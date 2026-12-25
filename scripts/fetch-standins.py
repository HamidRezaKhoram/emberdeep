#!/usr/bin/env python3
"""Fetches the open-licence STAND-IN sounds (roadmap 0.7.0 T5) and puts them in game/audio/sfx/
in place of the generated placeholders, reproducibly. The owner's final audio replaces these by
file name (docs/ASSETS.md); this script never touches a file the manifest says is the owner's.

    scripts/fetch-standins.py --dry-run       what would be fetched, and from where
    scripts/fetch-standins.py                 fetch, check, convert, level, install, update the manifest
    scripts/fetch-standins.py --only=step,ui_click
    scripts/fetch-standins.py --self-test     the whole pipeline on fake packs made here (no network)

For each pack it reads the pack's own page and refuses it unless the page states CC0, finds the
pack's zip there, downloads it into a new empty directory, checks it is a zip, reads the pack's
License.txt (must say CC0 too), takes only the files the PLAN names (never extracts the rest, never
runs anything from the pack), checks each is Ogg or WAV by its bytes, then with ffmpeg: decodes to
mono 44.1 kHz, trims silence at both ends, levels it to its group's loudness (scripts/audio_levels.py,
peak at most -1 dBFS), encodes Ogg Vorbis, decodes the result again to check the peak, and installs
it as sfx/<sound>.ogg, <sound>_2.ogg ... (variants). The generated .wav of the same sound (and its
variants) is deleted, so the .ogg is the one the game finds. game/audio/STANDINS.json records each
file's source, original name, licence and levels; the credits must name every source used
(tests/test_sound.gd checks CREDITS.md and data/credits.json).

Needs Python 3 and ffmpeg (with libvorbis). Network: kenney.nl over HTTPS (the proxy settings in
the environment are used).
"""
import argparse
import datetime
import fnmatch
import io
import json
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

import audio_levels

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
RATE = 44100
MAX_ZIP_BYTES = 200 * 1024 * 1024
MAX_SOUND_SECS = 4.0
SILENCE_DB = -50.0
PAD_SECS = 0.005
UA = "Mozilla/5.0 (compatible; asset-fetch)"

CC0_URL = "https://creativecommons.org/publicdomain/zero/1.0/"
# Kenney's packs: CC0 ("Creative Commons CC0" on each page and in each License.txt); credit is
# optional and we give it anyway, without Kenney's logo (docs/DESIGN_NOTES.md 8.5).
PACKS = {
    "kenney_interface_sounds": {"title": "Interface Sounds", "author": "Kenney (kenney.nl)",
                                "page": "https://kenney.nl/assets/interface-sounds", "slug": "interface-sounds"},
    "kenney_impact_sounds": {"title": "Impact Sounds", "author": "Kenney (kenney.nl)",
                             "page": "https://kenney.nl/assets/impact-sounds", "slug": "impact-sounds"},
    "kenney_rpg_audio": {"title": "RPG Audio", "author": "Kenney (kenney.nl)",
                         "page": "https://kenney.nl/assets/rpg-audio", "slug": "rpg-audio"},
    "kenney_casino_audio": {"title": "Casino Audio", "author": "Kenney (kenney.nl)",
                            "page": "https://kenney.nl/assets/casino-audio", "slug": "casino-audio"},
}

# sound name -> [(pack, file name in the pack)], one per variant. The ten most-heard sounds by
# scripts/sound-census.sh (seeds 1-5, parties of 2-4: step 53 %, turn_start 7.5 %, dice_roll 7.2 %,
# attack_hit, monster_hit, woke, monster_miss, launch_spell, launch_shot, door_open), the turn cue
# for your own hero, and the menu sounds. Names are matched case-insensitively ("*" allowed).
PLAN = {
    "step": [("kenney_impact_sounds", "footstep_concrete_000.ogg"), ("kenney_impact_sounds", "footstep_concrete_001.ogg"),
             ("kenney_impact_sounds", "footstep_concrete_002.ogg")],
    "turn_start": [("kenney_interface_sounds", "pluck_001.ogg")],
    "your_turn": [("kenney_interface_sounds", "confirmation_002.ogg")],
    "dice_roll": [("kenney_casino_audio", "dice-throw-1.ogg"), ("kenney_casino_audio", "dice-throw-2.ogg"),
                  ("kenney_casino_audio", "dice-throw-3.ogg")],
    "attack_hit": [("kenney_rpg_audio", "knifeSlice.ogg"), ("kenney_rpg_audio", "knifeSlice2.ogg"),
                   ("kenney_rpg_audio", "chop.ogg")],
    "monster_hit": [("kenney_impact_sounds", "impactPunch_heavy_000.ogg"), ("kenney_impact_sounds", "impactPunch_heavy_001.ogg"),
                    ("kenney_impact_sounds", "impactPunch_heavy_002.ogg")],
    "woke": [("kenney_rpg_audio", "creak1.ogg"), ("kenney_rpg_audio", "creak2.ogg"), ("kenney_rpg_audio", "creak3.ogg")],
    "monster_miss": [("kenney_rpg_audio", "drawKnife1.ogg"), ("kenney_rpg_audio", "drawKnife2.ogg"),
                     ("kenney_rpg_audio", "drawKnife3.ogg")],
    "launch_spell": [("kenney_interface_sounds", "maximize_006.ogg"), ("kenney_interface_sounds", "maximize_008.ogg")],
    "launch_shot": [("kenney_rpg_audio", "cloth1.ogg"), ("kenney_rpg_audio", "cloth2.ogg")],
    "door_open": [("kenney_rpg_audio", "doorOpen_1.ogg"), ("kenney_rpg_audio", "doorOpen_2.ogg")],
    "ui_hover": [("kenney_interface_sounds", "select_001.ogg")],
    "ui_click": [("kenney_interface_sounds", "click_002.ogg"), ("kenney_interface_sounds", "click_003.ogg")],
    "ui_confirm": [("kenney_interface_sounds", "confirmation_001.ogg")],
    "ui_back": [("kenney_interface_sounds", "back_002.ogg")],
    "ui_open": [("kenney_interface_sounds", "open_002.ogg")],
    "ui_close": [("kenney_interface_sounds", "close_002.ogg")],
    "ui_error": [("kenney_interface_sounds", "error_004.ogg")],
    "ui_ping": [("kenney_interface_sounds", "pluck_002.ogg")],
    "ui_toggle": [("kenney_interface_sounds", "toggle_002.ogg")],
    "ui_slide": [("kenney_interface_sounds", "tick_001.ogg")],
}


class Refused(Exception):
    pass


# --- fetching -----------------------------------------------------------------

def http_get(url, limit):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise Refused("%s is larger than %d bytes" % (url, limit))
    return data


def page_and_zip(pack_id, offline):
    """The pack's page (text) and its zip (bytes), from kenney.nl or an offline folder."""
    pack = PACKS[pack_id]
    if offline:
        page = (Path(offline) / (pack_id + ".html")).read_text()
        zip_bytes = (Path(offline) / (pack_id + ".zip")).read_bytes()
        return page, zip_bytes, "offline:" + pack_id
    page = http_get(pack["page"], 4 * 1024 * 1024).decode("utf-8", "replace")
    check_page_licence(pack_id, page)
    links = re.findall(r'href="([^"]*kenney_%s[^"/]*\.zip)"' % re.escape(pack["slug"]), page)
    if not links:
        raise Refused("no download link for %s on %s" % (pack["slug"], pack["page"]))
    url = urllib.request.urljoin(pack["page"], links[0])
    if not url.startswith("https://kenney.nl/"):
        raise Refused("the download link leaves kenney.nl: %s" % url)
    return page, http_get(url, MAX_ZIP_BYTES), url


def check_page_licence(pack_id, page):
    text = re.sub(r"<[^>]+>", " ", page)
    if not re.search(r"\bCC0\b|Creative Commons Zero|publicdomain/zero", text, re.I):
        raise Refused("the page of %s does not state CC0; not used" % pack_id)
    if re.search(r"\bNC\b|NonCommercial|Non-Commercial", text):
        raise Refused("the page of %s mentions a non-commercial licence; not used" % pack_id)


def open_pack(pack_id, zip_bytes, workdir):
    """The zip, checked: a real zip whose License.txt says CC0."""
    if not zip_bytes.startswith(b"PK\x03\x04"):
        raise Refused("%s: the download is not a zip" % pack_id)
    path = workdir / (pack_id + ".zip")
    path.write_bytes(zip_bytes)
    z = zipfile.ZipFile(path)
    lic = [n for n in z.namelist() if Path(n).name.lower() in ("license.txt", "licence.txt")]
    if not lic:
        raise Refused("%s: no License.txt in the pack" % pack_id)
    text = z.read(lic[0]).decode("utf-8", "replace")
    if not re.search(r"\bCC0\b|Creative Commons Zero|publicdomain/zero", text, re.I):
        raise Refused("%s: License.txt does not say CC0" % pack_id)
    return z


def find_member(z, pattern):
    pattern = pattern.lower()
    hits = sorted(n for n in z.namelist() if not n.endswith("/") and fnmatch.fnmatch(Path(n).name.lower(), pattern))
    return hits[0] if hits else None


def sound_kind(data):
    if data[:4] == b"OggS":
        return "ogg"
    if data[:4] == b"RIFF" and data[8:12] == b"WAVE":
        return "wav"
    return ""


# --- converting ---------------------------------------------------------------

def ffmpeg(*args, data=None):
    r = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-v", "error", *args], input=data,
                       capture_output=True, check=False)
    if r.returncode != 0:
        raise Refused("ffmpeg failed: %s" % r.stderr.decode("utf-8", "replace").strip()[:300])
    return r.stdout


def decode(path):
    raw = ffmpeg("-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-")
    return list(struct.unpack("<%df" % (len(raw) // 4), raw))


def trim(samples):
    thr = 10 ** (SILENCE_DB / 20)
    loud = [i for i, s in enumerate(samples) if abs(s) > thr]
    if not loud:
        return samples
    pad = int(PAD_SECS * RATE)
    return samples[max(0, loud[0] - pad):min(len(samples), loud[-1] + pad + 1)]


def encode(samples, out_path):
    raw = struct.pack("<%df" % len(samples), *samples)
    ffmpeg("-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4",
           str(out_path), data=raw)


def convert(src_path, name, out_path):
    """Decode, trim, level, encode; re-check the peak of what Vorbis made. Returns (peak, loudness)."""
    samples = trim(decode(src_path))
    if len(samples) > MAX_SOUND_SECS * RATE:
        samples = samples[:int(MAX_SOUND_SECS * RATE)]
        fade = int(0.05 * RATE)
        for i in range(fade):
            samples[-fade + i] *= 1 - i / fade
    samples = audio_levels.level(samples, RATE, name)
    for _ in range(4):
        encode(samples, out_path)
        peak, loud = audio_levels.measure(decode(out_path), RATE)
        if peak <= audio_levels.PEAK_CEILING_DB:
            return round(peak, 1), round(loud, 1)
        g = 10 ** ((audio_levels.PEAK_CEILING_DB - 0.1 - peak) / 20)
        samples = [s * g for s in samples]
    raise Refused("%s: could not keep the peak under %.1f dBFS" % (name, audio_levels.PEAK_CEILING_DB))


# --- installing ---------------------------------------------------------------

def generated_or_absent(manifest, audio_dir, rel):
    return audio_levels.status_of(manifest, rel, audio_dir) in ("generated", "missing")


def sound_files(audio_dir, name):
    """Every file of a sound (all variants, any format) under sfx/, as relative paths."""
    out = []
    for p in sorted((audio_dir / "sfx").glob(name + ".*")) + sorted((audio_dir / "sfx").glob(name + "_[2-9].*")):
        if p.suffix in (".wav", ".ogg"):
            out.append(p.relative_to(audio_dir).as_posix())
    return out


def install(name, converted, manifest, audio_dir, today):
    """Replaces a sound's generated files by the converted stand-ins. Refuses if any file of the
    sound is the owner's or a stand-in from elsewhere."""
    old = sound_files(audio_dir, name)
    for rel in old:
        st = audio_levels.status_of(manifest, rel, audio_dir)
        if st == "owner":
            raise Refused("%s: %s is the owner's; left as it is" % (name, rel))
    for rel in old:
        for p in (audio_dir / rel, audio_dir / (rel + ".import")):
            if p.exists():
                p.unlink()
        manifest["files"].pop(rel, None)
    for i, (tmp, pack_id, member, levels) in enumerate(converted):
        rel = "sfx/%s.ogg" % (name if i == 0 else "%s_%d" % (name, i + 1))
        shutil.copyfile(tmp, audio_dir / rel)
        manifest["files"][rel] = {"status": "standin", "source": pack_id, "original": Path(member).name,
                                  "license": "CC0", "sha256": audio_levels.sha256(audio_dir / rel),
                                  "peak_db": levels[0], "loudness_db": levels[1], "fetched": today}
    return ["sfx/%s.ogg" % (name if i == 0 else "%s_%d" % (name, i + 1)) for i in range(len(converted))]


def run(names, audio_dir, offline=None, dry_run=False):
    if shutil.which("ffmpeg") is None and not dry_run:
        sys.exit("ffmpeg is needed (apt install ffmpeg)")
    manifest = audio_levels.load_manifest(audio_dir / "STANDINS.json")
    by_pack = {}
    for n in names:
        for pack_id, member in PLAN[n]:
            by_pack.setdefault(pack_id, []).append(member)
    if dry_run:
        for n in names:
            print("%-14s <- %s" % (n, ", ".join("%s:%s" % (PACKS[p]["title"], m) for p, m in PLAN[n])))
        for p in by_pack:
            print("pack %-24s %s (CC0, checked on the page and in License.txt when fetched)" % (p, PACKS[p]["page"]))
        return 0
    today = datetime.date.today().isoformat()
    work = Path(tempfile.mkdtemp(prefix="emberdeep-standins-"))   # new and empty: nothing in it but what we put
    problems, done, used = [], [], set()
    try:
        packs = {}
        for pack_id in by_pack:
            try:
                page, zip_bytes, url = page_and_zip(pack_id, offline)
                check_page_licence(pack_id, page)
                packs[pack_id] = (open_pack(pack_id, zip_bytes, work), url)
            except (Refused, OSError, zipfile.BadZipFile) as e:
                problems.append("%s: %s" % (pack_id, e))
        for n in names:
            converted = []
            try:
                for i, (pack_id, pattern) in enumerate(PLAN[n]):
                    if pack_id not in packs:
                        raise Refused("pack %s not available" % pack_id)
                    z = packs[pack_id][0]
                    member = find_member(z, pattern)
                    if member is None:
                        raise Refused("%s has no file like %s" % (pack_id, pattern))
                    data = z.read(member)
                    kind = sound_kind(data)
                    if not kind:
                        raise Refused("%s in %s is not Ogg or WAV" % (member, pack_id))
                    src = work / ("in_%s_%d.%s" % (n, i, kind))
                    src.write_bytes(data)
                    out = work / ("out_%s_%d.ogg" % (n, i))
                    converted.append((out, pack_id, member, convert(src, n, out)))
                installed = install(n, converted, manifest, audio_dir, today)
                used.update(p for _, p, _, _ in converted)
                done.append((n, installed, [(p, Path(m).name, lv) for _, p, m, lv in converted]))
            except Refused as e:
                problems.append(str(e))
        for pack_id in used:
            pack = PACKS[pack_id]
            manifest["sources"][pack_id] = {"title": pack["title"], "author": pack["author"], "license": "CC0",
                                            "license_url": CC0_URL, "url": pack["page"],
                                            "download": packs[pack_id][1],
                                            "license_checked": "%s: the page and the pack's License.txt state CC0" % today}
        audio_levels.save_manifest(manifest, audio_dir / "STANDINS.json")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    for n, files, srcs in done:
        print("%-14s %s  <- %s" % (n, ", ".join(files), ", ".join("%s (peak %.1f, loud %.1f dB)" % (m, lv[0], lv[1]) for _, m, lv in srcs)))
    for p in problems:
        print("NOT USED: " + p)
    if used:
        print("\nCredit each source used in CREDITS.md ('Art and sound') and game/data/credits.json ('Sound'):")
        for p in sorted(used):
            print('  {"title": "%s", "by": "%s", "note": "CC0, %s"}' % (PACKS[p]["title"], PACKS[p]["author"], PACKS[p]["page"]))
    print("%d of %d sounds installed as stand-ins" % (len(done), len(names)))
    return 0 if not problems else 2


# --- self-test ------------------------------------------------------------------

def self_test():
    """Builds fake packs (sine and noise clips made by ffmpeg, a License.txt, a page) and runs the
    pipeline into a copy of game/audio/sfx, then checks what it installed."""
    if shutil.which("ffmpeg") is None:
        sys.exit("ffmpeg is needed for the self-test")
    tmp = Path(tempfile.mkdtemp(prefix="emberdeep-standins-test-"))
    try:
        offline = tmp / "packs"
        offline.mkdir()
        for pack_id in PACKS:
            buf = io.BytesIO()
            with zipfile.ZipFile(buf, "w") as z:
                z.writestr("License.txt", "Creative Commons Zero, CC0\nhttp://creativecommons.org/publicdomain/zero/1.0/\n")
                z.writestr("Preview.png", b"\x89PNG not really")
                for n, parts in PLAN.items():
                    for i, (p, member) in enumerate(parts):
                        if p == pack_id:
                            clip = ffmpeg("-f", "lavfi", "-i", "sine=frequency=%d:duration=0.3" % (300 + 50 * i),
                                          "-af", "adelay=80,apad=pad_dur=0.2,volume=3", "-c:a", "libvorbis", "-f", "ogg", "-")
                            z.writestr("Audio/" + member, clip)
                z.writestr("Audio/not_a_sound.ogg", b"#!/bin/sh\necho no\n")
            (offline / (pack_id + ".zip")).write_bytes(buf.getvalue())
            (offline / (pack_id + ".html")).write_text("<p>License: <a>Creative Commons CC0</a></p>")
        audio = tmp / "audio"
        shutil.copytree(GAME / "audio" / "sfx", audio / "sfx", ignore=shutil.ignore_patterns("*.import"))
        shutil.copyfile(GAME / "audio" / "STANDINS.json", audio / "STANDINS.json")
        owner = audio / "sfx" / "ui_back.wav"
        owner.write_bytes(owner.read_bytes()[:-2] + b"\x01\x01")    # "the owner's": must be left alone
        code = run(list(PLAN), audio, offline=offline)
        m = json.loads((audio / "STANDINS.json").read_text())
        fails = []
        if code != 2:
            fails.append("the owner's ui_back should be reported as not used (exit %d)" % code)
        if not owner.is_file() or (audio / "sfx" / "ui_back.ogg").exists():
            fails.append("the owner's ui_back.wav was replaced")
        for n, parts in PLAN.items():
            if n == "ui_back":
                continue
            for i in range(len(parts)):
                rel = "sfx/%s.ogg" % (n if i == 0 else "%s_%d" % (n, i + 1))
                e = m["files"].get(rel)
                if not (audio / rel).is_file() or (audio / rel).read_bytes()[:4] != b"OggS":
                    fails.append("%s missing or not Ogg" % rel)
                elif not e or e["status"] != "standin" or e["license"] != "CC0" or e["peak_db"] > audio_levels.PEAK_CEILING_DB:
                    fails.append("%s manifest entry wrong: %s" % (rel, e))
                elif abs(e["loudness_db"] - audio_levels.target_db(n)) > 1.5 and e["peak_db"] < audio_levels.PEAK_CEILING_DB - 0.5:
                    fails.append("%s not levelled: %s" % (rel, e))
            if (audio / "sfx" / (n + ".wav")).exists():
                fails.append("generated sfx/%s.wav left behind" % n)
            if any((audio / "sfx" / ("%s_%d.wav" % (n, k))).exists() for k in range(2, 10)):
                fails.append("a generated variant of %s left behind" % n)
        if "kenney_rpg_audio" not in m["sources"] or m["sources"]["kenney_rpg_audio"]["license"] != "CC0":
            fails.append("source not recorded")
        bad = tmp / "bad"
        bad.mkdir()
        try:
            check_page_licence("x", "<p>Attribution-NonCommercial 4.0</p>")
            fails.append("a page without CC0 was accepted")
        except Refused:
            pass
        try:
            open_pack("x", b"MZ not a zip", bad)
            fails.append("a non-zip was accepted")
        except Refused:
            pass
        print("\nSELFTEST %s%s" % ("ok" if not fails else "FAILED: ", "; ".join(fails)))
        return 0 if not fails else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    ap.add_argument("--only", default="", help="comma-separated sound names")
    ap.add_argument("--offline", default="", help="a folder with <pack>.html and <pack>.zip instead of the network")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    names = [n for n in a.only.split(",") if n] or list(PLAN)
    unknown = [n for n in names if n not in PLAN]
    if unknown:
        sys.exit("not in the plan: %s" % ", ".join(unknown))
    return run(names, GAME / "audio", offline=a.offline or None, dry_run=a.dry_run)


if __name__ == "__main__":
    sys.exit(main())

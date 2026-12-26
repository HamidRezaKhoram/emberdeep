#!/usr/bin/env python3
"""Compare two folders of screenshots pixel for pixel (0.13.0 T0: the BoardView seam must
change no pixel of the top-down pictures).

    scripts/compare-shots.py BEFORE_DIR AFTER_DIR [--ignore=name1,name2] [--diff=OUT_DIR]
                             [--learn=NOISE.json] [--known=NOISE.json]

Every PNG in BEFORE_DIR must exist in AFTER_DIR with the same size and the same RGBA bytes.
Prints one line per picture that differs (how many pixels, the box they're in), then a summary
`COMPARE compared=N identical=N differ=N missing=N extra=N`; exits 1 if any differ or are
missing. --ignore skips pictures known to vary from run to run (e.g. ones that show the clock
or the frame rate); they are counted as `ignored=`. --diff writes a red-on-grey picture of each
difference.

Some pictures vary from run to run on the same code even under Godot's --fixed-fps (the rolling
die shows a random face, the end screen and the saved delves show dates, the performance
overlay real numbers). --learn=NOISE.json run on two "before" folders records, per picture,
the box its differences fall in; --known=NOISE.json then counts a picture whose differences all
lie inside its recorded box (grown by 4 px) as `noise=` instead of `differ=` (identical but for
what varies on the unchanged code too). A "*" entry in NOISE.json is a box that may vary in any
picture: the rolling die in the HUD's lower right shows a random face while it tumbles (its own
RandomNumberGenerator, randomized), [930, 470, 965, 516] at 1280x720. Needs Pillow (python3-pil), which only this script uses.
"""
import os
import sys

from PIL import Image, ImageChops


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
    if len(args) != 2:
        print(__doc__)
        return 2
    before, after = args
    ignore = set(n for n in opts.get("ignore", "").split(",") if n)
    diff_dir = opts.get("diff", "")
    learn = opts.get("learn", "")
    known = {}
    if opts.get("known"):
        import json
        known = json.load(open(opts["known"]))
    learned = {}
    noise = 0
    if diff_dir:
        os.makedirs(diff_dir, exist_ok=True)
    names_b = sorted(n for n in os.listdir(before) if n.endswith(".png"))
    names_a = set(n for n in os.listdir(after) if n.endswith(".png"))
    same = differ = missing = ignored = 0
    for name in names_b:
        stem = name[:-4]
        if stem in ignore or name in ignore:
            ignored += 1
            continue
        if name not in names_a:
            print("MISSING %s" % name)
            missing += 1
            continue
        a = Image.open(os.path.join(before, name)).convert("RGBA")
        b = Image.open(os.path.join(after, name)).convert("RGBA")
        if a.size != b.size:
            print("DIFFER %s size %s vs %s" % (name, a.size, b.size))
            differ += 1
            continue
        if a.tobytes() == b.tobytes():
            same += 1
            continue
        d = ImageChops.difference(a, b)
        box = d.convert("RGB").getbbox() or d.getchannel("A").getbbox()
        mask = d.convert("L").point(lambda v: 255 if v else 0)
        count = mask.histogram()[255]
        if learn:
            learned[name] = list(box)
        k = known.get(name)
        die = known.get("*")   # a box that varies in any picture (the rolling die's random face)
        if die and box[0] >= die[0] and box[1] >= die[1] and box[2] <= die[2] and box[3] <= die[3]:
            k = die
        if k and box[0] >= k[0] - 4 and box[1] >= k[1] - 4 and box[2] <= k[2] + 4 and box[3] <= k[3] + 4:
            print("NOISE %s pixels=%d box=%s (inside the run-to-run box %s)" % (name, count, box, k))
            noise += 1
            continue
        print("DIFFER %s pixels=%d box=%s" % (name, count, box))
        differ += 1
        if diff_dir:
            out = Image.blend(a.convert("RGB"), Image.new("RGB", a.size, (60, 60, 60)), 0.7)
            out.paste((255, 0, 0), mask=mask)
            out.save(os.path.join(diff_dir, name))
    extra = len(names_a - set(names_b))
    if learn:
        import json
        old = json.load(open(learn)) if os.path.exists(learn) else {}
        for n, b in learned.items():   # several runs: the union of their boxes
            o = old.get(n)
            old[n] = b if not o else [min(o[0], b[0]), min(o[1], b[1]), max(o[2], b[2]), max(o[3], b[3])]
        json.dump(old, open(learn, "w"), indent=1, sort_keys=True)
        print("LEARNED %d pictures that vary run to run -> %s" % (len(learned), learn))
        return 0
    print("COMPARE compared=%d identical=%d noise=%d differ=%d missing=%d extra=%d ignored=%d"
          % (same + differ + noise, same, noise, differ, missing, extra, ignored))
    return 1 if differ or missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

# Builds and releases

How the downloadable executables are made, and what people see the first time they open one.

## The three builds

`scripts/export-all.sh` exports every desktop build from one Linux or macOS machine. It uses the
presets in `game/export_presets.cfg`, and the export templates from `scripts/fetch-godot.sh --templates`.

| Preset | Output | What it is |
|---|---|---|
| `Linux` | `build/linux/emberdeep.x86_64` | x86_64, one file, game data embedded |
| `Windows Desktop` | `build/windows/Emberdeep.exe` | x86_64, one file, game data embedded, icon and version info set (Godot's built-in resource editor, no rcedit needed), **not code-signed** |
| `macOS` | `build/macos/Emberdeep.zip` | `Emberdeep.app`, universal (Intel and Apple silicon), **ad-hoc signed, not notarized** |

`scripts/export-all.sh linux windows` builds just those. `--package` also writes
`build/dist/Emberdeep-<version>-linux-x86_64.tar.gz`, `…-windows-x86_64.exe` and `…-macos-universal.zip`:
the files to hand out. The Linux file goes in a `.tar.gz` because a plain download loses the executable bit.
Next to them it writes `Emberdeep-<version>-licenses.txt` (the Credits screen's text: the SRD 5.2.1
attribution, fonts, worlds, Godot's license notice, its third-party components and the full text of
their licenses; [LEGAL.md](LEGAL.md)) and `SHA256SUMS` (one line per file, checked once written;
`sha256sum -c SHA256SUMS` in the folder, `shasum -a 256 -c` on macOS).
The script fails if an export fails, an output is missing or under 20 MB, the licenses file lacks the
attributions, or the checksums don't verify.

The macOS universal build needs both VRAM texture formats to be imported, so `project.godot` sets
`rendering/textures/vram_compression/import_etc2_astc=true`. Leave that setting on.

Any build accepts `-- --smoke [--shot=out.png] [--steps=N]` for the bot run (needs a window; on a
headless Linux box use `xvfb-run -a build/linux/emberdeep.x86_64 -- --smoke`).

## Making a release

1. Set `config/version` in `game/project.godot`. It is the version everywhere: the title screen
   (`v0.4.0` under the buttons), the window's title bar (`Emberdeep 0.4.0`), the version check
   between host and friends, saves, the Windows file properties and the macOS app. Move the
   CHANGELOG's Unreleased section under the new version.
2. Before tagging: `scripts/run-tests.sh`, `scripts/bench.sh`, `scripts/net-scenarios.sh`, and at
   least once per release `scripts/soak.sh` (an hour; or the CI soak job by hand) and the
   two-machine [PLAYTEST_CHECKLIST.md](PLAYTEST_CHECKLIST.md). `scripts/export-all.sh --package`
   locally is a dry run of the build job.
3. Commit, then tag and push: `git tag v0.1.0 && git push origin v0.1.0`.
4. CI (`.github/workflows/ci.yml`) runs the tests (and a one-minute soak), refuses a tag that
   doesn't match `config/version`, builds all three on Linux, checks them (PE32+ exe, universal
   Mach-O in the app, Linux smoke run under Xvfb), uploads them with the licenses file and
   `SHA256SUMS` as workflow artifacts, checks the checksums again, and attaches all five files to
   a GitHub Release named after the tag, with generated release notes.

Running the workflow by hand (Actions > CI > Run workflow) builds and uploads the artifacts without
making a release; their version reads `<config/version>-dev.<commit>`.

What was checked without GitHub (there is no `act` here): the workflow parses as YAML with the
jobs `test`, `soak`, `net-soak`, `build`, `release`; `scripts/export-all.sh --package` builds the
five files; the build job's checks (`file` on the exe, `unzip` and `file` on the Mach-O) and the
release job's `sha256sum -c SHA256SUMS` pass on them; the tag check accepts `v0.4.0` for
`config/version="0.4.0"`; the packaged Linux build runs the smoke bot under Xvfb and writes its log
to `user://logs/`.

## Logs in release builds

Godot writes every run's output to `user://logs/godot.log` in release builds too
(`debug/file_logging/enable_file_logging.pc` is on by default for desktop platforms; Emberdeep
doesn't change it) and keeps 5 older ones (`max_log_files`). Where `user://` is on each system,
and what to send with a bug report: [PLAY_WITH_FRIENDS.md](PLAY_WITH_FRIENDS.md#if-something-goes-wrong).

## First launch: warnings for unsigned builds

The Windows and macOS builds aren't signed with a paid certificate, so each system warns the
first time. This is expected.

- **macOS (Gatekeeper):** unzip, then right-click (or Control-click) `Emberdeep.app` > **Open** >
  **Open**. On macOS 15 and later, if that offers no Open button, try to open it once, then go to
  System Settings > Privacy & Security and choose **Open Anyway**. Or, in Terminal:
  `xattr -dr com.apple.quarantine /path/to/Emberdeep.app`. After that it opens normally.
- **Windows (SmartScreen):** on "Windows protected your PC", choose **More info** > **Run anyway**.
- **Linux:** `tar xzf Emberdeep-*-linux-x86_64.tar.gz && ./emberdeep.x86_64`.

For LAN games, the host's firewall must let the game in (UDP 24565 for the game, 24566 for
discovery; see [NETWORKING.md](NETWORKING.md)). Windows asks the first time someone hosts (macOS
too, if its firewall is on): allow it on private networks.

## Not done yet

Code signing and notarization (Apple Developer ID; a Windows certificate), Windows on ARM, and
Linux packages (AppImage, Flatpak) are open items in [ROADMAP.md](ROADMAP.md) (M5).

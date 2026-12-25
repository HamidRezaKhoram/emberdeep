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
The script fails if an export fails or an output is missing or under 20 MB.

The macOS universal build needs both VRAM texture formats to be imported, so `project.godot` sets
`rendering/textures/vram_compression/import_etc2_astc=true`. Leave that setting on.

Any build accepts `-- --smoke [--shot=out.png] [--steps=N]` for the bot run (needs a window; on a
headless Linux box use `xvfb-run -a build/linux/emberdeep.x86_64 -- --smoke`).

## Making a release

1. Set `config/version` in `game/project.godot` (shown in the Windows file properties and the macOS app).
2. Commit, then tag and push: `git tag v0.1.0 && git push origin v0.1.0`.
3. CI (`.github/workflows/ci.yml`) runs the tests, builds all three on Linux, checks them
   (PE32+ exe, universal Mach-O in the app, Linux smoke run under Xvfb), uploads them as workflow
   artifacts, and attaches them to a GitHub Release named after the tag.

Running the workflow by hand (Actions > CI > Run workflow) builds and uploads the artifacts without
making a release; their version reads `<config/version>-dev.<commit>`.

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

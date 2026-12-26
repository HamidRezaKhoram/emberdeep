class_name Settings
extends RefCounted
## Player settings in user://settings.cfg (on Linux: ~/.local/share/godot/app_userdata/Emberdeep/).
## The Claude API key is read from the ANTHROPIC_API_KEY environment variable first;
## a key saved in the file is stored as plain text, so the env var is preferred.

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"player": {"name": "Adventurer", "build": {}},   # also class, species, background; build: the hand-picked parts (Character.CUSTOM_KEYS), {} = quick
	"controls": {
		"move_repeat_delay": 0.22,      # seconds before a held move repeats
		"move_repeat_interval": 0.11,   # seconds between repeats while held
		"click_to_move": true,          # left click on the floor walks there (clicks on creatures act either way)
		"glyphs": "auto",               # button pictures: auto (follow the pad's name), xbox, playstation, switch, steamdeck
		"enemy_speed": "normal",        # creatures' turns play back: normal | fast | instant (any key skips)
		"confirm_risky": true,          # ask once before a move that provokes, leaves a dying friend, or wastes a turn
	},
	"audio": {                          # volumes, 0.0 to 1.0
		"master": 1.0,
		"music": 0.8,
		"sfx": 1.0,
		"ambience": 0.7,
		"ui": 0.8,                       # menu and HUD sounds (the UI bus)
	},
	"ui": {
		"scale": 1.0,                   # text and HUD size, 0.75 to 2.0 (e.g. 1.25 on a Steam Deck)
		"reduce_motion": false,         # no screen shake, tumbling dice, flicker or typed-out text
		"colours": "default",           # hero colours: default (Okabe-Ito), deuteranopia, protanopia, tritanopia
		"font": "opensans",             # the UI font: opensans (Open Sans, the default since 0.10.0) or atkinson (Atkinson Hyperlegible)
		"font_chosen": false,           # true once the player picks a font in Settings > Display (0.10.0: see migrate_font)
		"follow_turns": true,           # in a fight the view eases to whoever acts
		"show_fps": false,              # the compact performance readout (FPS, frame ms, MB) in a corner of the map
	},
	"hints": {                          # first-run hints (game/scripts/ui/hints.gd): each is shown until done once
		"enabled": true,
		"move": false, "talk": false, "switch_hero": false, "attack": false, "end_turn": false, "potion": false,
	},
	"game": {                           # 0.10.0 T1: the next delve (the lobby sets it; --run-length= for one game)
		"run_length": "standard",       # short (2 levels) | standard (3) | long (5): the lair waits on the last
	},
	"net": {
		"port": 24565,                  # UDP port to host on, and the default when joining (open it in the host's firewall)
	},
	# [input] holds optional per-action overrides, e.g. end_turn="key:Enter, joy_button:a"
	# (defaults: data/input/bindings.json, formats: docs/INPUT.md)
	"gm": {
		"provider": "offline",            # offline | local | claude
		"claude_model": "claude-opus-5-5",
		"claude_effort": "low",           # low keeps narration snappy; raise for richer GMing
		"claude_api_key": "",
		"local_url": "http://127.0.0.1:11434/v1/chat/completions",  # Ollama; llama-server and LM Studio work too
		"local_model": "llama3.1:8b",
	},
}


## `path` is for tests; the game always uses PATH.
static func load_config(path: String = PATH) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing file is fine: defaults fill in below
	migrate_font(cfg)
	for section in DEFAULTS:
		for key in DEFAULTS[section]:
			if not cfg.has_section_key(section, key):
				cfg.set_value(section, key, DEFAULTS[section][key])
	return cfg


## 0.10.0: Open Sans became the default UI font (it was Atkinson Hyperlegible in 0.9.0). A
## file from before 0.10.0 holds [ui] font = "atkinson" whether the player picked it or the
## game wrote its default (every save writes every key), so the two can't be told apart:
## such a file switches to Open Sans once. Files written since carry [ui] font_chosen, and a
## pick in Settings sets it true, so a later choice of Atkinson is never overridden. True
## when the font was switched.
static func migrate_font(cfg: ConfigFile) -> bool:
	if cfg.has_section_key("ui", "font_chosen") or str(cfg.get_value("ui", "font", "")) != "atkinson":
		return false
	cfg.set_value("ui", "font", "opensans")
	cfg.set_value("ui", "font_chosen", false)
	return true


static func ui_scale(cfg: ConfigFile) -> float:
	return clampf(float(cfg.get_value("ui", "scale", 1.0)), 0.75, 2.0)


## Calmer presentation: no camera shake or token nudges, dice show their result at once,
## torches don't flicker, narration appears whole. The rules are the same either way.
static func reduce_motion(cfg: ConfigFile) -> bool:
	return bool(cfg.get_value("ui", "reduce_motion", false))


## In a fight the camera follows whoever acts (Settings > Display > Follow turns).
static func follow_turns(cfg: ConfigFile) -> bool:
	return bool(cfg.get_value("ui", "follow_turns", true))


## Settings > Display > Show FPS: the performance overlay's compact readout (PerfOverlay),
## in every build.
static func show_fps(cfg: ConfigFile) -> bool:
	return bool(cfg.get_value("ui", "show_fps", false))


## How creatures' turns play back: "normal", "fast" or "instant" (anything else: normal).
static func enemy_speed(cfg: ConfigFile) -> String:
	var v := str(cfg.get_value("controls", "enemy_speed", "normal"))
	return v if v in Presenter.ENEMY_SPEEDS else "normal"


## Ask once before a risky move (RiskGuard).
static func confirm_risky(cfg: ConfigFile) -> bool:
	return bool(cfg.get_value("controls", "confirm_risky", true))


## The UDP port to host on and to try when a typed address has none (1024 to 65535).
static func net_port(cfg: ConfigFile) -> int:
	var p := int(cfg.get_value("net", "port", 24565))
	return p if p >= 1024 and p <= 65535 else 24565


static func save_config(cfg: ConfigFile, path: String = PATH) -> void:
	cfg.save(path)


static func claude_api_key(cfg: ConfigFile) -> String:
	var env := OS.get_environment("ANTHROPIC_API_KEY")
	if not env.is_empty():
		return env
	return str(cfg.get_value("gm", "claude_api_key", ""))

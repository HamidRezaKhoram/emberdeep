extends Node
## The intent icons' honesty check, in full (ROADMAP 0.9.0: 200 seeded bot fights, 95 % or
## more). Run: scripts/intent-check.sh [--fights=200] [--verbose]. Prints the rates, the
## mismatch reasons and each case, then plays the same games again without any preview and
## checks every game ends in the same state hash (the preview is read-only). docs/TESTING.md.


func _ready() -> void:
	GameData.ensure_loaded()
	GameState.debug_enabled = false
	var h := IntentHarness.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fights="):
			h.fights_wanted = maxi(1, a.trim_prefix("--fights=").to_int())
		elif a == "--verbose":
			h.verbose = true
	var t0 := Time.get_ticks_msec()
	var s := h.run()
	var plain := IntentHarness.new()
	plain.preview = false
	plain.fights_wanted = h.fights_wanted
	plain.run()
	var same := plain.hashes == h.hashes
	print("INTENTS games=%d fights=%d turns=%d shown_match=%d rate=%.2f%% immediate=%d/%d (%.2f%%) unshown=%d" % [s["games"], s["fights"], s["turns"],
		s["shown_match"], 100.0 * float(s["shown_rate"]), s["immediate_match"], s["immediate_turns"], 100.0 * float(s["immediate_rate"]), s["unshown"]])
	print("INTENTS reasons %s" % JSON.stringify(s["reasons"]))
	for m in s["mismatches"]:
		print("INTENTS case %s" % JSON.stringify(m))
	print("INTENTS read-only: %s (%d games, the same state hashes with and without previews)" % ["yes" if same else "NO", h.hashes.size()])
	print("INTENTS time %d ms" % (Time.get_ticks_msec() - t0))
	var unexplained := int(s["reasons"].get("unexplained", 0))
	var ok: bool = same and float(s["shown_rate"]) >= 0.95 and unexplained == 0 and int(s["fights"]) >= h.fights_wanted
	print("INTENTS %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)

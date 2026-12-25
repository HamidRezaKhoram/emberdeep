extends SceneTree
## Writes the Credits screen's text (CreditsScreen.plain_text(): the attributions, the
## worlds' sources, Godot's license notice, its third-party components and the full license
## texts) to a file, for the release packages (scripts/export-all.sh --package):
##   godot --headless --path game -s res://scripts/debug/write_credits.gd -- OUT.txt


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: -s res://scripts/debug/write_credits.gd -- OUT.txt")
		quit(2)
		return
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if f == null:
		printerr("cannot write %s" % args[0])
		quit(1)
		return
	f.store_string(CreditsScreen.plain_text())
	f.close()
	print("CREDITS %s" % args[0])
	quit(0)

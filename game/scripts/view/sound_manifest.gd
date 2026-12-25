class_name SoundManifest
extends RefCounted
## Reads audio/STANDINS.json: where every audio file came from and under which licence, so
## the dev gallery, `make-placeholders.py --list` and the credits can say which files are the
## owner's, which are stand-ins and which are generated (docs/ASSETS.md "The sound manifest").
## Read-only and view-only. A file whose bytes no longer match its entry (the owner saved
## over it) counts as the owner's; a name with no file is "missing".

const PATH := "res://audio/STANDINS.json"
const STATUSES := ["owner", "standin", "generated"]
const LICENSES := ["CC0", "CC-BY-3.0", "CC-BY-4.0", "OFL", "own"]

var files: Dictionary = {}     # "sfx/step.wav" -> entry
var sources: Dictionary = {}   # source id -> {title, author, url, license, license_url}
var root := "res://audio/"


static func open(path: String = PATH) -> SoundManifest:
	var m := SoundManifest.new()
	m.root = path.get_base_dir() + "/"
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text) if text != "" else null
	if data is Dictionary:
		m.files = data.get("files", {})
		m.sources = data.get("sources", {})
	return m


## "owner", "standin" or "generated" for a file under audio/ ("sfx/step.wav"); "missing" if
## there is no such file. A file with no entry, or whose SHA-256 differs from its entry, is
## the owner's (they saved their own over it).
func status_of(rel: String) -> String:
	var path := root + rel
	if not FileAccess.file_exists(path):
		return "missing"
	var e: Dictionary = files.get(rel, {})
	var st := str(e.get("status", "owner"))
	if st != "owner" and str(e.get("sha256", "")) != FileAccess.get_sha256(path):
		return "owner"
	return st


## The files of a sound name under sfx/ (every variant, .wav before .ogg as AssetLibrary
## looks), with each one's status, and the sound's overall status: the status every file
## shares, "mixed" if they differ, "missing" if there is none.
## {name, status, files: [{path, status, source, author, license}]}
func sound(sound_name: String, folder: String = "sfx") -> Dictionary:
	var out := {"name": sound_name, "status": "missing", "files": []}
	for i in AssetLibrary.MAX_VARIANTS:
		var stem := "%s/%s" % [folder, sound_name if i == 0 else "%s_%d" % [sound_name, i + 1]]
		var found := ""
		for ext in AssetLibrary.SOUND_EXTENSIONS:
			if FileAccess.file_exists(root + stem + "." + ext):
				found = stem + "." + ext
				break
		if found == "":
			break
		var e: Dictionary = files.get(found, {})
		var st := status_of(found)
		var src: Dictionary = sources.get(str(e.get("source", "")), {})
		out["files"].append({"path": found, "status": st, "source": str(e.get("source", "")),
			"author": "the owner" if st == "owner" else str(src.get("author", e.get("author", ""))),
			"license": "own" if st == "owner" else str(e.get("license", src.get("license", "")))})
	var seen := {}
	for f in out["files"]:
		seen[f["status"]] = true
	if seen.size() == 1:
		out["status"] = seen.keys()[0]
	elif seen.size() > 1:
		out["status"] = "mixed"
	return out


## Every audio file under the folder (sfx/, music/, ambience/, recursively), relative paths.
func audio_files() -> Array[String]:
	var out: Array[String] = []
	_walk("", out)
	out.sort()
	return out


func _walk(rel: String, out: Array[String]) -> void:
	var d := DirAccess.open(root + rel)
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension() in AssetLibrary.SOUND_EXTENSIONS:
			out.append(rel + f)
	for sub in d.get_directories():
		_walk(rel + sub + "/", out)

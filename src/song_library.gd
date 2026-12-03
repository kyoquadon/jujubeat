class_name SongLibrary
extends RefCounted
## Finds charts and songs on disk.
##
## Folders searched, in order:
##   res://charts           bundled original charts (in every build)
##   res://import           private songs: from the Godot editor, and inside a
##                          private build made with tools/build_private_apk.sh
##   <exe folder>/songs     private songs next to jujubeat.exe on PC builds
##   Documents/jujubeat/songs   on Android (shared storage, so songs can be
##                              copied in over USB and survive reinstalls)
## Sub-folders are searched too (a few levels deep), so songs can be grouped
## in packs: songs/<pack>/<song>/song.mp3 + song.memon.
## CI and shared builds never contain private songs (import/ is git-ignored, see
## CLAUDE.md content rules). A chart found in more than one folder is listed
## once; the copy in the player's songs folder wins, so edits there apply.

const AUDIO_EXTS: Array[String] = ["mp3", "ogg", "wav"]
const MAX_DEPTH := 3

var charts := PackedStringArray()      ## .memon paths
var uncharted := PackedStringArray()   ## audio files no chart points at


## The folder players drop their songs into for this build.
static func songs_dir() -> String:
	if OS.has_feature("editor"):
		return "res://import"
	if OS.has_feature("android"):
		return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("jujubeat/songs")
	if OS.has_feature("ios"):
		return "user://songs"
	return OS.get_executable_path().get_base_dir().path_join("songs")


## Android only: shared storage needs "All files access" (Android 11+) or
## storage permission (older). True when the songs folder cannot be read yet.
static func needs_storage_permission() -> bool:
	if not OS.has_feature("android"):
		return false
	var granted := OS.get_granted_permissions()
	return not (granted.has("android.permission.MANAGE_EXTERNAL_STORAGE")
		or granted.has("android.permission.READ_EXTERNAL_STORAGE"))


static func search_dirs() -> PackedStringArray:
	var out := PackedStringArray(["res://charts", "res://import"])
	var mine := songs_dir()
	if not out.has(mine):
		out.append(mine)
	return out


## Scans the search folders (or `dirs` when given, for tests).
func scan(dirs: PackedStringArray = PackedStringArray()) -> void:
	charts.clear()
	uncharted.clear()
	if dirs.is_empty():
		dirs = search_dirs()
	var audio := PackedStringArray()
	for d in dirs:
		_walk(d, 0, audio)
	_dedupe_charts()
	# An audio file is charted when some chart names it as its audio.
	var used := {}
	for c in charts:
		var song := MemonLoader.new().load_path(c)
		if song != null and song.audio_path != "":
			used[_norm(song.audio_path)] = true
	for a in audio:
		if not used.has(_norm(a)):
			uncharted.append(a)


## Keeps the last chart for each file name (later folders win).
func _dedupe_charts() -> void:
	var last := {}
	for i in charts.size():
		last[charts[i].get_file().to_lower()] = i
	var kept := PackedStringArray()
	for i in charts.size():
		if last[charts[i].get_file().to_lower()] == i:
			kept.append(charts[i])
	charts = kept


func _walk(dir: String, depth: int, audio: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f in files:
		var ext: String = f.get_extension().to_lower()
		if ext == "memon":
			charts.append(dir.path_join(f))
		elif AUDIO_EXTS.has(ext):
			audio.append(dir.path_join(f))
	if depth >= MAX_DEPTH:
		return
	var subs := Array(DirAccess.get_directories_at(dir))
	subs.sort()
	for s in subs:
		# Stems made by tools/stems/split_stems.py are not songs of their own.
		if not s.begins_with(".") and not s.ends_with(StemSet.SUFFIX):
			_walk(dir.path_join(s), depth + 1, audio)


static func _norm(path: String) -> String:
	return path.simplify_path().to_lower()

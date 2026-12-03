extends GutTest

const ROOT := "user://test_songs"


func before_each() -> void:
	_rm(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("pack/charted"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("pack/new"))
	# A charted song: chart points at the audio beside it.
	_write(ROOT.path_join("pack/charted/a.mp3"), "x")
	var d := ChartDraft.new()
	d.audio_file = "a.mp3"
	d.add_note(0, 0.0)
	_write(ROOT.path_join("pack/charted/a.memon"), d.to_memon_text())
	# Two songs with no chart yet.
	_write(ROOT.path_join("pack/new/b.ogg"), "x")
	_write(ROOT.path_join("c.wav"), "x")
	_write(ROOT.path_join("notes.txt"), "ignored")
	# Stems of b.ogg must not show up as songs.
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("pack/new/b.stems"))
	_write(ROOT.path_join("pack/new/b.stems/drums.ogg"), "x")


func after_each() -> void:
	_rm(ROOT)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for s in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(s))
	DirAccess.remove_absolute(dir)


func test_finds_charts_in_sub_folders() -> void:
	var lib := SongLibrary.new()
	lib.scan(PackedStringArray([ROOT]))
	assert_eq(lib.charts.size(), 1)
	assert_true(lib.charts[0].ends_with("pack/charted/a.memon"))


func test_lists_songs_without_a_chart() -> void:
	var lib := SongLibrary.new()
	lib.scan(PackedStringArray([ROOT]))
	var names := Array(lib.uncharted).map(func(p): return p.get_file())
	names.sort()
	assert_eq(names, ["b.ogg", "c.wav"])


func test_missing_folder_is_fine() -> void:
	var lib := SongLibrary.new()
	lib.scan(PackedStringArray(["user://no_such_folder"]))
	assert_eq(lib.charts.size(), 0)
	assert_eq(lib.uncharted.size(), 0)


func test_editor_uses_import_folder() -> void:
	# Tests run from the editor binary, so the private folder is import/.
	assert_eq(SongLibrary.songs_dir(), "res://import")
	assert_true(SongLibrary.search_dirs().has("res://charts"))


func test_difficulty_order_includes_hard() -> void:
	var s := Song.new()
	for d in ["EXT", "HARD", "ADV"]:
		s.charts[d] = Chart.new()
	assert_eq(s.difficulty_names(), ["ADV", "HARD", "EXT"])


func test_same_chart_in_two_folders_is_listed_once_and_later_folder_wins() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("bundled"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("mine"))
	var d := ChartDraft.new()
	d.audio_file = "s.mp3"
	d.add_note(0, 0.0)
	_write(ROOT.path_join("bundled/Song.memon"), d.to_memon_text())
	_write(ROOT.path_join("mine/song.memon"), d.to_memon_text())
	var lib := SongLibrary.new()
	lib.scan(PackedStringArray([ROOT.path_join("bundled"), ROOT.path_join("mine")]))
	assert_eq(lib.charts.size(), 1)
	assert_eq(lib.charts[0], ROOT.path_join("mine/song.memon"))


func test_bundled_private_folder_is_searched() -> void:
	assert_true(SongLibrary.search_dirs().has("res://import"))

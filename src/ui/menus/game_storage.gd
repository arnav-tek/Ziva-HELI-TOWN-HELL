extends RefCounted
## Tests select a separate directory before any autoload touches the real profile.
static func path_for(filename: String) -> String:
	var directory := OS.get_environment("ZIVA_TEST_DATA_DIR")
	if directory.is_empty():
		_migrate_desktop_save(filename)
		return "user://" + filename
	DirAccess.make_dir_recursive_absolute(directory)
	return directory.path_join(filename)

static func _migrate_desktop_save(filename: String) -> void:
	if OS.has_feature("web") or FileAccess.file_exists("user://" + filename):
		return
	var data_root := OS.get_user_data_dir().get_base_dir()
	var engine_directory := "godot" if OS.get_name() in ["Linux", "FreeBSD", "NetBSD", "OpenBSD"] else "Godot"
	var old_path := data_root.path_join(engine_directory).path_join("app_userdata/ZIVA HELI TOWN HELLL").path_join(filename)
	if FileAccess.file_exists(old_path):
		var error := DirAccess.copy_absolute(old_path, "user://" + filename)
		if error != OK:
			push_warning("Could not migrate %s: %s" % [filename, error_string(error)])

static func write_json(path: String, data: Dictionary) -> Error:
	var payload := JSON.stringify(data, "\t")
	if OS.has_feature("web"):
		var direct := FileAccess.open(path, FileAccess.WRITE)
		if not direct:
			return FileAccess.get_open_error()
		direct.store_string(payload)
		direct.flush()
		var web_err := direct.get_error()
		direct.close()
		return web_err
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	if FileAccess.file_exists(path):
		error = DirAccess.copy_absolute(path, path + ".bak")
		if error != OK:
			return error
	var ren_err := DirAccess.rename_absolute(temporary, path)
	if ren_err != OK:
		var fallback := FileAccess.open(path, FileAccess.WRITE)
		if not fallback:
			return ren_err
		fallback.store_string(payload)
		fallback.flush()
		var fb_err := fallback.get_error()
		fallback.close()
		DirAccess.remove_absolute(temporary)
		return fb_err
	return OK

class_name ExportSink
extends RefCounted
## Single owner for handing exported files (MIDI, WAV stems) to the user.
##
## - Web: triggers a browser download (unchanged from the original exporters).
## - Android: writes to the shared Download/Syntholiloquy/<subdir> folder so the
##   files are visible in Files apps and DAWs. If shared storage is not writable
##   (Android 10, or a device policy), it falls back to the app-specific external
##   folder (Android/data/<package>/files/Download/...), which never needs a
##   permission, and finally to user://.
## - Desktop / headless: writes under user://<subdir> (unchanged).
##
## Returns {"ok", "filename", "path", "byte_count"} or {"ok": false, "message"}.

const APP_FOLDER := "Syntholiloquy"


static func save_bytes(bytes: PackedByteArray, filename: String, mime: String, subdir: String) -> Dictionary:
	if bytes.is_empty():
		return {"ok": false, "message": "EMPTY FILE"}

	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, filename, mime)
		_track_export(filename, bytes.size(), "download")
		return _ok(filename, filename, bytes.size(), "download")

	# Ordered fallbacks: [folder, label]
	var candidates: Array = []
	if OS.has_feature("android"):
		var shared := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS, true)
		if not shared.is_empty():
			candidates.append([shared.path_join(APP_FOLDER).path_join(subdir), "shared"])
		var app_specific := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS, false)
		if not app_specific.is_empty():
			candidates.append([app_specific.path_join(APP_FOLDER).path_join(subdir), "app"])
	candidates.append([ProjectSettings.globalize_path("user://%s" % subdir), "user"])

	var last_err := OK
	for entry in candidates:
		var dir_path: String = entry[0]
		var where: String = entry[1]
		var mk := DirAccess.make_dir_recursive_absolute(dir_path)
		if mk != OK and not DirAccess.dir_exists_absolute(dir_path):
			last_err = mk
			continue
		var full_path := dir_path.path_join(filename)
		var f := FileAccess.open(full_path, FileAccess.WRITE)
		if f == null:
			last_err = FileAccess.get_open_error()
			continue
		f.store_buffer(bytes)
		f.close()
		_track_export(filename, bytes.size(), where)
		return _ok(filename, full_path, bytes.size(), where)

	push_warning("ExportSink: could not save %s (%s)" % [filename, error_string(last_err)])
	return {"ok": false, "message": "SAVE ERR"}


## Human-readable location for status toasts ("Download/Syntholiloquy/stems").
static func describe_location(result: Dictionary) -> String:
	var path := str(result.get("path", ""))
	var marker := "/Download/"
	var at := path.find(marker)
	if at >= 0:
		return path.substr(at + 1).get_base_dir()
	return path.get_base_dir()


static func _ok(filename: String, path: String, size: int, where: String) -> Dictionary:
	return {
		"ok": true,
		"filename": filename,
		"path": path,
		"byte_count": size,
		"location": where,
	}


static func _track_export(filename: String, size: int, where: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var tel := tree.root.get_node_or_null("AppTelemetry")
	if tel != null and tel.has_method("track"):
		tel.track("file_exported", {"ext": filename.get_extension(), "bytes": size, "where": where})

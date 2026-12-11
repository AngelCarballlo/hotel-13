extends RefCounted

const DEFAULT := {"version":1,"best":0,"shifts":0,"sound":true}
const PATH := "user://hotel13-record.json"

static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return DEFAULT.duplicate()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != 1:
		return DEFAULT.duplicate()
	var best: Variant = data.get("best")
	var shifts: Variant = data.get("shifts")
	var sound: Variant = data.get("sound")
	if not _integer_in(best, 0, 8) or not _integer_in(shifts, 0, 2147483647) or not sound is bool:
		return DEFAULT.duplicate()
	return {"version":1,"best":int(best),"shifts":int(shifts),"sound":sound}

static func _integer_in(v: Variant, min_value: int, max_value: int) -> bool:
	return (v is int or v is float) and v >= min_value and v <= max_value and floor(v) == v

static func write(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	var moved := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path))
	if moved != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return moved == OK

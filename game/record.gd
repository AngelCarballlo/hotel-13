extends RefCounted

const DEFAULT := {"version":2,"best":0,"shifts":0,"sound":true,"motion":true,"slots":[
	{"best":0,"seconds":-1},{"best":0,"seconds":-1},{"best":0,"seconds":-1},
]}
const PATH := "user://hotel13-record.json"

static func read(path: String = PATH) -> Dictionary:
	var record := DEFAULT.duplicate(true)
	if not FileAccess.file_exists(path):
		return record
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary or (raw.get("version") != 1 and raw.get("version") != 2):
		return record
	var best: Variant = raw.get("best")
	var shifts: Variant = raw.get("shifts")
	var sound: Variant = raw.get("sound")
	if not _integer_in(best, 0, 8) or not _integer_in(shifts, 0, 2147483647) or not sound is bool:
		return record
	if raw.version == 2:
		var slots: Variant = raw.get("slots")
		var motion: Variant = raw.get("motion")
		if not slots is Array or slots.size() != 3 or not motion is bool:
			return record
		for i in range(3):
			var slot: Variant = slots[i]
			if not slot is Dictionary or not _integer_in(slot.get("best"),0,8) or not _integer_in(slot.get("seconds"),-1,120):
				return DEFAULT.duplicate(true)
			record.slots[i] = {"best":int(slot.best),"seconds":int(slot.seconds)}
		record.motion = motion
	else:
		record.slots[0].best = int(best)
	record.best = record.slots[0].best
	record.shifts = int(shifts)
	record.sound = sound
	return record

static func track(record: Dictionary, protocol: int, score: int, seconds: int, practice: bool) -> bool:
	if practice or protocol < 0 or protocol >= 3 or score < 0 or score > 8:
		return false
	var slot: Dictionary = record.slots[protocol]
	var elapsed := clampi(seconds,0,120)
	record.shifts = mini(2147483647,record.shifts + 1)
	if score < slot.best or (score == slot.best and slot.seconds >= 0 and elapsed >= slot.seconds):
		return false
	record.slots[protocol] = {"best":score,"seconds":elapsed}
	record.best = record.slots[0].best
	return true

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

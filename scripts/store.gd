class_name Store
## Lokale Einstellungen, Bestzeiten und Geister.
const PATH := "user://tischracer.json"
static var data := {"records": {}, "cfg": {}}

static func load_all() -> void:
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			data.merge(d, true)

static func save_all() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))

static func cfg(k: String, def: Variant) -> Variant:
	return data.cfg.get(k, def)

static func put(k: String, v: Variant) -> void:
	data.cfg[k] = v

static func key(track: String, rev: bool, cls: String) -> String:
	return "%s|%s|%s" % [track, "RW" if rev else "FW", cls]

static func record(k: String) -> float:
	return float(data.records.get(k, 0.0))

static func set_record(k: String, t: float, ghost: Array) -> void:
	data.records[k] = t
	save_all()
	var f := FileAccess.open("user://ghost_%s.json" % k.replace("|", "_").replace(" ", "_"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ghost))

static func ghost(k: String) -> Array:
	var p := "user://ghost_%s.json" % k.replace("|", "_").replace(" ", "_")
	if not FileAccess.file_exists(p):
		return []
	var g = JSON.parse_string(FileAccess.get_file_as_string(p))
	return g if g is Array else []

static func fmt(t: float) -> String:
	if t <= 0.0:
		return "--.---"
	if t >= 60.0:
		return "%d:%06.3f" % [int(t / 60.0), fmod(t, 60.0)]
	return "%.3f" % t

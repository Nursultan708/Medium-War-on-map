extends RefCounted

const FILE := "user://graphics.cfg"
const LABELS := ["Выключено", "Низкая", "Средняя", "Высокая"]
const GAIN := [0.0, 0.40, 0.72, 1.0]
const DUST_LIMIT := [0, 12, 24, 40]

static func read_level() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		return clampi(int(cfg.get_value("effects","battle",2)),0,3)
	return 2

static func write_level(level:int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(FILE)
	cfg.set_value("effects","battle",clampi(level,0,3))
	cfg.save(FILE)

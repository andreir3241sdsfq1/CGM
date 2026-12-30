class_name EloSystem
extends RefCounted

## Competitive ELO Rating & CS:GO 18-Tier Skill Group Persistence
## Tracks 1v1 Duel, 2v2 Wingman, and 5v5 Competitive independently.

const SAVE_PATH: String = "user://elo_profile.cfg"

const RANKS: Array[Dictionary] = [
	{"name": "Silver I", "min_elo": 0, "color": Color(0.72, 0.75, 0.80)},
	{"name": "Silver II", "min_elo": 550, "color": Color(0.74, 0.77, 0.82)},
	{"name": "Silver III", "min_elo": 625, "color": Color(0.76, 0.80, 0.85)},
	{"name": "Silver IV", "min_elo": 700, "color": Color(0.78, 0.82, 0.88)},
	{"name": "Silver Elite", "min_elo": 775, "color": Color(0.82, 0.86, 0.92)},
	{"name": "Silver Elite Master", "min_elo": 850, "color": Color(0.86, 0.90, 0.96)},
	{"name": "Gold Nova I", "min_elo": 925, "color": Color(0.92, 0.78, 0.34)},
	{"name": "Gold Nova II", "min_elo": 1000, "color": Color(0.95, 0.82, 0.36)},
	{"name": "Gold Nova III", "min_elo": 1075, "color": Color(0.98, 0.85, 0.38)},
	{"name": "Gold Nova Master", "min_elo": 1150, "color": Color(1.0, 0.88, 0.42)},
	{"name": "Master Guardian I", "min_elo": 1250, "color": Color(0.45, 0.82, 1.0)},
	{"name": "Master Guardian II", "min_elo": 1350, "color": Color(0.38, 0.76, 1.0)},
	{"name": "Master Guardian Elite", "min_elo": 1475, "color": Color(0.30, 0.68, 1.0)},
	{"name": "Distinguished Master Guardian", "min_elo": 1600, "color": Color(0.34, 0.54, 1.0)},
	{"name": "Legendary Eagle", "min_elo": 1750, "color": Color(0.68, 0.46, 1.0)},
	{"name": "Legendary Eagle Master", "min_elo": 1950, "color": Color(0.78, 0.38, 1.0)},
	{"name": "Supreme Master First Class", "min_elo": 2200, "color": Color(0.95, 0.32, 0.74)},
	{"name": "The Global Elite", "min_elo": 2500, "color": Color(1.0, 0.78, 0.20)},
]

const TRACKED_MODES: Array[String] = ["duel_1v1", "wingman_2v2", "comp_5v5"]

static var _loaded: bool = false
static var _modes: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_init_defaults()
	_loaded = true
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for m_key in TRACKED_MODES:
			var st: Dictionary = _modes[m_key]
			st["elo"] = int(cfg.get_value(m_key, "elo", 1000))
			st["wins"] = int(cfg.get_value(m_key, "wins", 0))
			st["losses"] = int(cfg.get_value(m_key, "losses", 0))
			st["kills"] = int(cfg.get_value(m_key, "kills", 0))
			st["deaths"] = int(cfg.get_value(m_key, "deaths", 0))
			st["mvps"] = int(cfg.get_value(m_key, "mvps", 0))


static func _init_defaults() -> void:
	_modes.clear()
	for m_key in TRACKED_MODES:
		_modes[m_key] = {
			"elo": 1000,
			"wins": 0,
			"losses": 0,
			"kills": 0,
			"deaths": 0,
			"mvps": 0,
		}


static func _save() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	var cfg := ConfigFile.new()
	for m_key in TRACKED_MODES:
		var st: Dictionary = _modes[m_key]
		for field in st:
			cfg.set_value(m_key, String(field), st[field])
	cfg.save(SAVE_PATH)


static func reset_all() -> void:
	_init_defaults()
	_loaded = true
	_save()


static func get_mode_stats(mode_key: String) -> Dictionary:
	_ensure_loaded()
	if _modes.has(mode_key):
		return (_modes[mode_key] as Dictionary).duplicate()
	return {"elo": 1000, "wins": 0, "losses": 0, "kills": 0, "deaths": 0, "mvps": 0}


static func get_elo(mode_key: String) -> int:
	return int(get_mode_stats(mode_key).get("elo", 1000))


static func get_overall_stats() -> Dictionary:
	_ensure_loaded()
	var peak := 0
	var wins := 0
	var losses := 0
	var kills := 0
	var deaths := 0
	for m_key in TRACKED_MODES:
		var st: Dictionary = _modes[m_key]
		peak = maxi(peak, int(st["elo"]))
		wins += int(st["wins"])
		losses += int(st["losses"])
		kills += int(st["kills"])
		deaths += int(st["deaths"])
	return {
		"peak_elo": peak,
		"wins": wins,
		"losses": losses,
		"kills": kills,
		"deaths": deaths,
	}


static func get_rank_info(elo: int) -> Dictionary:
	var tier_idx := 0
	for i in range(RANKS.size()):
		if elo >= int(RANKS[i]["min_elo"]):
			tier_idx = i
	var cur := RANKS[tier_idx]
	var cur_min := int(cur["min_elo"])
	var next_min := cur_min + 250
	var progress := 1.0
	if tier_idx < RANKS.size() - 1:
		next_min = int(RANKS[tier_idx + 1]["min_elo"])
		progress = clampf(float(elo - cur_min) / maxf(float(next_min - cur_min), 1.0), 0.0, 1.0)
	return {
		"tier": tier_idx,
		"name": String(cur["name"]),
		"min_elo": cur_min,
		"next_elo": next_min,
		"progress": progress,
		"color": cur["color"],
	}


static func record_match(mode_key: String, won: bool, kills: int, deaths: int, mvps: int) -> Dictionary:
	_ensure_loaded()
	if not _modes.has(mode_key):
		return {"mode": "", "old_elo": 1000, "new_elo": 1000, "delta": 0, "rank_name": "Gold Nova II", "color": Color.WHITE}

	var st: Dictionary = _modes[mode_key]
	var old_elo := int(st["elo"])
	var kd_bonus := clampi(kills - deaths, -8, 14)
	var mvp_bonus := clampi(mvps * 2, 0, 10)
	var delta := (26 + kd_bonus + mvp_bonus) if won else clampi(-22 + int(kd_bonus * 0.5) + int(mvp_bonus * 0.5), -36, -6)
	var new_elo := maxi(old_elo + delta, 100)
	delta = new_elo - old_elo

	st["elo"] = new_elo
	if won:
		st["wins"] = int(st["wins"]) + 1
	else:
		st["losses"] = int(st["losses"]) + 1
	st["kills"] = int(st["kills"]) + maxi(kills, 0)
	st["deaths"] = int(st["deaths"]) + maxi(deaths, 0)
	st["mvps"] = int(st["mvps"]) + maxi(mvps, 0)
	_save()

	var rinfo := get_rank_info(new_elo)
	return {
		"mode": mode_key,
		"old_elo": old_elo,
		"new_elo": new_elo,
		"delta": delta,
		"rank_name": String(rinfo["name"]),
		"color": rinfo["color"],
	}

class_name GameSession
extends RefCounted

## Global match session state shared between MainMenu, Dust2Map (Multi-Map World), GameHUD, and TestRange.

enum Mode { SANDBOX, DUEL_1V1, WINGMAN_2V2, COMP_5V5, DEATHMATCH, TEST_RANGE }

const MAP_ORDER: Array[String] = ["de_dust2", "de_mirage", "de_nuke", "de_inferno"]

const MAP_CATALOG: Dictionary = {
	"de_dust2": {
		"id": "de_dust2",
		"name": "Dust II",
		"upper": "DE_DUST2",
		"subtitle": "ACTIVE DUTY  •  MOROCCO (HD BSP v21)",
		"csgomap": "res://assets/maps/de_dust2.csgomap",
		"radar": "res://assets/ui/csgo/radars/de_dust2_radar.png",
		"lower_radar": "",
		"card": "res://assets/ui/csgo/maps/de_dust2_card.png",
		"ambient": "res://assets/audio/csgo/panorama/bg_dust2_01.ogg",
		"sky": "dust2",
	},
	"de_mirage": {
		"id": "de_mirage",
		"name": "Mirage",
		"upper": "DE_MIRAGE",
		"subtitle": "ACTIVE DUTY  •  MOROCCO (BSP v21)",
		"csgomap": "res://assets/maps/de_mirage.csgomap",
		"radar": "res://assets/ui/csgo/radars/de_mirage_radar.png",
		"lower_radar": "",
		"card": "res://assets/ui/csgo/maps/de_mirage_card.png",
		"ambient": "res://assets/audio/csgo/panorama/bg_mirage_01.ogg",
		"sky": "dust2",
	},
	"de_nuke": {
		"id": "de_nuke",
		"name": "Nuke",
		"upper": "DE_NUKE",
		"subtitle": "ACTIVE DUTY  •  CEDAR CREEK (BSP v21)",
		"csgomap": "res://assets/maps/de_nuke.csgomap",
		"radar": "res://assets/ui/csgo/radars/de_nuke_radar.png",
		"lower_radar": "res://assets/ui/csgo/radars/de_nuke_lower_radar.png",
		"card": "res://assets/ui/csgo/maps/de_nuke_card.png",
		"ambient": "res://assets/audio/csgo/panorama/bg_nuke_01.ogg",
		"sky": "clear",
	},
	"de_inferno": {
		"id": "de_inferno",
		"name": "Inferno",
		"upper": "DE_INFERNO",
		"subtitle": "ACTIVE DUTY  •  ITALY (BSP v21)",
		"csgomap": "res://assets/maps/de_inferno.csgomap",
		"radar": "res://assets/ui/csgo/radars/de_inferno_radar.png",
		"lower_radar": "",
		"card": "res://assets/ui/csgo/maps/de_inferno_card.png",
		"ambient": "res://assets/audio/csgo/panorama/bg_inferno_01.ogg",
		"sky": "sunset",
	},
}

static var mode: int = Mode.SANDBOX
static var map_id: String = "de_dust2"
static var player_team: String = "T"
static var start_weapon: String = "r8"
static var bot_skill: float = 0.85
static var max_rounds_to_win: int = 9
static var round_time_sec: int = 115
static var match_time_sec: int = 300
static var dm_kill_limit: int = 30
static var menu_music_enabled: bool = true
static var menu_music_volume_db: float = -12.0

# Optional direct raw Source BSP v21 + local CS:GO folder override
static var custom_bsp_path: String = ""
static var custom_csgo_dir: String = ""


static func get_map_info(id: String = "") -> Dictionary:
	var key := id if id != "" else map_id
	if MAP_CATALOG.has(key):
		return MAP_CATALOG[key]
	return MAP_CATALOG["de_dust2"]


static func set_map(id: String) -> void:
	if MAP_CATALOG.has(id):
		map_id = id


static func configure_mode(m: int) -> void:
	mode = m
	match m:
		Mode.DUEL_1V1:
			max_rounds_to_win = 9
			round_time_sec = 45
		Mode.WINGMAN_2V2:
			max_rounds_to_win = 9
			round_time_sec = 90
		Mode.COMP_5V5:
			max_rounds_to_win = 9
			round_time_sec = 115
		Mode.DEATHMATCH:
			match_time_sec = 300
			dm_kill_limit = 30
		_:
			max_rounds_to_win = 9
			round_time_sec = 115


static func is_ranked() -> bool:
	return mode == Mode.DUEL_1V1 or mode == Mode.WINGMAN_2V2 or mode == Mode.COMP_5V5


static func get_mode_key() -> String:
	match mode:
		Mode.DUEL_1V1:
			return "duel_1v1"
		Mode.WINGMAN_2V2:
			return "wingman_2v2"
		Mode.COMP_5V5:
			return "comp_5v5"
		Mode.DEATHMATCH:
			return "deathmatch"
		Mode.TEST_RANGE:
			return "test_range"
		_:
			return "sandbox"


static func get_mode_title() -> String:
	match mode:
		Mode.DUEL_1V1:
			return "1v1 DUEL [RANKED]"
		Mode.WINGMAN_2V2:
			return "2v2 WINGMAN [RANKED]"
		Mode.COMP_5V5:
			return "5v5 COMP [RANKED]"
		Mode.DEATHMATCH:
			return "DEATHMATCH FFA"
		Mode.TEST_RANGE:
			return "TEST RANGE"
		_:
			return "HVH SANDBOX"

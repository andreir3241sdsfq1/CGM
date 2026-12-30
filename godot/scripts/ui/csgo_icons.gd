class_name CsgoIcons
extends RefCounted

## Cached loader for authentic CS:GO Panorama SVG/PNG icons, map cards, and real CS:GO radar overviews.

const WEAPON_PATHS: Dictionary = {
	"ak47": "res://assets/ui/csgo/weapons/ak47.svg",
	"awp": "res://assets/ui/csgo/weapons/awp.svg",
	"ssg08": "res://assets/ui/csgo/weapons/ssg08.svg",
	"scar20": "res://assets/ui/csgo/weapons/scar20.svg",
	"deagle": "res://assets/ui/csgo/weapons/deagle.svg",
	"r8": "res://assets/ui/csgo/weapons/revolver.svg",
	"knife": "res://assets/ui/csgo/weapons/knife.svg",
	"armor": "res://assets/ui/csgo/weapons/armor.svg",
	"armor_helmet": "res://assets/ui/csgo/weapons/armor_helmet.svg",
	"kevlar": "res://assets/ui/csgo/weapons/kevlar.svg",
	"helmet": "res://assets/ui/csgo/weapons/helmet.svg",
}

const MAP_PATHS: Dictionary = {
	"de_dust2": "res://assets/ui/csgo/maps/de_dust2.png",
	"de_dust2_card": "res://assets/ui/csgo/maps/de_dust2_card.png",
	"de_mirage_card": "res://assets/ui/csgo/maps/de_mirage_card.png",
	"de_nuke_card": "res://assets/ui/csgo/maps/de_nuke_card.png",
	"de_inferno_card": "res://assets/ui/csgo/maps/de_inferno_card.png",
	"competitive": "res://assets/ui/csgo/maps/competitive.png",
	"deathmatch": "res://assets/ui/csgo/maps/deathmatch.png",
}

const RADAR_PATHS: Dictionary = {
	"de_dust2": "res://assets/ui/csgo/radars/de_dust2_radar.png",
	"de_mirage": "res://assets/ui/csgo/radars/de_mirage_radar.png",
	"de_nuke": "res://assets/ui/csgo/radars/de_nuke_radar.png",
	"de_nuke_lower": "res://assets/ui/csgo/radars/de_nuke_lower_radar.png",
	"de_inferno": "res://assets/ui/csgo/radars/de_inferno_radar.png",
}

const PANORAMA_PATHS: Dictionary = {
	"home": "res://assets/ui/csgo/panorama/icon_home.svg",
	"play": "res://assets/ui/csgo/panorama/icon_play.svg",
	"inventory": "res://assets/ui/csgo/panorama/icon_inventory.svg",
	"stats": "res://assets/ui/csgo/panorama/icon_stats.svg",
	"settings": "res://assets/ui/csgo/panorama/icon_settings.svg",
	"hvh": "res://assets/ui/csgo/panorama/icon_hvh.svg",
	"quit": "res://assets/ui/csgo/panorama/icon_quit.svg",
	"music": "res://assets/ui/csgo/panorama/icon_music.svg",
	"check": "res://assets/ui/csgo/panorama/icon_check.svg",
	"csgo_logo": "res://assets/ui/csgo/panorama/icon_csgo_logo.svg",
}

const KILLFEED_PATHS: Dictionary = {
	"headshot": "res://assets/ui/csgo/killfeed/headshot.svg",
	"penetrate": "res://assets/ui/csgo/killfeed/penetrate.svg",
	"noscope": "res://assets/ui/csgo/killfeed/noscope.svg",
	"inair": "res://assets/ui/csgo/killfeed/inairkill.svg",
	"smoke": "res://assets/ui/csgo/killfeed/smoke_kill.svg",
}

static var _cache: Dictionary = {}


static func _load_tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_cache[path] = tex
	return tex


static func get_weapon_icon(weapon_id: String) -> Texture2D:
	if WEAPON_PATHS.has(weapon_id):
		return _load_tex(String(WEAPON_PATHS[weapon_id]))
	return null


static func get_armor_icon(has_kevlar: bool, has_helmet: bool) -> Texture2D:
	if has_kevlar and has_helmet:
		return _load_tex(String(WEAPON_PATHS["armor_helmet"]))
	if has_kevlar:
		return _load_tex(String(WEAPON_PATHS["armor"]))
	return _load_tex(String(WEAPON_PATHS["kevlar"]))


static func get_skillgroup_icon(tier_idx: int) -> Texture2D:
	var rank_num := clampi(tier_idx + 1, 1, 18)
	var path := "res://assets/ui/csgo/skillgroups/skillgroup%d.png" % rank_num
	var tex := _load_tex(path)
	if tex != null:
		return tex
	return _load_tex("res://assets/ui/csgo/skillgroups/skillgroup_none.png")


static func get_map_icon(key: String) -> Texture2D:
	if MAP_PATHS.has(key):
		return _load_tex(String(MAP_PATHS[key]))
	return null


static func get_map_card(map_id: String) -> Texture2D:
	var key := map_id + "_card"
	if MAP_PATHS.has(key):
		return _load_tex(String(MAP_PATHS[key]))
	return get_map_icon("de_dust2")


static func get_radar_texture(map_id: String, lower: bool = false) -> Texture2D:
	if lower and RADAR_PATHS.has(map_id + "_lower"):
		return _load_tex(String(RADAR_PATHS[map_id + "_lower"]))
	if RADAR_PATHS.has(map_id):
		return _load_tex(String(RADAR_PATHS[map_id]))
	return _load_tex(String(RADAR_PATHS["de_dust2"]))


static func get_panorama_icon(key: String) -> Texture2D:
	if PANORAMA_PATHS.has(key):
		return _load_tex(String(PANORAMA_PATHS[key]))
	return null


static func get_killfeed_icon(key: String) -> Texture2D:
	if KILLFEED_PATHS.has(key):
		return _load_tex(String(KILLFEED_PATHS[key]))
	return null


static func clear_cache() -> void:
	_cache.clear()

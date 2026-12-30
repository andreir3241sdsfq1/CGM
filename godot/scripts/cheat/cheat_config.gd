class_name CheatConfig
extends RefCounted

## Global GameSense (skeet.cc) HvH Cheat & Vulkan Forward+ Graphics Configuration v8.0
## Menu toggled via PageUp or Insert (draggable window); Third-Person via V; Quick Peek via X;
## Manual AA via Z/C; Min Damage Override via M / Alt.

# Ragebot & Exploits (GameSense / Skeet.cc)
static var aimbot_enabled: bool = true
static var silent_aim: bool = true
static var auto_fire: bool = true
static var auto_wall: bool = true
static var auto_stop: bool = true
static var auto_scope: bool = true
static var dt_enabled: bool = true
static var dt_mode: String = "offensive" # "offensive", "defensive"
static var dt_hitchance: float = 65.0
static var hide_shots: bool = false
static var quick_peek_enabled: bool = false
static var target_selection: String = "damage" # "damage", "hitchance", "crosshair", "cycle"
static var accuracy_boost: String = "high" # "off", "low", "medium", "high"
static var aimbot_fov: float = 180.0
static var hitchance: float = 72.0
static var min_damage: float = 50.0
static var min_dmg_override_active: bool = false
static var min_dmg_override: float = 10.0
static var resolver_enabled: bool = true
static var safe_point: bool = false
static var prefer_safe_point: bool = true
static var prefer_baim: bool = false
static var baim_lethal: bool = true
static var baim_in_air: bool = true
static var hitbox_head: bool = true
static var hitbox_stomach: bool = true
static var hitbox_chest: bool = true
static var hitbox_legs: bool = false
static var head_scale: float = 0.75
static var body_scale: float = 0.75
static var rcs_enabled: bool = false
static var rcs_strength: float = 100.0

# Anti-Aim & Fake Lag
static var anti_aim_enabled: bool = false
static var aa_pitch: String = "down" # "down", "up", "zero", "random", "none"
static var aa_yaw: String = "backward" # "backward", "jitter", "spin", "side_l", "side_r"
static var aa_yaw_base: String = "at_targets" # "local", "at_targets"
static var aa_jitter_type: String = "center" # "center", "offset", "random"
static var aa_jitter_range: float = 75.0
static var aa_yaw_add: float = 0.0
static var aa_spin_speed: float = 12.0
static var aa_at_targets: bool = true
static var aa_freestanding: bool = true
static var aa_desync: bool = true
static var aa_body_yaw: String = "jitter" # "off", "opposite", "jitter", "static"
static var aa_desync_amount: float = 48.0
static var aa_desync_invert: bool = false
static var slow_walk_enabled: bool = true
static var slow_walk_speed: float = 85.0
static var fakelag_enabled: bool = false
static var fakelag_limit: int = 6
static var fakelag_variance: float = 15.0
static var fakelag_trigger: String = "peek" # "peek", "air", "always"
static var fake_duck: bool = false
static var leg_movement: String = "never_slide" # "default", "never_slide", "always_slide"

# Visuals (ESP, Chams, Skeet Effects, Camera, Viewmodel)
static var esp_enabled: bool = true
static var esp_box: bool = true
static var esp_box_style: String = "corner" # "corner", "glow", "full"
static var esp_skeleton: bool = true
static var esp_head_dot: bool = true
static var esp_oof_arrows: bool = true
static var esp_name: bool = true
static var esp_health: bool = true
static var esp_ammo_bar: bool = true
static var esp_flags: bool = true
static var esp_snaplines: bool = false
static var esp_dormant: bool = true
static var esp_color: Color = Color(0.584, 0.722, 0.024) # Signature Skeet Lime

static var chams_enabled: bool = true
static var chams_xqz: bool = true
static var chams_style: String = "glow" # "glow", "pearlescent", "metallic", "glass", "wireframe", "flat"
static var chams_color: Color = Color(0.584, 0.722, 0.024)
static var chams_xqz_color: Color = Color(0.24, 0.62, 1.0)

static var bullet_tracers: bool = true
static var esp_bullet_impacts: bool = true
static var esp_hit_matrix: bool = true
static var esp_sound_rings: bool = true
static var tracer_color: Color = Color(0.584, 0.722, 0.024)
static var damage_indicators: bool = true
static var kill_effect: bool = true

# GameSense Effects & Removals
static var remove_scope_overlay: bool = true
static var noscope_crosshair: bool = true
static var follow_recoil_crosshair: bool = true
static var remove_visual_recoil: bool = true
static var remove_fog: bool = false

static var third_person: bool = false
static var third_person_dist: float = 3.2
static var viewmodel_fov: float = 90.0
static var viewmodel_x: float = 0.23
static var viewmodel_y: float = -0.21
static var viewmodel_z: float = -0.39

# World & Vulkan Forward+ Graphics
static var sky_preset: String = "dust2_day" # "dust2_day", "sunset", "night_hvh"
static var nightmode_strength: float = 0.0
static var world_tint: Color = Color(1.0, 1.0, 1.0)
static var gfx_fsr_mode: String = "fsr2_ultra" # "fsr2_ultra", "fsr2_quality", "fsr2_balanced", "fsr2_perf", "native"
static var gfx_fsr_sharpness: float = 0.25
static var gfx_msaa: int = 0
static var gfx_taa: bool = true
static var gfx_ssao: bool = true
static var gfx_ssil: bool = true
static var gfx_sdfgi: bool = false
static var gfx_ssr: bool = true
static var gfx_glow: bool = true
static var gfx_fog: bool = true
static var gfx_volumetric_fog: bool = false
static var hd_map_textures: bool = true
static var sharpen_strength: float = 0.60

# Misc, Movement, Clantag, KillSay & Audio
static var bhop_enabled: bool = true
static var auto_strafe: bool = true
static var autostrafe_mode: String = "directional" # "directional", "mouse"
static var fast_stop: bool = true
static var edge_jump: bool = false
static var air_duck: bool = false
static var hitsound_style: String = "skeet" # "skeet", "bell", "cod", "laser", "off"
static var watermark_enabled: bool = true
static var keybinds_hud: bool = true
static var clantag_enabled: bool = true
static var killsay_enabled: bool = false
static var bots_hvh_enabled: bool = true
static var infinite_money_sandbox: bool = false

# Skin Changer (GameSense Inventory / Skins)
static var weapon_skin: String = "default" # "default", "fade", "dragon_lore", "asiimov", "hyper_beast", "printstream", "doppler_ruby", "doppler_sapphire", "crimson_web"
static var knife_skin: String = "doppler_ruby" # "default", "fade", "doppler_ruby", "doppler_sapphire", "crimson_web"
static var skin_wear: float = 0.02 # 0.0 (Factory New) .. 1.0 (Battle-Scarred)

# Menu Theme & State
static var menu_accent: Color = Color(0.584, 0.722, 0.024) # #95b806 GameSense lime
static var menu_open: bool = false
static var active_config_slot: String = "Rage"
static var _mem_configs: Dictionary = {}


static func get_effective_min_damage() -> float:
	return min_dmg_override if min_dmg_override_active else min_damage


static func reset_defaults() -> void:
	aimbot_enabled = true
	silent_aim = true
	auto_fire = true
	auto_wall = true
	auto_stop = true
	auto_scope = true
	dt_enabled = true
	dt_mode = "offensive"
	dt_hitchance = 65.0
	hide_shots = false
	quick_peek_enabled = false
	target_selection = "damage"
	accuracy_boost = "high"
	aimbot_fov = 180.0
	hitchance = 72.0
	min_damage = 50.0
	min_dmg_override_active = false
	min_dmg_override = 10.0
	resolver_enabled = true
	safe_point = false
	prefer_safe_point = true
	prefer_baim = false
	baim_lethal = true
	baim_in_air = true
	hitbox_head = true
	hitbox_stomach = true
	hitbox_chest = true
	hitbox_legs = false
	head_scale = 0.75
	body_scale = 0.75
	rcs_enabled = false
	rcs_strength = 100.0

	anti_aim_enabled = false
	aa_pitch = "down"
	aa_yaw = "backward"
	aa_yaw_base = "at_targets"
	aa_jitter_type = "center"
	aa_jitter_range = 75.0
	aa_yaw_add = 0.0
	aa_spin_speed = 12.0
	aa_at_targets = true
	aa_freestanding = true
	aa_desync = true
	aa_body_yaw = "jitter"
	aa_desync_amount = 48.0
	aa_desync_invert = false
	slow_walk_enabled = true
	slow_walk_speed = 85.0
	fakelag_enabled = false
	fakelag_limit = 6
	fakelag_variance = 15.0
	fakelag_trigger = "peek"
	fake_duck = false
	leg_movement = "never_slide"

	esp_enabled = true
	esp_box = true
	esp_box_style = "corner"
	esp_skeleton = true
	esp_head_dot = true
	esp_oof_arrows = true
	esp_name = true
	esp_health = true
	esp_ammo_bar = true
	esp_flags = true
	esp_snaplines = false
	esp_dormant = true
	esp_color = Color(0.584, 0.722, 0.024)

	chams_enabled = true
	chams_xqz = true
	chams_style = "glow"
	chams_color = Color(0.584, 0.722, 0.024)
	chams_xqz_color = Color(0.24, 0.62, 1.0)

	bullet_tracers = true
	esp_bullet_impacts = true
	esp_hit_matrix = true
	esp_sound_rings = true
	tracer_color = Color(0.584, 0.722, 0.024)
	damage_indicators = true
	kill_effect = true

	remove_scope_overlay = true
	noscope_crosshair = true
	follow_recoil_crosshair = true
	remove_visual_recoil = true
	remove_fog = false

	third_person = false
	third_person_dist = 3.2
	viewmodel_fov = 90.0
	viewmodel_x = 0.23
	viewmodel_y = -0.21
	viewmodel_z = -0.39

	sky_preset = "dust2_day"
	nightmode_strength = 0.0
	world_tint = Color(1.0, 1.0, 1.0)
	gfx_fsr_mode = "fsr2_ultra"
	gfx_fsr_sharpness = 0.25
	gfx_msaa = 0
	gfx_taa = true
	gfx_ssao = true
	gfx_ssil = true
	gfx_sdfgi = false
	gfx_ssr = true
	gfx_glow = true
	gfx_fog = true
	gfx_volumetric_fog = false
	hd_map_textures = true
	sharpen_strength = 0.60

	bhop_enabled = true
	auto_strafe = true
	autostrafe_mode = "directional"
	fast_stop = true
	edge_jump = false
	air_duck = false
	hitsound_style = "skeet"
	watermark_enabled = true
	keybinds_hud = true
	clantag_enabled = true
	killsay_enabled = false
	bots_hvh_enabled = true
	infinite_money_sandbox = false

	weapon_skin = "default"
	knife_skin = "doppler_ruby"
	skin_wear = 0.02

	menu_accent = Color(0.584, 0.722, 0.024)
	menu_open = false


static func apply_preset(preset_name: String) -> void:
	active_config_slot = preset_name
	match preset_name:
		"Skeet Rage":
			aimbot_enabled = true
			silent_aim = true
			auto_fire = true
			auto_wall = true
			auto_stop = true
			auto_scope = true
			dt_enabled = true
			dt_mode = "offensive"
			hitchance = 74.0
			min_damage = 55.0
			resolver_enabled = true
			anti_aim_enabled = true
			aa_pitch = "down"
			aa_yaw = "jitter"
			aa_jitter_range = 68.0
			aa_desync = true
			aa_body_yaw = "jitter"
			fakelag_enabled = true
			fakelag_limit = 7
			remove_scope_overlay = true
			noscope_crosshair = true
			remove_visual_recoil = true
			chams_enabled = true
			chams_xqz = true
			chams_style = "glow"
			esp_enabled = true
			hitsound_style = "skeet"
		"Scout Jump":
			aimbot_enabled = true
			silent_aim = true
			auto_fire = true
			auto_wall = true
			auto_stop = true
			auto_scope = true
			dt_enabled = false
			hitchance = 82.0
			min_damage = 85.0
			prefer_baim = false
			baim_in_air = false
			hitbox_head = true
			hitbox_stomach = true
			anti_aim_enabled = true
			aa_pitch = "down"
			aa_yaw = "backward"
			fakelag_enabled = true
			fakelag_limit = 9
			bhop_enabled = true
			auto_strafe = true
			autostrafe_mode = "directional"
			air_duck = true
			remove_scope_overlay = true
			noscope_crosshair = true
		"Semi-Rage":
			aimbot_enabled = true
			silent_aim = true
			auto_fire = false
			auto_wall = false
			auto_stop = true
			auto_scope = false
			dt_enabled = false
			aimbot_fov = 22.0
			hitchance = 65.0
			min_damage = 35.0
			anti_aim_enabled = false
			fakelag_enabled = false
			esp_enabled = true
			chams_enabled = true
			chams_xqz = false
			chams_style = "glass"
		"Legit":
			aimbot_enabled = false
			dt_enabled = false
			anti_aim_enabled = false
			fakelag_enabled = false
			chams_enabled = false
			esp_enabled = false
			remove_scope_overlay = false
			remove_visual_recoil = false
			rcs_enabled = false
			follow_recoil_crosshair = true
			bhop_enabled = false
			auto_strafe = false


static func export_dict() -> Dictionary:
	return {
		"aimbot_enabled": aimbot_enabled,
		"silent_aim": silent_aim,
		"auto_fire": auto_fire,
		"auto_wall": auto_wall,
		"auto_stop": auto_stop,
		"auto_scope": auto_scope,
		"dt_enabled": dt_enabled,
		"dt_mode": dt_mode,
		"hide_shots": hide_shots,
		"target_selection": target_selection,
		"aimbot_fov": aimbot_fov,
		"hitchance": hitchance,
		"min_damage": min_damage,
		"min_dmg_override": min_dmg_override,
		"resolver_enabled": resolver_enabled,
		"safe_point": safe_point,
		"prefer_safe_point": prefer_safe_point,
		"prefer_baim": prefer_baim,
		"anti_aim_enabled": anti_aim_enabled,
		"aa_pitch": aa_pitch,
		"aa_yaw": aa_yaw,
		"aa_jitter_range": aa_jitter_range,
		"aa_desync": aa_desync,
		"aa_body_yaw": aa_body_yaw,
		"aa_desync_amount": aa_desync_amount,
		"fakelag_enabled": fakelag_enabled,
		"fakelag_limit": fakelag_limit,
		"fakelag_variance": fakelag_variance,
		"slow_walk_speed": slow_walk_speed,
		"esp_enabled": esp_enabled,
		"esp_box_style": esp_box_style,
		"chams_enabled": chams_enabled,
		"chams_xqz": chams_xqz,
		"chams_style": chams_style,
		"remove_scope_overlay": remove_scope_overlay,
		"noscope_crosshair": noscope_crosshair,
		"follow_recoil_crosshair": follow_recoil_crosshair,
		"remove_visual_recoil": remove_visual_recoil,
		"remove_fog": remove_fog,
		"rcs_enabled": rcs_enabled,
		"rcs_strength": rcs_strength,
		"bhop_enabled": bhop_enabled,
		"auto_strafe": auto_strafe,
		"autostrafe_mode": autostrafe_mode,
		"air_duck": air_duck,
		"clantag_enabled": clantag_enabled,
		"killsay_enabled": killsay_enabled,
		"hitsound_style": hitsound_style,
		"weapon_skin": weapon_skin,
		"knife_skin": knife_skin,
		"skin_wear": skin_wear,
	}


static func import_dict(d: Dictionary) -> void:
	if d.has("aimbot_enabled"): aimbot_enabled = bool(d["aimbot_enabled"])
	if d.has("silent_aim"): silent_aim = bool(d["silent_aim"])
	if d.has("auto_fire"): auto_fire = bool(d["auto_fire"])
	if d.has("auto_wall"): auto_wall = bool(d["auto_wall"])
	if d.has("auto_stop"): auto_stop = bool(d["auto_stop"])
	if d.has("auto_scope"): auto_scope = bool(d["auto_scope"])
	if d.has("dt_enabled"): dt_enabled = bool(d["dt_enabled"])
	if d.has("dt_mode"): dt_mode = String(d["dt_mode"])
	if d.has("hide_shots"): hide_shots = bool(d["hide_shots"])
	if d.has("target_selection"): target_selection = String(d["target_selection"])
	if d.has("aimbot_fov"): aimbot_fov = float(d["aimbot_fov"])
	if d.has("hitchance"): hitchance = float(d["hitchance"])
	if d.has("min_damage"): min_damage = float(d["min_damage"])
	if d.has("min_dmg_override"): min_dmg_override = float(d["min_dmg_override"])
	if d.has("resolver_enabled"): resolver_enabled = bool(d["resolver_enabled"])
	if d.has("safe_point"): safe_point = bool(d["safe_point"])
	if d.has("prefer_safe_point"): prefer_safe_point = bool(d["prefer_safe_point"])
	if d.has("prefer_baim"): prefer_baim = bool(d["prefer_baim"])
	if d.has("anti_aim_enabled"): anti_aim_enabled = bool(d["anti_aim_enabled"])
	if d.has("aa_pitch"): aa_pitch = String(d["aa_pitch"])
	if d.has("aa_yaw"): aa_yaw = String(d["aa_yaw"])
	if d.has("aa_jitter_range"): aa_jitter_range = float(d["aa_jitter_range"])
	if d.has("aa_desync"): aa_desync = bool(d["aa_desync"])
	if d.has("aa_body_yaw"): aa_body_yaw = String(d["aa_body_yaw"])
	if d.has("aa_desync_amount"): aa_desync_amount = float(d["aa_desync_amount"])
	if d.has("fakelag_enabled"): fakelag_enabled = bool(d["fakelag_enabled"])
	if d.has("fakelag_limit"): fakelag_limit = int(d["fakelag_limit"])
	if d.has("fakelag_variance"): fakelag_variance = float(d["fakelag_variance"])
	if d.has("slow_walk_speed"): slow_walk_speed = float(d["slow_walk_speed"])
	if d.has("esp_enabled"): esp_enabled = bool(d["esp_enabled"])
	if d.has("esp_box_style"): esp_box_style = String(d["esp_box_style"])
	if d.has("chams_enabled"): chams_enabled = bool(d["chams_enabled"])
	if d.has("chams_xqz"): chams_xqz = bool(d["chams_xqz"])
	if d.has("chams_style"): chams_style = String(d["chams_style"])
	if d.has("remove_scope_overlay"): remove_scope_overlay = bool(d["remove_scope_overlay"])
	if d.has("noscope_crosshair"): noscope_crosshair = bool(d["noscope_crosshair"])
	if d.has("follow_recoil_crosshair"): follow_recoil_crosshair = bool(d["follow_recoil_crosshair"])
	if d.has("remove_visual_recoil"): remove_visual_recoil = bool(d["remove_visual_recoil"])
	if d.has("remove_fog"): remove_fog = bool(d["remove_fog"])
	if d.has("rcs_enabled"): rcs_enabled = bool(d["rcs_enabled"])
	if d.has("rcs_strength"): rcs_strength = float(d["rcs_strength"])
	if d.has("bhop_enabled"): bhop_enabled = bool(d["bhop_enabled"])
	if d.has("auto_strafe"): auto_strafe = bool(d["auto_strafe"])
	if d.has("autostrafe_mode"): autostrafe_mode = String(d["autostrafe_mode"])
	if d.has("air_duck"): air_duck = bool(d["air_duck"])
	if d.has("clantag_enabled"): clantag_enabled = bool(d["clantag_enabled"])
	if d.has("killsay_enabled"): killsay_enabled = bool(d["killsay_enabled"])
	if d.has("hitsound_style"): hitsound_style = String(d["hitsound_style"])
	if d.has("weapon_skin"): weapon_skin = String(d["weapon_skin"])
	if d.has("knife_skin"): knife_skin = String(d["knife_skin"])
	if d.has("skin_wear"): skin_wear = float(d["skin_wear"])


static func save_config_slot(slot_name: String) -> bool:
	active_config_slot = slot_name
	var data := export_dict()
	_mem_configs[slot_name] = data
	if DisplayServer.get_name().to_lower().contains("headless"):
		return true
	var cfg := ConfigFile.new()
	for k in data:
		cfg.set_value("skeet", String(k), data[k])
	return cfg.save("user://skeet_cfg_%s.cfg" % slot_name.to_lower().replace(" ", "_")) == OK


static func load_config_slot(slot_name: String) -> bool:
	active_config_slot = slot_name
	if _mem_configs.has(slot_name):
		import_dict(_mem_configs[slot_name])
		return true
	if DisplayServer.get_name().to_lower().contains("headless"):
		return false
	var cfg := ConfigFile.new()
	var path := "user://skeet_cfg_%s.cfg" % slot_name.to_lower().replace(" ", "_")
	if cfg.load(path) != OK:
		return false
	var loaded := {}
	if cfg.has_section("skeet"):
		for k in cfg.get_section_keys("skeet"):
			loaded[k] = cfg.get_value("skeet", k)
	import_dict(loaded)
	return true

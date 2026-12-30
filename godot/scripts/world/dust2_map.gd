class_name Dust2Map
extends Node3D

## Loads real CS:GO HD maps via native C++17 GDExtension Source BSP v21 (.csgomap),
## HDR 2048x2048 lightmaps, Valve surfaceproperties wallbang physics, CSGOAnimGraph,
## per-cheat HvH bots on full Valve NAV, and full Game Modes + Ranked ELO.

const MAP_SCALE: float = 1.454

const T_SPAWN_POS := Vector3(-13.0, 3.30, 20.0)
const CT_SPAWN_POS := Vector3(5.0, -3.10, -57.5)

const CT_SPAWN_SLOTS: Array[Vector3] = [
	Vector3(5.0, -3.10, -57.5),
	Vector3(3.2, -3.10, -57.5),
	Vector3(7.0, -3.10, -56.0),
	Vector3(3.5, -3.10, -55.0),
	Vector3(6.2, -3.10, -54.8),
]

const T_SPAWN_SLOTS: Array[Vector3] = [
	Vector3(-13.0, 3.30, 20.0),
	Vector3(-15.0, 3.30, 20.0),
	Vector3(-14.5, 3.30, 22.0),
	Vector3(-13.0, 3.30, 18.0),
	Vector3(-15.0, 3.30, 18.0),
]

var _active_map_id: String = "de_dust2"
var _active_map_info: Dictionary = {}
var _active_t_spawns: Array[Vector3] = []
var _active_ct_spawns: Array[Vector3] = []
var _nav: TacticalNav
var _bsp_parser: Object = null
var _map_stats: Dictionary = {}
var _bots: Array[BotAgent] = []
var _player: PlayerController
var _hud: GameHUD
var _cheat_menu: CheatMenu
var _effects_root: Node3D
var _map_root: Node3D
var _env: Environment
var _sun: DirectionalLight3D
var _sky_mat: PhysicalSkyMaterial
var _point_lights: Array[OmniLight3D] = []
var _dust2_materials: Array[Dictionary] = []
var _last_gfx_sig: String = ""
var _armor_mode: int = 2
var _moving_bots: bool = true
var _spawn_is_t: bool = true

# Match & Round State
var _ct_score: int = 0
var _t_score: int = 0
var _round_num: int = 1
var _round_timer: float = 115.0
var _round_end_timer: float = 0.0
var _round_over: bool = false
var _match_over: bool = false
var _halftime_swapped: bool = false
var _duel_arena_idx: int = 0
var _dm_timer: float = 300.0
var _player_respawn_timer: float = 0.0
var _scoreboard_sync_timer: float = 0.0
var _loss_streak: int = 0
var _round_kills: int = 0
var _spec_cam: Camera3D = null
var _spec_target_idx: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	CheatConfig.menu_open = false
	_active_map_id = GameSession.map_id
	_active_map_info = GameSession.get_map_info(_active_map_id)
	_spawn_is_t = (GameSession.player_team != "CT")
	_nav = TacticalNav.new(_active_map_id, false)
	_setup_environment()
	_load_csgo_bsp_map()
	_active_t_spawns = _nav.get_t_spawns() if not _nav.get_t_spawns().is_empty() else T_SPAWN_SLOTS.duplicate()
	_active_ct_spawns = _nav.get_ct_spawns() if not _nav.get_ct_spawns().is_empty() else CT_SPAWN_SLOTS.duplicate()
	_spawn_atmosphere_lights()
	_sync_gfx_and_materials()
	_spawn_player_and_hud()
	_spawn_bots_for_mode()
	_refresh_actor_targets()
	_start_initial_round()


func _process(delta: float) -> void:
	_sync_gfx_and_materials()
	_step_match_flow(delta)
	_step_spectator_camera(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		CsgoModels.clear_cache()
		CsgoIcons.clear_cache()
		MaterialLibrary.clear_cache()
		BulletTracer.clear_decals()


func get_nav() -> TacticalNav:
	return _nav


func get_bots() -> Array[BotAgent]:
	return _bots


func get_cheat_menu() -> CheatMenu:
	return _cheat_menu


func get_dust2_materials_count() -> int:
	return _dust2_materials.size()


func get_map_stats() -> Dictionary:
	return _map_stats


func get_environment_ref() -> Environment:
	return _env


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2:
			CheatConfig.menu_open = false
			get_tree().change_scene_to_file("res://scenes/TestRange.tscn")
		elif event.keycode == KEY_F3 and GameSession.mode == GameSession.Mode.SANDBOX:
			_swap_player_spawn()
		elif event.keycode == KEY_SPACE and _is_spectating():
			_spec_target_idx += 1
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _is_spectating():
		_spec_target_idx += 1


func _setup_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = PhysicalSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(_sun)

	MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)

	_effects_root = Node3D.new()
	_effects_root.name = "EffectsRoot"
	add_child(_effects_root)


func _spawn_atmosphere_lights() -> void:
	var light_defs: Array = []
	var meta := _nav.get_map_meta()
	if not meta.is_empty() and meta.has("lights"):
		for ld in meta["lights"]:
			if ld is Dictionary:
				var pv = ld.get("pos", Vector3(0, 2, 0))
				var cv = ld.get("color", ld.get("col", Vector3(1.0, 0.9, 0.8)))
				var pos := pv as Vector3 if pv is Vector3 else Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
				var col := Color(cv.x, cv.y, cv.z) if cv is Vector3 else Color(float(cv[0]), float(cv[1]), float(cv[2]))
				light_defs.append({
					"pos": pos,
					"col": col,
					"range": float(ld.get("range", 20.0)),
					"energy": float(ld.get("energy", 0.95)),
				})
	for d in light_defs:
		var omni := OmniLight3D.new()
		omni.position = d["pos"]
		omni.light_color = d["col"]
		omni.omni_range = float(d["range"])
		omni.light_energy = float(d["energy"])
		omni.omni_attenuation = 1.45
		omni.set_meta("base_energy", float(d["energy"]))
		add_child(omni)
		_point_lights.append(omni)


func _load_csgo_bsp_map() -> void:
	var map_path := String(_active_map_info.get("csgomap", "res://assets/maps/de_dust2.csgomap"))
	var vpk_dir := ""
	if GameSession.custom_bsp_path != "" and FileAccess.file_exists(GameSession.custom_bsp_path):
		map_path = GameSession.custom_bsp_path
		vpk_dir = GameSession.custom_csgo_dir

	var built := CsgoMapBuilder.build_map(map_path, vpk_dir, true)
	if bool(built.get("ok", false)):
		_map_root = built["root"] as Node3D
		_bsp_parser = built["parser"]
		_dust2_materials = built["materials"]
		_map_stats = built["stats"]
		add_child(_map_root)
		var info: Dictionary = built["info"]
		_nav.bind_bsp_parser(_bsp_parser, info)
		if is_instance_valid(_sun):
			var scol: Vector3 = info.get("sun_color", Vector3(1.0, 0.94, 0.84))
			_sun.light_color = Color(scol.x, scol.y, scol.z)
			_sun.rotation_degrees = Vector3(float(info.get("sun_pitch", -55.0)), float(info.get("sun_yaw", 35.0)), 0.0)
	else:
		push_error("Failed to load CS:GO BSP map: " + map_path)
		_nav.load_for_map(_active_map_id)

	# Compute lowest walkable floor so underground sites (like de_nuke B site!) never clip a catch box
	var min_y := -10.0
	for id in _nav.nodes:
		min_y = minf(min_y, (_nav.nodes[id]["pos"] as Vector3).y)
	for p in _nav.get_t_spawns():
		min_y = minf(min_y, p.y)
	for p in _nav.get_ct_spawns():
		min_y = minf(min_y, p.y)

	var catch_body := StaticBody3D.new()
	catch_body.collision_layer = 1
	catch_body.position = Vector3(0.0, min_y - 16.0, 0.0)
	var catch_col := CollisionShape3D.new()
	var catch_box := BoxShape3D.new()
	catch_box.size = Vector3(360.0, 1.0, 360.0)
	catch_col.shape = catch_box
	catch_body.add_child(catch_col)
	add_child(catch_body)


func _sync_gfx_and_materials() -> void:
	var sig := "%s|%.2f|%s|%s|%s|%s|%s|%s|%.2f|%s|%.2f|%d|%s|%s|%s|%s|%s" % [
		CheatConfig.sky_preset,
		CheatConfig.nightmode_strength,
		CheatConfig.world_tint.to_html(),
		str(CheatConfig.gfx_ssao),
		str(CheatConfig.gfx_ssil),
		str(CheatConfig.gfx_glow),
		str(CheatConfig.gfx_fog),
		str(CheatConfig.hd_map_textures),
		CheatConfig.sharpen_strength,
		CheatConfig.gfx_fsr_mode,
		CheatConfig.gfx_fsr_sharpness,
		CheatConfig.gfx_msaa,
		str(CheatConfig.gfx_taa),
		str(CheatConfig.gfx_sdfgi),
		str(CheatConfig.gfx_ssr),
		str(CheatConfig.gfx_volumetric_fog),
		str(CheatConfig.remove_fog),
	]
	if sig == _last_gfx_sig:
		return
	_last_gfx_sig = sig

	MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)
	MaterialLibrary.apply_viewport_gfx(get_viewport())

	# Preserve real BSP sun direction when not overridden by nightmode
	var meta := _nav.get_map_meta()
	if is_instance_valid(_sun) and meta.has("sun"):
		var sd: Dictionary = meta["sun"]
		_sun.rotation_degrees = Vector3(float(sd.get("pitch", -55.0)), float(sd.get("yaw", 35.0)), 0.0)

	var nm := clampf(CheatConfig.nightmode_strength, 0.0, 0.85)
	for omni in _point_lights:
		var base_e := float(omni.get_meta("base_energy", 0.95))
		omni.light_energy = base_e * lerpf(0.65, 2.4, nm)

	var tint := CheatConfig.world_tint * lerpf(1.0, 0.24, nm)
	for entry in _dust2_materials:
		var sm: StandardMaterial3D = entry["mat"]
		var base_col: Color = entry["base_color"]
		sm.albedo_color = Color(base_col.r * tint.r, base_col.g * tint.g, base_col.b * tint.b, base_col.a)
		if bool(entry.get("has_bump", false)):
			sm.normal_enabled = CheatConfig.hd_map_textures
			sm.normal_scale = 0.55 + CheatConfig.sharpen_strength * 0.90
		if bool(entry.get("has_lightmap", false)):
			sm.detail_enabled = true
			sm.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			sm.detail_albedo = entry.get("lightmap_tex", null)


func _spawn_player_and_hud() -> void:
	_player = PlayerController.new()
	var p_team := "FFA" if GameSession.mode == GameSession.Mode.DEATHMATCH else ("T" if _spawn_is_t else "CT")
	_player.set_team(p_team)
	_player.position = _active_t_spawns[0] if _spawn_is_t else _active_ct_spawns[0]
	_player.floor_max_angle = deg_to_rad(46.0)
	_player.floor_snap_length = 0.22
	add_child(_player)
	_player.set_effects_root(_effects_root)

	_hud = GameHUD.new()
	add_child(_hud)
	_hud.set_callbacks(
		Callable(self, "_on_hud_buy_weapon"),
		Callable(self, "_on_hud_buy_armor"),
		Callable(self, "_on_hud_exit_menu"),
		Callable(self, "_on_hud_replay")
	)
	_hud.set_radar_map(_active_map_id, _nav.get_map_meta().get("radar", {}))

	_spec_cam = Camera3D.new()
	_spec_cam.name = "SpectatorCamera"
	_spec_cam.fov = 90.0
	_spec_cam.near = 0.08
	_spec_cam.far = 420.0
	_spec_cam.current = false
	add_child(_spec_cam)

	_cheat_menu = CheatMenu.new()
	add_child(_cheat_menu)
	_cheat_menu.menu_toggled.connect(_player.set_menu_open)

	_player.state_updated.connect(_on_player_state_updated)
	_player.shot_hit.connect(_on_player_shot_hit)
	_player.shot_fired.connect(_on_player_shot_fired)
	_player.range_action_toggled.connect(_on_range_action)
	_hud.set_range_flags("K+H", "ON")
	_hud.set_mode_banner("%s  |  %s  |  B: Buy  |  Tab: Scoreboard  |  PgUp: Cheat" % [
		GameSession.get_mode_title(),
		String(_active_map_info.get("upper", "DE_DUST2")),
	])


func _on_hud_buy_weapon(wid: String) -> Dictionary:
	return _player.buy_weapon(wid) if is_instance_valid(_player) else {"ok": false, "reason": "N/A"}


func _on_hud_buy_armor(with_helmet: bool = true) -> Dictionary:
	return _player.buy_armor(with_helmet) if is_instance_valid(_player) else {"ok": false, "reason": "N/A"}


func _on_hud_exit_menu() -> void:
	CheatConfig.menu_open = false
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")


func _on_hud_replay() -> void:
	CheatConfig.menu_open = false
	if is_inside_tree():
		get_tree().reload_current_scene()


func _spawn_bots_for_mode() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.queue_free()
	_bots.clear()

	# Build a shuffled permutation of all 9 unique HvH cheat engines so every bot in 5v5 is 100% unique!
	var profile_pool: Array[int] = []
	for p_i in range(BotCheatEngine.CHEAT_ORDER.size()):
		profile_pool.append(p_i)
	for i in range(profile_pool.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp := profile_pool[i]
		profile_pool[i] = profile_pool[j]
		profile_pool[j] = tmp
	var next_prof := [0]

	var weapon_pool := ["ak47", "scar20", "awp", "ssg08", "deagle", "r8"]
	var ct_names := ["Bot Adler", "Bot Bishop", "Bot Connor", "Bot Darius", "Bot Ethan"]
	var t_names := ["Bot Viktor", "Bot Karim", "Bot Malik", "Bot Radek", "Bot Zoran"]
	var roles := [BotAgent.Role.MID_DUELIST, BotAgent.Role.RUSHER, BotAgent.Role.SITE_ROAMER, BotAgent.Role.FLANKER, BotAgent.Role.RUSHER]

	match GameSession.mode:
		GameSession.Mode.DUEL_1V1:
			var enemy_team := "CT" if _spawn_is_t else "T"
			var weap := GameSession.start_weapon if GameSession.start_weapon != "" else "ssg08"
			_add_bot("Duel Rival", enemy_team, BotAgent.Role.MID_DUELIST, weap, _active_ct_spawns[0] if enemy_team == "CT" else _active_t_spawns[0], false, profile_pool[0])
		GameSession.Mode.WINGMAN_2V2:
			var ally_team := "T" if _spawn_is_t else "CT"
			var enemy_team := "CT" if _spawn_is_t else "T"
			var ally_slots := _active_t_spawns if ally_team == "T" else _active_ct_spawns
			var enemy_slots := _active_ct_spawns if enemy_team == "CT" else _active_t_spawns
			_add_bot("Partner " + ("Malik" if ally_team == "T" else "Adler"), ally_team, BotAgent.Role.RUSHER, "ak47", ally_slots[1 % ally_slots.size()], false, profile_pool[0])
			_add_bot("Rival One", enemy_team, BotAgent.Role.SITE_ROAMER, "scar20", enemy_slots[0], false, profile_pool[1])
			_add_bot("Rival Two", enemy_team, BotAgent.Role.MID_DUELIST, "ssg08", enemy_slots[1 % enemy_slots.size()], false, profile_pool[2])
		GameSession.Mode.COMP_5V5:
			var ally_team := "T" if _spawn_is_t else "CT"
			var enemy_team := "CT" if _spawn_is_t else "T"
			var ally_slots := _active_t_spawns if ally_team == "T" else _active_ct_spawns
			var enemy_slots := _active_ct_spawns if enemy_team == "CT" else _active_t_spawns
			var a_names := t_names if ally_team == "T" else ct_names
			var e_names := ct_names if enemy_team == "CT" else t_names
			for i in range(4):
				_add_bot(a_names[i], ally_team, roles[i], weapon_pool[i % weapon_pool.size()], ally_slots[(i + 1) % ally_slots.size()], false, profile_pool[next_prof[0] % profile_pool.size()])
				next_prof[0] += 1
			for i in range(5):
				_add_bot(e_names[i], enemy_team, roles[i], weapon_pool[(i + 1) % weapon_pool.size()], enemy_slots[i % enemy_slots.size()], false, profile_pool[next_prof[0] % profile_pool.size()])
				next_prof[0] += 1
		GameSession.Mode.DEATHMATCH:
			var dm_spawns := _nav.get_dm_spawns()
			var dm_names := ["Kaze", "Vex", "Niko", "Scream", "ZywOo", "Kenny", "b1t", "Ropz", "m0NESY"]
			for i in range(9):
				var sp: Vector3 = dm_spawns[(i + 1) % dm_spawns.size()]
				_add_bot(dm_names[i], "FFA", roles[i % roles.size()], weapon_pool[i % weapon_pool.size()], sp, true, profile_pool[i % profile_pool.size()])
		_:
			# SANDBOX (default when Main.tscn runs standalone): 5 unique HvH enemy bots at CT spawn
			var bot_specs := [
				{"name": "Bot Alpha", "role": BotAgent.Role.MID_DUELIST, "weap": "ssg08"},
				{"name": "Bot Bravo", "role": BotAgent.Role.SITE_ROAMER, "weap": "deagle"},
				{"name": "Bot Charlie", "role": BotAgent.Role.SITE_ROAMER, "weap": "ak47"},
				{"name": "Bot Delta", "role": BotAgent.Role.RUSHER, "weap": "scar20"},
				{"name": "Bot Echo", "role": BotAgent.Role.FLANKER, "weap": "r8"},
			]
			var slots: Array[Vector3] = _active_ct_spawns if _spawn_is_t else _active_t_spawns
			var enemy_team := "CT" if _spawn_is_t else "T"
			for i in range(bot_specs.size()):
				var spec: Dictionary = bot_specs[i]
				_add_bot(String(spec["name"]), enemy_team, spec["role"], String(spec["weap"]), slots[i % slots.size()], true, profile_pool[i % profile_pool.size()])


func _add_bot(b_name: String, b_team: String, b_role: BotAgent.Role, weap: String, pos: Vector3, respawn_auto: bool, p_profile_idx: int = -1) -> void:
	var bot := BotAgent.new()
	bot.setup(_nav, _player, pos, b_name, b_role, weap, b_team, p_profile_idx)
	bot.auto_respawn = respawn_auto
	bot.skill_level = GameSession.bot_skill
	add_child(bot)
	bot.dummy_hit.connect(_on_bot_hit)
	bot.bot_fired.connect(_on_bot_fired.bind(bot))
	bot.bot_hit_player.connect(_on_bot_hit_player.bind(bot))
	bot.bot_hit_target.connect(_on_bot_hit_target)
	_bots.append(bot)


func _refresh_actor_targets() -> void:
	var enemies_for_player: Array = []
	var all_actors: Array = [_player]
	for b in _bots:
		all_actors.append(b)
		if b.team == "FFA" or b.team != _player.team:
			enemies_for_player.append(b)
	_player.set_targets(enemies_for_player)
	_hud.set_targets(enemies_for_player)
	for b in _bots:
		b.set_targets(all_actors)


func _start_initial_round() -> void:
	if GameSession.mode == GameSession.Mode.SANDBOX:
		return
	if GameSession.mode == GameSession.Mode.DEATHMATCH:
		_dm_timer = float(GameSession.match_time_sec)
		_player.reset_round_state(_pick_dm_spawn(_player), 0.0, false)
		_player.spawn_protect_timer = 1.5
		for b in _bots:
			b.reset_round_state(_pick_dm_spawn(b), 0.0)
			b.spawn_protect_timer = 1.5
		return
	_start_round()


func _start_round() -> void:
	_round_over = false
	_round_kills = 0
	_round_timer = float(GameSession.round_time_sec)
	_disable_spectator_camera()
	var ct_idx := 0
	var t_idx := 0

	if GameSession.mode == GameSession.Mode.DUEL_1V1:
		var arenas := _nav.get_duel_arenas()
		var arena: Dictionary = arenas[_duel_arena_idx % arenas.size()]
		_duel_arena_idx += 1
		var p_is_t := (_player.team == "T")
		var p_pos: Vector3 = arena["t_pos"] if p_is_t else arena["ct_pos"]
		var p_yaw: float = float(arena["t_yaw"] if p_is_t else arena["ct_yaw"])
		_player.reset_round_state(p_pos, p_yaw, true)
		_player.freeze_timer = 1.5
		for b in _bots:
			var b_pos: Vector3 = arena["t_pos"] if b.team == "T" else arena["ct_pos"]
			var b_yaw: float = float(arena["t_yaw"] if b.team == "T" else arena["ct_yaw"])
			b.reset_round_state(b_pos, b_yaw)
			b.freeze_timer = 1.5
		_hud.show_round_banner("ROUND %d  |  %s" % [_round_num, String(arena["name"])], Color(0.95, 0.85, 0.35), 2.2)
		return

	if _player.team == "T":
		_player.reset_round_state(_active_t_spawns[0], PI, true)
		t_idx = 1
	else:
		_player.reset_round_state(_active_ct_spawns[0], 0.0, true)
		ct_idx = 1
	_player.freeze_timer = 1.8

	for b in _bots:
		var sp := _active_ct_spawns[ct_idx % _active_ct_spawns.size()] if b.team == "CT" else _active_t_spawns[t_idx % _active_t_spawns.size()]
		if b.team == "CT":
			ct_idx += 1
		else:
			t_idx += 1
		b.choose_round_weapon(_round_num)
		b.reset_round_state(sp, 0.0 if b.team == "CT" else PI)
		b.freeze_timer = 1.8

	_hud.show_round_banner("ROUND %d  |  FIGHT!" % _round_num, Color(0.35, 0.86, 1.0), 2.0)


func _step_match_flow(delta: float) -> void:
	_scoreboard_sync_timer -= delta
	if _scoreboard_sync_timer <= 0.0:
		_scoreboard_sync_timer = 0.20
		_push_scoreboard_and_radar()

	if GameSession.mode == GameSession.Mode.SANDBOX or _match_over:
		return

	if GameSession.mode == GameSession.Mode.DEATHMATCH:
		if _player.is_dead:
			_player_respawn_timer -= delta
			if _player_respawn_timer <= 0.0:
				_player.reset_round_state(_pick_dm_spawn(_player), 0.0, true)
				_player.spawn_protect_timer = 1.5
		_dm_timer = maxf(_dm_timer - delta, 0.0)
		var top_kills := _player.kills
		var top_name := "YOU"
		for b in _bots:
			if b.kills > top_kills:
				top_kills = b.kills
				top_name = b.dummy_label
		if _dm_timer <= 0.0 or top_kills >= GameSession.dm_kill_limit:
			_finish_match(top_name == "YOU", "DEATHMATCH COMPLETE — WINNER: %s (%d KILLS)" % [top_name, top_kills])
		return

	if _round_over:
		_round_end_timer -= delta
		if _round_end_timer <= 0.0:
			var win_rounds := GameSession.max_rounds_to_win
			if _ct_score >= win_rounds or _t_score >= win_rounds:
				var won := (_player.team == "CT" and _ct_score > _t_score) or (_player.team == "T" and _t_score > _ct_score)
				var summary := "FINAL SCORE  CT %d : %d T" % [_ct_score, _t_score]
				_finish_match(won, summary)
				return
			_round_num += 1
			if GameSession.mode == GameSession.Mode.COMP_5V5 and not _halftime_swapped and (_ct_score + _t_score) == 8:
				_swap_halftime_sides()
			_start_round()
		return

	_round_timer = maxf(_round_timer - delta, 0.0)
	var urgent := _round_timer < 48.0
	var ct_alive := 0
	var t_alive := 0
	if not _player.is_dead:
		if _player.team == "CT":
			ct_alive += 1
		else:
			t_alive += 1
	for b in _bots:
		if not b.is_dead:
			b.round_urgent = urgent
			if b.team == "CT":
				ct_alive += 1
			else:
				t_alive += 1

	if ct_alive == 0:
		_end_round("T", "TERRORISTS WIN THE ROUND")
	elif t_alive == 0:
		_end_round("CT", "COUNTER-TERRORISTS WIN THE ROUND")
	elif _round_timer <= 0.0:
		_end_round("CT", "TIME EXPIRED — CT WINS")


func _is_spectating() -> bool:
	return is_instance_valid(_player) and _player.is_dead and not _match_over and GameSession.mode != GameSession.Mode.SANDBOX and GameSession.mode != GameSession.Mode.DEATHMATCH


func _disable_spectator_camera() -> void:
	if is_instance_valid(_spec_cam):
		_spec_cam.current = false
	if is_instance_valid(_hud):
		_hud.set_spectator_target("", "", "", 0)


func _step_spectator_camera(delta: float) -> void:
	if not _is_spectating() or not is_instance_valid(_spec_cam):
		if is_instance_valid(_spec_cam) and _spec_cam.current:
			_disable_spectator_camera()
		return

	var living: Array[BotAgent] = []
	for b in _bots:
		if is_instance_valid(b) and not b.is_dead and b.team == _player.team:
			living.append(b)
	if living.is_empty():
		for b in _bots:
			if is_instance_valid(b) and not b.is_dead:
				living.append(b)
	if living.is_empty():
		_disable_spectator_camera()
		return

	var target: BotAgent = living[posmod(_spec_target_idx, living.size())]
	if not _spec_cam.current:
		_spec_cam.current = true
	var back_dir := Vector3(sin(target._yaw), 0.0, cos(target._yaw))
	var desired_pos := target.global_position + Vector3(0.0, 2.15, 0.0) + back_dir * 3.1
	var look_pt := target.global_position + Vector3(0.0, 1.42, 0.0) - back_dir * 6.0
	_spec_cam.global_position = _spec_cam.global_position.lerp(desired_pos, minf(delta * 10.0, 1.0))
	if _spec_cam.global_position.distance_squared_to(look_pt) > 0.05:
		_spec_cam.look_at(look_pt, Vector3.UP)
	_hud.set_spectator_target(target.dummy_label, target.clantag, target.weapon_id, target.hp)


func _end_round(winner_team: String, banner: String) -> void:
	_round_over = true
	_round_end_timer = 2.8
	if winner_team == "CT":
		_ct_score += 1
	else:
		_t_score += 1
	var player_won := (_player.team == winner_team)
	if player_won:
		_loss_streak = 0
		_player.add_money(3250)
		if not _player.is_dead:
			_player.mvps += 1
			_player.score += 2
	else:
		_loss_streak = mini(_loss_streak + 1, 4)
		var loss_bonus := 1900 + (_loss_streak - 1) * 500
		_player.add_money(loss_bonus)
	_player.play_round_cue(player_won, winner_team)
	var col := Color(0.35, 0.78, 1.0) if winner_team == "CT" else Color(1.0, 0.72, 0.24)
	_hud.show_round_banner(banner, col, 2.6)


func _swap_halftime_sides() -> void:
	_halftime_swapped = true
	_loss_streak = 0
	var old_ct := _ct_score
	_ct_score = _t_score
	_t_score = old_ct
	_player.set_team("CT" if _player.team == "T" else "T")
	_player.init_mode_loadout()
	for b in _bots:
		b.set_team("CT" if b.team == "T" else "T")
	_refresh_actor_targets()
	_hud.show_round_banner("HALFTIME — SIDES SWAPPED", Color(1.0, 0.88, 0.35), 2.4)


func _finish_match(player_won: bool, summary: String) -> void:
	_match_over = true
	_player.set_input_locked(true)
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var elo_res := {"mode": "", "old_elo": 0, "new_elo": 0, "delta": 0, "rank_name": "UNRANKED"}
	if GameSession.is_ranked():
		elo_res = EloSystem.record_match(
			GameSession.get_mode_key(),
			player_won,
			_player.kills,
			_player.deaths,
			_player.mvps
		)
	_hud.show_match_result(player_won, summary, elo_res)


func _pick_dm_spawn(actor: Node3D) -> Vector3:
	var spawns := _nav.get_dm_spawns()
	var best_pt := spawns[_rng.randi() % spawns.size()]
	var best_min_d := -1.0
	for s in spawns:
		var min_d := INF
		for b in _bots:
			if b != actor and not b.is_dead:
				min_d = minf(min_d, s.distance_to(b.global_position))
		if _player != actor and not _player.is_dead:
			min_d = minf(min_d, s.distance_to(_player.global_position))
		if min_d > best_min_d:
			best_min_d = min_d
			best_pt = s
	return best_pt


func _push_scoreboard_and_radar() -> void:
	var rows: Array[Dictionary] = [{
		"name": "YOU (Local)",
		"team": _player.team,
		"kills": _player.kills,
		"deaths": _player.deaths,
		"mvps": _player.mvps,
		"score": _player.score,
		"alive": not _player.is_dead,
		"is_player": true,
		"weapon": _player._current_weapon_id,
	}]
	for b in _bots:
		rows.append({
			"name": ("%s %s" % [b.clantag, b.dummy_label]) if CheatConfig.bots_hvh_enabled else b.dummy_label,
			"team": b.team,
			"kills": b.kills,
			"deaths": b.deaths,
			"mvps": b.mvps,
			"score": b.score,
			"alive": not b.is_dead,
			"is_player": false,
			"weapon": b.weapon_id,
		})
	_hud.update_scoreboard(rows)
	_hud.update_radar(_player, _bots)


func _on_player_state_updated(state: Dictionary) -> void:
	state["callout"] = _nav.get_callout_at(_player.global_position)
	state["player_hp"] = _player.hp
	state["player_team"] = _player.team
	var alive := 0
	var ct_alive := 0
	var t_alive := 0
	if not _player.is_dead:
		if _player.team == "CT":
			ct_alive += 1
		elif _player.team == "T":
			t_alive += 1
	for b in _bots:
		if not b.is_dead:
			alive += 1
			if b.team == "CT":
				ct_alive += 1
			elif b.team == "T":
				t_alive += 1
	state["alive_bots"] = alive
	state["total_bots"] = _bots.size()
	state["ct_score"] = _ct_score
	state["t_score"] = _t_score
	state["ct_alive"] = ct_alive
	state["t_alive"] = t_alive
	state["round_num"] = _round_num
	state["round_timer"] = _dm_timer if GameSession.mode == GameSession.Mode.DEATHMATCH else _round_timer
	state["mode_title"] = GameSession.get_mode_title()
	state["player_kills"] = _player.kills
	state["player_deaths"] = _player.deaths
	_hud.update_state(state)


func _on_player_shot_fired(origin: Vector3) -> void:
	if CheatConfig.esp_sound_rings and _effects_root:
		BulletTracer.spawn_sound_ring(_effects_root, origin + Vector3(0.0, 0.08, 0.0), Color(0.95, 0.85, 0.35))
	for b in _bots:
		b.hear_gunshot(origin, _player)


func _on_player_shot_hit(zone: String, damage: int, killed: bool, wallbanged: bool, dummy_name: String, weapon_id: String) -> void:
	if killed:
		_player.kills += 1
		_player.score += 2
		_round_kills += 1
		var kill_reward := 1500 if weapon_id == "knife" else (100 if weapon_id == "awp" else 300)
		_player.add_money(kill_reward)
		_player.play_death_cue()
		_player.play_kill_streak_cue(_round_kills)
		var v_tag := ""
		var vic_team := "CT" if _player.team == "T" else "T"
		var vic_disp := dummy_name
		for b in _bots:
			if is_instance_valid(b) and b.dummy_label == dummy_name:
				v_tag = " " + b.clantag
				vic_team = b.team
				vic_disp = ("%s %s" % [b.clantag, b.dummy_label]) if CheatConfig.bots_hvh_enabled else b.dummy_label
				break
		var hs_wb := (" [HS]" if zone == "head" else "") + (" [WB]" if wallbanged else "")
		_hud.show_kill_streak(_round_kills, "%s%s (%s)%s" % [dummy_name, v_tag, weapon_id.to_upper(), hs_wb])
		_hud.push_kill_plaque(
			"YOU",
			_player.team,
			vic_disp,
			vic_team,
			weapon_id,
			zone == "head",
			wallbanged,
			_player.last_shot_was_noscope,
			_player.last_shot_was_inair,
			true
		)
	_hud.push_hit(zone, damage, killed, wallbanged, dummy_name, weapon_id, "YOU", false)


func _on_bot_hit(_dummy_name: String, _zone: String, _damage: int, _killed: bool, _wallbanged: bool) -> void:
	# Player hits are already logged via _on_player_shot_hit; keep signal wired for bot-vs-bot or tests.
	pass


func _on_bot_fired(start_pos: Vector3, end_pos: Vector3, _weapon_id: String, bot_ref: BotAgent = null) -> void:
	var t_col := bot_ref.tracer_color if is_instance_valid(bot_ref) else Color(1.0, 0.45, 0.32)
	BulletTracer.spawn_tracer(_effects_root, start_pos, end_pos, t_col)
	if CheatConfig.esp_sound_rings and _effects_root:
		BulletTracer.spawn_sound_ring(_effects_root, Vector3(start_pos.x, start_pos.y - 1.45, start_pos.z), t_col)


func _on_bot_hit_target(attacker: Node, victim: Node, _damage: int, zone: String, weapon_id: String, wallbanged: bool, killed: bool) -> void:
	if victim == _player:
		return
	if killed and attacker is BotAgent:
		var att := attacker as BotAgent
		var att_name := ("%s %s" % [att.clantag, att.dummy_label]) if CheatConfig.bots_hvh_enabled else att.dummy_label
		var vic_name := String(victim.get("dummy_label")) if victim.get("dummy_label") != null else "Bot"
		var vic_team := String(victim.get("team")) if victim.get("team") != null else ("CT" if att.team == "T" else "T")
		if victim is BotAgent and CheatConfig.bots_hvh_enabled:
			var vb := victim as BotAgent
			vic_name = "%s %s" % [vb.clantag, vb.dummy_label]
		_hud.push_kill_plaque(
			att_name,
			att.team,
			vic_name,
			vic_team,
			weapon_id,
			zone == "head",
			wallbanged,
			att.last_shot_was_noscope,
			att.last_shot_was_inair,
			false
		)


func _on_bot_hit_player(damage: int, zone: String, weapon_id: String, attacker_bot: BotAgent = null) -> void:
	if _player.is_dead or _player.spawn_protect_timer > 0.0:
		return
	_player.hp = maxi(_player.hp - damage, 0)
	_player.play_damage_flinch_cue(zone == "head")
	_hud.trigger_damage_vignette()
	if _player.hp <= 0:
		_player.deaths += 1
		_player.play_death_cue()
		var att_name := "BOT"
		var att_team := "CT" if _player.team == "T" else "T"
		var is_ns := false
		var is_air := false
		if is_instance_valid(attacker_bot):
			att_name = ("%s %s" % [attacker_bot.clantag, attacker_bot.dummy_label]) if CheatConfig.bots_hvh_enabled else attacker_bot.dummy_label
			att_team = attacker_bot.team
			is_ns = attacker_bot.last_shot_was_noscope
			is_air = attacker_bot.last_shot_was_inair
		if GameSession.mode == GameSession.Mode.SANDBOX:
			_player.hp = 100
			_player.position = _active_t_spawns[0] if _spawn_is_t else _active_ct_spawns[0]
			_player.velocity = Vector3.ZERO
		elif GameSession.mode == GameSession.Mode.DEATHMATCH:
			_player.is_dead = true
			_player_respawn_timer = 2.0
		else:
			_player.is_dead = true
		_hud.push_kill_plaque(
			att_name,
			att_team,
			"YOU",
			_player.team,
			weapon_id,
			zone == "head",
			false,
			is_ns,
			is_air,
			true
		)


func _swap_player_spawn() -> void:
	_spawn_is_t = not _spawn_is_t
	_player.set_team("T" if _spawn_is_t else "CT")
	_player.position = _active_t_spawns[0] if _spawn_is_t else _active_ct_spawns[0]
	_player.velocity = Vector3.ZERO
	var slots: Array[Vector3] = _active_ct_spawns if _spawn_is_t else _active_t_spawns
	var enemy_team := "CT" if _spawn_is_t else "T"
	for i in range(_bots.size()):
		_bots[i].set_team(enemy_team)
		_bots[i].set_spawn_pos(slots[i % slots.size()])
		_bots[i].respawn()
	_refresh_actor_targets()


func _on_range_action(action_name: String) -> void:
	if action_name == "toggle_armor":
		_armor_mode = (_armor_mode + 2) % 3
		var kev := _armor_mode >= 1
		var helm := _armor_mode == 2
		for b in _bots:
			b.set_armor(kev, helm)
		_hud.set_range_flags("K+H" if _armor_mode == 2 else ("Kevlar" if _armor_mode == 1 else "None"), "ON" if _moving_bots else "OFF")
	elif action_name == "toggle_bot_move":
		_moving_bots = not _moving_bots
		for b in _bots:
			b.moving_enabled = _moving_bots
		_hud.set_range_flags("K+H" if _armor_mode == 2 else ("Kevlar" if _armor_mode == 1 else "None"), "ON" if _moving_bots else "OFF")
	elif action_name == "reset_range":
		_player.hp = 100
		_player.is_dead = false
		for b in _bots:
			b.respawn()

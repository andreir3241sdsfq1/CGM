class_name TestRangeWorld
extends Node3D

## Dust2-styled Test Range platform with walls, penetrable doors/cover, distance lanes, and target dummies.

var _dummies: Array[TargetDummy] = []
var _armor_mode: int = 2 # 2 = Kevlar+Helmet, 1 = Kevlar only, 0 = No Armor
var _moving_bots: bool = true

var _player: PlayerController
var _hud: GameHUD
var _cheat_menu: CheatMenu
var _effects_root: Node3D
var _env: Environment
var _sun: DirectionalLight3D
var _sky_mat: PhysicalSkyMaterial
var _last_gfx_sig: String = ""


func _ready() -> void:
	CheatConfig.menu_open = false
	_setup_environment()
	_build_platform_and_walls()
	_spawn_dummies()
	_spawn_player_and_hud()
	_player.set_targets(_dummies)
	_hud.set_targets(_dummies)


func _process(_delta: float) -> void:
	_sync_gfx_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		CsgoModels.clear_cache()
		CsgoIcons.clear_cache()
		MaterialLibrary.clear_cache()
		BulletTracer.clear_decals()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		CheatConfig.menu_open = false
		get_tree().change_scene_to_file("res://scenes/Main.tscn")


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

	_sync_gfx_settings()

	_effects_root = Node3D.new()
	_effects_root.name = "EffectsRoot"
	add_child(_effects_root)


func _sync_gfx_settings() -> void:
	var sig := "%s|%.2f|%s|%s|%s|%s|%s|%.2f|%d|%s|%s|%s|%s|%s" % [
		CheatConfig.sky_preset,
		CheatConfig.nightmode_strength,
		str(CheatConfig.gfx_ssao),
		str(CheatConfig.gfx_ssil),
		str(CheatConfig.gfx_glow),
		str(CheatConfig.gfx_fog),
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


func _build_platform_and_walls() -> void:
	var sand := MaterialLibrary.get_mat("sand_ground")
	var sandstone := MaterialLibrary.get_mat("sandstone_wall")
	var wall_trim := MaterialLibrary.get_mat("sandstone_trim")
	var wood_door := MaterialLibrary.get_mat("wood_door")
	var crate_mat := MaterialLibrary.get_mat("crate")
	var concrete_mat := MaterialLibrary.get_mat("concrete_ramp")
	var stripe_mat := _make_mat(Color(0.86, 0.42, 0.16), 0.70)

	# Main Test Range Platform: 44m wide (X) x 56m long (Z)
	_add_static_box(Vector3(0.0, -0.5, -14.0), Vector3(44.0, 1.0, 56.0), sand, 0.0, "Ground")

	# Perimeter Sandstone Walls
	_add_static_box(Vector3(0.0, 2.5, -42.5), Vector3(46.0, 5.0, 1.0), sandstone, 0.20, "BackWall")
	_add_static_box(Vector3(0.0, 2.5, 14.5), Vector3(46.0, 5.0, 1.0), sandstone, 0.20, "SpawnBackWall")
	_add_static_box(Vector3(-22.5, 2.5, -14.0), Vector3(1.0, 5.0, 56.0), sandstone, 0.20, "LeftWall")
	_add_static_box(Vector3(22.5, 2.5, -14.0), Vector3(1.0, 5.0, 56.0), sandstone, 0.20, "RightWall")

	# Distance markers (from player spawn at Z = +8m)
	# 10m = Z -2, 20m = Z -12, 30m = Z -22
	for pair in [[-2.0, "10m"], [-12.0, "20m"], [-22.0, "30m"], [-32.0, "40m"]]:
		var z_pos := float(pair[0])
		var dist_lbl := String(pair[1])
		_add_visual_strip(Vector3(0.0, 0.008, z_pos), Vector3(40.0, 0.012, 0.16), stripe_mat)
		_add_world_label(dist_lbl, Vector3(-18.5, 0.12, z_pos - 0.35), 44)
		_add_world_label(dist_lbl, Vector3(18.5, 0.12, z_pos - 0.35), 44)

	# Left Lane: Spray & Spread Calibration Wall (at Z = -18m)
	_add_static_box(Vector3(-12.5, 2.0, -18.0), Vector3(8.0, 4.0, 0.6), wall_trim, 0.20, "SprayWall")
	_add_world_label("SPRAY & SPREAD WALL (26m)", Vector3(-12.5, 4.35, -17.6), 36)

	# Center-Right Lane: Dust2 Wooden Double Doors (penetrable wallbang test!)
	_add_static_box(Vector3(8.5, 1.8, -10.0), Vector3(3.2, 3.6, 0.16), wood_door, 0.85, "WoodDoor_L", 0.008)
	_add_static_box(Vector3(12.3, 1.8, -10.0), Vector3(3.2, 3.6, 0.16), wood_door, 0.85, "WoodDoor_R", 0.008)
	_add_world_label("WOOD DOOR (WALLBANGABLE)", Vector3(10.4, 3.9, -9.8), 32)

	# Concrete / Thin Brick Cover Test Pillar (medium penetration)
	_add_static_box(Vector3(-4.5, 1.3, -10.0), Vector3(2.2, 2.6, 0.35), concrete_mat, 0.45, "ThinConcrete", 0.015)
	_add_world_label("THIN CONCRETE (HEAVY PEN)", Vector3(-4.5, 2.9, -9.7), 28)

	# Dust2-style crates for peeking, head-glitching, and crouch-jump practice
	_add_static_box(Vector3(-3.5, 0.65, -2.0), Vector3(1.3, 1.3, 1.3), crate_mat, 0.72, "Crate_Low")
	_add_static_box(Vector3(-2.1, 0.95, -2.0), Vector3(1.3, 1.9, 1.3), crate_mat, 0.72, "Crate_Tall")
	_add_static_box(Vector3(3.6, 0.65, -4.5), Vector3(1.4, 1.3, 1.4), crate_mat, 0.72, "Crate_Peek")


func _spawn_dummies() -> void:
	var configs := [
		{"name": "10m Static", "pos": Vector3(-1.0, 0.0, -2.0), "strafe": false, "amp": 0.0},
		{"name": "20m Static", "pos": Vector3(0.5, 0.0, -12.0), "strafe": false, "amp": 0.0},
		{"name": "30m Static", "pos": Vector3(-2.5, 0.0, -22.0), "strafe": false, "amp": 0.0},
		{"name": "Door Wallbang", "pos": Vector3(10.4, 0.0, -14.0), "strafe": false, "amp": 0.0},
		{"name": "Strafe Mid (20m)", "pos": Vector3(5.0, 0.0, -13.0), "strafe": true, "amp": 2.4},
		{"name": "Strafe Far (32m)", "pos": Vector3(3.0, 0.0, -24.0), "strafe": true, "amp": 3.2},
	]
	for cfg in configs:
		var d := TargetDummy.new()
		d.dummy_label = String(cfg["name"])
		d.position = cfg["pos"]
		d.strafe_enabled = bool(cfg["strafe"])
		d.strafe_amplitude_m = float(cfg["amp"])
		add_child(d)
		_dummies.append(d)


func _spawn_player_and_hud() -> void:
	_player = PlayerController.new()
	_player.position = Vector3(0.0, 0.05, 8.0)
	add_child(_player)
	_player.unlock_all_weapons(16000)
	_player.set_effects_root(_effects_root)

	_hud = GameHUD.new()
	add_child(_hud)
	_hud.set_callbacks(
		Callable(self, "_on_hud_buy_weapon"),
		Callable(self, "_on_hud_buy_armor"),
		Callable(self, "_on_hud_exit_menu"),
		Callable(self, "_on_hud_replay")
	)

	_cheat_menu = CheatMenu.new()
	add_child(_cheat_menu)
	_cheat_menu.menu_toggled.connect(_player.set_menu_open)

	_player.state_updated.connect(_hud.update_state)
	_player.shot_hit.connect(_hud.push_hit)
	_player.range_action_toggled.connect(_on_range_action)
	_sync_range_flags()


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


func _on_range_action(action_name: String) -> void:
	if action_name == "toggle_armor":
		_armor_mode = (_armor_mode + 2) % 3 # Cycle: K+H -> Kevlar -> No Armor
		var kev := _armor_mode >= 1
		var helm := _armor_mode == 2
		for d in _dummies:
			d.set_armor(kev, helm)
		_sync_range_flags()
	elif action_name == "toggle_bot_move":
		_moving_bots = not _moving_bots
		for d in _dummies:
			if d.strafe_amplitude_m > 0.1:
				d.strafe_enabled = _moving_bots
		_sync_range_flags()
	elif action_name == "reset_range":
		for d in _dummies:
			d.respawn()


func _sync_range_flags() -> void:
	var armor_txt := "K+H" if _armor_mode == 2 else ("Kevlar" if _armor_mode == 1 else "None")
	var move_txt := "ON" if _moving_bots else "OFF"
	_hud.set_range_flags(armor_txt, move_txt)


func _make_mat(col: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	return m


func _add_static_box(pos: Vector3, size: Vector3, mat: StandardMaterial3D, pen_mod: float, body_name: String, dmg_loss_hu: float = 0.015) -> void:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.set_meta("penetration_modifier", pen_mod)
	body.set_meta("damage_reduction_per_hu", dmg_loss_hu)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)

	add_child(body)


func _add_visual_strip(pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


func _add_world_label(text: String, pos: Vector3, font_sz: int) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.font_size = font_sz
	lbl.outline_size = 6
	lbl.modulate = Color(0.98, 0.94, 0.85)
	add_child(lbl)

class_name PlayerController
extends CharacterBody3D

## CS:GO Legacy 64-tick Player Controller with Double Tap, Fake Lag, Quick Peek, Fake Duck,
## Articulated 3rd-Person CharacterRig + Desync/FakeLag Ghosts, and all 7 weapons.

signal state_updated(info: Dictionary)
signal shot_hit(zone: String, damage: int, killed: bool, wallbanged: bool, dummy_name: String, weapon_id: String)
signal shot_fired(origin: Vector3)
signal range_action_toggled(action_name: String)

const MOUSE_SENS: float = 0.0022
const ZOOM_SENS_MULT_1: float = 0.55
const ZOOM_SENS_MULT_2: float = 0.28

var team: String = "T"
var hp: int = 100
var max_hp: int = 100
var armor: int = 100
var money: int = 800
var has_kevlar: bool = true
var has_helmet: bool = true
var is_dead: bool = false
var aa_active: bool = false
var kills: int = 0
var deaths: int = 0
var assists: int = 0
var mvps: int = 0
var score: int = 0
var spawn_protect_timer: float = 0.0
var freeze_timer: float = 0.0
var last_shot_was_inair: bool = false
var last_shot_was_noscope: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _aim_punch: Vector2 = Vector2.ZERO # x = pitch_deg (up > 0), y = yaw_deg
var _aim_punch_vel: Vector2 = Vector2.ZERO
var _shots_fired: int = 0
var _spray_reset_timer: float = 0.0
var _land_inaccuracy: float = 0.0
var _footstep_dist: float = 0.0

var _head: Node3D
var _camera: Camera3D
var _tp_pivot: Node3D
var _tp_camera: Camera3D
var _tp_rig: CharacterRig
var _tp_desync_rig: CharacterRig
var _tp_fakelag_rig: CharacterRig
var _viewmodel: ViewmodelRig
var _sfx: SfxSynth
var _collision_shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _hitboxes: Array[Area3D] = []

var _current_weapon_id: String = "r8"
var _last_weapon_id: String = "knife"
var _ammo_state: Dictionary = {}
var owned_weapons: Dictionary = {}

var _fire_cooldown: float = 0.0
var _deploy_timer: float = 0.0
var _reload_timer: float = 0.0
var _is_reloading: bool = false
var _fire_inaccuracy: float = 0.0

# R8 Revolver cocking state
var _r8_cocking: bool = false
var _r8_cock_timer: float = 0.0
var _r8_cock_sound_played: bool = false

# Double Tap (DT) state
var _dt_charge: float = 1.0
var _dt_burst_pending: bool = false
var _dt_burst_timer: float = 0.0
var _dt_burst_aim_dir: Vector3 = Vector3.ZERO
var _dt_burst_weapon_id: String = ""

# Fake Lag choke state
var _fakelag_counter: int = 0
var _fakelag_server_pos: Vector3 = Vector3.ZERO
var _fakelag_server_yaw: float = 0.0

# Quick Peek state
var _peek_saved: bool = false
var _peek_origin: Vector3 = Vector3.ZERO
var _peek_retreating: bool = false

# Sniper zoom state
var _zoom_level: int = 0
var _re_scope_after_bolt: int = 0
var _waiting_rescope: bool = false

var _is_crouching: bool = false
var _was_on_floor: bool = true
var _current_eye_y: float = CSGOMovement.STAND_EYE_M
var _rng := RandomNumberGenerator.new()
var _mouse_captured: bool = true
var _world_effects_root: Node3D = null
var _targets: Array = []
var _mouse_dx_frame: float = 0.0
var _rage_scan: Dictionary = {"found": false}
var _rage_status: String = ""
var _last_hitchance: float = 0.0
var _aa_spin_phase: float = 0.0
var _aa_random_pitch: float = 0.0
var _aa_real_yaw_rel: float = 0.0
var _aa_pitch_deg: float = 0.0
var _manual_aa_override: float = NAN
var _tp_recoil_kick: float = 0.0
var _input_locked: bool = false


func _ready() -> void:
	_rng.randomize()
	collision_layer = 2 # Layer 2: Player
	collision_mask = 1  # Collide with World (Layer 1)
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.22

	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.36
	_capsule.height = CSGOMovement.STAND_HEIGHT_M
	_collision_shape = CollisionShape3D.new()
	_collision_shape.shape = _capsule
	_collision_shape.position = Vector3(0.0, CSGOMovement.STAND_HEIGHT_M * 0.5, 0.0)
	add_child(_collision_shape)

	_head = Node3D.new()
	_head.position = Vector3(0.0, CSGOMovement.STAND_EYE_M, 0.0)
	add_child(_head)

	_camera = Camera3D.new()
	_camera.fov = CheatConfig.viewmodel_fov
	_camera.near = 0.05
	_camera.far = 420.0
	_camera.current = true
	_head.add_child(_camera)

	_tp_pivot = Node3D.new()
	_tp_pivot.name = "ThirdPersonPivot"
	_head.add_child(_tp_pivot)

	_tp_camera = Camera3D.new()
	_tp_camera.fov = CheatConfig.viewmodel_fov
	_tp_camera.near = 0.05
	_tp_camera.far = 420.0
	_tp_camera.current = false
	_tp_pivot.add_child(_tp_camera)

	_build_third_person_character()

	_viewmodel = ViewmodelRig.new()
	_camera.add_child(_viewmodel)

	_sfx = SfxSynth.new()
	add_child(_sfx)

	_init_ammo()
	init_mode_loadout()
	_fakelag_server_pos = global_position

	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_mouse_captured = true


func set_team(new_team: String) -> void:
	team = new_team
	if _tp_rig:
		_tp_rig.build(team, false)
		_tp_rig.set_weapon(_current_weapon_id)
		_tp_rig.set_armor(has_kevlar, has_helmet)


func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	if locked:
		_mouse_captured = false


func is_third_person_active() -> bool:
	return CheatConfig.third_person and _zoom_level == 0


func get_active_camera() -> Camera3D:
	return _tp_camera if is_third_person_active() else _camera


func get_tp_root() -> Node3D:
	return _tp_rig


func get_aa_state() -> Dictionary:
	return {
		"enabled": CheatConfig.anti_aim_enabled,
		"pitch": CheatConfig.aa_pitch,
		"yaw": CheatConfig.aa_yaw,
		"desync": CheatConfig.aa_desync,
		"real_yaw_deg": rad_to_deg(_aa_real_yaw_rel),
		"pitch_deg": _aa_pitch_deg,
	}


func set_effects_root(root: Node3D) -> void:
	_world_effects_root = root


func set_targets(targets: Array) -> void:
	_targets = targets


func set_menu_open(is_open: bool) -> void:
	_mouse_captured = not is_open


func set_look_angles(yaw_rad: float, pitch_rad: float = 0.0) -> void:
	_yaw = yaw_rad
	_pitch = clampf(pitch_rad, deg_to_rad(-89.0), deg_to_rad(89.0))


func reset_round_state(spawn_pos: Vector3, look_yaw: float = 0.0, keep_weapons: bool = true) -> void:
	position = spawn_pos
	velocity = Vector3.ZERO
	_yaw = look_yaw
	_pitch = 0.0
	hp = max_hp
	is_dead = false
	_dt_charge = 1.0
	_dt_burst_pending = false
	_peek_saved = false
	_peek_retreating = false
	_fakelag_counter = 0
	_fakelag_server_pos = spawn_pos
	_zoom_level = 0
	_waiting_rescope = false
	_is_reloading = false
	_aim_punch = Vector2.ZERO
	_aim_punch_vel = Vector2.ZERO
	_shots_fired = 0
	_spray_reset_timer = 0.0
	_land_inaccuracy = 0.0
	if not keep_weapons:
		_init_ammo()
	else:
		for id in _ammo_state:
			var w := WeaponData.get_weapon(id)
			_ammo_state[id]["clip"] = int(w["clip_size"])
			_ammo_state[id]["reserve"] = int(w["reserve_max"])


func init_mode_loadout() -> void:
	owned_weapons.clear()
	owned_weapons["knife"] = true
	var starter := "deagle"
	match GameSession.mode:
		GameSession.Mode.COMP_5V5, GameSession.Mode.WINGMAN_2V2:
			money = 800
			has_kevlar = false
			has_helmet = false
			armor = 0
			starter = "r8" if GameSession.start_weapon == "r8" else "deagle"
			owned_weapons[starter] = true
		GameSession.Mode.DUEL_1V1:
			money = 1600
			has_kevlar = true
			has_helmet = true
			armor = 100
			starter = "r8" if GameSession.start_weapon == "r8" else "deagle"
			owned_weapons[starter] = true
		GameSession.Mode.DEATHMATCH:
			money = 16000
			has_kevlar = true
			has_helmet = true
			armor = 100
			starter = GameSession.start_weapon if GameSession.start_weapon != "" else "ak47"
			owned_weapons["deagle"] = true
			owned_weapons[starter] = true
		GameSession.Mode.TEST_RANGE:
			unlock_all_weapons(16000)
			return
		_:
			# SANDBOX: Realistic CS:GO economy starting at $4000 with starter pistol + knife!
			money = 4000
			has_kevlar = true
			has_helmet = true
			armor = 100
			starter = "r8"
			owned_weapons[starter] = true
	if _tp_rig:
		_tp_rig.set_armor(has_kevlar, has_helmet)
	_last_weapon_id = "knife"
	_equip_weapon(starter, false)


func unlock_all_weapons(set_money: int = 16000) -> void:
	money = set_money
	has_kevlar = true
	has_helmet = true
	armor = 100
	owned_weapons.clear()
	for id in WeaponData.SLOT_ORDER:
		owned_weapons[id] = true
	if _tp_rig:
		_tp_rig.set_armor(true, true)


func add_money(amount: int) -> void:
	money = clampi(money + amount, 0, 16000)


func has_weapon(weapon_id: String) -> bool:
	return bool(owned_weapons.get(weapon_id, false))


func buy_weapon(weapon_id: String) -> Dictionary:
	if not WeaponData.WEAPONS.has(weapon_id):
		return {"ok": false, "reason": "INVALID WEAPON"}
	var w := WeaponData.get_weapon(weapon_id)
	var price := int(w.get("price", 0))
	if GameSession.mode == GameSession.Mode.DEATHMATCH or GameSession.mode == GameSession.Mode.TEST_RANGE:
		price = 0
	if has_weapon(weapon_id):
		_ammo_state[weapon_id] = {"clip": int(w["clip_size"]), "reserve": int(w["reserve_max"])}
		_equip_weapon(weapon_id, true)
		return {"ok": true, "reason": "EQUIPPED %s" % String(w["name"]).to_upper(), "price": 0}
	if money < price:
		if _sfx:
			_sfx.play("empty", -6.0)
		return {"ok": false, "reason": "NEED $%d (HAVE $%d)" % [price, money], "price": price}
	money = maxi(money - price, 0)
	owned_weapons[weapon_id] = true
	_ammo_state[weapon_id] = {"clip": int(w["clip_size"]), "reserve": int(w["reserve_max"])}
	_equip_weapon(weapon_id, false)
	if _sfx:
		_sfx.play("buy_item", -5.0, 0.02)
	return {"ok": true, "reason": "BOUGHT %s (-$%d)" % [String(w["name"]).to_upper(), price], "price": price}


func buy_armor(with_helmet: bool = true) -> Dictionary:
	var cost := 1000 if with_helmet else 650
	if has_kevlar and armor >= 100 and (not with_helmet or has_helmet):
		return {"ok": false, "reason": "ARMOR ALREADY FULL", "price": 0}
	if with_helmet and has_kevlar and not has_helmet and armor >= 100:
		cost = 350 # Authentic CS:GO $350 helmet upgrade!
	if GameSession.mode == GameSession.Mode.DEATHMATCH or GameSession.mode == GameSession.Mode.TEST_RANGE:
		cost = 0
	if money < cost:
		if _sfx:
			_sfx.play("empty", -6.0)
		return {"ok": false, "reason": "NEED $%d (HAVE $%d)" % [cost, money], "price": cost}
	money = maxi(money - cost, 0)
	has_kevlar = true
	if with_helmet:
		has_helmet = true
	armor = 100
	if _tp_rig:
		_tp_rig.set_armor(has_kevlar, has_helmet)
	if _sfx:
		_sfx.play("buy_item", -5.0, 0.02)
	var label := "KEVLAR + HELMET" if with_helmet else "KEVLAR VEST"
	return {"ok": true, "reason": "BOUGHT %s (-$%d)" % [label, cost], "price": cost}


func refill_armor() -> void:
	buy_armor(true)


func play_round_cue(won: bool, winner_team: String = "") -> void:
	if _sfx:
		_sfx.play_round_radio(winner_team, won)


func play_death_cue() -> void:
	if _sfx:
		_sfx.play_death()


func play_kill_streak_cue(streak: int) -> void:
	if _sfx:
		if streak >= 5:
			_sfx.play("kill_ace", -2.5, 0.0)
		elif streak >= 2:
			_sfx.play("kill_streak", -4.5, 0.02)


func _init_ammo() -> void:
	for id in WeaponData.SLOT_ORDER:
		var w := WeaponData.get_weapon(id)
		_ammo_state[id] = {
			"clip": int(w["clip_size"]),
			"reserve": int(w["reserve_max"]),
		}


func _unhandled_input(event: InputEvent) -> void:
	if CheatConfig.menu_open or _input_locked:
		return

	if event is InputEventMouseMotion and _mouse_captured:
		var mult := 1.0
		if _zoom_level == 1:
			mult = ZOOM_SENS_MULT_1
		elif _zoom_level == 2:
			mult = ZOOM_SENS_MULT_2
		_yaw -= event.relative.x * MOUSE_SENS * mult
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS * mult, deg_to_rad(-89.0), deg_to_rad(89.0))
		_mouse_dx_frame += event.relative.x
		if _viewmodel:
			_viewmodel.add_mouse_sway(event.relative.x, event.relative.y)

	elif event is InputEventMouseButton and event.pressed:
		if not _mouse_captured and not DisplayServer.get_name().to_lower().contains("headless"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_mouse_captured = true
			return

		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cycle_weapon(1)
			else:
				_cycle_weapon(-1)

	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_mouse_captured = not _mouse_captured
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_V:
			CheatConfig.third_person = not CheatConfig.third_person
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Z:
			_manual_aa_override = PI * 0.5 if is_nan(_manual_aa_override) or absf(_manual_aa_override - PI * 0.5) > 0.1 else NAN
		elif event.keycode == KEY_C:
			_manual_aa_override = -PI * 0.5 if is_nan(_manual_aa_override) or absf(_manual_aa_override + PI * 0.5) > 0.1 else NAN
		elif event.keycode == KEY_X:
			CheatConfig.quick_peek_enabled = not CheatConfig.quick_peek_enabled
			_peek_saved = false
			_peek_retreating = false
		elif event.keycode == KEY_ALT:
			CheatConfig.min_dmg_override_active = not CheatConfig.min_dmg_override_active
		elif event.is_action("inspect_weapon"):
			if _viewmodel:
				_viewmodel.trigger_inspect()
		elif event.is_action("slot_1"):
			_try_equip_owned("r8")
		elif event.is_action("slot_2"):
			_try_equip_owned("ssg08")
		elif event.is_action("slot_3"):
			_try_equip_owned("awp")
		elif event.is_action("slot_4"):
			_try_equip_owned("deagle")
		elif event.is_action("slot_5"):
			_try_equip_owned("knife")
		elif event.is_action("slot_6"):
			_try_equip_owned("scar20")
		elif event.is_action("slot_7"):
			_try_equip_owned("ak47")
		elif event.is_action("last_weapon"):
			_try_equip_owned(_last_weapon_id)
		elif event.is_action("reload"):
			_try_start_reload()
		elif event.is_action("toggle_armor"):
			range_action_toggled.emit("toggle_armor")
		elif event.is_action("toggle_bot_move"):
			range_action_toggled.emit("toggle_bot_move")
		elif event.is_action("reset_range"):
			range_action_toggled.emit("reset_range")


func _try_equip_owned(weapon_id: String) -> bool:
	if not has_weapon(weapon_id):
		if _sfx:
			_sfx.play("empty", -10.0)
		return false
	_equip_weapon(weapon_id, true)
	return true


func _cycle_weapon(dir: int) -> void:
	var owned_list: Array[String] = []
	for id in WeaponData.SLOT_ORDER:
		if has_weapon(id):
			owned_list.append(id)
	if owned_list.size() <= 1:
		return
	var idx := owned_list.find(_current_weapon_id)
	if idx == -1:
		idx = 0
	var next_idx := posmod(idx + dir, owned_list.size())
	_equip_weapon(owned_list[next_idx])


func _equip_weapon(weapon_id: String, play_sound: bool = true) -> void:
	if not owned_weapons.has(weapon_id):
		owned_weapons[weapon_id] = true
	if weapon_id == _current_weapon_id and _deploy_timer <= 0.0:
		return
	if weapon_id != _current_weapon_id:
		_last_weapon_id = _current_weapon_id
	_current_weapon_id = weapon_id
	var w := WeaponData.get_weapon(_current_weapon_id)
	_deploy_timer = float(w["deploy_time"]) * 0.42
	_is_reloading = false
	_reload_timer = 0.0
	_r8_cocking = false
	_r8_cock_timer = 0.0
	_r8_cock_sound_played = false
	_dt_burst_pending = false
	_zoom_level = 0
	_waiting_rescope = false
	_re_scope_after_bolt = 0
	_fire_inaccuracy = 0.0
	_shots_fired = 0
	_spray_reset_timer = 0.0
	_aim_punch = Vector2.ZERO
	_aim_punch_vel = Vector2.ZERO
	if _viewmodel:
		_viewmodel.set_weapon(_current_weapon_id)
	if _tp_rig:
		_tp_rig.set_weapon(_current_weapon_id)
	if _tp_desync_rig:
		_tp_desync_rig.set_weapon(_current_weapon_id)
	if _tp_fakelag_rig:
		_tp_fakelag_rig.set_weapon(_current_weapon_id)
	if play_sound and _sfx:
		_sfx.play_draw(_current_weapon_id)


func _physics_process(delta: float) -> void:
	aa_active = CheatConfig.anti_aim_enabled
	if CheatConfig.infinite_money_sandbox and GameSession.mode == GameSession.Mode.SANDBOX:
		money = 16000
	if spawn_protect_timer > 0.0:
		spawn_protect_timer = maxf(spawn_protect_timer - delta, 0.0)
	if freeze_timer > 0.0:
		freeze_timer = maxf(freeze_timer - delta, 0.0)
	_step_double_tap(delta)
	_scan_rage_target()
	_step_movement(delta)
	_step_fakelag(delta)
	_step_camera_and_recoil(delta)
	_step_weapon(delta)
	_emit_hud_state()


func _step_double_tap(delta: float) -> void:
	if not CheatConfig.dt_enabled:
		_dt_charge = 0.0
		_dt_burst_pending = false
		return

	if _dt_burst_pending:
		_dt_burst_timer -= delta
		if _dt_burst_timer <= 0.0:
			_dt_burst_pending = false
			if _dt_burst_weapon_id == _current_weapon_id and not _is_reloading:
				var w := WeaponData.get_weapon(_current_weapon_id)
				var st: Dictionary = _ammo_state[_current_weapon_id]
				if int(st["clip"]) > 0:
					_fire_cooldown = 0.0
					_fire_inaccuracy *= 0.35
					_fire_bullet_weapon(w, false, _dt_burst_aim_dir, true)
					if _sfx:
						_sfx.play("dt_tick", -7.0, 0.01)
		return

	if _dt_charge < 1.0:
		var recharge_rate := 2.2 if CheatConfig.dt_mode == "defensive" else 1.8
		_dt_charge = minf(_dt_charge + delta * recharge_rate, 1.0)


func _step_fakelag(delta: float) -> void:
	if not CheatConfig.fakelag_enabled:
		_fakelag_counter = 0
		_fakelag_server_pos = global_position
		_fakelag_server_yaw = _yaw
		if _tp_fakelag_rig:
			_tp_fakelag_rig.visible = false
		return

	var should_choke := true
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	match CheatConfig.fakelag_trigger:
		"air":
			should_choke = not is_on_floor()
		"peek":
			should_choke = horiz_spd > 2.2 or not is_on_floor()
		_:
			should_choke = true

	var variance_ratio := clampf(CheatConfig.fakelag_variance / 100.0, 0.0, 0.8)
	var eff_limit := clampi(CheatConfig.fakelag_limit, 1, 14)
	if variance_ratio > 0.01:
		var jitter_ticks := int(round(float(eff_limit) * variance_ratio * sin(float(Engine.get_physics_frames()) * 0.35)))
		eff_limit = clampi(eff_limit - abs(jitter_ticks), 1, 14)

	if should_choke:
		_fakelag_counter += 1
		if _fakelag_counter >= eff_limit:
			_fakelag_counter = 0
			_fakelag_server_pos = global_position
			_fakelag_server_yaw = _yaw + _aa_real_yaw_rel
	else:
		_fakelag_counter = 0
		_fakelag_server_pos = global_position
		_fakelag_server_yaw = _yaw + _aa_real_yaw_rel

	if _tp_fakelag_rig:
		var show_fl := is_third_person_active() and _fakelag_server_pos.distance_to(global_position) > 0.16
		_tp_fakelag_rig.visible = show_fl
		if show_fl:
			_tp_fakelag_rig.global_position = _fakelag_server_pos
			_tp_fakelag_rig.global_rotation = Vector3(0.0, _fakelag_server_yaw, 0.0)
			_tp_fakelag_rig.update_pose(delta, horiz_spd, is_on_floor(), _is_crouching, deg_to_rad(_aa_pitch_deg))


func _scan_rage_target() -> void:
	_rage_scan = {"found": false}
	_rage_status = ""
	_last_hitchance = 0.0
	if not CheatConfig.aimbot_enabled or _targets.is_empty() or _input_locked:
		return
	var w := WeaponData.get_weapon(_current_weapon_id)
	if bool(w.get("is_melee", false)) or _is_reloading or _deploy_timer > 0.0:
		return
	var st: Dictionary = _ammo_state[_current_weapon_id]
	if int(st["clip"]) <= 0:
		return

	var space := get_world_3d().direct_space_state
	var cam_basis := _camera.global_transform.basis
	var enabled_zones := {
		"head": CheatConfig.hitbox_head,
		"stomach": CheatConfig.hitbox_stomach,
		"chest": CheatConfig.hitbox_chest,
		"leg": CheatConfig.hitbox_legs,
	}
	_rage_scan = Ragebot.scan_best_target(
		space,
		_camera.global_position,
		-cam_basis.z,
		w,
		_targets,
		CheatConfig.auto_wall,
		CheatConfig.aimbot_fov,
		CheatConfig.get_effective_min_damage(),
		enabled_zones
	)


func _step_movement(delta: float) -> void:
	var w := WeaponData.get_weapon(_current_weapon_id)
	var input_active := _mouse_captured and not CheatConfig.menu_open and not _input_locked and not is_dead and freeze_timer <= 0.0
	var is_walking := input_active and Input.is_action_pressed("walk")
	var crouch_held := input_active and Input.is_action_pressed("crouch")

	if CheatConfig.fake_duck and crouch_held:
		_is_crouching = (Engine.get_physics_frames() % 14) < 7
	elif CheatConfig.air_duck and not is_on_floor():
		_is_crouching = true
	else:
		_is_crouching = crouch_held

	var target_eye := CSGOMovement.CROUCH_EYE_M if _is_crouching else CSGOMovement.STAND_EYE_M
	var target_h := CSGOMovement.CROUCH_HEIGHT_M if _is_crouching else CSGOMovement.STAND_HEIGHT_M
	_current_eye_y = lerpf(_current_eye_y, target_eye, minf(delta * 16.0, 1.0))
	_capsule.height = lerpf(_capsule.height, target_h, minf(delta * 16.0, 1.0))
	_collision_shape.position.y = _capsule.height * 0.5

	var move_input := Vector2.ZERO
	if input_active:
		move_input.x = Input.get_axis("move_left", "move_right")
		move_input.y = Input.get_axis("move_forward", "move_backward")
	if move_input.length_squared() > 1.0:
		move_input = move_input.normalized()

	var yaw_basis := Basis(Vector3.UP, _yaw)
	var wish_dir := (yaw_basis * Vector3(move_input.x, 0.0, move_input.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	# Quick Peek Assist anchor & auto-retreat
	if CheatConfig.quick_peek_enabled and input_active:
		if move_input.length_squared() > 0.05 and not _peek_saved and is_on_floor():
			_peek_saved = true
			_peek_origin = global_position
		if _peek_retreating and _peek_saved:
			var to_home := Vector3(_peek_origin.x - global_position.x, 0.0, _peek_origin.z - global_position.z)
			if to_home.length() < 0.35:
				_peek_retreating = false
				wish_dir = Vector3.ZERO
			else:
				wish_dir = to_home.normalized()

	# Fast Stop when no movement keys pressed
	if CheatConfig.fast_stop and input_active and move_input.length_squared() < 0.01 and not _peek_retreating and is_on_floor():
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		if horiz.length() * CSGOMovement.HU_PER_METER > 28.0:
			wish_dir = -horiz.normalized()

	# Auto-Strafe in air
	if input_active and not is_on_floor() and CheatConfig.auto_strafe:
		wish_dir = Ragebot.compute_autostrafe_wish_dir(Vector3(velocity.x, 0.0, velocity.z), _yaw, move_input, _mouse_dx_frame)
	_mouse_dx_frame = 0.0

	# Auto-Scope & Auto-Stop when Ragebot finds target
	if input_active and bool(_rage_scan.get("found", false)) and not _is_reloading and _deploy_timer <= 0.0:
		if CheatConfig.auto_scope and bool(w.get("is_sniper", false)) and _zoom_level == 0 and not _waiting_rescope and _fire_cooldown <= 0.0:
			_zoom_level = 1
			_sfx.play("scope", -6.0)

		if CheatConfig.auto_stop and is_on_floor() and not bool(w.get("is_melee", false)) and not bool(w.get("has_cock_fire", false)) and _fire_cooldown <= 0.14:
			var horiz := Vector3(velocity.x, 0.0, velocity.z)
			var horiz_spd_hu := horiz.length() * CSGOMovement.HU_PER_METER
			var ref_max: float = float(w["scoped_speed_hu"]) if _zoom_level > 0 else float(w["max_speed_hu"])
			var accurate_limit := ref_max * Ballistics.ACCURATE_SPEED_THRESHOLD_RATIO
			if horiz_spd_hu > accurate_limit * 0.85:
				wish_dir = -horiz.normalized()
				is_walking = true
			elif horiz_spd_hu > 10.0:
				wish_dir = Vector3.ZERO

	var weapon_speed_hu: float = float(w["scoped_speed_hu"]) if _zoom_level > 0 else float(w["max_speed_hu"])
	var max_speed_hu := CSGOMovement.get_effective_max_speed_hu(weapon_speed_hu, is_walking, _is_crouching)
	if is_walking and CheatConfig.slow_walk_enabled:
		max_speed_hu = minf(max_speed_hu, clampf(CheatConfig.slow_walk_speed, 45.0, 140.0))

	var was_on_floor_prev := _was_on_floor
	var vel_hu := CSGOMovement.vec_meters_to_hu(velocity)
	var jump_pressed := false
	if input_active:
		jump_pressed = Input.is_action_pressed("jump") if CheatConfig.bhop_enabled else Input.is_action_just_pressed("jump")
		if CheatConfig.edge_jump and _was_on_floor and not is_on_floor() and velocity.y <= 0.0:
			jump_pressed = true
	_was_on_floor = is_on_floor()

	var prev_vel_y := velocity.y
	vel_hu = CSGOMovement.step_velocity_hu(vel_hu, wish_dir, max_speed_hu, is_on_floor(), jump_pressed, delta)
	velocity = CSGOMovement.vec_hu_to_meters(vel_hu)
	move_and_slide()

	# Authentic CS:GO landing inaccuracy spike + real land.wav / land3-4.wav impact audio
	if not was_on_floor_prev and is_on_floor():
		_land_inaccuracy = minf(_land_inaccuracy + float(w.get("inaccuracy_land", 0.025)), 0.14)
		if _sfx and not is_dead:
			if prev_vel_y < -5.2:
				_sfx.play("land_heavy", -5.5, 0.05)
			else:
				_sfx.play("land_light", -8.0, 0.07)
	_land_inaccuracy = maxf(_land_inaccuracy - delta * 0.16, 0.0)

	if is_on_floor() and not is_dead and not is_walking and not _is_crouching:
		var spd_m := Vector2(velocity.x, velocity.z).length()
		if spd_m > 3.2:
			_footstep_dist += spd_m * delta
			if _footstep_dist >= 2.05:
				_footstep_dist = 0.0
				if _sfx:
					_sfx.play("step_sand", -13.0, 0.10)
	else:
		_footstep_dist = 0.0


func _step_camera_and_recoil(delta: float) -> void:
	# Authentic CS:GO spring-damped aim_punch decay
	var punch_res := Ballistics.step_aim_punch(_aim_punch, _aim_punch_vel, delta)
	_aim_punch = punch_res[0]
	_aim_punch_vel = punch_res[1]
	_tp_recoil_kick = maxf(_tp_recoil_kick - delta * 6.0, 0.0)

	if _spray_reset_timer > 0.0:
		_spray_reset_timer -= delta
		if _spray_reset_timer <= 0.0:
			_shots_fired = 0

	rotation.y = _yaw
	_head.position.y = _current_eye_y
	# CS:GO camera visual punch is ~0.45x of aim_punch (bullet recoil is 2.0x aim_punch!)
	var vis_punch_p := 0.0 if CheatConfig.remove_visual_recoil else (_aim_punch.x * 0.45)
	var vis_punch_y := 0.0 if CheatConfig.remove_visual_recoil else (_aim_punch.y * 0.45)
	_head.rotation.x = clampf(_pitch + deg_to_rad(vis_punch_p), deg_to_rad(-89.0), deg_to_rad(89.0))
	_head.rotation.y = deg_to_rad(vis_punch_y)

	var w := WeaponData.get_weapon(_current_weapon_id)
	var target_fov := CheatConfig.viewmodel_fov
	if _zoom_level > 0 and w.get("is_sniper", false):
		var fovs: Array = w["zoom_fovs"]
		var idx := clampi(_zoom_level - 1, 0, fovs.size() - 1)
		target_fov = float(fovs[idx])
	_camera.fov = lerpf(_camera.fov, target_fov, minf(delta * 22.0, 1.0))
	_tp_camera.fov = CheatConfig.viewmodel_fov

	var tp_active := is_third_person_active()
	_tp_rig.visible = tp_active
	if tp_active:
		if not _tp_camera.current:
			_tp_camera.current = true
			_camera.current = false
		_update_third_person_camera()
	else:
		if not _camera.current:
			_camera.current = true
			_tp_camera.current = false

	_step_third_person_antiaim(delta)


func _step_weapon(delta: float) -> void:
	var w := WeaponData.get_weapon(_current_weapon_id)
	_fire_inaccuracy = Ballistics.decay_fire_inaccuracy(_fire_inaccuracy, w, _is_crouching, delta)

	if _deploy_timer > 0.0:
		_deploy_timer = maxf(_deploy_timer - delta, 0.0)
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
		if _waiting_rescope and _fire_cooldown <= 0.05:
			_zoom_level = _re_scope_after_bolt
			_waiting_rescope = false
			if _zoom_level > 0:
				_sfx.play("scope", -8.0)

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	var input_active := _mouse_captured and not CheatConfig.menu_open and not _input_locked and not is_dead and freeze_timer <= 0.0
	if input_active and _deploy_timer <= 0.0 and not _is_reloading:
		if w.get("is_sniper", false) and Input.is_action_just_pressed("fire_secondary"):
			var fovs: Array = w["zoom_fovs"]
			_zoom_level = (_zoom_level + 1) % (fovs.size() + 1)
			_waiting_rescope = false
			_sfx.play("scope", -6.0)

		var rage_fired := false
		if CheatConfig.aimbot_enabled and bool(_rage_scan.get("found", false)) and not bool(w.get("is_melee", false)):
			var vel_hu := CSGOMovement.vec_meters_to_hu(velocity)
			var cur_horiz_hu := Vector2(vel_hu.x, vel_hu.z).length()
			var total_inacc := Ballistics.compute_inaccuracy(
				w, cur_horiz_hu, vel_hu.y, is_on_floor(), _is_crouching, _zoom_level > 0, _fire_inaccuracy, false, _land_inaccuracy
			)
			var hc := Ragebot.compute_hitchance(total_inacc, float(_rage_scan["distance_m"]), String(_rage_scan["zone"]))
			_last_hitchance = hc
			var t_node: Node = _rage_scan["target"]
			var t_name := String(t_node.get("dummy_label")) if is_instance_valid(t_node) else "Target"
			var wb_txt := " WB" if bool(_rage_scan["wallbanged"]) else ""
			var res_txt := " RES" if bool(_rage_scan.get("resolved", false)) else ""
			_rage_status = "LOCK: %s [%s] HC:%d%% DMG:%d%s%s" % [
				t_name,
				String(_rage_scan["zone"]).to_upper(),
				int(round(hc)),
				int(_rage_scan["damage"]),
				wb_txt,
				res_txt,
			]

			var st_clip := int(_ammo_state[_current_weapon_id]["clip"])
			if bool(w.get("has_cock_fire", false)):
				if CheatConfig.auto_fire and _fire_cooldown <= 0.0 and st_clip > 0 and not Input.is_action_just_pressed("fire_secondary"):
					if not _r8_cocking:
						_r8_cocking = true
						_r8_cock_timer = 0.0
						_r8_cock_sound_played = false
					if not _r8_cock_sound_played:
						_sfx.play("r8_cock", -6.0, 0.02)
						_r8_cock_sound_played = true
					_r8_cock_timer += delta
					if _r8_cock_timer >= float(w["cock_time"]):
						_r8_cocking = false
						_r8_cock_timer = 0.0
						_r8_cock_sound_played = false
						_fire_rage_shot(w, _rage_scan["aim_point"])
					rage_fired = true
			elif CheatConfig.auto_fire and _fire_cooldown <= 0.0 and st_clip > 0 and hc >= CheatConfig.hitchance:
				_fire_rage_shot(w, _rage_scan["aim_point"])
				rage_fired = true
			elif Input.is_action_just_pressed("fire_primary") and _fire_cooldown <= 0.0:
				_fire_rage_shot(w, _rage_scan["aim_point"])
				rage_fired = true

		if not rage_fired:
			if w.get("has_cock_fire", false):
				_handle_r8_fire(w, delta)
			elif w.get("is_melee", false):
				if Input.is_action_just_pressed("fire_primary") and _fire_cooldown <= 0.0:
					_fire_knife(false)
				elif Input.is_action_just_pressed("fire_secondary") and _fire_cooldown <= 0.0:
					_fire_knife(true)
			elif bool(w.get("is_auto", false)):
				if Input.is_action_pressed("fire_primary") and _fire_cooldown <= 0.0:
					_fire_bullet_weapon(w, false)
			else:
				if Input.is_action_just_pressed("fire_primary") and _fire_cooldown <= 0.0:
					_fire_bullet_weapon(w, false)

	var horiz_speed_hu := Vector2(velocity.x, velocity.z).length() * CSGOMovement.HU_PER_METER
	var cock_ratio := (_r8_cock_timer / float(w["cock_time"])) if (_r8_cocking and float(w["cock_time"]) > 0.0) else 0.0
	_viewmodel.set_cock_ratio(cock_ratio)
	_viewmodel.update_rig(delta, horiz_speed_hu, is_on_floor(), _zoom_level > 0, _is_reloading)


func _fire_rage_shot(w: Dictionary, aim_point: Vector3) -> void:
	var aim_dir := (aim_point - _camera.global_position).normalized()
	if not CheatConfig.silent_aim:
		_yaw = atan2(-aim_dir.x, -aim_dir.z)
		_pitch = clampf(asin(clampf(aim_dir.y, -0.999, 0.999)), deg_to_rad(-89.0), deg_to_rad(89.0))
		rotation.y = _yaw
		_head.rotation.x = _pitch
	_fire_bullet_weapon(w, false, aim_dir)


func _handle_r8_fire(w: Dictionary, delta: float) -> void:
	var clip: int = _ammo_state[_current_weapon_id]["clip"]
	if Input.is_action_just_pressed("fire_secondary") and _fire_cooldown <= 0.0:
		_r8_cocking = false
		_r8_cock_timer = 0.0
		_r8_cock_sound_played = false
		_fire_bullet_weapon(w, true)
		return

	if Input.is_action_pressed("fire_primary") and _fire_cooldown <= 0.0:
		if clip <= 0:
			if Input.is_action_just_pressed("fire_primary"):
				_sfx.play("empty", -6.0)
				_try_start_reload()
			return
		if not _r8_cocking:
			_r8_cocking = true
			_r8_cock_timer = 0.0
			_r8_cock_sound_played = false
		if not _r8_cock_sound_played:
			_sfx.play("r8_cock", -6.0, 0.02)
			_r8_cock_sound_played = true
		_r8_cock_timer += delta
		if _r8_cock_timer >= float(w["cock_time"]):
			_r8_cocking = false
			_r8_cock_timer = 0.0
			_r8_cock_sound_played = false
			if CheatConfig.aimbot_enabled and bool(_rage_scan.get("found", false)):
				_fire_rage_shot(w, _rage_scan["aim_point"])
			else:
				_fire_bullet_weapon(w, false)
	else:
		_r8_cocking = false
		_r8_cock_timer = 0.0
		_r8_cock_sound_played = false


func _try_start_reload() -> void:
	if _is_reloading:
		return
	var w := WeaponData.get_weapon(_current_weapon_id)
	if w.get("is_melee", false):
		return
	var st: Dictionary = _ammo_state[_current_weapon_id]
	if st["clip"] >= int(w["clip_size"]) or st["reserve"] <= 0:
		return
	_is_reloading = true
	_reload_timer = float(w["reload_time"])
	_zoom_level = 0
	_waiting_rescope = false
	_r8_cocking = false
	_r8_cock_timer = 0.0
	_dt_burst_pending = false
	_viewmodel.trigger_reload(float(w["reload_time"]))
	if is_instance_valid(_tp_rig):
		_tp_rig.trigger_reload_anim()
	_sfx.play_reload_start(_current_weapon_id)


func _finish_reload() -> void:
	_is_reloading = false
	var w := WeaponData.get_weapon(_current_weapon_id)
	var st: Dictionary = _ammo_state[_current_weapon_id]
	var needed := int(w["clip_size"]) - int(st["clip"])
	var take := mini(needed, int(st["reserve"]))
	st["clip"] = int(st["clip"]) + take
	st["reserve"] = int(st["reserve"]) - take
	if _sfx:
		_sfx.play_reload_finish(_current_weapon_id)


func _fire_knife(is_heavy: bool) -> void:
	_fire_cooldown = 0.65 if is_heavy else 0.40
	last_shot_was_inair = not is_on_floor()
	last_shot_was_noscope = false
	_viewmodel.trigger_fire_kick(0.7 if is_heavy else 0.45, is_heavy)
	_tp_recoil_kick = 0.8
	if is_instance_valid(_tp_rig):
		_tp_rig.trigger_fire_anim()
	_sfx.play("knife_stab" if is_heavy else "knife", -4.5)
	var space := get_world_3d().direct_space_state
	var origin := _camera.global_position
	var forward := -_camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + forward * 1.9, 1 | 4)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col is Area3D and col.has_meta("dummy"):
			var dummy: Node = col.get_meta("dummy")
			if dummy == self:
				return
			var dmg := 65 if is_heavy else 40
			var zone := String(col.get_meta("hitbox_zone", "chest"))
			dummy.call("apply_hit", zone, dmg, false, "knife")
			_sfx.play("knife_hit", -3.0, 0.03)
			_sfx.play_hitsound(false)
			shot_hit.emit(zone, dmg, bool(dummy.get("is_dead")), false, String(dummy.get("dummy_label")), "knife")


func _fire_bullet_weapon(w: Dictionary, is_secondary_fan: bool, override_dir: Vector3 = Vector3.ZERO, is_dt_second: bool = false) -> void:
	var st: Dictionary = _ammo_state[_current_weapon_id]
	if int(st["clip"]) <= 0:
		_sfx.play("empty", -6.0)
		_fire_cooldown = 0.25
		_try_start_reload()
		return

	st["clip"] = int(st["clip"]) - 1
	_fire_cooldown = float(w["fan_interval"]) if is_secondary_fan else float(w["fire_interval"])

	var vel_hu := CSGOMovement.vec_meters_to_hu(velocity)
	var horiz_speed_hu := Vector2(vel_hu.x, vel_hu.z).length()
	var total_inacc := Ballistics.compute_inaccuracy(
		w, horiz_speed_hu, vel_hu.y, is_on_floor(), _is_crouching, _zoom_level > 0, _fire_inaccuracy, is_secondary_fan, _land_inaccuracy
	)
	var base_spread := float(w.get("base_spread", 0.0012))

	var cam_basis := _camera.global_transform.basis
	var forward := -cam_basis.z
	var right := cam_basis.x
	var up := cam_basis.y
	var is_rage_shot := override_dir.length_squared() > 0.5
	if is_rage_shot:
		forward = override_dir.normalized()
		right = forward.cross(Vector3.UP)
		if right.length_squared() < 0.001:
			right = cam_basis.x
		else:
			right = right.normalized()
		up = right.cross(forward).normalized()

	# Authentic CS:GO dual-polar spread + deterministic 2D spray pattern via aim_punch * 2.0
	var rcs_ratio := 1.0 if is_rage_shot else (clampf(CheatConfig.rcs_strength / 100.0, 0.0, 1.0) if CheatConfig.rcs_enabled else 0.0)
	var shot_dir := Ballistics.apply_csgo_spread_and_recoil(
		forward, right, up, base_spread, total_inacc, _aim_punch, rcs_ratio, _rng
	)

	var kick := Ballistics.get_recoil_kick(w, _shots_fired, _is_crouching, is_secondary_fan, _rng)
	_aim_punch += kick * 0.45
	_aim_punch_vel += kick * 5.8
	_shots_fired += 1
	_spray_reset_timer = maxf(float(w["fire_interval"]) * 2.6, 0.36)
	_fire_inaccuracy += float(w["inaccuracy_fire"]) * (1.35 if is_secondary_fan else 1.0)
	_tp_recoil_kick = 1.0
	last_shot_was_inair = not is_on_floor()
	last_shot_was_noscope = bool(w.get("is_sniper", false)) and _zoom_level == 0
	if is_instance_valid(_tp_rig):
		_tp_rig.trigger_fire_anim()

	if w.get("is_sniper", false) and _zoom_level > 0:
		_re_scope_after_bolt = _zoom_level
		_zoom_level = 0
		_waiting_rescope = true

	_viewmodel.trigger_fire_kick(1.4 if w.get("is_sniper", false) else 1.0, false, is_secondary_fan)
	_sfx.play(_current_weapon_id, -2.5)
	if _world_effects_root and not is_third_person_active() and _zoom_level == 0 and _current_weapon_id != "r8":
		var eject_pos := _viewmodel.get_shell_eject_world_position() if _viewmodel.is_using_animated_viewmodel(_current_weapon_id) else (_viewmodel.get_muzzle_world_position() - forward * 0.22 + right * 0.04)
		BulletTracer.spawn_shell_casing(_world_effects_root, eject_pos, right, up)
	shot_fired.emit(global_position)

	# Double Tap burst trigger on primary shot if charged
	if not is_dt_second and not is_secondary_fan and CheatConfig.dt_enabled and _dt_charge >= 1.0 and int(st["clip"]) > 0 and _current_weapon_id != "awp":
		_dt_charge = 0.0
		_dt_burst_pending = true
		_dt_burst_timer = 0.055
		_dt_burst_aim_dir = forward
		_dt_burst_weapon_id = _current_weapon_id

	if CheatConfig.quick_peek_enabled and _peek_saved and not is_dt_second:
		_peek_retreating = true

	_perform_wallbang_raycast(w, _camera.global_position, shot_dir)

	if int(st["clip"]) == 0 and int(st["reserve"]) > 0:
		_try_start_reload()


func _perform_wallbang_raycast(w: Dictionary, ray_origin: Vector3, ray_dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var max_dist_m := CSGOMovement.hu_to_meters(Ballistics.MAX_RANGE_HU)
	var current_origin := ray_origin
	var remaining_dist_m := max_dist_m
	var remaining_pen: float = float(w["penetration"])
	var dmg_mult: float = 1.0
	var wallbanged: bool = false
	var pen_count: int = 0
	var exclude_rids: Array[RID] = []
	var hit_dummies: Array[Node] = []
	var tracer_start := _viewmodel.get_muzzle_world_position() if (_zoom_level == 0 and not is_third_person_active()) else (ray_origin + Vector3(0.0, -0.10, 0.0))
	var final_end := ray_origin + ray_dir * 60.0

	for _step in range(3):
		var query := PhysicsRayQueryParameters3D.create(current_origin, current_origin + ray_dir * remaining_dist_m, 1 | 4)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = exclude_rids
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break

		var hit_pos: Vector3 = hit["position"]
		var hit_normal: Vector3 = hit["normal"]
		var col: Object = hit["collider"]
		final_end = hit_pos

		if col is Area3D and col.has_meta("dummy"):
			var dummy: Node = col.get_meta("dummy")
			var d_team: Variant = dummy.get("team")
			var is_ally := (d_team != null and team != "FFA" and String(d_team) != "FFA" and String(d_team) == team)
			if dummy == self or dummy in hit_dummies or is_ally:
				exclude_rids.append(hit["rid"])
				current_origin = hit_pos + ray_dir * 0.02
				continue
			hit_dummies.append(dummy)
			var zone := String(col.get_meta("hitbox_zone", "chest"))
			var total_dist_hu := ray_origin.distance_to(hit_pos) * CSGOMovement.HU_PER_METER
			var dmg := Ballistics.compute_hitbox_damage(w, zone, total_dist_hu, bool(dummy.get("has_kevlar")), bool(dummy.get("has_helmet")), dmg_mult)
			dummy.call("apply_hit", zone, dmg, wallbanged, _current_weapon_id)
			var killed_now := bool(dummy.get("is_dead"))
			_sfx.play_hitsound(zone == "head")
			if _world_effects_root:
				BulletTracer.spawn_impact(_world_effects_root, hit_pos, hit_normal, true, false, zone == "head")
				if CheatConfig.esp_bullet_impacts:
					BulletTracer.spawn_impact_box(_world_effects_root, hit_pos, Color(1.0, 0.25, 0.35, 0.78))
				if CheatConfig.esp_hit_matrix and dummy is Node3D:
					BulletTracer.spawn_hit_matrix(_world_effects_root, (dummy as Node3D).global_position, Color(0.24, 0.88, 1.0))
				if CheatConfig.damage_indicators:
					BulletTracer.spawn_damage_popup(_world_effects_root, hit_pos, dmg, zone == "head", wallbanged)
				if killed_now and CheatConfig.kill_effect and dummy is Node3D:
					BulletTracer.spawn_kill_lightning(_world_effects_root, (dummy as Node3D).global_position)
			shot_hit.emit(zone, dmg, killed_now, wallbanged, String(dummy.get("dummy_label")), _current_weapon_id)
			break

		if _world_effects_root:
			BulletTracer.spawn_impact(_world_effects_root, hit_pos, hit_normal, false, false)
			if CheatConfig.esp_bullet_impacts:
				BulletTracer.spawn_impact_box(_world_effects_root, hit_pos, Color(0.22, 0.65, 1.0, 0.72))

		if pen_count >= 2:
			break
		var pen_mod := float(col.get_meta("penetration_modifier", 0.0)) if col is Node else 0.0
		var dmg_loss_hu := float(col.get_meta("damage_reduction_per_hu", 0.022)) if col is Node else 0.022
		if pen_mod <= 0.0 or remaining_pen <= 0.05:
			break

		var exit_info := Ragebot.probe_wall_exit(space, hit_pos, ray_dir, col, remaining_pen, pen_mod, remaining_dist_m)
		if not bool(exit_info.get("ok", false)):
			break

		var exit_pos: Vector3 = exit_info["exit_pos"]
		var exit_normal: Vector3 = exit_info["exit_normal"]
		var thickness_hu: float = float(exit_info["thickness_hu"])

		var pen_res := Ballistics.compute_wallbang_attenuation(remaining_pen, thickness_hu, pen_mod, dmg_loss_hu)
		if not pen_res["penetrated"]:
			break

		wallbanged = true
		pen_count += 1
		dmg_mult *= float(pen_res["damage_mult"])
		remaining_pen = float(pen_res["remaining_pen"])
		if _world_effects_root:
			BulletTracer.spawn_impact(_world_effects_root, exit_pos, exit_normal, false, true)

		var traveled := current_origin.distance_to(exit_pos) + 0.04
		remaining_dist_m = maxf(remaining_dist_m - traveled, 0.1)
		current_origin = exit_pos + ray_dir * 0.04

	if _world_effects_root and CheatConfig.bullet_tracers:
		BulletTracer.spawn_tracer(_world_effects_root, tracer_start, final_end, CheatConfig.tracer_color)


func _emit_hud_state() -> void:
	var w := WeaponData.get_weapon(_current_weapon_id)
	var st: Dictionary = _ammo_state[_current_weapon_id]
	var vel_hu := CSGOMovement.vec_meters_to_hu(velocity)
	var horiz_speed_hu := Vector2(vel_hu.x, vel_hu.z).length()
	var total_inacc := Ballistics.compute_inaccuracy(
		w, horiz_speed_hu, vel_hu.y, is_on_floor(), _is_crouching, _zoom_level > 0, _fire_inaccuracy, false, _land_inaccuracy
	)
	var ref_max: float = float(w["scoped_speed_hu"]) if _zoom_level > 0 else float(w["max_speed_hu"])
	var is_accurate: bool = is_on_floor() and horiz_speed_hu <= ref_max * Ballistics.ACCURATE_SPEED_THRESHOLD_RATIO

	var cock_ratio := 0.0
	if _r8_cocking and float(w["cock_time"]) > 0.0:
		cock_ratio = clampf(_r8_cock_timer / float(w["cock_time"]), 0.0, 1.0)

	state_updated.emit({
		"weapon_id": _current_weapon_id,
		"weapon_name": String(w["name"]),
		"clip": int(st["clip"]),
		"reserve": int(st["reserve"]),
		"is_reloading": _is_reloading,
		"is_scoped": _zoom_level > 0,
		"zoom_level": _zoom_level,
		"speed_hu": horiz_speed_hu,
		"is_accurate": is_accurate,
		"inaccuracy": total_inacc,
		"cock_ratio": cock_ratio,
		"on_ground": is_on_floor(),
		"is_crouching": _is_crouching,
		"mouse_captured": _mouse_captured,
		"menu_open": CheatConfig.menu_open,
		"rage_status": _rage_status,
		"anti_aim": CheatConfig.anti_aim_enabled,
		"third_person": is_third_person_active(),
		"aa_info": "%s / %s" % [CheatConfig.aa_yaw.to_upper(), CheatConfig.aa_pitch.to_upper()],
		"dt_charge": _dt_charge,
		"dt_enabled": CheatConfig.dt_enabled,
		"fakelag_choke": _fakelag_counter,
		"fakelag_limit": CheatConfig.fakelag_limit,
		"fakelag_enabled": CheatConfig.fakelag_enabled,
		"quick_peek": CheatConfig.quick_peek_enabled,
		"hide_shots": CheatConfig.hide_shots,
		"fake_duck": CheatConfig.fake_duck,
		"min_dmg_override": CheatConfig.min_dmg_override_active,
		"yaw_rad": _yaw,
		"aim_punch_pitch": _aim_punch.x,
		"aim_punch_yaw": _aim_punch.y,
		"shots_fired": _shots_fired,
		"money": money,
		"armor": armor,
		"has_kevlar": has_kevlar,
		"has_helmet": has_helmet,
		"owned_weapons": owned_weapons.keys(),
	})


func _build_third_person_character() -> void:
	_tp_rig = CharacterRig.new()
	_tp_rig.name = "ThirdPersonBody"
	_tp_rig.build(team, false)
	_tp_rig.visible = false
	add_child(_tp_rig)

	_tp_desync_rig = CharacterRig.new()
	_tp_desync_rig.name = "DesyncGhost"
	_tp_desync_rig.build(team, true, Color(0.20, 0.82, 1.0, 0.28))
	_tp_desync_rig.visible = false
	add_child(_tp_desync_rig)

	_tp_fakelag_rig = CharacterRig.new()
	_tp_fakelag_rig.name = "FakeLagGhost"
	_tp_fakelag_rig.build(team, true, Color(0.96, 0.38, 0.76, 0.24))
	_tp_fakelag_rig.visible = false
	_tp_fakelag_rig.top_level = true
	add_child(_tp_fakelag_rig)


func _update_third_person_camera() -> void:
	var origin := _head.global_position
	var cam_basis := _head.global_transform.basis
	var back_dir := cam_basis.z.normalized()
	var right_dir := cam_basis.x.normalized()
	var desired_offset := back_dir * CheatConfig.third_person_dist + right_dir * 0.34 + Vector3(0.0, 0.22, 0.0)
	var desired_pos := origin + desired_offset

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, desired_pos, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hit_p: Vector3 = hit["position"]
		var hit_dir := (hit_p - origin).normalized()
		desired_pos = hit_p - hit_dir * 0.24

	_tp_camera.global_position = desired_pos
	var look_target := origin - cam_basis.z * 8.0
	var look_dir := (look_target - desired_pos).normalized()
	var up_vec := Vector3.UP if absf(look_dir.dot(Vector3.UP)) < 0.985 else cam_basis.y
	if desired_pos.distance_squared_to(look_target) > 0.01:
		_tp_camera.look_at(look_target, up_vec)


func _step_third_person_antiaim(delta: float) -> void:
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	if not CheatConfig.anti_aim_enabled:
		_aa_real_yaw_rel = 0.0
		_aa_pitch_deg = rad_to_deg(_pitch)
		_tp_rig.rotation.y = 0.0
		_tp_rig.update_pose(delta, horiz_spd, is_on_floor(), _is_crouching, _pitch, _tp_recoil_kick, 0.0, is_dead, velocity, _yaw, true)
		_tp_desync_rig.visible = false
		return

	_aa_spin_phase = wrapf(_aa_spin_phase + CheatConfig.aa_spin_speed * delta, -PI, PI)
	if (Engine.get_physics_frames() % 4) == 0:
		_aa_random_pitch = _rng.randf_range(-89.0, 89.0)

	if CheatConfig.hide_shots and _tp_recoil_kick > 0.5:
		_aa_pitch_deg = -89.0
	else:
		match CheatConfig.aa_pitch:
			"down":
				_aa_pitch_deg = -89.0
			"up":
				_aa_pitch_deg = 89.0
			"zero":
				_aa_pitch_deg = 0.0
			"random":
				_aa_pitch_deg = _aa_random_pitch
			_:
				_aa_pitch_deg = rad_to_deg(_pitch)

	var base_rel := PI
	if not is_nan(_manual_aa_override):
		base_rel = _manual_aa_override
	else:
		if CheatConfig.aa_at_targets and not _targets.is_empty():
			var nearest_pos := Vector3.ZERO
			var best_d2 := INF
			for t in _targets:
				if is_instance_valid(t) and t.get("is_dead") != true and t is Node3D:
					var d2 := global_position.distance_squared_to((t as Node3D).global_position)
					if d2 < best_d2:
						best_d2 = d2
						nearest_pos = (t as Node3D).global_position
			if best_d2 < INF:
				var to_t := nearest_pos - global_position
				var target_world_yaw := atan2(-to_t.x, -to_t.z)
				base_rel = wrapf((target_world_yaw - _yaw) + PI, -PI, PI)

		if CheatConfig.aa_freestanding:
			var fs := Ragebot.compute_freestanding_yaw_rel(get_world_3d().direct_space_state, _head.global_position, _yaw)
			if bool(fs["found"]):
				base_rel = float(fs["yaw_rel"])

		var jitter_sign := 1.0 if ((Engine.get_physics_frames() / 2) % 2) == 0 else -1.0
		var j_rad := deg_to_rad(CheatConfig.aa_jitter_range)
		match CheatConfig.aa_yaw:
			"jitter":
				match CheatConfig.aa_jitter_type:
					"offset":
						_aa_real_yaw_rel = base_rel + (j_rad if jitter_sign > 0.0 else 0.0)
					"random":
						_aa_real_yaw_rel = base_rel + _rng.randf_range(-j_rad * 0.5, j_rad * 0.5)
					_:
						_aa_real_yaw_rel = base_rel + j_rad * 0.5 * jitter_sign
			"spin":
				_aa_real_yaw_rel = _aa_spin_phase
			"side_l":
				_aa_real_yaw_rel = PI * 0.5
			"side_r":
				_aa_real_yaw_rel = -PI * 0.5
			_:
				_aa_real_yaw_rel = base_rel

	_aa_real_yaw_rel = wrapf(_aa_real_yaw_rel + deg_to_rad(CheatConfig.aa_yaw_add), -PI, PI)
	_tp_rig.rotation.y = _aa_real_yaw_rel
	_tp_rig.update_pose(delta, horiz_spd, is_on_floor(), _is_crouching, deg_to_rad(_aa_pitch_deg), _tp_recoil_kick, 0.0, is_dead, velocity, _yaw + _aa_real_yaw_rel, true)

	var desync_vis := is_third_person_active() and CheatConfig.aa_desync and CheatConfig.aa_body_yaw != "off"
	_tp_desync_rig.visible = desync_vis
	if desync_vis:
		var side := -1.0 if CheatConfig.aa_desync_invert else 1.0
		if CheatConfig.aa_body_yaw == "jitter":
			side = 1.0 if ((Engine.get_physics_frames() / 3) % 2) == 0 else -1.0
		elif CheatConfig.aa_body_yaw == "opposite":
			side = -side
		var desync_yaw_rel := _aa_real_yaw_rel + deg_to_rad(CheatConfig.aa_desync_amount) * side
		_tp_desync_rig.rotation.y = desync_yaw_rel
		_tp_desync_rig.update_pose(delta, horiz_spd, is_on_floor(), _is_crouching, deg_to_rad(_aa_pitch_deg), 0.0, 0.0, is_dead, velocity, _yaw + desync_yaw_rel, true)


func play_damage_flinch_cue(is_head: bool = false) -> void:
	if _sfx:
		_sfx.play("damage_flinch", -4.5 if is_head else -6.5, 0.06)
	if is_instance_valid(_tp_rig):
		_tp_rig.trigger_flinch_anim(is_head)

class_name BotAgent
extends CharacterBody3D

## Ultra-Smart 64-tick CS:GO HvH Bot v11.0 (Stages 2/3/4):
## - Dedicated per-bot BotCheatEngine subclasses (GameSense, Neverlose, Fatality, Onetap,
##   Pandora, Aimware, Nixware, Legendware) with genuinely distinct resolvers, multipoint,
##   autostop precision, tickbase exploits, and Anti-Aim.
## - Full C++ Valve .NAV A* tactical routing, corner pre-aim, Auto-Peek retreat, Fake-Duck,
##   wallbang memory prefire, and zero spawn-stuck recovery.

signal dummy_hit(dummy_name: String, zone: String, damage: int, killed: bool, wallbanged: bool)
signal bot_fired(start_pos: Vector3, end_pos: Vector3, weapon_id: String)
signal bot_hit_player(damage: int, zone: String, weapon_id: String)
signal bot_hit_target(attacker: Node, victim: Node, damage: int, zone: String, weapon_id: String, wallbanged: bool, killed: bool)

enum Role { RUSHER, MID_DUELIST, FLANKER, SITE_ROAMER }

@export var dummy_label: String = "Bot"
@export var role: Role = Role.SITE_ROAMER

var team: String = "CT" # "CT", "T", or "FFA"
var hp: int = 100
var max_hp: int = 100
var has_kevlar: bool = true
var has_helmet: bool = true
var is_dead: bool = false
var is_crouching: bool = false
var weapon_id: String = "deagle"
var moving_enabled: bool = true
var auto_respawn: bool = true
var respawn_delay: float = 3.2
var aa_active: bool = false
var skill_level: float = 0.85
var round_urgent: bool = false

# Unique per-bot HvH Cheat Engine (Stage 3)
var profile_index: int = -1
var cheat_engine: BotCheatEngine = null
var hvh_profile: Dictionary = {}
var cheat_tag: String = "SKEET"
var clantag: String = "[gamesense]"
var tracer_color: Color = Color(0.584, 0.85, 0.08)
var bot_money: int = 4000
var last_shot_was_inair: bool = false
var last_shot_was_noscope: bool = false

# Scoreboard stats
var kills: int = 0
var deaths: int = 0
var assists: int = 0
var mvps: int = 0
var score: int = 0
var spawn_protect_timer: float = 0.0
var freeze_timer: float = 0.0

var _nav: TacticalNav = null
var _player_ref: Node3D = null
var _targets: Array = []
var _spawn_pos: Vector3 = Vector3.ZERO
var _rng := RandomNumberGenerator.new()

var _path: Array[Vector3] = []
var _path_idx: int = 0
var _hold_timer: float = 0.0
var _no_contact_timer: float = 0.0
var _hunt_repath_timer: float = 0.0
var _last_goal_id: String = ""
var _investigate_pos: Vector3 = Vector3.ZERO
var _has_investigate: bool = false

var _yaw: float = 0.0
var _aim_pitch_rad: float = 0.0
var _fire_cooldown: float = 0.0
var _reaction_timer: float = 0.0
var _burst_shots: int = 0
var _current_target: Node3D = null
var _can_see_target: bool = false
var _strafe_dir: float = 1.0
var _strafe_switch_timer: float = 0.0
var _flinch_timer: float = 0.0
var _respawn_timer: float = 0.0
var _flash_timer: float = 0.0
var _last_hit_text: String = ""
var _last_hit_timer: float = 0.0
var _hvh_autowall_point: Vector3 = Vector3.ZERO
var _hvh_autowall_zone: String = "chest"
var _hvh_has_autowall: bool = false
var _recoil_kick: float = 0.0
var _last_attacker: Node = null
var _clip_ammo: int = 30

# Per-bot DT burst + Jump-Scout + Auto-Peek + Fake-Duck + Prefire memory
var _dt_charge: float = 1.0
var _dt_pending: bool = false
var _dt_timer: float = 0.0
var _jump_scout_cd: float = 0.0
var _peek_anchor: Vector3 = Vector3.ZERO
var _has_peek_anchor: bool = false
var _peek_retreat_timer: float = 0.0
var _fakeduck_phase: float = 0.0
var _last_seen_enemy: Node3D = null
var _last_seen_pos: Vector3 = Vector3.ZERO
var _last_seen_timer: float = 0.0

var _collision: CollisionShape3D
var _capsule: CapsuleShape3D
var _visual_root: Node3D
var _rig: CharacterRig
var _status_label: Label3D
var _hitboxes: Array[Area3D] = []
var _bhop_cooldown: float = 0.0
var _avoid_dir: Vector3 = Vector3.ZERO
var _avoid_timer: float = 0.0
var _progress_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
var _stuck_count: int = 0


func setup(
	nav: TacticalNav,
	player_node: Node3D,
	spawn_position: Vector3,
	bot_name: String,
	assigned_role: Role,
	weap: String,
	p_team: String = "CT",
	p_profile_idx: int = -1
) -> void:
	_nav = nav
	_player_ref = player_node
	_spawn_pos = spawn_position
	dummy_label = bot_name
	role = assigned_role
	weapon_id = weap
	team = p_team
	position = spawn_position
	_last_progress_pos = spawn_position
	var w := WeaponData.get_weapon(weapon_id)
	_clip_ammo = int(w["clip_size"])
	if p_profile_idx >= 0:
		apply_hvh_profile(p_profile_idx)


func apply_hvh_profile(idx: int) -> void:
	profile_index = posmod(idx, BotCheatEngine.CHEAT_ORDER.size())
	cheat_engine = BotCheatEngine.create_for_index(profile_index)
	hvh_profile = cheat_engine.to_profile_dict()
	cheat_tag = cheat_engine.cheat_tag
	clantag = cheat_engine.clantag
	tracer_color = cheat_engine.tracer_color
	if _rig:
		_rig.set_weapon_skin(cheat_engine.skin_id, 0.04)
	_update_label()


func apply_cheat_by_id(cid: String) -> void:
	cheat_engine = BotCheatEngine.create_by_id(cid)
	var idx := BotCheatEngine.CHEAT_ORDER.find(cheat_engine.cheat_id)
	profile_index = idx if idx >= 0 else 0
	hvh_profile = cheat_engine.to_profile_dict()
	cheat_tag = cheat_engine.cheat_tag
	clantag = cheat_engine.clantag
	tracer_color = cheat_engine.tracer_color
	if _rig:
		_rig.set_weapon_skin(cheat_engine.skin_id, 0.04)
	_update_label()


func choose_round_weapon(round_num: int, money: int = -1) -> String:
	if money >= 0:
		bot_money = money
	var chosen := "ak47"
	if round_num <= 1 or bot_money < 1500:
		chosen = "r8" if (cheat_engine != null and cheat_engine.tier == "S" and _rng.randf() < 0.55) else "deagle"
	elif bot_money < 2700:
		chosen = "ssg08" if _rng.randf() < 0.65 else "deagle"
	elif cheat_engine != null:
		match cheat_engine.cheat_id:
			"fatality":
				chosen = "awp" if bot_money >= 4750 and _rng.randf() < 0.55 else "ssg08"
			"gamesense", "neverlose":
				chosen = "scar20" if bot_money >= 5000 and _rng.randf() < 0.60 else ("awp" if bot_money >= 4750 and _rng.randf() < 0.5 else "ssg08")
			"primordial", "onetap", "pandora":
				chosen = "scar20" if bot_money >= 5000 and _rng.randf() < 0.45 else ("ak47" if _rng.randf() < 0.55 else "ssg08")
			"aimware":
				chosen = "ak47" if _rng.randf() < 0.55 else "ssg08"
			_:
				chosen = "ak47" if _rng.randf() < 0.55 else "ssg08"
	weapon_id = chosen
	var w := WeaponData.get_weapon(weapon_id)
	_clip_ammo = int(w["clip_size"])
	if is_instance_valid(_rig):
		_rig.set_weapon(weapon_id)
	return chosen


func get_profile_flags() -> Array[String]:
	if cheat_engine == null:
		return []
	return cheat_engine.get_esp_flags(weapon_id, CheatConfig.bots_hvh_enabled)


func set_targets(actors: Array) -> void:
	_targets = actors


func set_spawn_pos(spawn_position: Vector3) -> void:
	_spawn_pos = spawn_position


func is_enemy_of(actor: Node) -> bool:
	if actor == null or not is_instance_valid(actor) or actor == self:
		return false
	if actor.get("is_dead") == true:
		return false
	var other_team := String(actor.get("team")) if actor.get("team") != null else "T"
	if team == "FFA" or other_team == "FFA":
		return true
	return other_team != team


func _ready() -> void:
	_rng.randomize()
	if cheat_engine == null:
		var auto_idx := posmod(abs(dummy_label.hash()) + get_instance_id(), BotCheatEngine.CHEAT_ORDER.size())
		apply_hvh_profile(auto_idx)

	collision_layer = 0
	collision_mask = 1
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.18

	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.34
	_capsule.height = CSGOMovement.STAND_HEIGHT_M
	_collision = CollisionShape3D.new()
	_collision.shape = _capsule
	_collision.position = Vector3(0.0, CSGOMovement.STAND_HEIGHT_M * 0.5, 0.0)
	add_child(_collision)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_rig = CharacterRig.new()
	_rig.name = "CharacterRig"
	var rig_team := "CT" if team == "CT" else "T"
	_rig.build(rig_team, false)
	_rig.set_weapon(weapon_id)
	_rig.set_weapon_skin(String(hvh_profile.get("skin", "default")), 0.04)
	_rig.set_armor(has_kevlar, has_helmet)
	_visual_root.add_child(_rig)

	_build_hitboxes()
	_update_visuals()
	_rig.sync_chams(true)
	_pick_next_objective()


func set_team(new_team: String) -> void:
	team = new_team
	if _rig:
		_rig.build("CT" if team == "CT" else "T", false)
		_rig.set_weapon(weapon_id)
		_rig.set_weapon_skin(String(hvh_profile.get("skin", "default")), 0.04)
		_rig.set_armor(has_kevlar, has_helmet)
		_rig.sync_chams(true)


func hear_gunshot(sound_pos: Vector3, shooter: Node = null) -> void:
	if is_dead or not moving_enabled:
		return
	if shooter != null and not is_enemy_of(shooter):
		return
	var dist := global_position.distance_to(sound_pos)
	var hear_range := 68.0 if float(hvh_profile.get("aggression", 0.8)) >= 0.8 else 56.0
	if dist <= hear_range and not _can_see_target:
		_investigate_pos = sound_pos
		_has_investigate = true
		_hold_timer = 0.0
		if _path.is_empty() or _rng.randf() < 0.80:
			_route_to_world_pos(sound_pos)


func set_armor(kevlar: bool, helmet: bool) -> void:
	has_kevlar = kevlar
	has_helmet = helmet
	_update_visuals()


func reset_round_state(spawn_pos: Vector3, look_yaw: float = 0.0, new_weapon: String = "") -> void:
	_spawn_pos = spawn_pos
	_yaw = look_yaw
	round_urgent = false
	if new_weapon != "" and WeaponData.WEAPONS.has(new_weapon):
		weapon_id = new_weapon
		if _rig:
			_rig.set_weapon(weapon_id)
	respawn()


func respawn() -> void:
	hp = max_hp
	is_dead = false
	is_crouching = false
	_last_hit_text = ""
	_last_attacker = null
	position = _spawn_pos
	_last_progress_pos = _spawn_pos
	velocity = Vector3.ZERO
	_has_investigate = false
	_current_target = null
	_can_see_target = false
	_hold_timer = 0.0
	_no_contact_timer = 0.0
	_hunt_repath_timer = 0.0
	_reaction_timer = 0.0
	_avoid_timer = 0.0
	_stuck_count = 0
	_progress_timer = 0.0
	_burst_shots = 0
	_dt_charge = 1.0
	_dt_pending = false
	_dt_timer = 0.0
	_jump_scout_cd = 0.0
	_has_peek_anchor = false
	_peek_retreat_timer = 0.0
	_last_seen_enemy = null
	_last_seen_timer = 0.0
	if cheat_engine != null:
		cheat_engine.reset_round()
	var w := WeaponData.get_weapon(weapon_id)
	_clip_ammo = int(w["clip_size"])
	_visual_root.visible = true
	_status_label.visible = true
	if _rig:
		_rig.reset_death()
		_rig.clear_flash()
	for hb in _hitboxes:
		hb.monitorable = true
		hb.monitoring = true
		for child in hb.get_children():
			if child is CollisionShape3D:
				child.disabled = false
	_pick_next_objective()
	_update_visuals()


func apply_hit(zone: String, damage: int, wallbanged: bool = false, _attacker_weapon: String = "", attacker: Node = null) -> void:
	if is_dead or spawn_protect_timer > 0.0:
		return
	if attacker != null and attacker != self:
		_last_attacker = attacker
	hp = maxi(hp - damage, 0)
	_flash_timer = 0.12
	if _rig:
		_rig.flash_hit(zone == "head")
		_rig.trigger_flinch_anim(zone == "head", 1.0 if _rng.randf() < 0.5 else -1.0)

	var wb_tag := " [WB]" if wallbanged else ""
	_last_hit_text = "-%d %s%s" % [damage, zone.to_upper(), wb_tag]
	_last_hit_timer = 1.6

	_flinch_timer = 0.45
	_strafe_dir = -_strafe_dir
	_hold_timer = 0.0
	if attacker is Node3D and not _can_see_target:
		_investigate_pos = (attacker as Node3D).global_position
		_has_investigate = true
		_last_seen_enemy = attacker as Node3D
		_last_seen_pos = _investigate_pos
		_last_seen_timer = 2.6
		var to_att := _investigate_pos - global_position
		_yaw = atan2(-to_att.x, -to_att.z)
		_route_to_world_pos(_investigate_pos)

	var killed := hp <= 0
	if killed:
		is_dead = true
		deaths += 1
		_dt_pending = false
		_respawn_timer = respawn_delay
		if _rig:
			_rig.trigger_death_side(1.0 if _rng.randf() < 0.5 else -1.0)
		for hb in _hitboxes:
			for child in hb.get_children():
				if child is CollisionShape3D:
					child.disabled = true
		_status_label.visible = false

	_update_label()
	dummy_hit.emit(dummy_label, zone, damage, killed, wallbanged)


func _physics_process(delta: float) -> void:
	aa_active = CheatConfig.bots_hvh_enabled
	if _rig:
		_rig.sync_chams()
		_rig.step_chams_pulse()

	if spawn_protect_timer > 0.0:
		spawn_protect_timer = maxf(spawn_protect_timer - delta, 0.0)
	if freeze_timer > 0.0:
		freeze_timer = maxf(freeze_timer - delta, 0.0)

	if is_dead:
		if _rig:
			_rig.update_pose(delta, 0.0, true, false, 0.0, 0.0, 0.0, true)
		if auto_respawn:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				respawn()
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _rig:
			_rig.clear_flash()

	if _last_hit_timer > 0.0:
		_last_hit_timer -= delta
		if _last_hit_timer <= 0.0:
			_last_hit_text = ""
			_update_label()

	_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
	_flinch_timer = maxf(_flinch_timer - delta, 0.0)
	_recoil_kick = maxf(_recoil_kick - delta * 6.5, 0.0)
	_jump_scout_cd = maxf(_jump_scout_cd - delta, 0.0)
	_peek_retreat_timer = maxf(_peek_retreat_timer - delta, 0.0)
	_last_seen_timer = maxf(_last_seen_timer - delta, 0.0)
	_fakeduck_phase += delta * 22.0

	# Recharge per-bot CheatEngine Double Tap exploit
	if _dt_pending:
		_dt_timer -= delta
		if _dt_timer <= 0.0:
			_dt_pending = false
			if _can_see_target and _current_target != null and is_instance_valid(_current_target) and _current_target.get("is_dead") != true:
				_bot_shoot_at_target(WeaponData.get_weapon(weapon_id), true)
	elif cheat_engine != null and cheat_engine.dt_enabled and _dt_charge < 1.0:
		_dt_charge = minf(_dt_charge + delta * cheat_engine.dt_recharge_rate, 1.0)

	_strafe_switch_timer -= delta
	if _strafe_switch_timer <= 0.0:
		_strafe_switch_timer = _rng.randf_range(0.32, 0.85)
		_strafe_dir = 1.0 if _rng.randf() < 0.5 else -1.0

	_check_target_los(delta)
	_step_ai_movement_and_combat(delta)


func _get_candidate_targets() -> Array:
	if not _targets.is_empty():
		return _targets
	if _player_ref != null:
		return [_player_ref]
	return []


func _find_nearest_living_enemy() -> Node3D:
	var best: Node3D = null
	var best_d2 := INF
	for t in _get_candidate_targets():
		if not (t is Node3D) or not is_enemy_of(t):
			continue
		var t3d := t as Node3D
		var d2 := global_position.distance_squared_to(t3d.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = t3d
	return best


func _check_target_los(delta: float) -> void:
	_can_see_target = false
	_hvh_has_autowall = false
	_current_target = null

	var candidates := _get_candidate_targets()
	if candidates.is_empty():
		_reaction_timer = maxf(_reaction_timer - delta * 2.0, 0.0)
		return

	var space := get_world_3d().direct_space_state
	var eye := global_position + Vector3(0.0, CSGOMovement.CROUCH_EYE_M if is_crouching else CSGOMovement.STAND_EYE_M, 0.0)
	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var w := WeaponData.get_weapon(weapon_id)
	var ce := cheat_engine
	var use_aw := CheatConfig.bots_hvh_enabled and (ce == null or ce.autowall)
	var pref_baim := (ce != null and ce.prefer_baim)
	var zone_order: Array[String] = ["head", "chest", "stomach"]
	if pref_baim:
		zone_order = ["stomach", "chest", "head"]

	var best_target: Node3D = null
	var best_score := -INF
	var best_aw := false
	var best_aw_pt := Vector3.ZERO
	var best_aw_zone := "chest"

	for t in candidates:
		if not (t is Node3D) or not is_enemy_of(t):
			continue
		if float(t.get("spawn_protect_timer") if t.get("spawn_protect_timer") != null else 0.0) > 0.0:
			continue
		var t3d := t as Node3D
		var target_eye := t3d.global_position + Vector3(0.0, 1.45, 0.0)
		var to_t := target_eye - eye
		var dist := to_t.length()
		if dist > 82.0 or dist < 0.25:
			continue

		var q := PhysicsRayQueryParameters3D.create(eye, target_eye, 1)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		var dir_xz := Vector3(to_t.x, 0.0, to_t.z).normalized()
		var in_fov := CheatConfig.bots_hvh_enabled or forward.dot(dir_xz) > 0.22 or dist < 18.0 or _flinch_timer > 0.0

		if hit.is_empty() and in_fov:
			var hp_bonus := clampf(100.0 - float(t3d.get("hp") if t3d.get("hp") != null else 100), 0.0, 100.0) * 0.35
			var sc := 130.0 - dist + hp_bonus + (35.0 if t3d == _last_attacker else 0.0)
			if sc > best_score:
				best_score = sc
				best_target = t3d
				best_aw = false
		elif use_aw and dist <= (54.0 if (t3d == _last_seen_enemy and _last_seen_timer > 0.0) else 46.0):
			# Per-cheat Multipoint + Valve surfaceprop AutoWall scan!
			var min_dmg := ce.get_effective_min_damage(t3d, w) if ce != null else 38
			var right_t := Vector3(-dir_xz.z, 0.0, dir_xz.x)
			var found_aw := false
			for z in zone_order:
				var y_off := 1.60 if z == "head" else (1.28 if z == "chest" else 0.96)
				var base_pt := t3d.global_position + Vector3(0.0, y_off, 0.0)
				var mp_offsets: Array[Vector3] = ce.get_multipoint_offsets(z) if ce != null else [Vector3.ZERO]
				for off in mp_offsets:
					var aim_pt := base_pt + right_t * off.x + Vector3(0.0, off.y, 0.0)
					var sim := Ragebot.simulate_shot_to_point(space, eye, aim_pt, w, t3d, z, true, true, true)
					if bool(sim.get("hit", false)) and int(sim.get("damage", 0)) >= min_dmg:
						var sc := 84.0 - dist + float(sim.get("damage", 0)) * 0.30
						if sc > best_score:
							best_score = sc
							best_target = t3d
							best_aw = true
							best_aw_pt = aim_pt
							best_aw_zone = z
						found_aw = true
						break
				if found_aw:
					break

	if best_target != null:
		if not _has_peek_anchor and not _can_see_target:
			# Save cover edge anchor for Auto-Peek retreat!
			_peek_anchor = global_position
			_has_peek_anchor = true
		_current_target = best_target
		_can_see_target = true
		_no_contact_timer = 0.0
		_hvh_has_autowall = best_aw
		_hvh_autowall_point = best_aw_pt
		_hvh_autowall_zone = best_aw_zone
		_last_seen_enemy = best_target
		_last_seen_pos = best_target.global_position
		_last_seen_timer = 2.6
		_investigate_pos = best_target.global_position
		_has_investigate = true
		_reaction_timer += delta
	else:
		_reaction_timer = maxf(_reaction_timer - delta * 2.0, 0.0)
		if _last_seen_timer <= 0.0:
			_has_peek_anchor = false


func _step_ai_movement_and_combat(delta: float) -> void:
	var w := WeaponData.get_weapon(weapon_id)
	var ce := cheat_engine
	var wish_dir := Vector3.ZERO
	var jump_pressed := false
	var target_yaw := _yaw
	is_crouching = false

	_bhop_cooldown = maxf(_bhop_cooldown - delta, 0.0)
	_avoid_timer = maxf(_avoid_timer - delta, 0.0)

	if freeze_timer > 0.0:
		velocity = Vector3.ZERO
		_rig.update_pose(delta, 0.0, is_on_floor(), false, 0.0, _recoil_kick, _flinch_timer, false, Vector3.ZERO, _yaw, true)
		return

	var aggression := ce.aggression if ce != null else 0.82
	var use_slow_walk := CheatConfig.bots_hvh_enabled and (ce != null and ce.slow_walk)

	if _can_see_target and _current_target != null:
		var to_p := _current_target.global_position - global_position
		target_yaw = atan2(-to_p.x, -to_p.z)
		_aim_pitch_rad = clampf(atan2(to_p.y, maxf(Vector2(to_p.x, to_p.z).length(), 0.5)), -1.2, 1.2)
		var horiz_speed_hu := Vector2(velocity.x, velocity.z).length() * CSGOMovement.HU_PER_METER
		var dist_m := to_p.length()

		var react_mult := ce.reaction_mult if ce != null else 1.0
		var react_base := (0.11 if CheatConfig.bots_hvh_enabled else lerpf(0.28, 0.14, skill_level)) * react_mult
		if _reaction_timer >= react_base:
			var right := Vector3(cos(target_yaw), 0.0, -sin(target_yaw))

			# Auto-Peek Retreat: after firing a shot, retreat back to cover anchor while cycling!
			if _peek_retreat_timer > 0.0 and _has_peek_anchor and (ce != null and ce.auto_peek) and not _dt_pending:
				var to_anchor := Vector3(_peek_anchor.x - global_position.x, 0.0, _peek_anchor.z - global_position.z)
				if to_anchor.length() > 0.45:
					wish_dir = to_anchor.normalized()
				else:
					_peek_retreat_timer = 0.0
			elif ce != null:
				wish_dir = ce.compute_autostop_wish(velocity, right, _strafe_dir, _fire_cooldown)
				if _fire_cooldown > 0.14 and dist_m > 16.0 and aggression > 0.82:
					var fwd_push := Vector3(to_p.x, 0.0, to_p.z).normalized()
					wish_dir = (wish_dir + fwd_push * 0.35).normalized()
			else:
				wish_dir = right * _strafe_dir

			# Authentic HvH Fake-Duck behind cover / mid-duel for S/A+/B+ cheats!
			if CheatConfig.bots_hvh_enabled and (ce != null and ce.fake_duck) and is_on_floor() and dist_m > 6.5:
				if sin(_fakeduck_phase) > 0.15:
					is_crouching = true
			elif bool(w.get("is_auto", false)) and _burst_shots > 1:
				is_crouching = true

			var can_fire_now := ce.should_fire_now(horiz_speed_hu, weapon_id, not is_on_floor(), false) if ce != null else (is_on_floor() and horiz_speed_hu <= 60.0)
			if _fire_cooldown <= 0.0 and can_fire_now:
				_bot_shoot_at_target(w, false)
	elif moving_enabled:
		_aim_pitch_rad = lerpf(_aim_pitch_rad, 0.0, minf(delta * 8.0, 1.0))
		_burst_shots = 0
		_no_contact_timer += delta
		_hunt_repath_timer = maxf(_hunt_repath_timer - delta, 0.0)

		# Active Hunt Timer — never sit camping at spawn or across the map!
		var hunt_threshold := lerpf(3.8, 1.8, clampf(aggression, 0.0, 1.0))
		if round_urgent:
			hunt_threshold = 0.6
		if _no_contact_timer >= hunt_threshold and _hunt_repath_timer <= 0.0:
			var enemy := _find_nearest_living_enemy()
			if enemy != null:
				_hold_timer = 0.0
				_has_investigate = true
				_investigate_pos = enemy.global_position
				_route_to_world_pos(enemy.global_position)
				_hunt_repath_timer = 2.2 if round_urgent else 3.4

		if _hold_timer > 0.0:
			_hold_timer -= delta
			# Angle-holding: watch last known enemy / nearest enemy direction instead of spinning randomly!
			var watch_enemy := _find_nearest_living_enemy()
			if watch_enemy != null:
				var to_e := watch_enemy.global_position - global_position
				target_yaw = atan2(-to_e.x, -to_e.z) + sin(Time.get_ticks_msec() * 0.002 + float(get_instance_id() % 7)) * 0.09
			if _hold_timer <= 0.0:
				_pick_next_objective()
		elif _path_idx < _path.size():
			var wp := _path[_path_idx]
			var to_wp := Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
			if to_wp.length() < 1.35:
				_path_idx += 1
				_stuck_count = 0
				_avoid_timer = 0.0
				if _path_idx >= _path.size():
					if round_urgent or _no_contact_timer >= hunt_threshold:
						_hold_timer = 0.0
						_has_investigate = false
						_pick_next_objective()
					else:
						var h_min := ce.hold_min if ce != null else 0.12
						var h_max := ce.hold_max if ce != null else 0.55
						_hold_timer = _rng.randf_range(h_min, h_max)
						_has_investigate = false
			else:
				var desired_dir := to_wp.normalized()
				wish_dir = desired_dir

				if _avoid_timer > 0.0:
					wish_dir = (desired_dir * 0.30 + _avoid_dir * 0.90).normalized()
				elif is_on_wall() or _is_chest_blocked(desired_dir, 1.05):
					# Check if it's just a low step/curb we can hop over vs a real wall to steer around
					if is_on_floor() and _is_knee_blocked(desired_dir, 0.95) and not _is_chest_blocked(desired_dir, 1.05):
						jump_pressed = true
					else:
						_avoid_dir = _pick_open_steer_dir(desired_dir)
						_avoid_timer = 0.42
						wish_dir = _avoid_dir

				# Pre-aim upcoming corner (next waypoint ahead) when swinging around corridors!
				var look_dir := wish_dir
				if _path_idx + 1 < _path.size():
					var next_wp := _path[_path_idx + 1]
					var to_next := Vector3(next_wp.x - global_position.x, 0.0, next_wp.z - global_position.z)
					if to_next.length() > 1.0:
						look_dir = to_next.normalized()
				target_yaw = atan2(-look_dir.x, -look_dir.z)

				_progress_timer += delta
				if _progress_timer >= 0.48:
					_progress_timer = 0.0
					var moved_xz := Vector2(global_position.x - _last_progress_pos.x, global_position.z - _last_progress_pos.z).length()
					_last_progress_pos = global_position
					if moved_xz < 0.38:
						_stuck_count += 1
						_avoid_dir = _pick_open_steer_dir(desired_dir)
						_avoid_timer = 0.50
						if _stuck_count == 1 and is_on_floor():
							jump_pressed = true
							if _path_idx + 1 < _path.size():
								_path_idx += 1
						elif _stuck_count == 2:
							_has_investigate = false
							_pick_next_objective(true)
						elif _stuck_count >= 3:
							_stuck_count = 0
							_nudge_toward_nearest_nav()
							_has_investigate = false
							_pick_next_objective(true)
					else:
						_stuck_count = 0
		else:
			_pick_next_objective()

	_yaw = lerp_angle(_yaw, target_yaw, minf(delta * 16.0, 1.0))
	var pose_pitch := _apply_unique_antiaim(delta)

	# Clean open-space Bhop for cheats with bhop=true
	if CheatConfig.bots_hvh_enabled and (ce != null and ce.bhop):
		var cur_spd_hu := Vector2(velocity.x, velocity.z).length() * CSGOMovement.HU_PER_METER
		if moving_enabled and wish_dir.length_squared() > 0.5 and is_on_floor() and not _can_see_target and not is_on_wall() and _avoid_timer <= 0.0 and _stuck_count == 0 and _bhop_cooldown <= 0.0 and cur_spd_hu >= 195.0 and not _is_chest_blocked(wish_dir, 2.8):
			jump_pressed = true
			_bhop_cooldown = _rng.randf_range(0.85, 1.35)

	var speed_scale := 0.98
	var walking := use_slow_walk and _can_see_target
	var max_spd := CSGOMovement.get_effective_max_speed_hu(float(w["max_speed_hu"]) * speed_scale, walking, is_crouching)
	if not moving_enabled:
		wish_dir = Vector3.ZERO

	var vel_hu := CSGOMovement.vec_meters_to_hu(velocity)
	vel_hu = CSGOMovement.step_velocity_hu(vel_hu, wish_dir, max_spd, is_on_floor(), jump_pressed, delta)
	velocity = CSGOMovement.vec_hu_to_meters(vel_hu)
	move_and_slide()

	var horiz_spd_m := Vector2(velocity.x, velocity.z).length()
	_rig.update_pose(delta, horiz_spd_m, is_on_floor(), is_crouching, pose_pitch, _recoil_kick, _flinch_timer, false, velocity, _visual_root.rotation.y, true)


func _apply_unique_antiaim(delta: float) -> float:
	if not CheatConfig.bots_hvh_enabled or cheat_engine == null:
		_visual_root.rotation.y = _yaw
		return _aim_pitch_rad

	var enemy_dir := Vector3.ZERO
	if _current_target != null and is_instance_valid(_current_target):
		enemy_dir = _current_target.global_position - global_position
	var aa_res := cheat_engine.step_anti_aim(delta, _yaw, _rng, enemy_dir)
	_visual_root.rotation.y = float(aa_res["visual_yaw"])
	return float(aa_res["pitch_rad"])


func _nudge_toward_nearest_nav() -> void:
	if _nav == null:
		return
	var target_pos := global_position
	if _nav.has_method("get_random_point_by_tag_mask"):
		var rp: Vector3 = _nav.get_random_point_by_tag_mask(TacticalNav.TAG_MID | TacticalNav.TAG_CHOKE, _rng)
		if rp != Vector3.ZERO:
			target_pos = rp
	elif not _nav.nodes.is_empty():
		var nid := _nav.get_nearest_node_id(global_position)
		target_pos = _nav.nodes[nid]["pos"]
	var to_n := target_pos - global_position
	var horiz := Vector3(to_n.x, 0.0, to_n.z)
	if horiz.length() > 0.2:
		global_position += horiz.normalized() * minf(horiz.length(), 1.1)
	_avoid_timer = 0.0


func _is_chest_blocked(dir: Vector3, dist_m: float) -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 0.98, 0.0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * dist_m, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	return not space.intersect_ray(q).is_empty()


func _is_knee_blocked(dir: Vector3, dist_m: float) -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 0.36, 0.0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * dist_m, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	return not space.intersect_ray(q).is_empty()


func _pick_open_steer_dir(desired_dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0.0, 0.95, 0.0)
	var best_dir := Vector3(-desired_dir.z, 0.0, desired_dir.x)
	var best_dist := -1.0
	for deg in [42.0, -42.0, 78.0, -78.0, 120.0, -120.0, 160.0]:
		var cand := desired_dir.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + cand * 3.0, 1)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		var d := 3.0 if hit.is_empty() else origin.distance_to(hit["position"])
		if d > best_dist:
			best_dist = d
			best_dir = cand
	return best_dir


func _bot_shoot_at_target(w: Dictionary, is_dt_second: bool = false) -> void:
	if _current_target == null or not is_instance_valid(_current_target):
		return

	var ce := cheat_engine
	_clip_ammo -= 1
	if _clip_ammo <= 0:
		_clip_ammo = int(w["clip_size"])
		_fire_cooldown = float(w["reload_time"])
		_burst_shots = 0
		if _rig:
			_rig.trigger_reload_anim(float(w["reload_time"]))
		return

	_burst_shots += 1
	_recoil_kick = 0.95
	last_shot_was_inair = not is_on_floor()
	last_shot_was_noscope = (weapon_id == "awp" or weapon_id == "ssg08" or weapon_id == "scar20") and last_shot_was_inair
	if _rig:
		_rig.trigger_fire_anim(1.15 if weapon_id == "awp" or weapon_id == "deagle" else 0.85)

	if bool(w.get("is_auto", false)):
		if CheatConfig.bots_hvh_enabled:
			_fire_cooldown = maxf(float(w["fire_interval"]) * 1.04, 0.095)
		else:
			_fire_cooldown = float(w["fire_interval"]) * 1.45 if _burst_shots < 4 else 0.42
			if _burst_shots >= 4:
				_burst_shots = 0
	else:
		_fire_cooldown = maxf(float(w["fire_interval"]) * (1.06 if CheatConfig.bots_hvh_enabled else 1.45), 0.30)

	# Trigger per-cheat Double Tap 2nd burst bullet!
	if not is_dt_second and CheatConfig.bots_hvh_enabled and (ce != null and ce.dt_enabled) and _dt_charge >= 1.0 and _clip_ammo > 0 and weapon_id != "awp" and weapon_id != "ssg08":
		_dt_charge = 0.0
		_dt_pending = true
		_dt_timer = 0.056 if ce.dt_mode == "offensive" else 0.068
	elif ce != null and ce.auto_peek and _has_peek_anchor:
		# Retreat back behind cover immediately after firing!
		_peek_retreat_timer = 0.42

	# Run this bot's dedicated CheatEngine Resolver against target's Anti-Aim / Desync!
	var target_has_aa := false
	var target_desync_deg := 0.0
	if _current_target == _player_ref:
		target_has_aa = CheatConfig.anti_aim_enabled
		target_desync_deg = CheatConfig.aa_desync_amount if CheatConfig.aa_desync else 18.0
	elif _current_target is BotAgent:
		var tb := _current_target as BotAgent
		target_has_aa = CheatConfig.bots_hvh_enabled
		target_desync_deg = tb.cheat_engine.desync_amt if tb.cheat_engine != null else 35.0

	var resolver_res := ce.compute_resolver_hit_prob(_current_target, target_has_aa, target_desync_deg, _rng) if ce != null else {"resolved": true, "mode": "std", "inacc_mult": 1.0, "force_baim": false}
	var resolved_ok: bool = bool(resolver_res.get("resolved", true))

	var eye := global_position + Vector3(0.0, CSGOMovement.CROUCH_EYE_M if is_crouching else CSGOMovement.STAND_EYE_M, 0.0)
	var chosen_zone := _hvh_autowall_zone if _hvh_has_autowall else (ce.select_target_zone(_current_target, w, _rng, resolver_res) if ce != null else "chest")
	var aim_h := 1.60 if chosen_zone == "head" else (0.98 if chosen_zone == "stomach" else 1.28)
	var aim_point := _hvh_autowall_point if _hvh_has_autowall else (_current_target.global_position + Vector3(0.0, aim_h, 0.0))

	# If budget cheat dumped fake (failed resolver), offset aim horizontally onto fake desync head!
	if not resolved_ok and target_has_aa:
		var to_t_xz := Vector3(aim_point.x - eye.x, 0.0, aim_point.z - eye.z).normalized()
		var fake_side := Vector3(-to_t_xz.z, 0.0, to_t_xz.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		aim_point += fake_side * 0.24

	var dir := (aim_point - eye).normalized()
	var right := dir.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up := right.cross(dir).normalized()

	var bot_inacc: float = 0.015 + float(w["inaccuracy_stand"]) * 1.5
	if CheatConfig.bots_hvh_enabled:
		var inacc_mult := float(resolver_res.get("inacc_mult", 1.0))
		var move_pen := maxf(Vector2(velocity.x, velocity.z).length() * CSGOMovement.HU_PER_METER - 45.0, 0.0) * 0.00025
		bot_inacc = maxf(float(w["inaccuracy_stand"]), 0.0018) * inacc_mult + move_pen
	var shot_dir := Ballistics.apply_spread_to_direction(dir, right, up, bot_inacc, _rng)

	var space := get_world_3d().direct_space_state
	var current_origin := eye
	var remaining_dist_m := 85.0
	var remaining_pen := float(w["penetration"])
	var dmg_mult := 1.0
	var wallbanged := false
	var pen_count := 0
	var end_pos := eye + shot_dir * 60.0
	var exclude_rids: Array[RID] = []
	var can_pen := CheatConfig.bots_hvh_enabled and (ce == null or ce.autowall)
	var hit_confirmed := false

	for _step in range(3):
		var q := PhysicsRayQueryParameters3D.create(current_origin, current_origin + shot_dir * remaining_dist_m, 1 | 2 | 4)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		q.exclude = exclude_rids
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		end_pos = hit["position"]
		var col: Object = hit["collider"]

		if col is Area3D and col.has_meta("dummy"):
			var victim: Node = col.get_meta("dummy")
			if victim == self or not is_enemy_of(victim):
				exclude_rids.append(hit["rid"])
				current_origin = end_pos + shot_dir * 0.02
				continue
			var zone := String(col.get_meta("hitbox_zone", "chest"))
			var dist_hu := eye.distance_to(end_pos) * CSGOMovement.HU_PER_METER
			var dmg := Ballistics.compute_hitbox_damage(w, zone, dist_hu, bool(victim.get("has_kevlar")), bool(victim.get("has_helmet")), dmg_mult)
			if victim.has_method("apply_hit"):
				victim.call("apply_hit", zone, dmg, wallbanged, weapon_id, self)
			var killed_now := bool(victim.get("is_dead"))
			if killed_now:
				kills += 1
				score += 2
				bot_money = mini(bot_money + 300, 16000)
			hit_confirmed = true
			bot_hit_target.emit(self, victim, dmg, zone, weapon_id, wallbanged, killed_now)
			break

		if col == _player_ref:
			var dist_hu := eye.distance_to(end_pos) * CSGOMovement.HU_PER_METER
			var zone := chosen_zone
			if CheatConfig.anti_aim_enabled and zone == "head" and not resolved_ok:
				zone = "chest"
			var dmg := Ballistics.compute_hitbox_damage(w, zone, dist_hu, bool(_player_ref.get("has_kevlar")), bool(_player_ref.get("has_helmet")), dmg_mult)
			if dmg > 0:
				hit_confirmed = true
				bot_hit_player.emit(dmg, zone, weapon_id)
				bot_hit_target.emit(self, _player_ref, dmg, zone, weapon_id, wallbanged, false)
			break

		if not can_pen or pen_count >= 2:
			break
		var pen_mod := float(col.get_meta("penetration_modifier", 0.0)) if col is Node else 0.0
		var dmg_loss_hu := float(col.get_meta("damage_reduction_per_hu", 0.022)) if col is Node else 0.022
		if pen_mod <= 0.0 or remaining_pen <= 0.05:
			break
		var exit_info := Ragebot.probe_wall_exit(space, end_pos, shot_dir, col, remaining_pen, pen_mod, remaining_dist_m)
		if not bool(exit_info.get("ok", false)):
			break
		var exit_pos: Vector3 = exit_info["exit_pos"]
		var thickness_hu: float = float(exit_info["thickness_hu"])
		var pen_res := Ballistics.compute_wallbang_attenuation(remaining_pen, thickness_hu, pen_mod, dmg_loss_hu)
		if not bool(pen_res["penetrated"]):
			break
		wallbanged = true
		pen_count += 1
		dmg_mult *= float(pen_res["damage_mult"])
		remaining_pen = float(pen_res["remaining_pen"])
		var traveled := current_origin.distance_to(exit_pos) + 0.04
		remaining_dist_m = maxf(remaining_dist_m - traveled, 0.1)
		current_origin = exit_pos + shot_dir * 0.04

	if ce != null:
		ce.record_shot_outcome(_current_target, hit_confirmed)
	bot_fired.emit(eye + dir * 0.45 + Vector3(0.0, -0.08, 0.0), end_pos, weapon_id)


func _pick_next_objective(avoid_last: bool = false) -> void:
	if _nav == null:
		return

	# 1. Investigate gunshot / last known enemy position directly via full C++ NAV A*
	if _has_investigate and not avoid_last and global_position.distance_to(_investigate_pos) > 2.5:
		_route_to_world_pos(_investigate_pos)
		if not _path.is_empty():
			return

	# 2. Aggressive hunt or urgent round push directly toward nearest living enemy
	var agg := cheat_engine.aggression if cheat_engine != null else 0.82
	if round_urgent or (not avoid_last and _no_contact_timer > 2.0 and _rng.randf() < agg):
		var enemy := _find_nearest_living_enemy()
		if enemy != null and global_position.distance_to(enemy.global_position) > 2.5:
			_route_to_world_pos(enemy.global_position)
			if not _path.is_empty():
				return

	# 3. Full C++ NAV tactical zone routing (Sites, Mid, Chokes, Flanks — NEVER stuck at spawn!)
	var tag_mask := TacticalNav.TAG_MID | TacticalNav.TAG_CHOKE
	match role:
		Role.RUSHER:
			tag_mask = TacticalNav.TAG_A_SITE | TacticalNav.TAG_B_SITE | TacticalNav.TAG_MID
		Role.MID_DUELIST:
			tag_mask = TacticalNav.TAG_MID | TacticalNav.TAG_CHOKE
		Role.FLANKER:
			tag_mask = (TacticalNav.TAG_CT_SPAWN if team == "T" else TacticalNav.TAG_T_SPAWN) | TacticalNav.TAG_CHOKE
		Role.SITE_ROAMER:
			tag_mask = TacticalNav.TAG_A_SITE | TacticalNav.TAG_B_SITE

	var target_pos := _nav.get_random_point_by_tag_mask(tag_mask, _rng)
	if target_pos != Vector3.ZERO and global_position.distance_to(target_pos) > 3.5:
		_route_to_world_pos(target_pos)
		if not _path.is_empty():
			return

	# Fallback to legacy anchor nodes if needed
	var candidates: Array[String] = []
	for k in _nav.nodes.keys():
		candidates.append(String(k))
	if candidates.is_empty():
		return
	var start_id := _nav.get_nearest_node_id(global_position)
	var goal_id := candidates[_rng.randi() % candidates.size()]
	for _try in range(4):
		if goal_id != start_id and (not avoid_last or goal_id != _last_goal_id):
			break
		goal_id = candidates[_rng.randi() % candidates.size()]
	_last_goal_id = goal_id
	_path = _nav.find_path(start_id, goal_id, _rng, 0.45)
	_path_idx = 0


func _route_to_world_pos(world_pos: Vector3) -> void:
	if _nav == null:
		return
	var pts := _nav.find_path_positions(global_position, world_pos, _rng)
	if not pts.is_empty():
		_path = pts
		_path_idx = 0
		return
	var start_id := _nav.get_nearest_node_id(global_position)
	var goal_id := _nav.get_nearest_node_id(world_pos)
	_last_goal_id = goal_id
	_path = _nav.find_path(start_id, goal_id, _rng, 0.35)
	_path_idx = 0


func _update_visuals() -> void:
	if _rig:
		_rig.set_armor(has_kevlar, has_helmet)
	_update_label()


func _update_label() -> void:
	if not _status_label:
		return
	var team_tag := "[%s] " % team if team != "FFA" else "[FFA] "
	var cfg_tag := (" %s" % clantag) if CheatConfig.bots_hvh_enabled else ""
	var txt := "%s%s%s [%s]\n%d HP" % [team_tag, dummy_label, cfg_tag, weapon_id.to_upper(), hp]
	if _last_hit_text != "":
		txt += "\n" + _last_hit_text
	_status_label.text = txt
	if _last_hit_text.contains("HEAD"):
		_status_label.modulate = Color(1.0, 0.85, 0.25)
	elif team == "CT":
		_status_label.modulate = Color(0.58, 0.82, 1.0)
	elif team == "T":
		_status_label.modulate = Color(1.0, 0.80, 0.45)
	else:
		_status_label.modulate = Color(0.95, 0.96, 0.98)


func _build_hitboxes() -> void:
	_add_hitbox_sphere("head", Vector3(0.0, 1.63, 0.0), 0.145)
	_add_hitbox_box("chest", Vector3(0.0, 1.28, 0.0), Vector3(0.42, 0.34, 0.24))
	_add_hitbox_box("stomach", Vector3(0.0, 0.96, 0.0), Vector3(0.38, 0.28, 0.22))
	_add_hitbox_box("arm", Vector3(-0.30, 1.18, 0.0), Vector3(0.14, 0.56, 0.15))
	_add_hitbox_box("arm", Vector3(0.30, 1.18, 0.0), Vector3(0.14, 0.56, 0.15))
	_add_hitbox_box("leg", Vector3(-0.11, 0.41, 0.0), Vector3(0.16, 0.82, 0.18))
	_add_hitbox_box("leg", Vector3(0.11, 0.41, 0.0), Vector3(0.16, 0.82, 0.18))

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 2.08, 0.0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 26
	_status_label.outline_size = 6
	add_child(_status_label)


func _add_hitbox_box(zone: String, pos: Vector3, size: Vector3) -> void:
	var area := Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.position = pos
	area.set_meta("hitbox_zone", zone)
	area.set_meta("dummy", self)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	area.add_child(col)

	_visual_root.add_child(area)
	_hitboxes.append(area)


func _add_hitbox_sphere(zone: String, pos: Vector3, radius: float) -> void:
	var area := Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.position = pos
	area.set_meta("hitbox_zone", zone)
	area.set_meta("dummy", self)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	area.add_child(col)

	_visual_root.add_child(area)
	_hitboxes.append(area)

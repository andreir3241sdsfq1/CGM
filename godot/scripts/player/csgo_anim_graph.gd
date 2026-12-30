class_name CSGOAnimGraph
extends Node

## Authentic CS:GO AnimGraph (CCSGOPlayerAnimState) built on Godot 4.7 AnimationTree + SkeletonModifier3D.
## Implements:
## - AnimationTree (AnimationNodeBlendTree + AnimationNodeTransition + TimeScale) smooth clip blending
## - Independent GoalFeetYaw (LBY ±58° lag + turn-in-place step + HvH AA/Desync torso counter-twist)
## - Smooth exponential duck_amount (0..1) + airborne tuck + spring-damped additive landing compression shock
## - Counter-strafe / acceleration spine lean (lateral + forward momentum)
## - Upper-body Aim Pitch / Anti-Aim pitch + Fire Recoil + Reload Sway + Directional Hit Flinch
## - Dual-Raycast Analytic Two-Bone Foot IK on BSP stairs, ramps, and uneven displacements

const STATE_CLIPS: Array[String] = [
	"idle", "walk", "run", "crouch_idle", "crouch_walk",
	"pistol_idle", "pistol_run", "knife_run", "jump", "death",
]

const MAX_LBY_DELTA_RAD: float = deg_to_rad(58.0)

var _owner_rig: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _anim_tree: AnimationTree = null
var _modifier: CSGOAnimModifier = null
var _state_indices: Dictionary = {}

# Cached skeleton axes in skeleton-local space
var _axis_right: Vector3 = Vector3(0.0, -1.0, 0.0)
var _axis_up: Vector3 = Vector3(0.0, 0.0, 1.0)
var _axis_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
var _skel_scale_to_m: float = 0.0254

# Cached bone indices
var _bone_pelvis: int = -1
var _bone_spines: Array[Dictionary] = [] # [{idx, pitch_w, yaw_w, lean_w}]
var _bone_neck: int = -1
var _bone_head: int = -1
var _bone_arm_r: int = -1
var _bone_arm_l: int = -1
var _bone_leg_u_l: int = -1
var _bone_leg_l_l: int = -1
var _bone_ankle_l: int = -1
var _bone_leg_u_r: int = -1
var _bone_leg_l_r: int = -1
var _bone_ankle_r: int = -1

# CCSGOPlayerAnimState live state (readable by tests, HUD & ESP)
var active_clip: String = "idle"
var active_speed: float = 1.0
var eye_yaw_rad: float = 0.0
var goal_feet_yaw_rad: float = 0.0
var feet_yaw_delta_rad: float = 0.0
var move_yaw_rad: float = 0.0
var duck_amount: float = 0.0
var in_air_time: float = 0.0
var air_blend: float = 0.0
var land_dip: float = 0.0
var land_dip_vel: float = 0.0
var lean_lat: float = 0.0
var lean_fwd: float = 0.0
var aim_pitch_rad: float = 0.0
var fire_recoil: float = 0.0
var reload_sway_timer: float = 0.0
var reload_sway_dur: float = 0.0
var flinch_amount: float = 0.0
var flinch_dir_sign: float = 1.0
var flinch_is_head: bool = false
var is_on_ground_state: bool = true
var is_dead_state: bool = false
var foot_ik_enabled: bool = true
var ik_pelvis_offset_m: float = 0.0
var ik_left_lift_m: float = 0.0
var ik_right_lift_m: float = 0.0
var last_land_impact_speed: float = 0.0

var _was_on_ground: bool = true
var _peak_fall_speed: float = 0.0
var _prev_vel_xz: Vector2 = Vector2.ZERO
var _yaw_initialized: bool = false
var _lby_turn_active: bool = false
var _mod_applied_for_pose: bool = false


class CSGOAnimModifier extends SkeletonModifier3D:
	var graph: CSGOAnimGraph = null

	func _process_modification_with_delta(_delta: float) -> void:
		if graph != null and is_instance_valid(graph):
			graph._apply_skeleton_modification()


func setup(owner_rig: Node3D, skeleton: Skeleton3D, anim_player: AnimationPlayer) -> bool:
	if owner_rig == null or skeleton == null or anim_player == null:
		return false
	_owner_rig = owner_rig
	_skeleton = skeleton
	_anim_player = anim_player
	name = "CSGOAnimGraph"

	_cache_axes_and_bones()
	_build_animation_tree()
	_attach_skeleton_modifier()
	return _anim_tree != null and _modifier != null


func _cache_axes_and_bones() -> void:
	var basis_chain := Basis.IDENTITY
	var scale_est := 1.0
	var cur: Node = _skeleton
	while cur != null and cur != _owner_rig:
		if cur is Node3D:
			var t := (cur as Node3D).transform
			scale_est *= t.basis.get_scale().x
			basis_chain = t.basis.orthonormalized() * basis_chain
		cur = cur.get_parent()
	_skel_scale_to_m = maxf(absf(scale_est), 0.001)
	var inv_b := basis_chain.inverse()
	_axis_right = (inv_b * Vector3.RIGHT).normalized()
	_axis_up = (inv_b * Vector3.UP).normalized()
	_axis_fwd = (inv_b * Vector3.FORWARD).normalized()

	_bone_pelvis = _skeleton.find_bone("pelvis")
	_bone_neck = _skeleton.find_bone("neck_0")
	_bone_head = _skeleton.find_bone("head_0")
	_bone_arm_r = _skeleton.find_bone("arm_upper_R")
	_bone_arm_l = _skeleton.find_bone("arm_upper_L")
	_bone_leg_u_l = _skeleton.find_bone("leg_upper_L")
	_bone_leg_l_l = _skeleton.find_bone("leg_lower_L")
	_bone_ankle_l = _skeleton.find_bone("ankle_L")
	_bone_leg_u_r = _skeleton.find_bone("leg_upper_R")
	_bone_leg_l_r = _skeleton.find_bone("leg_lower_R")
	_bone_ankle_r = _skeleton.find_bone("ankle_R")

	_bone_spines.clear()
	for spec in [
		["spine_0", 0.00, 0.22, 0.20],
		["spine_1", 0.06, 0.28, 0.30],
		["spine_2", 0.16, 0.26, 0.28],
		["spine_3", 0.22, 0.24, 0.22],
	]:
		var idx := _skeleton.find_bone(String(spec[0]))
		if idx >= 0:
			_bone_spines.append({
				"idx": idx,
				"pitch_w": float(spec[1]),
				"yaw_w": float(spec[2]),
				"lean_w": float(spec[3]),
			})


func _build_animation_tree() -> void:
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "CSGOAnimationTree"
	_anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var bt := AnimationNodeBlendTree.new()
	var trans := AnimationNodeTransition.new()
	trans.xfade_time = 0.14
	trans.allow_transition_to_self = false

	_state_indices.clear()
	var available: Array[String] = []
	for cname in STATE_CLIPS:
		if _anim_player.has_animation(cname):
			available.append(cname)
	if available.is_empty():
		available.append("idle")

	trans.input_count = available.size()
	var ts := AnimationNodeTimeScale.new()
	bt.add_node(&"state_trans", trans, Vector2(-100, 120))
	bt.add_node(&"cadence", ts, Vector2(140, 120))

	for i in range(available.size()):
		var cname := available[i]
		trans.set_input_name(i, cname)
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(cname)
		bt.add_node(StringName("clip_" + cname), an, Vector2(-380, i * 70))
		bt.connect_node(&"state_trans", i, StringName("clip_" + cname))
		_state_indices[cname] = i

	bt.connect_node(&"cadence", 0, &"state_trans")
	bt.connect_node(&"output", 0, &"cadence")

	_anim_tree.tree_root = bt
	add_child(_anim_tree)

	if is_inside_tree():
		_bind_anim_tree_paths()
	else:
		tree_entered.connect(_bind_anim_tree_paths, CONNECT_ONE_SHOT)


func _bind_anim_tree_paths() -> void:
	if _anim_tree == null or _anim_player == null or not is_inside_tree():
		return
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	var ap_root := _anim_player.get_node_or_null(_anim_player.root_node)
	if ap_root != null:
		_anim_tree.root_node = _anim_tree.get_path_to(ap_root)
	_anim_tree.active = true

	if _state_indices.has("idle"):
		active_clip = "idle"
		_anim_tree.set(&"parameters/state_trans/transition_request", "idle")
		_anim_tree.set(&"parameters/cadence/scale", 1.0)
		_anim_tree.advance(0.01)


func _attach_skeleton_modifier() -> void:
	_modifier = CSGOAnimModifier.new()
	_modifier.name = "CSGOAnimModifier"
	_modifier.graph = self
	_modifier.active = true
	_modifier.influence = 1.0
	_skeleton.add_child(_modifier)


func trigger_fire(strength: float = 1.0) -> void:
	fire_recoil = clampf(maxf(fire_recoil, 0.72 * strength), 0.0, 1.35)


func trigger_reload(duration: float = 1.8) -> void:
	reload_sway_dur = maxf(duration, 0.4)
	reload_sway_timer = reload_sway_dur


func trigger_flinch(is_head: bool = false, dir_sign: float = 1.0) -> void:
	flinch_amount = 1.0 if is_head else 0.78
	flinch_is_head = is_head
	flinch_dir_sign = 1.0 if dir_sign >= 0.0 else -1.0


func trigger_death() -> void:
	is_dead_state = true
	if _anim_tree != null and _state_indices.has("death"):
		active_clip = "death"
		_anim_tree.set(&"parameters/state_trans/transition_request", "death")
		_anim_tree.set(&"parameters/cadence/scale", 1.0)


func reset_state() -> void:
	is_dead_state = false
	duck_amount = 0.0
	in_air_time = 0.0
	air_blend = 0.0
	land_dip = 0.0
	land_dip_vel = 0.0
	lean_lat = 0.0
	lean_fwd = 0.0
	fire_recoil = 0.0
	reload_sway_timer = 0.0
	flinch_amount = 0.0
	ik_pelvis_offset_m = 0.0
	ik_left_lift_m = 0.0
	ik_right_lift_m = 0.0
	_was_on_ground = true
	_peak_fall_speed = 0.0
	_prev_vel_xz = Vector2.ZERO
	_yaw_initialized = false
	feet_yaw_delta_rad = 0.0
	last_land_impact_speed = 0.0
	if _anim_tree != null and _state_indices.has("idle"):
		active_clip = "idle"
		_anim_tree.set(&"parameters/state_trans/transition_request", "idle")
		_anim_tree.set(&"parameters/cadence/scale", 1.0)
		_anim_tree.advance(0.01)


func step(
	delta: float,
	weapon_id: String,
	horiz_speed_m: float,
	on_ground: bool,
	is_crouching: bool,
	p_aim_pitch_rad: float,
	recoil_kick: float = 0.0,
	flinch_ext: float = 0.0,
	is_dead: bool = false,
	world_velocity: Vector3 = Vector3.ZERO,
	world_eye_yaw_rad: float = NAN,
	has_world_vel: bool = false
) -> bool:
	## Advances the CS:GO AnimState & AnimationTree by `delta`.
	## Returns true on the exact frame the character touches down from air (for landing audio!).
	var dt := clampf(delta, 0.001, 0.1)
	is_dead_state = is_dead
	is_on_ground_state = on_ground
	aim_pitch_rad = p_aim_pitch_rad

	if is_dead:
		if active_clip != "death" and _state_indices.has("death"):
			active_clip = "death"
			_anim_tree.set(&"parameters/state_trans/transition_request", "death")
		_anim_tree.set(&"parameters/cadence/scale", 1.0)
		_anim_tree.advance(dt)
		_skeleton.force_update_all_bone_transforms()
		return false

	# 1. Smooth Valve duck_amount (crouch 6.8/s down, 5.4/s up)
	var duck_target := 1.0 if is_crouching else 0.0
	var duck_rate := 6.8 if is_crouching else 5.4
	duck_amount = move_toward(duck_amount, duck_target, dt * duck_rate)

	# 2. Air time & Spring-Damped Landing Compression Shock
	var landed_now := false
	if not on_ground:
		in_air_time += dt
		air_blend = move_toward(air_blend, 1.0, dt * 8.5)
		if has_world_vel and world_velocity.y < 0.0:
			_peak_fall_speed = maxf(_peak_fall_speed, -world_velocity.y)
		else:
			_peak_fall_speed = maxf(_peak_fall_speed, minf(in_air_time * 9.5, 8.5))
	else:
		if not _was_on_ground and in_air_time > 0.06:
			landed_now = true
			last_land_impact_speed = maxf(_peak_fall_speed, 2.2)
			var impact_norm := clampf(last_land_impact_speed / 6.8, 0.30, 1.0)
			land_dip_vel = maxf(land_dip_vel, 3.25 * impact_norm)
		in_air_time = 0.0
		_peak_fall_speed = 0.0
		air_blend = move_toward(air_blend, 0.0, dt * 11.0)
	_was_on_ground = on_ground

	# Critically-damped landing compression spring (pelvis dip + knee shock absorption)
	var spring_k := 96.0
	var spring_d := 17.5
	var spring_acc := -spring_k * land_dip - spring_d * land_dip_vel
	land_dip_vel += spring_acc * dt
	land_dip = clampf(land_dip + land_dip_vel * dt, -0.02, 0.28)
	if absf(land_dip) < 0.0005 and absf(land_dip_vel) < 0.005:
		land_dip = 0.0
		land_dip_vel = 0.0

	# 3. Authentic CCSGOPlayerAnimState GoalFeetYaw (LBY ±58° lag + Turn-in-Place)
	var cur_eye_yaw := world_eye_yaw_rad
	if is_nan(cur_eye_yaw):
		cur_eye_yaw = _owner_rig.global_rotation.y if _owner_rig.is_inside_tree() else _owner_rig.rotation.y
	eye_yaw_rad = cur_eye_yaw
	if not _yaw_initialized:
		goal_feet_yaw_rad = cur_eye_yaw
		_yaw_initialized = true

	var yaw_diff := wrapf(cur_eye_yaw - goal_feet_yaw_rad, -PI, PI)
	if horiz_speed_m > 0.28 or not on_ground:
		# Moving / airborne: feet smoothly align toward movement / eye yaw
		var target_feet := cur_eye_yaw
		if has_world_vel and Vector2(world_velocity.x, world_velocity.z).length() > 0.45:
			var vel_yaw := atan2(-world_velocity.x, -world_velocity.z)
			move_yaw_rad = wrapf(vel_yaw - cur_eye_yaw, -PI, PI)
			# Keep feet within ±42° of eye yaw while strafing so legs twist naturally in 8-way motion
			target_feet = cur_eye_yaw + clampf(move_yaw_rad * 0.42, -deg_to_rad(38.0), deg_to_rad(38.0))
		else:
			move_yaw_rad = 0.0
		goal_feet_yaw_rad = lerp_angle(goal_feet_yaw_rad, target_feet, minf(dt * 10.5, 1.0))
		_lby_turn_active = false
	else:
		# Stationary: authentic CS:GO LBY holds feet planted up to ±58°, then steps smoothly!
		move_yaw_rad = lerpf(move_yaw_rad, 0.0, minf(dt * 10.0, 1.0))
		if absf(yaw_diff) > MAX_LBY_DELTA_RAD:
			_lby_turn_active = true
			var excess := yaw_diff - signf(yaw_diff) * MAX_LBY_DELTA_RAD
			goal_feet_yaw_rad = wrapf(goal_feet_yaw_rad + excess, -PI, PI)
		if _lby_turn_active:
			goal_feet_yaw_rad = lerp_angle(goal_feet_yaw_rad, cur_eye_yaw, minf(dt * 5.8, 1.0))
			if absf(wrapf(cur_eye_yaw - goal_feet_yaw_rad, -PI, PI)) < deg_to_rad(4.0):
				_lby_turn_active = false
	feet_yaw_delta_rad = clampf(wrapf(goal_feet_yaw_rad - cur_eye_yaw, -PI, PI), -MAX_LBY_DELTA_RAD, MAX_LBY_DELTA_RAD)

	# 4. Counter-Strafe / Acceleration Spine Lean (local-space velocity delta)
	var target_lean_lat := 0.0
	var target_lean_fwd := 0.0
	if has_world_vel:
		var vel_xz := Vector2(world_velocity.x, world_velocity.z)
		var accel_xz := (vel_xz - _prev_vel_xz) / dt
		_prev_vel_xz = vel_xz
		var fwd_2d := Vector2(-sin(cur_eye_yaw), -cos(cur_eye_yaw))
		var right_2d := Vector2(cos(cur_eye_yaw), -sin(cur_eye_yaw))
		var local_accel_r := accel_xz.dot(right_2d)
		var local_accel_f := accel_xz.dot(fwd_2d)
		var local_vel_r := vel_xz.dot(right_2d)
		target_lean_lat = clampf(local_accel_r * 0.011 + local_vel_r * 0.014, -deg_to_rad(12.0), deg_to_rad(12.0))
		target_lean_fwd = clampf(local_accel_f * 0.008, -deg_to_rad(8.0), deg_to_rad(8.0))
	lean_lat = lerpf(lean_lat, target_lean_lat, minf(dt * 9.5, 1.0))
	lean_fwd = lerpf(lean_fwd, target_lean_fwd, minf(dt * 9.5, 1.0))

	# 5. Upper-body Action Layers (Fire Recoil, Reload Sway, Hit Flinch)
	fire_recoil = maxf(maxf(fire_recoil - dt * 6.8, 0.0), recoil_kick)
	if reload_sway_timer > 0.0:
		reload_sway_timer = maxf(reload_sway_timer - dt, 0.0)
	flinch_amount = maxf(maxf(flinch_amount - dt * 3.8, 0.0), flinch_ext)

	# 6. Select & Crossfade AnimationTree Locomotion Clip + Stride Cadence
	var target_clip := _choose_clip(weapon_id, horiz_speed_m, on_ground, is_crouching)
	var target_speed := _choose_speed(target_clip, horiz_speed_m)
	if target_clip != active_clip and _state_indices.has(target_clip):
		var trans_node := (_anim_tree.tree_root as AnimationNodeBlendTree).get_node(&"state_trans") as AnimationNodeTransition
		if trans_node != null:
			trans_node.xfade_time = 0.08 if (target_clip == "jump" or active_clip == "jump") else 0.14
		active_clip = target_clip
		_anim_tree.set(&"parameters/state_trans/transition_request", target_clip)

	active_speed = target_speed
	_anim_tree.set(&"parameters/cadence/scale", target_speed)
	_anim_tree.advance(dt)
	_mod_applied_for_pose = false

	# Update Dual-Raycast Foot IK offsets before applying procedural skeleton overlay
	_update_foot_ik(dt, on_ground, horiz_speed_m)

	# Apply procedural SkeletonModifier3D overlay immediately (guarded against double-apply)
	# so hitboxes, ESP bones, and head world position match on this exact 64-tick frame!
	_apply_skeleton_modification()
	_skeleton.force_update_all_bone_transforms()
	return landed_now


func _choose_clip(weapon_id: String, horiz_speed_m: float, on_ground: bool, is_crouching: bool) -> String:
	var is_pistol := (weapon_id == "deagle" or weapon_id == "r8")
	var is_knife := (weapon_id == "knife")
	var target := "idle"
	if not on_ground:
		target = "jump"
	elif is_crouching:
		target = "crouch_walk" if horiz_speed_m > 0.35 else "crouch_idle"
	elif is_knife:
		target = "knife_run" if horiz_speed_m > 0.45 else ("pistol_idle" if _state_indices.has("pistol_idle") else "idle")
	elif is_pistol:
		target = "pistol_run" if horiz_speed_m > 0.45 else "pistol_idle"
	else:
		if horiz_speed_m > 3.1:
			target = "run"
		elif horiz_speed_m > 0.45:
			target = "walk"
		else:
			target = "idle"
	if not _state_indices.has(target):
		target = "idle"
	return target


func _choose_speed(clip: String, horiz_speed_m: float) -> float:
	match clip:
		"crouch_walk":
			return clampf(horiz_speed_m / 2.1, 0.70, 1.45)
		"knife_run":
			return clampf(horiz_speed_m / 5.6, 0.72, 1.40)
		"pistol_run":
			return clampf(horiz_speed_m / 5.2, 0.72, 1.38)
		"run":
			return clampf(horiz_speed_m / 5.2, 0.78, 1.38)
		"walk":
			return clampf(horiz_speed_m / 2.8, 0.72, 1.35)
		_:
			return 1.0


func _update_foot_ik(dt: float, on_ground: bool, horiz_speed_m: float) -> void:
	var target_pelvis := 0.0
	var target_l := 0.0
	var target_r := 0.0

	if foot_ik_enabled and on_ground and not is_dead_state and _owner_rig.is_inside_tree() and _bone_ankle_l >= 0 and _bone_ankle_r >= 0:
		var world := _owner_rig.get_world_3d()
		if world != null:
			var space := world.direct_space_state
			var skel_gt := _skeleton.global_transform
			var base_y := _owner_rig.global_position.y
			var al_w := skel_gt * _skeleton.get_bone_global_pose(_bone_ankle_l).origin
			var ar_w := skel_gt * _skeleton.get_bone_global_pose(_bone_ankle_r).origin

			var hit_l := _raycast_foot(space, al_w)
			var hit_r := _raycast_foot(space, ar_w)
			var dl := clampf(hit_l - base_y, -0.26, 0.24) if not is_nan(hit_l) else 0.0
			var dr := clampf(hit_r - base_y, -0.26, 0.24) if not is_nan(hit_r) else 0.0
			var ik_weight := clampf(1.0 - (horiz_speed_m / 9.5), 0.35, 1.0)
			if not is_nan(hit_l) or not is_nan(hit_r):
				var lower_d := minf(dl, dr)
				target_pelvis = clampf(lower_d * ik_weight, -0.22, 0.04)
				target_l = clampf((dl - lower_d) * ik_weight, 0.0, 0.28)
				target_r = clampf((dr - lower_d) * ik_weight, 0.0, 0.28)

	var rate := minf(dt * 16.0, 1.0)
	ik_pelvis_offset_m = lerpf(ik_pelvis_offset_m, target_pelvis, rate)
	ik_left_lift_m = lerpf(ik_left_lift_m, target_l, rate)
	ik_right_lift_m = lerpf(ik_right_lift_m, target_r, rate)


func _raycast_foot(space: PhysicsDirectSpaceState3D, ankle_world: Vector3) -> float:
	var from := Vector3(ankle_world.x, ankle_world.y + 0.42, ankle_world.z)
	var to := Vector3(ankle_world.x, ankle_world.y - 0.42, ankle_world.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return (hit["position"] as Vector3).y


func _rotate_bone_around_skel_axis(bidx: int, skel_axis: Vector3, angle_rad: float) -> void:
	if bidx < 0 or absf(angle_rad) < 0.0005:
		return
	var parent_idx := _skeleton.get_bone_parent(bidx)
	var parent_basis := Basis.IDENTITY
	if parent_idx >= 0:
		parent_basis = _skeleton.get_bone_global_pose(parent_idx).basis.orthonormalized()
	var local_axis := (parent_basis.inverse() * skel_axis).normalized()
	var cur_rot := _skeleton.get_bone_pose_rotation(bidx)
	var delta_q := Quaternion(local_axis, angle_rad)
	_skeleton.set_bone_pose_rotation(bidx, (delta_q * cur_rot).normalized())


func _translate_bone_along_skel_axis(bidx: int, skel_axis: Vector3, meters_offset: float) -> void:
	if bidx < 0 or absf(meters_offset) < 0.0005:
		return
	var parent_idx := _skeleton.get_bone_parent(bidx)
	var parent_basis := Basis.IDENTITY
	if parent_idx >= 0:
		parent_basis = _skeleton.get_bone_global_pose(parent_idx).basis.orthonormalized()
	var local_dir := (parent_basis.inverse() * skel_axis).normalized()
	var skel_units := meters_offset / _skel_scale_to_m
	_skeleton.set_bone_pose_position(bidx, _skeleton.get_bone_pose_position(bidx) + local_dir * skel_units)


func _apply_skeleton_modification() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton) or is_dead_state or _mod_applied_for_pose:
		return
	_mod_applied_for_pose = true

	# 1. Pelvis: LBY GoalFeetYaw twist + Landing Compression Dip + Foot IK height drop
	if _bone_pelvis >= 0:
		var pelvis_drop_m := ik_pelvis_offset_m - land_dip * 0.65
		if absf(pelvis_drop_m) > 0.0005:
			_translate_bone_along_skel_axis(_bone_pelvis, _axis_up, pelvis_drop_m)
		if absf(feet_yaw_delta_rad) > 0.002:
			_rotate_bone_around_skel_axis(_bone_pelvis, _axis_up, feet_yaw_delta_rad)

	# 2. Analytic Two-Bone Knee/Hip Flexion for Landing Shock + Air Tuck + Foot IK Stair Planting
	var base_knee_bend := land_dip * 2.1 + air_blend * 0.28
	var left_bend := clampf(base_knee_bend + ik_left_lift_m * 3.2, 0.0, 1.25)
	var right_bend := clampf(base_knee_bend + ik_right_lift_m * 3.2, 0.0, 1.25)
	if left_bend > 0.004:
		_rotate_bone_around_skel_axis(_bone_leg_u_l, _axis_right, left_bend * 0.52)
		_rotate_bone_around_skel_axis(_bone_leg_l_l, _axis_right, -left_bend * 0.98)
		_rotate_bone_around_skel_axis(_bone_ankle_l, _axis_right, left_bend * 0.42)
	if right_bend > 0.004:
		_rotate_bone_around_skel_axis(_bone_leg_u_r, _axis_right, right_bend * 0.52)
		_rotate_bone_around_skel_axis(_bone_leg_l_r, _axis_right, -right_bend * 0.98)
		_rotate_bone_around_skel_axis(_bone_ankle_r, _axis_right, right_bend * 0.42)

	# 3. Upper-Body Aim Pitch + Anti-Aim Pitch + LBY Spine Counter-Twist + Strafe Lean + Recoil + Flinch
	var reload_sway := 0.0
	if reload_sway_timer > 0.0 and reload_sway_dur > 0.01:
		var prog := 1.0 - (reload_sway_timer / reload_sway_dur)
		reload_sway = sin(prog * PI * 2.0) * 0.10 * sin(prog * PI)

	var total_pitch := clampf(
		aim_pitch_rad * 0.88 + fire_recoil * 0.16 + flinch_amount * (0.28 if flinch_is_head else 0.18) + lean_fwd,
		deg_to_rad(-82.0),
		deg_to_rad(82.0)
	)
	var counter_yaw := -feet_yaw_delta_rad

	for entry in _bone_spines:
		var bidx := int(entry["idx"])
		var pw := float(entry["pitch_w"])
		var yw := float(entry["yaw_w"])
		var lw := float(entry["lean_w"])
		if absf(counter_yaw * yw) > 0.001:
			_rotate_bone_around_skel_axis(bidx, _axis_up, counter_yaw * yw)
		if absf(total_pitch * pw) > 0.001:
			_rotate_bone_around_skel_axis(bidx, _axis_right, total_pitch * pw)
		if absf(lean_lat * lw) > 0.001:
			_rotate_bone_around_skel_axis(bidx, _axis_fwd, lean_lat * lw)

	# Neck & Head pitch + directional hit flinch
	if _bone_neck >= 0:
		_rotate_bone_around_skel_axis(_bone_neck, _axis_right, total_pitch * 0.22)
		if flinch_amount > 0.02:
			_rotate_bone_around_skel_axis(_bone_neck, _axis_up, flinch_amount * flinch_dir_sign * 0.16)
	if _bone_head >= 0:
		_rotate_bone_around_skel_axis(_bone_head, _axis_right, total_pitch * 0.40)
		if flinch_amount > 0.02:
			_rotate_bone_around_skel_axis(_bone_head, _axis_fwd, flinch_amount * flinch_dir_sign * (0.26 if flinch_is_head else 0.12))

	# Upper-body weapon arm recoil & reload sway
	if _bone_arm_r >= 0 and (fire_recoil > 0.01 or absf(reload_sway) > 0.002):
		_rotate_bone_around_skel_axis(_bone_arm_r, _axis_right, fire_recoil * 0.14 + reload_sway)
	if _bone_arm_l >= 0 and absf(reload_sway) > 0.002:
		_rotate_bone_around_skel_axis(_bone_arm_l, _axis_right, -reload_sway * 1.35)


func get_debug_state() -> Dictionary:
	return {
		"clip": active_clip,
		"speed": active_speed,
		"duck_amount": duck_amount,
		"eye_yaw_deg": rad_to_deg(eye_yaw_rad),
		"goal_feet_yaw_deg": rad_to_deg(goal_feet_yaw_rad),
		"lby_delta_deg": rad_to_deg(feet_yaw_delta_rad),
		"land_dip": land_dip,
		"lean_lat_deg": rad_to_deg(lean_lat),
		"ik_pelvis_offset_m": ik_pelvis_offset_m,
		"fire_recoil": fire_recoil,
		"flinch": flinch_amount,
		"has_anim_tree": _anim_tree != null,
		"has_modifier": _modifier != null,
	}

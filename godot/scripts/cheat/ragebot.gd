class_name Ragebot
extends RefCounted

## GameSense (skeet.cc) Ragebot, Realistic AutoWall Penetration, Target Selection,
## Hitchance, Resolver, Freestanding AA, and Straight-Line Directional Auto-Strafe math.

const HITBOX_RADII_M: Dictionary = {
	"head": 0.135,
	"stomach": 0.18,
	"chest": 0.21,
	"leg": 0.12,
}

const ZONE_PRIORITY: Dictionary = {
	"head": 4,
	"stomach": 3,
	"chest": 2,
	"leg": 1,
}

static var _cycle_index: int = 0


static func compute_hitchance(total_inaccuracy: float, distance_m: float, zone: String) -> float:
	if distance_m <= 0.2:
		return 100.0
	var radius := float(HITBOX_RADII_M.get(zone, 0.16))
	var target_angle := radius / distance_m
	var boost_mult := 1.0
	match CheatConfig.accuracy_boost:
		"high":
			boost_mult = 0.88
		"medium":
			boost_mult = 0.94
		"low":
			boost_mult = 0.98
		_:
			boost_mult = 1.04
	var sigma := maxf(total_inaccuracy * 0.55 * boost_mult, 0.00015)
	var ratio := target_angle / sigma
	return clampf((1.0 - exp(-0.5 * ratio * ratio)) * 100.0, 0.0, 100.0)


static func compute_autostrafe_wish_dir(
	vel_xz: Vector3,
	yaw: float,
	move_input: Vector2,
	mouse_dx: float,
	tick_override: int = -1
) -> Vector3:
	## Straight-line directional air auto-strafe:
	## Accelerates cleanly along the player's WASD (or forward look) direction without pulling sideways!
	## Preserves perpendicular Source air-acceleration impulse so speed climbs from 250 to 320+ HU/s.
	var basis := Basis(Vector3.UP, yaw)
	var desired_dir := Vector3.ZERO
	if move_input.length_squared() > 0.01:
		desired_dir = basis * Vector3(move_input.x, 0.0, move_input.y)
		desired_dir.y = 0.0
		desired_dir = desired_dir.normalized()
	else:
		desired_dir = -basis.z
		desired_dir.y = 0.0
		desired_dir = desired_dir.normalized()

	var horiz := Vector3(vel_xz.x, 0.0, vel_xz.z)
	var speed_hu := horiz.length() * CSGOMovement.HU_PER_METER
	if speed_hu < 32.0:
		return desired_dir

	var vel_dir := horiz.normalized()
	var perp := Vector3(-vel_dir.z, 0.0, vel_dir.x)

	var side := 1.0
	var use_mouse := (CheatConfig.autostrafe_mode == "mouse" and absf(mouse_dx) > 0.25) or absf(mouse_dx) > 3.5
	if use_mouse:
		side = 1.0 if mouse_dx > 0.0 else -1.0
	else:
		# Compare velocity direction vs desired straight line: steer back whenever deviated by > 0.45 deg,
		# otherwise alternate left/right EVERY single tick so lateral drift cancels symmetrically to ~0!
		var align_perp := desired_dir.dot(perp)
		if absf(align_perp) > 0.008:
			side = 1.0 if align_perp > 0.0 else -1.0
		else:
			var tick := tick_override if tick_override >= 0 else Engine.get_physics_frames()
			side = 1.0 if (tick % 2) == 0 else -1.0

	return (perp * side).normalized()


static func compute_freestanding_yaw_rel(space: PhysicsDirectSpaceState3D, eye_pos: Vector3, base_yaw: float) -> Dictionary:
	## Probes left/right/back walls around player eye and returns {"found": bool, "yaw_rel": float} to hide head behind cover.
	var best_yaw_rel := PI
	var closest_dist := 1.65
	var found := false
	for deg_offset in [-90.0, 90.0, 135.0, -135.0, 180.0]:
		var rel := deg_to_rad(deg_offset)
		var world_yaw := base_yaw + rel
		var dir := Vector3(-sin(world_yaw), 0.0, -cos(world_yaw))
		var q := PhysicsRayQueryParameters3D.create(eye_pos, eye_pos + dir * 1.65, 1)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d := eye_pos.distance_to(hit["position"])
			if d < closest_dist:
				closest_dist = d
				best_yaw_rel = rel
				found = true
	return {"found": found, "yaw_rel": best_yaw_rel}


static func probe_wall_exit(
	space: PhysicsDirectSpaceState3D,
	hit_pos: Vector3,
	ray_dir: Vector3,
	col: Object,
	remaining_pen: float,
	pen_mod: float,
	remaining_dist_m: float
) -> Dictionary:
	## Realistic CS:GO penetration exit-face probe.
	## Rejects hollow single-sided map buildings (no close exit face) so bullets NEVER shoot across the entire map.
	var max_pen_m := CSGOMovement.hu_to_meters(remaining_pen * pen_mod * 24.0) + 0.04
	var surface_cap_m := 1.10 if pen_mod >= 0.70 else 0.58
	var probe_dist := minf(minf(max_pen_m, surface_cap_m), maxf(remaining_dist_m, 0.12))
	if probe_dist < 0.06:
		return {"ok": false}

	var probe_start := hit_pos + ray_dir * probe_dist
	var back_q := PhysicsRayQueryParameters3D.create(probe_start, hit_pos + ray_dir * 0.02, 1)
	back_q.collide_with_areas = false
	back_q.collide_with_bodies = true
	var back_hit := space.intersect_ray(back_q)

	if back_hit.is_empty():
		if col is Node and bool(col.get_meta("single_sided_fallback", false)):
			return {
				"ok": true,
				"exit_pos": hit_pos + ray_dir * 0.24,
				"exit_normal": -ray_dir,
				"thickness_hu": 10.0,
			}
		return {"ok": false}

	var exit_pos: Vector3 = back_hit["position"]
	var exit_normal: Vector3 = back_hit["normal"]
	# Require exit surface to genuinely face outward along the bullet direction (prevents hitting an unrelated inward wall)
	if exit_normal.dot(ray_dir) < 0.10:
		return {"ok": false}

	var thickness_m := hit_pos.distance_to(exit_pos)
	var thickness_hu := thickness_m * CSGOMovement.HU_PER_METER
	# Reject paper-thin / degenerate self-hits (< 1.5 HU) that aren't true 3D thickness
	if thickness_hu < 1.5 or thickness_m > surface_cap_m:
		return {"ok": false}

	return {
		"ok": true,
		"exit_pos": exit_pos,
		"exit_normal": exit_normal,
		"thickness_hu": thickness_hu,
	}


static func scan_best_target(
	space: PhysicsDirectSpaceState3D,
	eye_pos: Vector3,
	cam_forward: Vector3,
	weapon: Dictionary,
	targets: Array,
	allow_autowall: bool,
	fov_deg: float,
	min_dmg: float,
	enabled_zones: Dictionary
) -> Dictionary:
	var best := {"found": false, "score": -1e9}
	var cos_fov := cos(deg_to_rad(clampf(fov_deg, 1.0, 180.0)))
	var t_count := targets.size()
	if t_count == 0:
		return best
	var start_idx := (_cycle_index % t_count) if CheatConfig.target_selection == "cycle" else 0
	if CheatConfig.target_selection == "cycle":
		_cycle_index = (_cycle_index + 1) % maxi(t_count, 1)

	for step_i in range(t_count):
		var t: Variant = targets[(start_idx + step_i) % t_count]
		if not is_instance_valid(t) or t.get("is_dead") == true:
			continue
		var target_node := t as Node3D
		if target_node == null:
			continue

		var has_kevlar: bool = (t.get("has_kevlar") == true)
		var has_helmet: bool = (t.get("has_helmet") == true)
		var raw_hp: Variant = t.get("hp")
		var target_hp: int = int(raw_hp) if raw_hp != null else 100
		var eff_min_dmg := minf(min_dmg, float(target_hp))
		var target_in_air := false
		if t is CharacterBody3D:
			target_in_air = not (t as CharacterBody3D).is_on_floor()

		var candidate_points := _get_candidate_points(target_node, enabled_zones)
		for cp in candidate_points:
			var pt: Vector3 = cp["point"]
			var zone: String = cp["zone"]
			var is_center: bool = bool(cp.get("center", true))
			var to_pt := pt - eye_pos
			var dist_m := to_pt.length()
			if dist_m < 0.2 or dist_m > 160.0:
				continue

			var dir := to_pt / dist_m
			var dot_fov := cam_forward.dot(dir)
			if fov_deg < 179.5 and dot_fov < cos_fov:
				continue

			var sim := simulate_shot_to_point(space, eye_pos, pt, weapon, target_node, zone, has_kevlar, has_helmet, allow_autowall)
			if not bool(sim["hit"]):
				continue

			var dmg := int(sim["damage"])
			if float(dmg) < eff_min_dmg:
				continue

			var lethal_bonus := 520.0 if dmg >= target_hp else 0.0
			var prio := float(ZONE_PRIORITY.get(zone, 1)) * 25.0
			if zone != "head":
				if CheatConfig.prefer_baim:
					prio += 65.0
				if CheatConfig.baim_lethal and dmg >= target_hp:
					prio += 95.0
				if CheatConfig.baim_in_air and target_in_air:
					prio += 70.0
			if (CheatConfig.safe_point or CheatConfig.prefer_safe_point) and is_center:
				prio += 24.0
			var wb_penalty := -12.0 if bool(sim["wallbanged"]) else 0.0

			var score := 0.0
			match CheatConfig.target_selection:
				"crosshair":
					score = dot_fov * 900.0 + lethal_bonus * 0.25 + float(dmg) * 0.5 + wb_penalty
				"hitchance":
					var hc_est := compute_hitchance(float(weapon.get("inaccuracy_stand", 0.004)), dist_m, zone)
					score = hc_est * 8.0 + lethal_bonus * 0.4 + prio + wb_penalty
				"cycle":
					score = (1000.0 - float(step_i) * 120.0) + lethal_bonus * 0.4 + prio + float(dmg) + wb_penalty
				_: # "damage"
					score = lethal_bonus + prio + float(dmg) + wb_penalty - dist_m * 0.15

			if score > float(best["score"]):
				best = {
					"found": true,
					"score": score,
					"target": target_node,
					"aim_point": pt,
					"zone": zone,
					"damage": dmg,
					"wallbanged": bool(sim["wallbanged"]),
					"distance_m": dist_m,
					"resolved": CheatConfig.resolver_enabled and (t.get("aa_active") == true),
				}

	return best


static func simulate_shot_to_point(
	space: PhysicsDirectSpaceState3D,
	eye_pos: Vector3,
	target_point: Vector3,
	weapon: Dictionary,
	target_node: Node3D,
	zone: String,
	has_kevlar: bool,
	has_helmet: bool,
	allow_autowall: bool
) -> Dictionary:
	var to_target := target_point - eye_pos
	var total_dist_m := to_target.length()
	if total_dist_m < 0.05:
		return {"hit": false}
	var ray_dir := to_target / total_dist_m

	var current_origin := eye_pos
	var remaining_dist_m := total_dist_m + 0.05
	var remaining_pen := float(weapon["penetration"])
	var dmg_mult := 1.0
	var wallbanged := false
	var pen_count := 0

	for _step in range(3):
		var q := PhysicsRayQueryParameters3D.create(current_origin, current_origin + ray_dir * remaining_dist_m, 1)
		q.collide_with_areas = false
		q.collide_with_bodies = true
		var hit := space.intersect_ray(q)

		if hit.is_empty() or eye_pos.distance_to(hit["position"]) >= total_dist_m - 0.18:
			var dist_hu := total_dist_m * CSGOMovement.HU_PER_METER
			var dmg := Ballistics.compute_hitbox_damage(weapon, zone, dist_hu, has_kevlar, has_helmet, dmg_mult)
			return {"hit": dmg > 0, "damage": dmg, "wallbanged": wallbanged}

		if not allow_autowall or pen_count >= 2:
			return {"hit": false}

		var hit_pos: Vector3 = hit["position"]
		var col: Object = hit["collider"]
		if col == target_node:
			var dist_hu := total_dist_m * CSGOMovement.HU_PER_METER
			var dmg := Ballistics.compute_hitbox_damage(weapon, zone, dist_hu, has_kevlar, has_helmet, dmg_mult)
			return {"hit": dmg > 0, "damage": dmg, "wallbanged": wallbanged}

		var pen_mod := float(col.get_meta("penetration_modifier", 0.0)) if col is Node else 0.0
		var dmg_loss_hu := float(col.get_meta("damage_reduction_per_hu", 0.022)) if col is Node else 0.022
		if pen_mod <= 0.0 or remaining_pen <= 0.05:
			return {"hit": false}

		var dist_left := maxf(total_dist_m - eye_pos.distance_to(hit_pos), 0.15)
		var exit_info := probe_wall_exit(space, hit_pos, ray_dir, col, remaining_pen, pen_mod, dist_left)
		if not bool(exit_info.get("ok", false)):
			return {"hit": false}

		var exit_pos: Vector3 = exit_info["exit_pos"]
		var thickness_hu: float = float(exit_info["thickness_hu"])

		var pen_res := Ballistics.compute_wallbang_attenuation(remaining_pen, thickness_hu, pen_mod, dmg_loss_hu)
		if not bool(pen_res["penetrated"]):
			return {"hit": false}

		wallbanged = true
		pen_count += 1
		dmg_mult *= float(pen_res["damage_mult"])
		remaining_pen = float(pen_res["remaining_pen"])

		var traveled := current_origin.distance_to(exit_pos) + 0.04
		remaining_dist_m = maxf(remaining_dist_m - traveled, 0.05)
		current_origin = exit_pos + ray_dir * 0.04

	return {"hit": false}


static func _get_candidate_points(target: Node3D, enabled_zones: Dictionary) -> Array[Dictionary]:
	var pts: Array[Dictionary] = []
	var base := target.global_position
	var basis := target.global_transform.basis
	var right := basis.x.normalized()
	var crouching: bool = (target.get("_is_crouching") == true) or (target.get("is_crouching") == true)
	var h_scale := 0.74 if crouching else 1.0
	var hs := clampf(CheatConfig.head_scale, 0.2, 1.0)
	var bs := clampf(CheatConfig.body_scale, 0.2, 1.0)
	var force_sp := CheatConfig.safe_point

	if bool(enabled_zones.get("head", true)):
		var hc := base + Vector3(0.0, 1.63 * h_scale, 0.0)
		pts.append({"zone": "head", "point": hc, "center": true})
		if not force_sp:
			pts.append({"zone": "head", "point": hc + right * (0.095 * hs), "center": false})
			pts.append({"zone": "head", "point": hc - right * (0.095 * hs), "center": false})
	if bool(enabled_zones.get("stomach", true)):
		var sc := base + Vector3(0.0, 0.96 * h_scale, 0.0)
		pts.append({"zone": "stomach", "point": sc, "center": true})
		if not force_sp:
			pts.append({"zone": "stomach", "point": sc + right * (0.14 * bs), "center": false})
			pts.append({"zone": "stomach", "point": sc - right * (0.14 * bs), "center": false})
	if bool(enabled_zones.get("chest", true)):
		var cc := base + Vector3(0.0, 1.28 * h_scale, 0.0)
		pts.append({"zone": "chest", "point": cc, "center": true})
		if not force_sp:
			pts.append({"zone": "chest", "point": cc + right * (0.15 * bs), "center": false})
			pts.append({"zone": "chest", "point": cc - right * (0.15 * bs), "center": false})
	if bool(enabled_zones.get("leg", false)):
		pts.append({"zone": "leg", "point": base + Vector3(0.0, 0.44 * h_scale, 0.0) + right * 0.11, "center": true})
		pts.append({"zone": "leg", "point": base + Vector3(0.0, 0.44 * h_scale, 0.0) - right * 0.11, "center": true})
	return pts

class_name Ballistics
extends RefCounted

## Authentic CS:GO Source Engine ballistics:
## - Dual-vector polar spread (base_spread + dynamic inaccuracy) matching CWeaponCSBaseGun::FireBullet
## - Deterministic 2D spray patterns + spring-damped aim_punch * weapon_recoil_scale (2.0)
## - Non-linear movement inaccuracy curve, landing inaccuracy, crouch reduction, and wallbang math.

const HITBOX_MULTIPLIERS: Dictionary = {
	"head": 4.0,
	"chest": 1.0,
	"stomach": 1.25,
	"arm": 1.0,
	"leg": 0.75,
}

const ACCURATE_SPEED_THRESHOLD_RATIO: float = 0.34
const MAX_RANGE_HU: float = 8192.0
const RECOIL_SCALE: float = 2.0 # CS:GO weapon_recoil_scale = 2.0


static func compute_inaccuracy(
	weapon: Dictionary,
	horiz_speed_hu: float,
	vert_speed_hu: float,
	on_ground: bool,
	is_crouching: bool,
	is_scoped: bool,
	fire_inaccuracy: float,
	is_secondary_fan: bool = false,
	land_inaccuracy: float = 0.0
) -> float:
	if weapon.get("is_melee", false):
		return 0.0

	var base_inacc: float = float(weapon["inaccuracy_crouch"]) if is_crouching else float(weapon["inaccuracy_stand"])

	if is_secondary_fan and bool(weapon.get("has_cock_fire", false)):
		base_inacc = float(weapon["inaccuracy_fan"])
	elif bool(weapon.get("is_sniper", false)) and not is_scoped:
		base_inacc += float(weapon["inaccuracy_unscoped"])

	var ref_max_speed: float = float(weapon["scoped_speed_hu"]) if is_scoped else float(weapon["max_speed_hu"])
	var accurate_limit := ref_max_speed * ACCURATE_SPEED_THRESHOLD_RATIO

	if not on_ground:
		# Realistic CS:GO airborne inaccuracy: shooting in mid-air always carries heavy jump/fall spread
		# (no pinpoint jump-apex laser for SSG 08 or any rifle/pistol), plus horizontal air-speed penalty.
		var vert_factor := clampf(absf(vert_speed_hu) / 260.0, 0.45, 1.45)
		base_inacc += float(weapon["inaccuracy_air"]) * (0.78 + 0.50 * vert_factor)
		if horiz_speed_hu > accurate_limit:
			var air_excess := clampf((horiz_speed_hu - accurate_limit) / maxf(ref_max_speed - accurate_limit, 1.0), 0.0, 1.35)
			base_inacc += float(weapon["inaccuracy_move"]) * 0.65 * pow(air_excess, 1.4)
	elif horiz_speed_hu > accurate_limit:
		# Authentic CS:GO non-linear movement spread curve: ramps sharply above 34% max speed
		var excess_ratio := clampf((horiz_speed_hu - accurate_limit) / maxf(ref_max_speed - accurate_limit, 1.0), 0.0, 1.35)
		base_inacc += float(weapon["inaccuracy_move"]) * pow(excess_ratio, 1.65)

	return base_inacc + fire_inaccuracy + maxf(land_inaccuracy, 0.0)


static func decay_fire_inaccuracy(current_inaccuracy: float, weapon: Dictionary, is_crouching: bool, dt: float) -> float:
	if current_inaccuracy <= 0.0:
		return 0.0
	var recovery_time: float = float(weapon["recovery_time_crouch"]) if is_crouching else float(weapon["recovery_time_stand"])
	recovery_time = maxf(recovery_time, 0.05)
	# Source Engine exponential decay (~90% recovery at recovery_time)
	var factor := exp(-2.302585 * dt / recovery_time)
	var decayed := current_inaccuracy * factor
	return 0.0 if decayed < 0.00008 else decayed


static func get_recoil_kick(weapon: Dictionary, shot_index: int, is_crouching: bool, is_secondary_fan: bool, rng: RandomNumberGenerator) -> Vector2:
	## Returns per-shot aim_punch delta in degrees: Vector2(pitch_up_deg, yaw_right_deg).
	var crouch_mult := 0.80 if is_crouching else 1.0
	if is_secondary_fan and bool(weapon.get("has_cock_fire", false)):
		var fp := float(weapon.get("fan_recoil_pitch", 3.4))
		var fy := float(weapon.get("fan_recoil_yaw_max", 1.6))
		return Vector2(fp * rng.randf_range(0.85, 1.15), rng.randf_range(-fy, fy)) * crouch_mult

	var pattern: Array = weapon.get("recoil_pattern", [])
	if not pattern.is_empty():
		var idx := clampi(shot_index, 0, pattern.size() - 1)
		var step: Vector2 = pattern[idx]
		# Tiny micro-variance like CS:GO recoil variance while preserving exact spray shape
		var jitter_p := rng.randf_range(0.95, 1.05)
		var jitter_y := rng.randf_range(-0.06, 0.06)
		return Vector2(step.x * jitter_p, step.y + jitter_y) * crouch_mult

	var pitch_k := float(weapon.get("recoil_pitch", 2.0))
	var yaw_k := float(weapon.get("recoil_yaw_max", 0.35))
	return Vector2(pitch_k, rng.randf_range(-yaw_k, yaw_k)) * crouch_mult


static func step_aim_punch(punch: Vector2, punch_vel: Vector2, dt: float) -> Array:
	## Authentic CS:GO spring-damped DecayAimPunchAngle:
	## Returns [new_punch: Vector2, new_punch_vel: Vector2].
	var damping := 10.5
	var spring_k := 52.0
	var acc := -punch * spring_k - punch_vel * damping
	var new_vel := punch_vel + acc * dt
	var new_punch := punch + new_vel * dt
	# Prevent overshoot below zero on pitch & clamp tiny residuals
	if new_punch.x < 0.0 and punch.x >= 0.0:
		new_punch.x = 0.0
		new_vel.x = 0.0
	if new_punch.length() < 0.008 and new_vel.length() < 0.04:
		new_punch = Vector2.ZERO
		new_vel = Vector2.ZERO
	return [new_punch, new_vel]


static func apply_csgo_spread_and_recoil(
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	base_spread: float,
	inaccuracy: float,
	aim_punch_deg: Vector2,
	rcs_ratio: float,
	rng: RandomNumberGenerator
) -> Vector3:
	## Authentic CS:GO FireBullet calculation:
	## 1. Rotate bullet direction by aim_punch * weapon_recoil_scale (2.0) * (1 - rcs_ratio)
	## 2. Add two independent polar spread disks: base_spread + inaccuracy
	var eff_mult := RECOIL_SCALE * clampf(1.0 - rcs_ratio, 0.0, 1.0)
	var pitch_rad := deg_to_rad(aim_punch_deg.x * eff_mult)
	var yaw_rad := deg_to_rad(aim_punch_deg.y * eff_mult)

	# Pitch up (+up), yaw right (+right)
	var dir := (forward + up * tan(clampf(pitch_rad, -0.7, 0.7)) + right * tan(clampf(yaw_rad, -0.7, 0.7))).normalized()

	var total_check := base_spread + inaccuracy
	if total_check <= 0.00001:
		return dir

	# Dual-polar spread: r1 in [0, base_spread], r2 distributed realistically across the cone
	# (pow(..., 0.62) prevents shots from unnaturally clustering on the dead-center crosshair while airborne/moving).
	var t1 := rng.randf() * TAU
	var r1 := pow(rng.randf(), 0.72) * maxf(base_spread, 0.0)
	var t2 := rng.randf() * TAU
	var r2 := pow(rng.randf(), 0.62) * maxf(inaccuracy, 0.0)
	var ox := cos(t1) * r1 + cos(t2) * r2
	var oy := sin(t1) * r1 + sin(t2) * r2

	return (dir + right * ox + up * oy).normalized()


static func apply_spread_to_direction(forward: Vector3, right: Vector3, up: Vector3, total_inaccuracy: float, rng: RandomNumberGenerator) -> Vector3:
	return apply_csgo_spread_and_recoil(forward, right, up, total_inaccuracy * 0.15, total_inaccuracy * 0.85, Vector2.ZERO, 1.0, rng)


static func compute_hitbox_damage(
	weapon: Dictionary,
	hit_zone: String,
	distance_hu: float,
	has_kevlar: bool,
	has_helmet: bool,
	wallbang_mult: float = 1.0
) -> int:
	var base_dmg: float = float(weapon["base_damage"])
	var range_mod: float = float(weapon["range_modifier"])
	var zone_mult: float = float(HITBOX_MULTIPLIERS.get(hit_zone, 1.0))

	var dmg := base_dmg * pow(range_mod, distance_hu / 500.0)
	dmg *= zone_mult
	dmg *= clampf(wallbang_mult, 0.0, 1.0)

	if dmg <= 0.0:
		return 0

	var armored := false
	if hit_zone == "head":
		armored = has_helmet
	elif hit_zone == "chest" or hit_zone == "stomach" or hit_zone == "arm":
		armored = has_kevlar
	elif hit_zone == "leg":
		armored = false

	if armored:
		var armor_pen: float = clampf(float(weapon["armor_ratio"]) * 0.5, 0.0, 1.0)
		dmg *= armor_pen

	return int(floor(dmg))


static func compute_wallbang_attenuation(
	penetration_power: float,
	wall_thickness_hu: float,
	material_pen_modifier: float,
	damage_reduction_per_hu: float
) -> Dictionary:
	## Returns {"penetrated": bool, "damage_mult": float, "remaining_pen": float}
	if penetration_power <= 0.0 or material_pen_modifier <= 0.0:
		return {"penetrated": false, "damage_mult": 0.0, "remaining_pen": 0.0}

	var max_thickness_hu := penetration_power * material_pen_modifier * 24.0
	if wall_thickness_hu > max_thickness_hu:
		return {"penetrated": false, "damage_mult": 0.0, "remaining_pen": 0.0}

	var dmg_loss := clampf((wall_thickness_hu / maxf(max_thickness_hu, 1.0)) * 0.62 + wall_thickness_hu * damage_reduction_per_hu, 0.05, 0.92)
	var remaining := maxf(penetration_power - (wall_thickness_hu / maxf(material_pen_modifier * 24.0, 1.0)) * penetration_power, 0.0)
	return {
		"penetrated": true,
		"damage_mult": 1.0 - dmg_loss,
		"remaining_pen": remaining,
	}

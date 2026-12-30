class_name CSGOMovement
extends RefCounted

## CS:GO Legacy (64-tick) Source-style movement math.
## Scale: 40 Hammer Units (HU) = 1.0 meter (player height 72 HU = 1.80 m, eye 64 HU = 1.60 m).

const TICK_RATE: int = 64
const TICK_DT: float = 1.0 / 64.0
const HU_PER_METER: float = 40.0

const SV_ACCELERATE: float = 5.5
const SV_FRICTION: float = 5.2
const SV_STOPSPEED: float = 80.0
const SV_AIRACCELERATE: float = 12.0
const AIR_WISH_CAP_HU: float = 30.0
const SV_GRAVITY_HU: float = 800.0
const JUMP_VELOCITY_HU: float = 301.993

const STAND_HEIGHT_M: float = 72.0 / HU_PER_METER
const CROUCH_HEIGHT_M: float = 54.0 / HU_PER_METER
const STAND_EYE_M: float = 64.0 / HU_PER_METER
const CROUCH_EYE_M: float = 46.0 / HU_PER_METER
const WALK_SPEED_MULT: float = 0.52
const CROUCH_SPEED_MULT: float = 0.34


static func meters_to_hu(meters: float) -> float:
	return meters * HU_PER_METER


static func hu_to_meters(hu: float) -> float:
	return hu / HU_PER_METER


static func vec_meters_to_hu(v: Vector3) -> Vector3:
	return v * HU_PER_METER


static func vec_hu_to_meters(v: Vector3) -> Vector3:
	return v / HU_PER_METER


static func get_effective_max_speed_hu(weapon_max_speed_hu: float, is_walking: bool, is_crouching: bool) -> float:
	if is_crouching:
		return weapon_max_speed_hu * CROUCH_SPEED_MULT
	if is_walking:
		return weapon_max_speed_hu * WALK_SPEED_MULT
	return weapon_max_speed_hu


static func apply_friction_hu(vel_hu: Vector3, dt: float, friction: float = SV_FRICTION, stopspeed: float = SV_STOPSPEED) -> Vector3:
	var horiz := Vector2(vel_hu.x, vel_hu.z)
	var speed := horiz.length()
	if speed < 0.1:
		return Vector3(0.0, vel_hu.y, 0.0)

	var control := stopspeed if speed < stopspeed else speed
	var drop := control * friction * dt
	var new_speed := maxf(speed - drop, 0.0)
	if new_speed != speed:
		horiz *= new_speed / speed
	return Vector3(horiz.x, vel_hu.y, horiz.y)


static func accelerate_hu(vel_hu: Vector3, wish_dir: Vector3, wish_speed_hu: float, accel: float, dt: float) -> Vector3:
	var dir_xz := Vector3(wish_dir.x, 0.0, wish_dir.z)
	if dir_xz.length_squared() < 0.0001 or wish_speed_hu <= 0.0:
		return vel_hu
	dir_xz = dir_xz.normalized()

	var current_speed := vel_hu.x * dir_xz.x + vel_hu.z * dir_xz.z
	var add_speed := wish_speed_hu - current_speed
	if add_speed <= 0.0:
		return vel_hu

	var accel_speed := accel * wish_speed_hu * dt
	if accel_speed > add_speed:
		accel_speed = add_speed

	return Vector3(
		vel_hu.x + accel_speed * dir_xz.x,
		vel_hu.y,
		vel_hu.z + accel_speed * dir_xz.z
	)


static func air_accelerate_hu(vel_hu: Vector3, wish_dir: Vector3, wish_speed_hu: float, air_accel: float, dt: float) -> Vector3:
	var dir_xz := Vector3(wish_dir.x, 0.0, wish_dir.z)
	if dir_xz.length_squared() < 0.0001 or wish_speed_hu <= 0.0:
		return vel_hu
	dir_xz = dir_xz.normalized()

	var wish_spd := minf(wish_speed_hu, AIR_WISH_CAP_HU)
	var current_speed := vel_hu.x * dir_xz.x + vel_hu.z * dir_xz.z
	var add_speed := wish_spd - current_speed
	if add_speed <= 0.0:
		return vel_hu

	var accel_speed := air_accel * wish_speed_hu * dt
	if accel_speed > add_speed:
		accel_speed = add_speed

	return Vector3(
		vel_hu.x + accel_speed * dir_xz.x,
		vel_hu.y,
		vel_hu.z + accel_speed * dir_xz.z
	)


static func step_velocity_hu(
	vel_hu: Vector3,
	wish_dir: Vector3,
	max_speed_hu: float,
	on_ground: bool,
	jump_pressed: bool,
	dt: float
) -> Vector3:
	var v := vel_hu
	if on_ground:
		v = apply_friction_hu(v, dt)
		v = accelerate_hu(v, wish_dir, max_speed_hu, SV_ACCELERATE, dt)
		if jump_pressed:
			v.y = JUMP_VELOCITY_HU
		else:
			v.y = 0.0
	else:
		v = air_accelerate_hu(v, wish_dir, max_speed_hu, SV_AIRACCELERATE, dt)
		v.y -= SV_GRAVITY_HU * dt
	return v

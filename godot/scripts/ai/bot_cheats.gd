class_name BotCheatEngine
extends RefCounted

## Modular Per-Bot HvH Cheat Engine Architecture (Stage 3).
## Each CS:GO HvH cheat (GameSense, Neverlose, Fatality, Onetap, Pandora, Aimware, Nixware, Legendware)
## is implemented as its own dedicated subclass with genuinely different resolver algorithms,
## multipoint scanning, hitchance/mindmg rules, autostop precision, tickbase exploits, and Anti-Aim.

const CHEAT_ORDER: Array[String] = [
	"gamesense",
	"neverlose",
	"fatality",
	"primordial",
	"onetap",
	"pandora",
	"aimware",
	"nixware",
	"legendware",
]

var cheat_id: String = "gamesense"
var cheat_name: String = "GameSense"
var cheat_tag: String = "SKEET"
var clantag: String = "[gamesense]"
var tier: String = "S"
var skin_id: String = "dragon_lore"
var tracer_color: Color = Color(0.584, 0.85, 0.08)

# Core tuning (subclasses override both properties AND algorithm methods!)
var aa_pitch: String = "down"
var aa_yaw: String = "jitter"
var aa_jitter_range: float = 74.0
var aa_spin_speed: float = 14.0
var desync_amt: float = 54.0
var fakelag_limit: int = 8

var dt_enabled: bool = true
var dt_mode: String = "offensive"
var dt_recharge_rate: float = 1.75
var hide_shots: bool = false
var jump_scout: bool = false
var auto_peek: bool = true
var fake_duck: bool = true
var bhop: bool = true
var slow_walk: bool = false
var autowall: bool = true

var min_damage: int = 40
var head_bias: float = 0.72
var prefer_baim: bool = false
var autostop_threshold_hu: float = 38.0
var autostop_strength: float = 1.0
var spread_mult: float = 1.0
var reaction_mult: float = 0.90
var aggression: float = 0.84
var hold_min: float = 0.14
var hold_max: float = 0.55

# Live resolver telemetry (per-target miss memory & desync side tracking)
var last_resolver_mode: String = "init"
var missed_shots_total: int = 0
var resolved_shots_total: int = 0
var _target_misses: Dictionary = {} # target_instance_id -> int
var _target_resolved_side: Dictionary = {} # target_instance_id -> float (-1/+1)
var _aa_phase: float = 0.0
var _fakelag_counter: int = 0
var _aa_rand_pitch: float = -89.0
var _aa_rand_yaw: float = 0.0


static func create_for_index(idx: int) -> BotCheatEngine:
	var cid := CHEAT_ORDER[posmod(idx, CHEAT_ORDER.size())]
	return create_by_id(cid)


static func create_by_id(cid: String) -> BotCheatEngine:
	match cid.to_lower():
		"gamesense", "skeet":
			return GameSenseCheat.new()
		"neverlose", "nl":
			return NeverloseCheat.new()
		"fatality", "ft":
			return FatalityCheat.new()
		"primordial", "prim":
			return PrimordialCheat.new()
		"onetap", "ot":
			return OnetapCheat.new()
		"pandora", "pand":
			return PandoraCheat.new()
		"aimware", "aw":
			return AimwareCheat.new()
		"nixware", "nix":
			return NixwareCheat.new()
		"legendware", "lw":
			return LegendwareCheat.new()
		_:
			return GameSenseCheat.new()


func reset_round() -> void:
	_target_misses.clear()
	_target_resolved_side.clear()
	last_resolver_mode = "ready"


func get_misses_on(target: Object) -> int:
	if target == null:
		return 0
	return int(_target_misses.get(target.get_instance_id(), 0))


func record_shot_outcome(target: Object, hit: bool) -> void:
	if target == null:
		return
	var tid := target.get_instance_id()
	if hit:
		resolved_shots_total += 1
		_target_misses[tid] = maxi(int(_target_misses.get(tid, 0)) - 1, 0)
	else:
		missed_shots_total += 1
		var m := int(_target_misses.get(tid, 0)) + 1
		_target_misses[tid] = m
		var prev_side := float(_target_resolved_side.get(tid, 1.0))
		_target_resolved_side[tid] = -prev_side


func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
	## Subclasses implement distinct HvH resolver math!
	## Returns: { "resolved": bool, "mode": String, "inacc_mult": float, "force_baim": bool }
	var misses := get_misses_on(target)
	if not target_has_aa:
		last_resolver_mode = "no_aa"
		return {"resolved": true, "mode": "no_aa", "inacc_mult": spread_mult, "force_baim": false}
	var base_prob := clampf(0.62 - (target_desync_deg / 58.0) * 0.22 + float(misses) * 0.14, 0.20, 0.92)
	var ok := rng.randf() < base_prob
	last_resolver_mode = "brute_%d" % misses
	return {"resolved": ok, "mode": last_resolver_mode, "inacc_mult": spread_mult * (1.0 if ok else 1.85), "force_baim": misses >= 2}


func get_multipoint_offsets(zone: String) -> Array[Vector3]:
	## Returns local offsets around hitbox center for multipoint scanning.
	if zone == "head":
		return [Vector3.ZERO, Vector3(0.08, 0.0, 0.0), Vector3(-0.08, 0.0, 0.0)]
	return [Vector3.ZERO]


func select_target_zone(target: Object, weapon: Dictionary, rng: RandomNumberGenerator, resolver_res: Dictionary) -> String:
	var target_hp := int(target.get("hp")) if target != null and target.get("hp") != null else 100
	var base_dmg := float(weapon.get("damage", 36.0))
	if bool(resolver_res.get("force_baim", false)) or prefer_baim:
		return "stomach" if rng.randf() < 0.62 else "chest"
	# Lethal body-aim logic when 1 body shot kills
	if target_hp <= int(base_dmg * 0.92):
		return "stomach"
	if rng.randf() < head_bias:
		return "head"
	return "stomach" if rng.randf() < 0.48 else "chest"


func get_effective_min_damage(target: Object, weapon: Dictionary) -> int:
	var target_hp := int(target.get("hp")) if target != null and target.get("hp") != null else 100
	var md := min_damage
	if String(weapon.get("id", "")) == "awp":
		md = maxi(md, 75)
	return mini(md, maxi(target_hp + 2, 12))


func should_fire_now(horiz_speed_hu: float, weapon_id: String, in_air: bool, _at_jump_apex: bool) -> bool:
	if in_air:
		return false
	if weapon_id == "r8":
		return true
	return horiz_speed_hu <= autostop_threshold_hu


func compute_autostop_wish(velocity: Vector3, right: Vector3, strafe_dir: float, fire_cooldown: float) -> Vector3:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var spd_hu := horiz.length() * CSGOMovement.HU_PER_METER
	if fire_cooldown <= 0.14 and spd_hu > autostop_threshold_hu * 0.72:
		return -horiz.normalized() * autostop_strength
	return right * strafe_dir


func step_anti_aim(delta: float, base_yaw: float, rng: RandomNumberGenerator, enemy_dir_world: Vector3 = Vector3.ZERO) -> Dictionary:
	## Returns { "visual_yaw": float, "pitch_rad": float, "desync_deg": float, "aa_short": String }
	var fl_lim := clampi(fakelag_limit, 1, 14)
	_aa_phase = wrapf(_aa_phase + delta * aa_spin_speed, -PI, PI)
	_fakelag_counter = (_fakelag_counter + 1) % fl_lim
	if _fakelag_counter == 0:
		_aa_rand_pitch = rng.randf_range(-89.0, 89.0)
		_aa_rand_yaw = rng.randf_range(-deg_to_rad(aa_jitter_range) * 0.5, deg_to_rad(aa_jitter_range) * 0.5)

	var jitter_sign := 1.0 if ((Engine.get_physics_frames() / 2) % 2) == 0 else -1.0
	var j_rad := deg_to_rad(aa_jitter_range)
	var at_target_yaw := base_yaw
	if enemy_dir_world.length_squared() > 0.01:
		at_target_yaw = atan2(-enemy_dir_world.x, -enemy_dir_world.z)

	var rel_yaw := PI
	match aa_yaw:
		"spin":
			rel_yaw = _aa_phase
		"jitter":
			rel_yaw = PI + j_rad * 0.5 * jitter_sign
		"side_l":
			rel_yaw = PI * 0.5 + j_rad * 0.25 * jitter_sign
		"side_r":
			rel_yaw = -PI * 0.5 + j_rad * 0.25 * jitter_sign
		"random":
			rel_yaw = PI + _aa_rand_yaw
		_:
			rel_yaw = PI + sin(_aa_phase * 0.5) * j_rad * 0.3

	var pitch_deg := -89.0
	match aa_pitch:
		"up":
			pitch_deg = 89.0
		"zero":
			pitch_deg = 0.0
		"random":
			pitch_deg = _aa_rand_pitch
		_:
			pitch_deg = -89.0

	var aa_short := "SPIN" if aa_yaw == "spin" else ("JIT" if aa_yaw == "jitter" else ("RND" if aa_yaw == "random" else ("LEGIT" if aa_pitch == "zero" else "BACK")))
	return {
		"visual_yaw": wrapf(at_target_yaw + rel_yaw, -PI, PI),
		"pitch_rad": deg_to_rad(pitch_deg),
		"desync_deg": desync_amt,
		"aa_short": aa_short,
	}


func get_esp_flags(weapon_id: String, bots_hvh: bool) -> Array[String]:
	var flags: Array[String] = [cheat_tag]
	if bots_hvh:
		var aa_short := "SPIN" if aa_yaw == "spin" else ("JIT" if aa_yaw == "jitter" else ("RND" if aa_yaw == "random" else ("LEGIT" if aa_pitch == "zero" else "BACK")))
		flags.append("AA:" + aa_short)
		if dt_enabled:
			flags.append("DT")
		if fake_duck:
			flags.append("FD")
		if jump_scout and weapon_id == "ssg08":
			flags.append("JS")
		flags.append("FL:%d" % fakelag_limit)
		if last_resolver_mode != "" and last_resolver_mode != "init" and last_resolver_mode != "ready":
			flags.append("R:" + last_resolver_mode.to_upper().substr(0, 6))
	return flags


func to_profile_dict() -> Dictionary:
	return {
		"cheat_id": cheat_id,
		"cheat_name": cheat_name,
		"cheat_tag": cheat_tag,
		"clantag": clantag,
		"tier": tier,
		"aa_pitch": aa_pitch,
		"aa_yaw": aa_yaw,
		"aa_jitter_range": aa_jitter_range,
		"aa_spin_speed": aa_spin_speed,
		"desync_amt": desync_amt,
		"dt_enabled": dt_enabled,
		"dt_mode": dt_mode,
		"fakelag_limit": fakelag_limit,
		"autowall": autowall,
		"min_damage": min_damage,
		"head_bias": head_bias,
		"prefer_baim": prefer_baim,
		"jump_scout": jump_scout,
		"bhop": bhop,
		"slow_walk": slow_walk,
		"hold_min": hold_min,
		"hold_max": hold_max,
		"aggression": aggression,
		"reaction_mult": reaction_mult,
		"skin": skin_id,
		"tracer_color": tracer_color,
	}


# ==============================================================================
# 1. GAMESENSE (SKEET) — Tier S: AnimLayer + Freestanding Resolver, Full Multipoint, Offensive DT + HideShots
# ==============================================================================
class GameSenseCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "gamesense"
		cheat_name = "GameSense"
		cheat_tag = "SKEET"
		clantag = "[gamesense]"
		tier = "S"
		skin_id = "dragon_lore"
		tracer_color = Color(0.584, 0.85, 0.08)
		aa_pitch = "down"
		aa_yaw = "jitter"
		aa_jitter_range = 74.0
		aa_spin_speed = 15.0
		desync_amt = 56.0
		fakelag_limit = 9
		dt_enabled = true
		dt_mode = "offensive"
		dt_recharge_rate = 1.90
		hide_shots = true
		jump_scout = false
		auto_peek = true
		fake_duck = true
		bhop = true
		autowall = true
		min_damage = 42
		head_bias = 0.78
		autostop_threshold_hu = 32.0
		autostop_strength = 1.15
		spread_mult = 0.82
		reaction_mult = 0.82
		aggression = 0.86
		hold_min = 0.14
		hold_max = 0.50

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "anim_ok"
			return {"resolved": true, "mode": "anim_ok", "inacc_mult": spread_mult, "force_baim": false}
		# 3-stage AnimLayer + Freestanding + Memory inversion
		var prob := 0.80 - (target_desync_deg / 58.0) * 0.08
		var mode := "anim"
		if misses == 1:
			prob = 0.89
			mode = "fs_inv"
		elif misses >= 2:
			prob = 0.94
			mode = "mem_lk"
		var ok := rng.randf() < clampf(prob, 0.40, 0.96)
		last_resolver_mode = mode
		return {"resolved": ok, "mode": mode, "inacc_mult": spread_mult * (0.95 if ok else 1.45), "force_baim": misses >= 2}

	func get_multipoint_offsets(zone: String) -> Array[Vector3]:
		if zone == "head":
			return [Vector3.ZERO, Vector3(0.10, 0.02, 0.0), Vector3(-0.10, 0.02, 0.0), Vector3(0.0, 0.08, 0.0)]
		return [Vector3.ZERO, Vector3(0.12, 0.0, 0.0), Vector3(-0.12, 0.0, 0.0)]


# ==============================================================================
# 2. NEVERLOSE (NL) — Tier S: Defensive DT Peek, Predictive Delta Resolver, Spin/Switch AA
# ==============================================================================
class NeverloseCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "neverlose"
		cheat_name = "Neverlose"
		cheat_tag = "NL"
		clantag = "[neverlose]"
		tier = "S"
		skin_id = "doppler_sapphire"
		tracer_color = Color(0.20, 0.82, 1.0)
		aa_pitch = "down"
		aa_yaw = "spin"
		aa_jitter_range = 52.0
		aa_spin_speed = 24.0
		desync_amt = 52.0
		fakelag_limit = 11
		dt_enabled = true
		dt_mode = "defensive"
		dt_recharge_rate = 2.08
		hide_shots = false
		jump_scout = true
		auto_peek = true
		fake_duck = true
		bhop = true
		autowall = true
		min_damage = 38
		head_bias = 0.74
		autostop_threshold_hu = 36.0
		autostop_strength = 1.12
		spread_mult = 0.86
		reaction_mult = 0.80
		aggression = 0.92
		hold_min = 0.10
		hold_max = 0.40

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "pred"
			return {"resolved": true, "mode": "pred", "inacc_mult": spread_mult, "force_baim": false}
		var prob := 0.78 - (target_desync_deg / 58.0) * 0.10 + float(misses) * 0.11
		var mode := "pred_d" if misses == 0 else ("flip" if misses == 1 else "safe")
		var ok := rng.randf() < clampf(prob, 0.35, 0.94)
		last_resolver_mode = mode
		return {"resolved": ok, "mode": mode, "inacc_mult": spread_mult * (0.98 if ok else 1.50), "force_baim": misses >= 3}

	func step_anti_aim(delta: float, base_yaw: float, rng: RandomNumberGenerator, enemy_dir_world: Vector3 = Vector3.ZERO) -> Dictionary:
		var res := super.step_anti_aim(delta, base_yaw, rng, enemy_dir_world)
		# Defensive DT tickbase shift breaks pitch for 2 ticks every 14 frames
		if dt_enabled and (Engine.get_physics_frames() % 14) < 2:
			res["pitch_rad"] = deg_to_rad(32.0)
			res["aa_short"] = "DEF-DT"
		return res


# ==============================================================================
# 3. FATALITY (FT) — Tier A+: Head-Focused Sniper/Scout Resolver, Strict Autostop, Max 58° Desync
# ==============================================================================
class FatalityCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "fatality"
		cheat_name = "Fatality"
		cheat_tag = "FT"
		clantag = "[fatality]"
		tier = "A+"
		skin_id = "fade"
		tracer_color = Color(0.98, 0.24, 0.62)
		aa_pitch = "down"
		aa_yaw = "backward"
		aa_jitter_range = 34.0
		aa_spin_speed = 11.0
		desync_amt = 58.0
		fakelag_limit = 12
		dt_enabled = true
		dt_mode = "offensive"
		dt_recharge_rate = 1.65
		jump_scout = true
		auto_peek = true
		fake_duck = true
		bhop = true
		autowall = true
		min_damage = 64
		head_bias = 0.88
		autostop_threshold_hu = 26.0
		autostop_strength = 1.18
		spread_mult = 0.84
		reaction_mult = 0.85
		aggression = 0.78
		hold_min = 0.18
		hold_max = 0.62

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "head"
			return {"resolved": true, "mode": "head", "inacc_mult": spread_mult, "force_baim": false}
		var prob := 0.75 - (target_desync_deg / 58.0) * 0.12 + float(misses) * 0.12
		var mode := "low_d" if misses == 0 else "opp_m"
		var ok := rng.randf() < clampf(prob, 0.35, 0.92)
		last_resolver_mode = mode
		return {"resolved": ok, "mode": mode, "inacc_mult": spread_mult * (0.95 if ok else 1.55), "force_baim": false}


# ==============================================================================
# 4. ONETAP (OT) — Tier A: Wide Center Jitter, Ultra-Aggressive Offensive DT, Fast Baim on <55 HP
# ==============================================================================
class OnetapCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "onetap"
		cheat_name = "Onetap"
		cheat_tag = "OT"
		clantag = "[onetap]"
		tier = "A"
		skin_id = "asiimov"
		tracer_color = Color(1.0, 0.56, 0.14)
		aa_pitch = "down"
		aa_yaw = "jitter"
		aa_jitter_range = 98.0
		aa_spin_speed = 18.0
		desync_amt = 48.0
		fakelag_limit = 9
		dt_enabled = true
		dt_mode = "offensive"
		dt_recharge_rate = 1.95
		auto_peek = true
		fake_duck = false
		bhop = true
		autowall = true
		min_damage = 34
		head_bias = 0.74
		autostop_threshold_hu = 44.0
		autostop_strength = 1.05
		spread_mult = 0.94
		reaction_mult = 0.84
		aggression = 0.95
		hold_min = 0.08
		hold_max = 0.30

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "direct"
			return {"resolved": true, "mode": "direct", "inacc_mult": spread_mult, "force_baim": false}
		var prob := 0.70 - (target_desync_deg / 58.0) * 0.16 + float(misses) * 0.12
		var mode := "ot_l" if (misses % 2 == 0) else "ot_r"
		var ok := rng.randf() < clampf(prob, 0.30, 0.88)
		last_resolver_mode = mode
		return {"resolved": ok, "mode": mode, "inacc_mult": spread_mult * (1.0 if ok else 1.65), "force_baim": misses >= 2}

	func select_target_zone(target: Object, weapon: Dictionary, rng: RandomNumberGenerator, resolver_res: Dictionary) -> String:
		var hp := int(target.get("hp")) if target != null and target.get("hp") != null else 100
		if hp <= 55:
			return "stomach"
		return super.select_target_zone(target, weapon, rng, resolver_res)


# ==============================================================================
# 5. PANDORA — Tier B+: Safe-Point Body-Aim Specialist, Slow-Walk Discipline, Wide Jitter
# ==============================================================================
class PandoraCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "pandora"
		cheat_name = "Pandora"
		cheat_tag = "PAND"
		clantag = "[pandora]"
		tier = "B+"
		skin_id = "hyper_beast"
		tracer_color = Color(0.66, 0.34, 1.0)
		aa_pitch = "down"
		aa_yaw = "jitter"
		aa_jitter_range = 110.0
		aa_spin_speed = 13.0
		desync_amt = 50.0
		fakelag_limit = 7
		dt_enabled = true
		dt_mode = "defensive"
		dt_recharge_rate = 1.40
		auto_peek = false
		fake_duck = true
		bhop = false
		slow_walk = true
		autowall = true
		min_damage = 48
		head_bias = 0.28
		prefer_baim = true
		autostop_threshold_hu = 40.0
		autostop_strength = 1.0
		spread_mult = 1.02
		reaction_mult = 0.96
		aggression = 0.74
		hold_min = 0.22
		hold_max = 0.72

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "safe"
			return {"resolved": true, "mode": "safe", "inacc_mult": spread_mult, "force_baim": true}
		var prob := 0.64 - (target_desync_deg / 58.0) * 0.18 + float(misses) * 0.10
		var ok := rng.randf() < clampf(prob, 0.28, 0.84)
		last_resolver_mode = "sp_baim"
		return {"resolved": ok, "mode": "sp_baim", "inacc_mult": spread_mult * (1.05 if ok else 1.70), "force_baim": true}


# ==============================================================================
# 6. AIMWARE (AW) — Tier B: Legacy 4-Step Brute Resolver (Slow Adaptation), Legit-Zero/Side AA
# ==============================================================================
class AimwareCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "aimware"
		cheat_name = "Aimware"
		cheat_tag = "AW"
		clantag = "[aimware]"
		tier = "B"
		skin_id = "crimson_web"
		tracer_color = Color(0.95, 0.18, 0.22)
		aa_pitch = "zero"
		aa_yaw = "side_l"
		aa_jitter_range = 20.0
		aa_spin_speed = 9.0
		desync_amt = 38.0
		fakelag_limit = 5
		dt_enabled = false
		dt_mode = "defensive"
		auto_peek = false
		fake_duck = false
		bhop = false
		slow_walk = true
		autowall = true
		min_damage = 55
		head_bias = 0.58
		autostop_threshold_hu = 72.0
		autostop_strength = 0.85
		spread_mult = 1.24
		reaction_mult = 1.05
		aggression = 0.70
		hold_min = 0.26
		hold_max = 0.85

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "aw_std"
			return {"resolved": true, "mode": "aw_std", "inacc_mult": spread_mult, "force_baim": false}
		# Legacy brute: weak on first 2 shots against strong desync, recovers after 3 misses
		var step_bonus := 0.0 if misses < 2 else float(misses - 1) * 0.16
		var prob := 0.48 - (target_desync_deg / 58.0) * 0.20 + step_bonus
		var mode := "aw_b%d" % mini(misses, 4)
		var ok := rng.randf() < clampf(prob, 0.20, 0.80)
		last_resolver_mode = mode
		return {"resolved": ok, "mode": mode, "inacc_mult": spread_mult * (1.10 if ok else 2.05), "force_baim": misses >= 3}

	func get_multipoint_offsets(_zone: String) -> Array[Vector3]:
		return [Vector3.ZERO]


# ==============================================================================
# 7. NIXWARE (NIX) — Tier C+: Budget HvH, Naive 2-Angle Brute (Dumps Fake Often), Sloppy Autostop
# ==============================================================================
class NixwareCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "nixware"
		cheat_name = "Nixware"
		cheat_tag = "NIX"
		clantag = "[nixware]"
		tier = "C+"
		skin_id = "printstream"
		tracer_color = Color(0.86, 0.92, 1.0)
		aa_pitch = "down"
		aa_yaw = "jitter"
		aa_jitter_range = 52.0
		aa_spin_speed = 11.0
		desync_amt = 28.0
		fakelag_limit = 4
		dt_enabled = false
		auto_peek = false
		fake_duck = false
		bhop = false
		autowall = false
		min_damage = 28
		head_bias = 0.46
		prefer_baim = false
		autostop_threshold_hu = 96.0
		autostop_strength = 0.65
		spread_mult = 1.55
		reaction_mult = 1.14
		aggression = 0.88
		hold_min = 0.12
		hold_max = 0.45

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "nix_raw"
			return {"resolved": true, "mode": "nix_raw", "inacc_mult": spread_mult, "force_baim": false}
		# Frequently dumps fake on strong desync!
		var prob := 0.36 - (target_desync_deg / 58.0) * 0.18 + float(misses % 2) * 0.08
		var mode := "dump!" if prob < 0.32 else "nix_f"
		var ok := rng.randf() < clampf(prob, 0.14, 0.58)
		last_resolver_mode = mode if ok else "dump!"
		return {"resolved": ok, "mode": last_resolver_mode, "inacc_mult": spread_mult * (1.25 if ok else 2.55), "force_baim": false}

	func get_multipoint_offsets(_zone: String) -> Array[Vector3]:
		return [Vector3.ZERO]


# ==============================================================================
# 8. LEGENDWARE (LW) — Tier C: Weakest HvH, Static Resolver, Shoots While Moving, Predictable AA
# ==============================================================================
class LegendwareCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "legendware"
		cheat_name = "Legendware"
		cheat_tag = "LW"
		clantag = "[legendware]"
		tier = "C"
		skin_id = "default"
		tracer_color = Color(0.62, 0.72, 0.84)
		aa_pitch = "down"
		aa_yaw = "backward"
		aa_jitter_range = 14.0
		aa_spin_speed = 6.0
		desync_amt = 18.0
		fakelag_limit = 2
		dt_enabled = false
		auto_peek = false
		fake_duck = false
		bhop = false
		autowall = false
		min_damage = 25
		head_bias = 0.36
		autostop_threshold_hu = 128.0
		autostop_strength = 0.42
		spread_mult = 1.92
		reaction_mult = 1.26
		aggression = 0.80
		hold_min = 0.22
		hold_max = 0.75

	func compute_resolver_hit_prob(_target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		if not target_has_aa:
			last_resolver_mode = "none"
			return {"resolved": true, "mode": "none", "inacc_mult": spread_mult, "force_baim": false}
		var prob := 0.24 - (target_desync_deg / 58.0) * 0.12
		var ok := rng.randf() < clampf(prob, 0.10, 0.36)
		last_resolver_mode = "static" if ok else "missed"
		return {"resolved": ok, "mode": last_resolver_mode, "inacc_mult": spread_mult * (1.40 if ok else 3.10), "force_baim": false}

	func get_multipoint_offsets(_zone: String) -> Array[Vector3]:
		return [Vector3.ZERO]


# ==============================================================================
# 9. PRIMORDIAL (PRIM) — Tier A+: Defensive DT, Roll/Jitter AA, Safe-Point Baim Priority
# ==============================================================================
class PrimordialCheat extends BotCheatEngine:
	func _init() -> void:
		cheat_id = "primordial"
		cheat_name = "Primordial"
		cheat_tag = "PRIM"
		clantag = "[primordial.dev]"
		tier = "A+"
		skin_id = "printstream"
		tracer_color = Color(0.86, 0.42, 0.96)
		aa_pitch = "down"
		aa_yaw = "jitter"
		aa_jitter_range = 64.0
		aa_spin_speed = 11.0
		desync_amt = 56.0
		fakelag_limit = 9
		dt_enabled = true
		dt_mode = "defensive"
		dt_recharge_rate = 1.65
		hide_shots = true
		auto_peek = true
		fake_duck = true
		bhop = true
		autowall = true
		min_damage = 42
		head_bias = 0.62
		prefer_baim = false
		autostop_threshold_hu = 34.0
		autostop_strength = 0.96
		spread_mult = 0.96
		reaction_mult = 0.90
		aggression = 0.78
		hold_min = 0.16
		hold_max = 0.58

	func compute_resolver_hit_prob(target: Object, target_has_aa: bool, target_desync_deg: float, rng: RandomNumberGenerator) -> Dictionary:
		var misses := get_misses_on(target)
		if not target_has_aa:
			last_resolver_mode = "prim_safepoint"
			return {"resolved": true, "mode": "prim_safepoint", "inacc_mult": spread_mult * 0.92, "force_baim": false}
		var prob := 0.78 - (target_desync_deg / 58.0) * 0.15 + float(misses) * 0.12
		var ok := rng.randf() < clampf(prob, 0.45, 0.95)
		last_resolver_mode = "prim_sp" if misses == 0 else ("prim_baim" if misses >= 2 else "prim_flip")
		return {"resolved": ok, "mode": last_resolver_mode, "inacc_mult": spread_mult * (0.94 if ok else 1.48), "force_baim": misses >= 1}

	func get_multipoint_offsets(zone: String) -> Array[Vector3]:
		if zone == "head":
			return [Vector3.ZERO, Vector3(0.06, 0.0, 0.0), Vector3(-0.06, 0.0, 0.0)]
		if zone == "stomach" or zone == "chest":
			return [Vector3.ZERO, Vector3(0.11, 0.0, 0.0), Vector3(-0.11, 0.0, 0.0)]
		return [Vector3.ZERO]


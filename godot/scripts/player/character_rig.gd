class_name CharacterRig
extends Node3D

## Articulated 3D CS:GO Character Model (CT SAS / T Phoenix) with real CS:GO Skeleton3D + AnimationPlayer
## (idle/walk/run/crouch/jump/pistol/knife/death), BoneAttachment3D held weapons for all 7 slots,
## procedural Anti-Aim / aim-pitch upper-body bone overlay, live ESP bone export, and 2-pass Chams XQZ.

const SOURCE_TO_METERS: float = 0.0254
const METERS_TO_SOURCE: float = 1.0 / 0.0254

const LOOPING_ANIMS: Array[String] = [
	"idle", "run", "walk", "crouch_idle", "crouch_walk",
	"pistol_idle", "pistol_run", "knife_run",
]

const ONESHOT_ANIMS: Array[String] = [
	"jump", "death",
]

const ESP_BONE_MAP: Dictionary = {
	"head": "head_0",
	"neck": "neck_0",
	"pelvis": "pelvis",
	"l_sh": "arm_upper_L",
	"l_elbow": "arm_lower_L",
	"l_hand": "hand_L",
	"r_sh": "arm_upper_R",
	"r_elbow": "arm_lower_R",
	"r_hand": "hand_R",
	"l_hip": "leg_upper_L",
	"l_knee": "leg_lower_L",
	"l_foot": "ankle_L",
	"r_hip": "leg_upper_R",
	"r_knee": "leg_lower_R",
	"r_foot": "ankle_R",
}

var team: String = "CT"
var _is_ghost: bool = false
var _ghost_color: Color = Color(0.20, 0.82, 1.0, 0.28)

var _pelvis: Node3D
var _torso: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _forearm_l: Node3D
var _forearm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _shin_l: Node3D
var _shin_r: Node3D
var _weapon_mount: Node3D
var _weapon_models: Dictionary = {}

var _csgo_model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _anim_graph: CSGOAnimGraph = null
var _weapon_bone_att: BoneAttachment3D = null
var _pitch_bones: Array[Dictionary] = []
var _esp_bone_idx: Dictionary = {}
var _char_right_in_skel: Vector3 = Vector3(0.0, -1.0, 0.0)
var _current_weapon_id: String = "deagle"
var _current_anim: String = ""

var _armor_meshes: Array[MeshInstance3D] = []
var _helmet_meshes: Array[MeshInstance3D] = []
var _weapon_skin_meshes: Array[Dictionary] = []
var _chams_entries: Array[Dictionary] = []
var _body_mats: Array[StandardMaterial3D] = []
var _current_skin_id: String = "default"
var _current_skin_wear: float = 0.05

var _chams_vis_mat: StandardMaterial3D = null
var _chams_xqz_mat: StandardMaterial3D = null
var _last_chams_sig: String = ""

var _walk_phase: float = 0.0
var _death_blend: float = 0.0
var _death_roll: float = 1.0
var uses_csgo_model: bool = false
var uses_skeletal_anim: bool = false
var _uses_csgo_weapons: bool = false
var _hit_flash_mat: StandardMaterial3D = null
var _ghost_mat: StandardMaterial3D = null


func build(p_team: String = "CT", is_ghost: bool = false, ghost_color: Color = Color(0.20, 0.82, 1.0, 0.26)) -> void:
	team = p_team
	_is_ghost = is_ghost
	_ghost_color = ghost_color
	_clear()
	_build_skeleton()
	set_weapon(_current_weapon_id)


func _clear() -> void:
	for c in get_children():
		c.queue_free()
	_armor_meshes.clear()
	_helmet_meshes.clear()
	_weapon_skin_meshes.clear()
	_chams_entries.clear()
	_body_mats.clear()
	_weapon_models.clear()
	_pitch_bones.clear()
	_esp_bone_idx.clear()
	_csgo_model_root = null
	_skeleton = null
	_anim_player = null
	_anim_graph = null
	_weapon_bone_att = null
	_pelvis = null
	_torso = null
	_head_pivot = null
	_current_anim = ""
	uses_csgo_model = false
	uses_skeletal_anim = false
	_uses_csgo_weapons = false
	_ghost_mat = null


func set_weapon(weapon_id: String) -> void:
	_current_weapon_id = weapon_id
	for wid in _weapon_models:
		var m: Node3D = _weapon_models[wid]
		if is_instance_valid(m):
			m.visible = (wid == weapon_id)


func get_current_anim_name() -> String:
	if _anim_graph != null and is_instance_valid(_anim_graph):
		return _anim_graph.active_clip
	return _current_anim


func get_anim_graph() -> CSGOAnimGraph:
	return _anim_graph


func trigger_fire_anim(strength: float = 1.0) -> void:
	if _anim_graph != null and is_instance_valid(_anim_graph):
		_anim_graph.trigger_fire(strength)


func trigger_reload_anim(duration: float = 1.8) -> void:
	if _anim_graph != null and is_instance_valid(_anim_graph):
		_anim_graph.trigger_reload(duration)


func trigger_flinch_anim(is_head: bool = false, dir_sign: float = 1.0) -> void:
	if _anim_graph != null and is_instance_valid(_anim_graph):
		_anim_graph.trigger_flinch(is_head, dir_sign)


func get_available_animations() -> PackedStringArray:
	if _anim_player != null and is_instance_valid(_anim_player):
		return _anim_player.get_animation_list()
	return PackedStringArray()


func get_skeleton_world_points() -> Dictionary:
	if not uses_skeletal_anim or _skeleton == null or not is_instance_valid(_skeleton) or not _skeleton.is_inside_tree():
		return {}
	var skel_gt := _skeleton.global_transform
	var pts: Dictionary = {}
	for key in _esp_bone_idx:
		var idx := int(_esp_bone_idx[key])
		if idx >= 0:
			var bp := _skeleton.get_bone_global_pose(idx)
			pts[key] = skel_gt * bp.origin
	return pts


func get_head_world_position() -> Vector3:
	if uses_skeletal_anim and _skeleton != null and is_instance_valid(_skeleton) and _skeleton.is_inside_tree():
		var hidx := int(_esp_bone_idx.get("head", -1))
		if hidx >= 0:
			return _skeleton.global_transform * _skeleton.get_bone_global_pose(hidx).origin
	return (global_position if is_inside_tree() else position) + Vector3(0.0, 1.63, 0.0)


func set_weapon_skin(skin_id: String, wear: float = 0.05) -> void:
	_current_skin_id = skin_id
	_current_skin_wear = wear
	if _is_ghost:
		return
	var skin_mat := MaterialLibrary.get_skin_material(skin_id, wear)
	for entry in _weapon_skin_meshes:
		var mi: MeshInstance3D = entry["mesh"]
		if is_instance_valid(mi):
			var target_mat: Material = skin_mat if skin_mat != null else entry["base_mat"]
			entry["active_mat"] = target_mat
			mi.material_override = target_mat


func set_armor(has_kevlar: bool, has_helmet: bool) -> void:
	for am in _armor_meshes:
		if is_instance_valid(am):
			am.visible = has_kevlar
	for hm in _helmet_meshes:
		if is_instance_valid(hm):
			hm.visible = has_helmet


func flash_hit(is_head: bool) -> void:
	if _is_ghost:
		return
	var col := Color(1.0, 0.72, 0.12) if is_head else Color(0.95, 0.16, 0.14)
	if uses_csgo_model:
		if _hit_flash_mat == null:
			_hit_flash_mat = StandardMaterial3D.new()
			_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_hit_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_hit_flash_mat.emission_enabled = true
			_hit_flash_mat.emission_energy_multiplier = 1.35
		_hit_flash_mat.albedo_color = Color(col.r, col.g, col.b, 0.42)
		_hit_flash_mat.emission = col
		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_overlay = _hit_flash_mat
	else:
		for m in _body_mats:
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 1.1


func clear_flash() -> void:
	if uses_csgo_model:
		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_overlay = null
	else:
		for m in _body_mats:
			m.emission_enabled = false


func trigger_death_side(rng_sign: float = 1.0) -> void:
	_death_blend = 0.0
	_death_roll = rng_sign
	if _anim_graph != null and is_instance_valid(_anim_graph):
		_current_anim = "death"
		_anim_graph.trigger_death()
	elif uses_skeletal_anim and _anim_player != null and is_instance_valid(_anim_player) and _anim_player.has_animation("death"):
		_current_anim = "death"
		_anim_player.speed_scale = 1.0
		_anim_player.play("death", 0.06)


func reset_death() -> void:
	_death_blend = 0.0
	rotation = Vector3.ZERO
	position.y = 0.0
	_current_anim = ""
	if _anim_graph != null and is_instance_valid(_anim_graph):
		_current_anim = "idle"
		_anim_graph.reset_state()
	elif uses_skeletal_anim and _anim_player != null and is_instance_valid(_anim_player) and _anim_player.has_animation("idle"):
		_current_anim = "idle"
		_anim_player.speed_scale = 1.0
		_anim_player.play("idle", 0.0)
		_anim_player.advance(0.01)


func sync_chams(force: bool = false) -> void:
	if _is_ghost:
		return
	var sig := "%s|%s|%s|%s|%s" % [
		str(CheatConfig.chams_enabled),
		str(CheatConfig.chams_xqz),
		CheatConfig.chams_style,
		CheatConfig.chams_color.to_html(),
		CheatConfig.chams_xqz_color.to_html(),
	]
	if not force and sig == _last_chams_sig:
		return
	_last_chams_sig = sig

	if CheatConfig.chams_enabled:
		if _chams_vis_mat == null:
			_chams_vis_mat = StandardMaterial3D.new()
		if _chams_xqz_mat == null:
			_chams_xqz_mat = StandardMaterial3D.new()

		_configure_cham_material(_chams_vis_mat, CheatConfig.chams_color, CheatConfig.chams_style, false)
		_chams_vis_mat.render_priority = 11

		var final_mat: Material = _chams_vis_mat
		if CheatConfig.chams_xqz:
			_configure_cham_material(_chams_xqz_mat, CheatConfig.chams_xqz_color, CheatConfig.chams_style, true)
			_chams_xqz_mat.render_priority = 10
			_chams_xqz_mat.next_pass = _chams_vis_mat
			final_mat = _chams_xqz_mat
		else:
			_chams_xqz_mat.next_pass = null

		if CheatConfig.chams_style == "wireframe":
			final_mat = _build_wireframe_cham_material()

		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_override = final_mat
	else:
		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_override = entry["base_mat"]


func step_chams_pulse() -> void:
	if _is_ghost or not CheatConfig.chams_enabled or _chams_vis_mat == null:
		return
	if CheatConfig.chams_style == "glow":
		var e := 1.45 + 0.55 * sin(Time.get_ticks_msec() * 0.0055)
		_chams_vis_mat.emission_energy_multiplier = e
		if _chams_xqz_mat != null:
			_chams_xqz_mat.emission_energy_multiplier = e * 0.85


func _configure_cham_material(mat: StandardMaterial3D, col: Color, style: String, is_xqz: bool) -> void:
	mat.no_depth_test = is_xqz
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED if is_xqz else BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if is_xqz else BaseMaterial3D.TRANSPARENCY_DISABLED
	var alpha := 0.72 if is_xqz else 1.0

	match style:
		"metallic":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			mat.metallic = 0.96
			mat.roughness = 0.12
			mat.clearcoat = 0.92
			mat.emission_enabled = true
			mat.emission = col * 0.30
			mat.emission_energy_multiplier = 0.85
			mat.rim_enabled = true
			mat.rim = 0.75
		"pearlescent":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.albedo_color = Color(col.r * 0.45, col.g * 0.45, col.b * 0.65, alpha)
			mat.metallic = 0.78
			mat.roughness = 0.16
			mat.clearcoat = 1.0
			mat.emission_enabled = true
			mat.emission = Color(col.b, col.r, 1.0 - col.g * 0.5) * 0.48
			mat.emission_energy_multiplier = 1.15
			mat.rim_enabled = true
			mat.rim = 1.0
			mat.rim_tint = 0.85
		"wireframe":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 1.4
		"glow":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.albedo_color = Color(col.r * 0.38, col.g * 0.38, col.b * 0.38, alpha)
			mat.metallic = 0.18
			mat.roughness = 0.26
			mat.clearcoat = 0.40
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 1.55
			mat.rim_enabled = true
			mat.rim = 0.95
		"glass":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(col.r, col.g, col.b, 0.36 if is_xqz else 0.48)
			mat.metallic = 0.25
			mat.roughness = 0.08
			mat.clearcoat = 1.0
			mat.emission_enabled = true
			mat.emission = col * 0.65
			mat.emission_energy_multiplier = 0.90
			mat.rim_enabled = true
			mat.rim = 1.0
			mat.rim_tint = 0.95
		_: # "flat"
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			mat.metallic = 0.0
			mat.roughness = 1.0
			mat.clearcoat = 0.0
			mat.emission_enabled = false
			mat.rim_enabled = false


func _build_wireframe_cham_material() -> ShaderMaterial:
	var vis_sh := Shader.new()
	vis_sh.code = "shader_type spatial;\nrender_mode unshaded, wireframe;\nuniform vec4 col : source_color;\nvoid fragment() { ALBEDO = col.rgb; ALPHA = col.a; }"
	var vis_mat := ShaderMaterial.new()
	vis_mat.shader = vis_sh
	vis_mat.set_shader_parameter("col", CheatConfig.chams_color)
	vis_mat.render_priority = 11
	if not CheatConfig.chams_xqz:
		return vis_mat
	var xqz_sh := Shader.new()
	xqz_sh.code = "shader_type spatial;\nrender_mode unshaded, wireframe, depth_test_disabled;\nuniform vec4 col : source_color;\nvoid fragment() { ALBEDO = col.rgb; ALPHA = 0.75; }"
	var xqz_mat := ShaderMaterial.new()
	xqz_mat.shader = xqz_sh
	xqz_mat.set_shader_parameter("col", CheatConfig.chams_xqz_color)
	xqz_mat.render_priority = 10
	xqz_mat.next_pass = vis_mat
	return xqz_mat


func update_pose(
	delta: float,
	horiz_speed_m: float,
	on_ground: bool,
	is_crouching: bool,
	aim_pitch_rad: float,
	recoil_kick: float = 0.0,
	flinch: float = 0.0,
	is_dead: bool = false,
	world_velocity: Vector3 = Vector3.ZERO,
	world_eye_yaw_rad: float = NAN,
	has_world_vel: bool = false
) -> void:
	if uses_skeletal_anim:
		_update_skeletal_pose(delta, horiz_speed_m, on_ground, is_crouching, aim_pitch_rad, recoil_kick, flinch, is_dead, world_velocity, world_eye_yaw_rad, has_world_vel)
		return
	if _pelvis == null:
		return

	if is_dead:
		_death_blend = minf(_death_blend + delta * 3.4, 1.0)
		var ease_t := 1.0 - pow(1.0 - _death_blend, 2.5)
		rotation.x = lerpf(0.0, deg_to_rad(-82.0), ease_t)
		rotation.z = lerpf(0.0, deg_to_rad(18.0 * _death_roll), ease_t)
		position.y = lerpf(0.0, 0.18, ease_t)
		return

	rotation.x = 0.0
	rotation.z = 0.0
	position.y = 0.0

	var crouch_t := 1.0 if is_crouching else 0.0
	var pelvis_y := lerpf(0.88, 0.62, crouch_t)

	if on_ground and horiz_speed_m > 0.35:
		_walk_phase += delta * clampf(horiz_speed_m * 2.35, 3.5, 14.0)
	else:
		_walk_phase = lerp_angle(_walk_phase, 0.0, minf(delta * 8.0, 1.0))

	var stride_amp := clampf(horiz_speed_m / 6.2, 0.0, 1.0) * (0.68 if is_crouching else 0.85)
	if not on_ground:
		stride_amp = 0.15

	var leg_swing := sin(_walk_phase) * stride_amp
	var knee_l := maxf(-sin(_walk_phase) * stride_amp * 1.15, 0.0)
	var knee_r := maxf(sin(_walk_phase) * stride_amp * 1.15, 0.0)

	if not on_ground:
		# Classic CS:GO bhop tuck
		_pelvis.position.y = pelvis_y - 0.06
		_leg_l.rotation.x = deg_to_rad(36.0)
		_shin_l.rotation.x = deg_to_rad(-65.0)
		_leg_r.rotation.x = deg_to_rad(24.0)
		_shin_r.rotation.x = deg_to_rad(-48.0)
	elif is_crouching:
		_pelvis.position.y = pelvis_y
		_leg_l.rotation.x = deg_to_rad(46.0) + leg_swing * 0.55
		_shin_l.rotation.x = deg_to_rad(-84.0)
		_leg_r.rotation.x = deg_to_rad(46.0) - leg_swing * 0.55
		_shin_r.rotation.x = deg_to_rad(-84.0)
	else:
		_pelvis.position.y = pelvis_y + absf(cos(_walk_phase)) * 0.028 * clampf(horiz_speed_m / 5.0, 0.0, 1.0)
		_leg_l.rotation.x = leg_swing
		_shin_l.rotation.x = -knee_l
		_leg_r.rotation.x = -leg_swing
		_shin_r.rotation.x = -knee_r

	var lean := deg_to_rad(-12.0 if is_crouching else -4.0) + recoil_kick * 0.16 + flinch * 0.22
	_torso.rotation.x = lean
	_head_pivot.rotation.x = clampf(aim_pitch_rad - lean * 0.4, deg_to_rad(-89.0), deg_to_rad(89.0))

	var aim_arm_pitch := clampf(aim_pitch_rad * 0.65, deg_to_rad(-55.0), deg_to_rad(55.0))
	_arm_r.rotation.x = deg_to_rad(72.0) + aim_arm_pitch + recoil_kick * 0.35
	_arm_r.rotation.y = deg_to_rad(10.0)
	_forearm_r.rotation.x = deg_to_rad(24.0)
	_arm_l.rotation.x = deg_to_rad(68.0) + aim_arm_pitch + recoil_kick * 0.25
	_arm_l.rotation.y = deg_to_rad(-24.0)
	_forearm_l.rotation.x = deg_to_rad(32.0)


func _build_skeleton() -> void:
	if _is_ghost:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.albedo_color = _ghost_color
		_ghost_mat.emission_enabled = true
		_ghost_mat.emission = Color(_ghost_color.r, _ghost_color.g, _ghost_color.b)
		_ghost_mat.emission_energy_multiplier = 0.85

	if _try_build_csgo_skeleton():
		return

	var uniform_mat: StandardMaterial3D
	var vest_mat: StandardMaterial3D
	var head_mat: StandardMaterial3D
	var visor_mat: StandardMaterial3D
	var boot_mat: StandardMaterial3D

	if _is_ghost:
		uniform_mat = _ghost_mat
		vest_mat = _ghost_mat
		head_mat = _ghost_mat
		visor_mat = _ghost_mat
		boot_mat = _ghost_mat
	else:
		var is_ct := (team == "CT")
		uniform_mat = (MaterialLibrary.get_mat("ct_uniform") if is_ct else MaterialLibrary.get_mat("t_uniform")).duplicate() as StandardMaterial3D
		vest_mat = (MaterialLibrary.get_mat("ct_kevlar") if is_ct else MaterialLibrary.get_mat("t_kevlar")).duplicate() as StandardMaterial3D
		head_mat = MaterialLibrary.get_mat("skin_hand").duplicate() as StandardMaterial3D
		visor_mat = MaterialLibrary.get_mat("visor_cyan" if is_ct else "visor_amber")
		boot_mat = MaterialLibrary.get_mat("weapon_rubber").duplicate() as StandardMaterial3D
		_body_mats = [uniform_mat, vest_mat, head_mat, boot_mat]

	_pelvis = Node3D.new()
	_pelvis.position = Vector3(0.0, 0.88, 0.0)
	add_child(_pelvis)
	_add_mesh(_pelvis, _box_mesh(Vector3(0.36, 0.16, 0.22)), Vector3.ZERO, uniform_mat)

	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 0.08, 0.0)
	_pelvis.add_child(_torso)
	_add_mesh(_torso, _box_mesh(Vector3(0.40, 0.46, 0.23)), Vector3(0.0, 0.23, 0.0), uniform_mat)

	# Tactical Kevlar Plate Carrier + Pouches
	var vest := _add_mesh(_torso, _box_mesh(Vector3(0.44, 0.38, 0.265)), Vector3(0.0, 0.24, 0.0), vest_mat)
	_armor_meshes.append(vest)
	for px in [-0.11, 0.0, 0.11]:
		var pouch := _add_mesh(_torso, _box_mesh(Vector3(0.075, 0.11, 0.055)), Vector3(px, 0.16, -0.15), vest_mat)
		_armor_meshes.append(pouch)

	# Head & Helmet + Glowing Visor (so AA yaw/pitch is unmistakably clear!)
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.50, 0.0)
	_torso.add_child(_head_pivot)
	_add_mesh(_head_pivot, _cyl_mesh(0.065, 0.075, 0.12), Vector3(0.0, 0.03, 0.0), uniform_mat)
	_add_mesh(_head_pivot, _sphere_mesh(0.132, 0.26), Vector3(0.0, 0.14, 0.0), head_mat)

	var helmet := _add_mesh(_head_pivot, _sphere_mesh(0.148, 0.23), Vector3(0.0, 0.17, 0.01), vest_mat)
	_helmet_meshes.append(helmet)
	var visor := _add_mesh(_head_pivot, _box_mesh(Vector3(0.19, 0.055, 0.085)), Vector3(0.0, 0.145, -0.118), visor_mat)
	_helmet_meshes.append(visor)

	# Arms + Weapon Mount
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.26, 0.42, 0.0)
	_torso.add_child(_arm_l)
	_add_mesh(_arm_l, _cyl_mesh(0.064, 0.056, 0.28), Vector3(0.0, -0.13, 0.0), uniform_mat)
	_forearm_l = Node3D.new()
	_forearm_l.position = Vector3(0.0, -0.26, 0.0)
	_arm_l.add_child(_forearm_l)
	_add_mesh(_forearm_l, _cyl_mesh(0.052, 0.044, 0.25), Vector3(0.0, -0.12, 0.0), uniform_mat)
	_add_mesh(_forearm_l, _box_mesh(Vector3(0.075, 0.085, 0.075)), Vector3(0.0, -0.26, 0.0), boot_mat)

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.26, 0.42, 0.0)
	_torso.add_child(_arm_r)
	_add_mesh(_arm_r, _cyl_mesh(0.064, 0.056, 0.28), Vector3(0.0, -0.13, 0.0), uniform_mat)
	_forearm_r = Node3D.new()
	_forearm_r.position = Vector3(0.0, -0.26, 0.0)
	_arm_r.add_child(_forearm_r)
	_add_mesh(_forearm_r, _cyl_mesh(0.052, 0.044, 0.25), Vector3(0.0, -0.12, 0.0), uniform_mat)
	_add_mesh(_forearm_r, _box_mesh(Vector3(0.075, 0.085, 0.075)), Vector3(0.0, -0.26, 0.0), boot_mat)

	_weapon_mount = Node3D.new()
	_weapon_mount.position = Vector3(0.0, -0.26, -0.04)
	_weapon_mount.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_forearm_r.add_child(_weapon_mount)
	_build_world_weapons()

	# Articulated Legs + Boots
	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.11, -0.04, 0.0)
	_pelvis.add_child(_leg_l)
	_add_mesh(_leg_l, _cyl_mesh(0.085, 0.070, 0.42), Vector3(0.0, -0.20, 0.0), uniform_mat)
	_shin_l = Node3D.new()
	_shin_l.position = Vector3(0.0, -0.40, 0.0)
	_leg_l.add_child(_shin_l)
	_add_mesh(_shin_l, _cyl_mesh(0.066, 0.054, 0.38), Vector3(0.0, -0.18, 0.0), uniform_mat)
	_add_mesh(_shin_l, _box_mesh(Vector3(0.11, 0.11, 0.22)), Vector3(0.0, -0.39, -0.04), boot_mat)

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.11, -0.04, 0.0)
	_pelvis.add_child(_leg_r)
	_add_mesh(_leg_r, _cyl_mesh(0.085, 0.070, 0.42), Vector3(0.0, -0.20, 0.0), uniform_mat)
	_shin_r = Node3D.new()
	_shin_r.position = Vector3(0.0, -0.40, 0.0)
	_leg_r.add_child(_shin_r)
	_add_mesh(_shin_r, _cyl_mesh(0.066, 0.054, 0.38), Vector3(0.0, -0.18, 0.0), uniform_mat)
	_add_mesh(_shin_r, _box_mesh(Vector3(0.11, 0.11, 0.22)), Vector3(0.0, -0.39, -0.04), boot_mat)


func _update_skeletal_pose(
	delta: float,
	horiz_speed_m: float,
	on_ground: bool,
	is_crouching: bool,
	aim_pitch_rad: float,
	recoil_kick: float,
	flinch: float,
	is_dead: bool,
	world_velocity: Vector3 = Vector3.ZERO,
	world_eye_yaw_rad: float = NAN,
	has_world_vel: bool = false
) -> void:
	if _anim_player == null or _skeleton == null or not is_instance_valid(_anim_player) or not is_instance_valid(_skeleton):
		return

	if _anim_graph != null and is_instance_valid(_anim_graph):
		_anim_graph.step(
			delta,
			_current_weapon_id,
			horiz_speed_m,
			on_ground,
			is_crouching,
			aim_pitch_rad,
			recoil_kick,
			flinch,
			is_dead,
			world_velocity,
			world_eye_yaw_rad,
			has_world_vel
		)
		_current_anim = _anim_graph.active_clip
		if is_dead:
			_death_blend = minf(_death_blend + delta * 3.4, 1.0)
			var ease_t := 1.0 - pow(1.0 - _death_blend, 2.5)
			rotation.x = lerpf(0.0, deg_to_rad(-82.0), ease_t)
			rotation.z = lerpf(0.0, deg_to_rad(18.0 * _death_roll), ease_t)
			position.y = lerpf(0.0, 0.18, ease_t)
		else:
			rotation.x = 0.0
			rotation.z = 0.0
			position.y = 0.0
		return

	if is_dead:
		if _current_anim != "death" and _anim_player.has_animation("death"):
			_current_anim = "death"
			_anim_player.speed_scale = 1.0
			_anim_player.play("death", 0.06)
		_anim_player.advance(delta)
		_skeleton.force_update_all_bone_transforms()
		_death_blend = minf(_death_blend + delta * 3.4, 1.0)
		var ease_t := 1.0 - pow(1.0 - _death_blend, 2.5)
		rotation.x = lerpf(0.0, deg_to_rad(-82.0), ease_t)
		rotation.z = lerpf(0.0, deg_to_rad(18.0 * _death_roll), ease_t)
		position.y = lerpf(0.0, 0.18, ease_t)
		return

	rotation.x = 0.0
	rotation.z = 0.0
	position.y = 0.0

	var target_anim := "idle"
	var target_speed := 1.0
	var is_pistol := (_current_weapon_id == "deagle" or _current_weapon_id == "r8")
	var is_knife := (_current_weapon_id == "knife")

	if not on_ground:
		target_anim = "jump"
		target_speed = 1.0
	elif is_crouching:
		if horiz_speed_m > 0.35:
			target_anim = "crouch_walk"
			target_speed = clampf(horiz_speed_m / 2.1, 0.70, 1.45)
		else:
			target_anim = "crouch_idle"
			target_speed = 1.0
	elif is_knife:
		if horiz_speed_m > 0.45:
			target_anim = "knife_run"
			target_speed = clampf(horiz_speed_m / 5.6, 0.72, 1.40)
		else:
			target_anim = "pistol_idle" if _anim_player.has_animation("pistol_idle") else "idle"
			target_speed = 1.0
	elif is_pistol:
		if horiz_speed_m > 0.45:
			target_anim = "pistol_run"
			target_speed = clampf(horiz_speed_m / 5.2, 0.72, 1.38)
		else:
			target_anim = "pistol_idle"
			target_speed = 1.0
	else:
		if horiz_speed_m > 3.1:
			target_anim = "run"
			target_speed = clampf(horiz_speed_m / 5.2, 0.78, 1.38)
		elif horiz_speed_m > 0.45:
			target_anim = "walk"
			target_speed = clampf(horiz_speed_m / 2.8, 0.72, 1.35)
		else:
			target_anim = "idle"
			target_speed = 1.0

	if not _anim_player.has_animation(target_anim):
		target_anim = "idle"

	if target_anim != _current_anim:
		var blend := 0.08 if (target_anim == "jump" or _current_anim == "jump" or _current_anim == "") else 0.14
		_current_anim = target_anim
		_anim_player.play(target_anim, blend)

	_anim_player.speed_scale = target_speed
	_anim_player.advance(delta)

	# Apply procedural upper-body pitch overlay (aim pitch, Anti-Aim Down/Up, recoil kick, flinch)
	var total_pitch := clampf(aim_pitch_rad * 0.88 + recoil_kick * 0.18 + flinch * 0.25, deg_to_rad(-82.0), deg_to_rad(82.0))
	if absf(total_pitch) > 0.004 and not _pitch_bones.is_empty():
		for entry in _pitch_bones:
			var bidx := int(entry["idx"])
			var weight := float(entry["weight"])
			var parent_idx := _skeleton.get_bone_parent(bidx)
			var parent_basis := Basis.IDENTITY
			if parent_idx >= 0:
				parent_basis = _skeleton.get_bone_global_pose(parent_idx).basis.orthonormalized()
			var local_axis := (parent_basis.inverse() * _char_right_in_skel).normalized()
			var cur_rot := _skeleton.get_bone_pose_rotation(bidx)
			var delta_q := Quaternion(local_axis, total_pitch * weight)
			_skeleton.set_bone_pose_rotation(bidx, (delta_q * cur_rot).normalized())

	_skeleton.force_update_all_bone_transforms()


func _compute_char_right_in_skeleton(skel: Skeleton3D) -> Vector3:
	var basis_chain := Basis.IDENTITY
	var cur: Node = skel
	while cur != null and cur != self:
		if cur is Node3D:
			basis_chain = (cur as Node3D).transform.basis.orthonormalized() * basis_chain
		cur = cur.get_parent()
	return (basis_chain.inverse() * Vector3.RIGHT).normalized()


func _try_build_csgo_skeleton() -> bool:
	var src_root := CsgoModels.instantiate_player(team)
	if src_root == null:
		return false
	var skel := CsgoModels.find_skeleton(src_root)
	var ap := CsgoModels.find_animation_player(src_root)
	var src_meshes: Array[MeshInstance3D] = []
	CsgoModels.collect_meshes(src_root, src_meshes)
	if skel == null or ap == null or src_meshes.is_empty():
		src_root.free()
		return false

	_csgo_model_root = src_root
	_csgo_model_root.name = "CsgoPlayerModel"
	add_child(_csgo_model_root)
	_skeleton = skel
	_anim_player = ap

	for mi in src_meshes:
		mi.extra_cull_margin = 4.0
		if _is_ghost and _ghost_mat != null:
			mi.material_override = _ghost_mat
		elif not _is_ghost:
			_chams_entries.append({"mesh": mi, "base_mat": null})

	for anim_name in LOOPING_ANIMS:
		CsgoModels.set_animation_loop(_anim_player, anim_name, true)
	for anim_name in ONESHOT_ANIMS:
		CsgoModels.set_animation_loop(_anim_player, anim_name, false)

	# Drive AnimationPlayer deterministically from update_pose() so procedural pitch overlay
	# always applies cleanly on top of the active keyframe pose with zero frame accumulation.
	_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim_player.playback_default_blend_time = 0.14

	_char_right_in_skel = _compute_char_right_in_skeleton(_skeleton)

	# Cache upper-body pitch chain (parent-to-child order) for Aim Pitch & HvH Anti-Aim
	_pitch_bones.clear()
	for pair in [["spine_2", 0.16], ["spine_3", 0.22], ["neck_0", 0.22], ["head_0", 0.40]]:
		var bidx := _skeleton.find_bone(String(pair[0]))
		if bidx >= 0:
			_pitch_bones.append({"idx": bidx, "weight": float(pair[1])})

	# Cache ESP skeleton bone indices
	_esp_bone_idx.clear()
	for key in ESP_BONE_MAP:
		var bidx := _skeleton.find_bone(String(ESP_BONE_MAP[key]))
		if bidx >= 0:
			_esp_bone_idx[key] = bidx

	# Mount world weapons directly to CS:GO weapon_hand_R bone via BoneAttachment3D
	var hand_bone := "weapon_hand_R"
	if _skeleton.find_bone(hand_bone) < 0:
		hand_bone = "hand_R"
	if _skeleton.find_bone(hand_bone) >= 0:
		_weapon_bone_att = BoneAttachment3D.new()
		_weapon_bone_att.name = "WeaponHandAttachment"
		_weapon_bone_att.bone_name = hand_bone
		_skeleton.add_child(_weapon_bone_att)
		_weapon_mount = Node3D.new()
		_weapon_mount.name = "WeaponMount"
		# Map Godot weapon axes (+X right, +Y up, -Z fwd) onto CS:GO weapon_hand_R (+X fwd, +Y left, +Z up)
		# and counter-scale SourceRoot's 0.0254 (inches -> meters) back to 1.0m world weapon scale.
		var mount_basis := Basis(Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0))
		_weapon_mount.transform = Transform3D(mount_basis.scaled(Vector3.ONE * METERS_TO_SOURCE), Vector3.ZERO)
		_weapon_bone_att.add_child(_weapon_mount)
	else:
		_weapon_mount = Node3D.new()
		_weapon_mount.position = Vector3(0.14, 1.32, -0.32)
		add_child(_weapon_mount)

	_build_world_weapons()
	uses_csgo_model = true
	uses_skeletal_anim = true

	# Attach CSGOAnimGraph (AnimationTree + SkeletonModifier3D + Foot IK + LBY GoalFeetYaw)
	var graph := CSGOAnimGraph.new()
	add_child(graph)
	if graph.setup(self, _skeleton, _anim_player):
		_anim_graph = graph
		_anim_graph.foot_ik_enabled = not _is_ghost
		_current_anim = _anim_graph.active_clip
		_skeleton.force_update_all_bone_transforms()
	else:
		graph.queue_free()
		if _anim_player.has_animation("idle"):
			_current_anim = "idle"
			_anim_player.play("idle", 0.0)
			_anim_player.advance(0.01)
			_skeleton.force_update_all_bone_transforms()
	return true


func _build_world_weapons() -> void:
	if _try_build_csgo_world_weapons():
		if _current_skin_id != "default":
			set_weapon_skin(_current_skin_id, _current_skin_wear)
		return

	var steel := MaterialLibrary.get_mat("weapon_steel")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var chrome := MaterialLibrary.get_mat("weapon_chrome")
	var awp_m := MaterialLibrary.get_mat("weapon_awp_green")
	var ssg_m := MaterialLibrary.get_mat("weapon_ssg_olive")
	var scar_m := MaterialLibrary.get_mat("weapon_scar_tan")
	var wood_m := MaterialLibrary.get_mat("weapon_grip")
	var dam_m := MaterialLibrary.get_mat("weapon_damascus")

	# R8
	var r8 := Node3D.new()
	_add_weapon_mesh(r8, _box_mesh(Vector3(0.036, 0.06, 0.26)), Vector3(0, 0.02, -0.10), steel, true)
	_add_weapon_mesh(r8, _cyl_mesh(0.025, 0.025, 0.06), Vector3(0, 0.02, -0.05), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(r8, _box_mesh(Vector3(0.032, 0.09, 0.045)), Vector3(0, -0.04, 0.0), wood_m, false)
	_weapon_mount.add_child(r8)
	_weapon_models["r8"] = r8

	# Deagle
	var de := Node3D.new()
	_add_weapon_mesh(de, _box_mesh(Vector3(0.038, 0.056, 0.24)), Vector3(0, 0.025, -0.09), chrome, true)
	_add_weapon_mesh(de, _box_mesh(Vector3(0.034, 0.09, 0.046)), Vector3(0, -0.04, 0.0), dark, false)
	_weapon_mount.add_child(de)
	_weapon_models["deagle"] = de

	# SSG08
	var ssg := Node3D.new()
	_add_weapon_mesh(ssg, _box_mesh(Vector3(0.048, 0.07, 0.56)), Vector3(0, 0.0, -0.14), ssg_m, true)
	_add_weapon_mesh(ssg, _cyl_mesh(0.013, 0.015, 0.46), Vector3(0, 0.028, -0.45), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(ssg, _cyl_mesh(0.020, 0.020, 0.22), Vector3(0, 0.07, -0.12), dark, false, Vector3(90, 0, 0))
	_weapon_mount.add_child(ssg)
	_weapon_models["ssg08"] = ssg

	# AWP
	var awp := Node3D.new()
	_add_weapon_mesh(awp, _box_mesh(Vector3(0.056, 0.08, 0.62)), Vector3(0, 0.0, -0.16), awp_m, true)
	_add_weapon_mesh(awp, _cyl_mesh(0.016, 0.018, 0.54), Vector3(0, 0.032, -0.50), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(awp, _box_mesh(Vector3(0.040, 0.034, 0.06)), Vector3(0, 0.032, -0.78), steel, false)
	_add_weapon_mesh(awp, _cyl_mesh(0.024, 0.022, 0.26), Vector3(0, 0.08, -0.14), dark, false, Vector3(90, 0, 0))
	_weapon_mount.add_child(awp)
	_weapon_models["awp"] = awp

	# SCAR-20
	var scar := Node3D.new()
	_add_weapon_mesh(scar, _box_mesh(Vector3(0.056, 0.09, 0.54)), Vector3(0, 0.01, -0.14), scar_m, true)
	_add_weapon_mesh(scar, _cyl_mesh(0.014, 0.015, 0.42), Vector3(0, 0.03, -0.46), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(scar, _cyl_mesh(0.022, 0.022, 0.22), Vector3(0, 0.08, -0.12), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(scar, _box_mesh(Vector3(0.036, 0.11, 0.06)), Vector3(0, -0.07, -0.16), dark, false)
	_weapon_mount.add_child(scar)
	_weapon_models["scar20"] = scar

	# AK-47
	var ak := Node3D.new()
	_add_weapon_mesh(ak, _box_mesh(Vector3(0.046, 0.075, 0.48)), Vector3(0, 0.01, -0.12), dark, true)
	_add_weapon_mesh(ak, _box_mesh(Vector3(0.048, 0.068, 0.22)), Vector3(0, -0.01, 0.14), wood_m, true)
	_add_weapon_mesh(ak, _box_mesh(Vector3(0.048, 0.055, 0.18)), Vector3(0, 0.01, -0.26), wood_m, true)
	_add_weapon_mesh(ak, _cyl_mesh(0.012, 0.012, 0.34), Vector3(0, 0.02, -0.44), dark, false, Vector3(90, 0, 0))
	_add_weapon_mesh(ak, _box_mesh(Vector3(0.030, 0.15, 0.055)), Vector3(0, -0.09, -0.15), dark, false)
	_weapon_mount.add_child(ak)
	_weapon_models["ak47"] = ak

	# Knife
	var kn := Node3D.new()
	_add_weapon_mesh(kn, _box_mesh(Vector3(0.010, 0.032, 0.18)), Vector3(0, 0.01, -0.11), dam_m, true)
	_add_weapon_mesh(kn, _cyl_mesh(0.016, 0.016, 0.10), Vector3(0, 0.01, 0.02), dark, false, Vector3(90, 0, 0))
	_weapon_mount.add_child(kn)
	_weapon_models["knife"] = kn

	if _current_skin_id != "default":
		set_weapon_skin(_current_skin_id, _current_skin_wear)


func _try_build_csgo_world_weapons() -> bool:
	var scales: Dictionary = {
		"r8": 1.0,
		"deagle": 1.0,
		"ssg08": 0.92,
		"awp": 0.92,
		"scar20": 0.92,
		"ak47": 0.95,
		"knife": 1.05,
	}
	var loaded := 0
	for wid in ["r8", "deagle", "ssg08", "awp", "scar20", "ak47", "knife"]:
		var model := CsgoModels.instantiate_weapon(wid)
		if model == null:
			continue
		var meshes: Array[MeshInstance3D] = []
		CsgoModels.collect_meshes(model, meshes)
		if meshes.is_empty():
			model.queue_free()
			continue
		var holder := Node3D.new()
		holder.scale = Vector3.ONE * float(scales[wid])
		holder.position = Vector3(0.0, 0.02, -0.02)
		holder.add_child(model)
		for mi in meshes:
			if _is_ghost and _ghost_mat != null:
				mi.material_override = _ghost_mat
			elif not _is_ghost:
				_weapon_skin_meshes.append({"mesh": mi, "base_mat": null, "active_mat": null})
		_weapon_mount.add_child(holder)
		_weapon_models[wid] = holder
		loaded += 1
	if loaded == 7:
		_uses_csgo_weapons = true
		return true
	# Partial load fallback -> clear and let procedural builder populate all 7
	for wid in _weapon_models:
		var n: Node3D = _weapon_models[wid]
		if is_instance_valid(n):
			n.queue_free()
	_weapon_models.clear()
	_weapon_skin_meshes.clear()
	return false


func _add_weapon_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, skinnable: bool, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	if not _is_ghost and skinnable:
		_weapon_skin_meshes.append({"mesh": mi, "base_mat": mat, "active_mat": mat})
	return mi


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	if not _is_ghost:
		_chams_entries.append({"mesh": mi, "base_mat": mat})
	return mi


func _box_mesh(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _sphere_mesh(radius: float, height: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = height
	return s


func _cyl_mesh(top_r: float, bot_r: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = height
	c.radial_segments = 12
	return c

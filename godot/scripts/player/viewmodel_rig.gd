class_name ViewmodelRig
extends Node3D

## Authentic CS:GO First-Person Animated Viewmodels (v_*.glb with CS:GO gloves & Skeleton3D/AnimationPlayer)
## for R8, SSG08, AWP, Deagle, Karambit Knife, SCAR-20, and AK-47, with procedural fallback,
## BoneAttachment3D muzzle flash / shell ejection, R8 hammer prepare scrubbing, and weapon-only 3D Skin Changer.

const DEFAULT_VM_OFFSET := Vector3(0.23, -0.21, -0.39)

const MUZZLE_BONES: Dictionary = {
	"ak47": "v_weapon.AK47_flash",
	"awp": "v_weapon.awp_flash",
	"ssg08": "v_weapon.weapon_flash",
	"scar20": "v_weapon.flash",
	"deagle": "v_weapon.flash",
	"r8": "v_weapon.ejector",
	"knife": "v_weapon.knife",
}

const EJECT_BONES: Dictionary = {
	"ak47": "v_weapon.AK47_shelleject",
	"awp": "v_weapon.awp_shelleject",
	"ssg08": "v_weapon.weapon_shelleject",
	"scar20": "v_weapon.shelleject",
	"deagle": "v_weapon.shelleject",
	"r8": "v_weapon.deagle_parent",
	"knife": "",
}

var _weapon_roots: Dictionary = {}
var _vm_rigs: Dictionary = {} # weapon_id -> {"anim_player": AnimationPlayer, "skeleton": Skeleton3D, "muzzle": Node3D, "eject": Node3D, "is_animated": bool}
var _r8_hammer: MeshInstance3D = null
var _r8_cylinder: Node3D = null
var _deagle_slide: MeshInstance3D = null
var _ak_bolt: MeshInstance3D = null
var _scar_bolt: MeshInstance3D = null
var _muzzle_flash: Node3D = null
var _muzzle_light: OmniLight3D = null

var _current_id: String = "r8"
var _recoil_offset: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _slide_kick: float = 0.0
var _knife_swing: float = 0.0
var _knife_heavy: bool = false
var _muzzle_timer: float = 0.0
var _deploy_progress: float = 1.0
var _is_reloading: bool = false
var _inspect_timer: float = 0.0
var _bob_time: float = 0.0
var _sway_offset: Vector2 = Vector2.ZERO
var _cock_ratio: float = 0.0
var _was_cocking: bool = false
var _base_pos := DEFAULT_VM_OFFSET
var _skin_targets: Dictionary = {} # weapon_id -> Array[{"mesh": MeshInstance3D, "base_mat": Material}]
var _csgo_loaded: Dictionary = {}
var _animated_vm_loaded: Dictionary = {}
var _last_skin_sig: String = ""


func _ready() -> void:
	position = Vector3.ZERO
	if not _build_csgo_viewmodel("r8"):
		if not _build_csgo_weapon("r8", Vector3(0.0, 0.040, -0.262), false, Vector3(0.0, -0.056, 0.020), Vector3(-0.018, -0.062, 0.014)):
			_build_r8()
	if not _build_csgo_viewmodel("ssg08"):
		if not _build_csgo_weapon("ssg08", Vector3(0.0, 0.056, -0.892), true, Vector3(0.0, -0.072, 0.010), Vector3(0.0, -0.026, -0.25)):
			_build_ssg08()
	if not _build_csgo_viewmodel("awp"):
		if not _build_csgo_weapon("awp", Vector3(0.0, 0.026, -0.984), true, Vector3(0.0, -0.076, 0.005), Vector3(0.0, -0.032, -0.28)):
			_build_awp()
	if not _build_csgo_viewmodel("deagle"):
		if not _build_csgo_weapon("deagle", Vector3(0.0, 0.043, -0.253), false, Vector3(0.0, -0.050, 0.008), Vector3(-0.018, -0.058, 0.004)):
			_build_deagle()
	if not _build_csgo_viewmodel("knife"):
		if not _build_csgo_weapon("knife", Vector3(-0.05, 0.03, -0.18), false, Vector3(-0.042, -0.036, 0.020), Vector3(-0.14, -0.09, 0.08), Vector3(14.0, 22.0, -14.0), Vector3(-0.04, -0.02, -0.04), 1.05):
			_build_knife()
	if not _build_csgo_viewmodel("scar20"):
		if not _build_csgo_weapon("scar20", Vector3(0.0, 0.025, -0.779), true, Vector3(0.0, -0.068, 0.008), Vector3(0.0, -0.028, -0.25)):
			_build_scar20()
	if not _build_csgo_viewmodel("ak47"):
		if not _build_csgo_weapon("ak47", Vector3(0.0, 0.080, -0.716), true, Vector3(0.0, -0.068, 0.015), Vector3(0.0, -0.022, -0.27)):
			_build_ak47()
	_build_muzzle_flash()
	set_weapon("r8")
	sync_skins(true)


func is_using_csgo_model(weapon_id: String) -> bool:
	return bool(_csgo_loaded.get(weapon_id, false))


func is_using_animated_viewmodel(weapon_id: String) -> bool:
	return bool(_animated_vm_loaded.get(weapon_id, false))


func get_current_anim_name() -> String:
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	var ap: AnimationPlayer = rig.get("anim_player", null)
	if ap != null and is_instance_valid(ap):
		if ap.current_animation != &"":
			return String(ap.current_animation)
		return String(ap.assigned_animation)
	return ""


func get_viewmodel_animations(weapon_id: String) -> PackedStringArray:
	var rig: Dictionary = _vm_rigs.get(weapon_id, {})
	var ap: AnimationPlayer = rig.get("anim_player", null)
	if ap != null and is_instance_valid(ap):
		return ap.get_animation_list()
	return PackedStringArray()


func _build_csgo_viewmodel(wid: String) -> bool:
	var model := CsgoModels.instantiate_viewmodel(wid)
	if model == null:
		return false
	var skel := CsgoModels.find_skeleton(model)
	var ap := CsgoModels.find_animation_player(model)
	var meshes: Array[MeshInstance3D] = []
	CsgoModels.collect_meshes(model, meshes)
	if skel == null or ap == null or meshes.is_empty():
		model.queue_free()
		return false

	var root := Node3D.new()
	root.name = "VM_" + wid
	root.add_child(model)

	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		var mname := String(mi.name).to_lower()
		# Keep authentic CS:GO operator gloves/arms untouched by Weapon Skin Changer
		if not mname.contains("glove") and not mname.contains("arm") and not mname.contains("sleeve"):
			_register_skin_mesh(wid, mi, null)

	CsgoModels.set_animation_loop(ap, "idle", true)
	for oneshot in ["draw", "fire", "alt_fire", "prepare", "reload", "inspect"]:
		CsgoModels.set_animation_loop(ap, oneshot, false)

	ap.animation_finished.connect(_on_vm_anim_finished.bind(wid))

	var muzzle_node: Node3D = null
	var m_bone := String(MUZZLE_BONES.get(wid, ""))
	if m_bone != "" and skel.find_bone(m_bone) >= 0:
		var m_att := BoneAttachment3D.new()
		m_att.name = "MuzzleAttachment"
		m_att.bone_name = m_bone
		skel.add_child(m_att)
		var mp := Node3D.new()
		mp.name = "MuzzlePoint"
		m_att.add_child(mp)
		muzzle_node = mp
	else:
		_add_muzzle(root, Vector3(0.12, -0.08, -0.65))
		muzzle_node = root.get_node_or_null("MuzzlePoint") as Node3D

	var eject_node: Node3D = null
	var e_bone := String(EJECT_BONES.get(wid, ""))
	if e_bone != "" and skel.find_bone(e_bone) >= 0:
		var e_att := BoneAttachment3D.new()
		e_att.name = "EjectAttachment"
		e_att.bone_name = e_bone
		skel.add_child(e_att)
		var ep := Node3D.new()
		ep.name = "EjectPoint"
		e_att.add_child(ep)
		eject_node = ep

	add_child(root)
	_weapon_roots[wid] = root
	_vm_rigs[wid] = {
		"anim_player": ap,
		"skeleton": skel,
		"muzzle": muzzle_node,
		"eject": eject_node,
		"is_animated": true,
	}
	_csgo_loaded[wid] = true
	_animated_vm_loaded[wid] = true
	if ap.has_animation("idle"):
		ap.play("idle")
	return true


func _on_vm_anim_finished(anim_name: StringName, wid: String) -> void:
	if wid != _current_id:
		return
	if anim_name == &"prepare" and _cock_ratio > 0.01:
		return
	var rig: Dictionary = _vm_rigs.get(wid, {})
	var ap: AnimationPlayer = rig.get("anim_player", null)
	if ap != null and is_instance_valid(ap) and ap.has_animation("idle"):
		ap.speed_scale = 1.0
		ap.play("idle", 0.03)


func _build_csgo_weapon(
	wid: String,
	muzzle_pos: Vector3,
	two_handed: bool,
	grip_pos: Vector3,
	support_pos: Vector3,
	rot_deg: Vector3 = Vector3.ZERO,
	offset: Vector3 = Vector3.ZERO,
	scale_val: float = 1.0
) -> bool:
	var model := CsgoModels.instantiate_weapon(wid)
	if model == null:
		return false
	var meshes: Array[MeshInstance3D] = []
	CsgoModels.collect_meshes(model, meshes)
	if meshes.is_empty():
		model.queue_free()
		return false

	var root := Node3D.new()
	var holder := Node3D.new()
	holder.position = offset
	holder.rotation_degrees = rot_deg
	holder.scale = Vector3.ONE * scale_val
	holder.add_child(model)
	root.add_child(holder)

	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_register_skin_mesh(wid, mi, null)

	_add_muzzle(root, muzzle_pos)
	_build_tactical_hands(root, two_handed, grip_pos, support_pos)
	add_child(root)
	_weapon_roots[wid] = root
	_csgo_loaded[wid] = true
	return true


func set_weapon(weapon_id: String) -> void:
	_current_id = weapon_id
	_deploy_progress = 0.0
	_is_reloading = false
	_inspect_timer = 0.0
	_cock_ratio = 0.0
	_was_cocking = false
	_slide_kick = 0.0
	_knife_swing = 0.0
	for id in _weapon_roots:
		_weapon_roots[id].visible = (id == weapon_id)
	var rig: Dictionary = _vm_rigs.get(weapon_id, {})
	if bool(rig.get("is_animated", false)):
		var ap: AnimationPlayer = rig["anim_player"]
		if is_instance_valid(ap):
			ap.stop()
			if ap.has_animation("draw"):
				ap.speed_scale = 1.15
				ap.play("draw", 0.0)
			elif ap.has_animation("idle"):
				ap.speed_scale = 1.0
				ap.play("idle", 0.0)


func trigger_fire_kick(strength: float = 1.0, is_heavy_knife: bool = false, is_alt_fire: bool = false) -> void:
	_inspect_timer = 0.0
	_was_cocking = false
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	var is_anim := bool(rig.get("is_animated", false))
	if is_anim:
		var ap: AnimationPlayer = rig["anim_player"]
		if is_instance_valid(ap):
			var clip := "alt_fire" if ((is_alt_fire or is_heavy_knife) and ap.has_animation("alt_fire")) else "fire"
			if ap.has_animation(clip):
				ap.stop()
				ap.speed_scale = 1.0
				ap.play(clip, 0.02)

	if _current_id == "knife":
		if not is_anim:
			_knife_swing = 1.0
			_knife_heavy = is_heavy_knife
		return

	var kick_scale := 0.36 if is_anim else 1.0
	_recoil_offset = Vector3(0.0, 0.016 * strength * kick_scale, 0.082 * strength * kick_scale)
	_recoil_rot = Vector3(deg_to_rad(9.5 * strength * kick_scale), randf_range(-0.035, 0.035) * kick_scale, 0.0)
	_slide_kick = 1.0
	_muzzle_timer = 0.048
	if _muzzle_flash and _weapon_roots.has(_current_id):
		if is_inside_tree():
			_muzzle_flash.global_position = get_muzzle_world_position()
		else:
			var muzzle := _weapon_roots[_current_id].get_node_or_null("MuzzlePoint") as Node3D
			if muzzle:
				_muzzle_flash.position = muzzle.position
		_muzzle_flash.rotation.z = randf_range(0.0, TAU)
		_muzzle_flash.visible = true
		if _muzzle_light:
			_muzzle_light.light_energy = 2.6


func trigger_reload(duration: float = 2.0) -> void:
	_is_reloading = true
	_inspect_timer = 0.0
	_was_cocking = false
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	if bool(rig.get("is_animated", false)):
		var ap: AnimationPlayer = rig["anim_player"]
		if is_instance_valid(ap) and ap.has_animation("reload"):
			var anim := ap.get_animation("reload")
			var anim_len := anim.length if anim != null else duration
			ap.stop()
			ap.speed_scale = clampf(anim_len / maxf(duration, 0.25), 0.55, 2.2)
			ap.play("reload", 0.06)


func trigger_inspect() -> void:
	if _is_reloading:
		return
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	if bool(rig.get("is_animated", false)):
		var ap: AnimationPlayer = rig["anim_player"]
		if is_instance_valid(ap) and ap.has_animation("inspect"):
			ap.stop()
			ap.speed_scale = 1.0
			ap.play("inspect", 0.08)
			return
	_inspect_timer = 2.6


func add_mouse_sway(dx: float, dy: float) -> void:
	_sway_offset.x = clampf(_sway_offset.x - dx * 0.00035, -0.025, 0.025)
	_sway_offset.y = clampf(_sway_offset.y + dy * 0.00035, -0.020, 0.020)


func set_cock_ratio(ratio: float) -> void:
	_cock_ratio = clampf(ratio, 0.0, 1.0)
	if _current_id != "r8":
		_was_cocking = false
		return
	var rig: Dictionary = _vm_rigs.get("r8", {})
	if not bool(rig.get("is_animated", false)):
		return
	var ap: AnimationPlayer = rig["anim_player"]
	if not is_instance_valid(ap) or not ap.has_animation("prepare"):
		return
	if _cock_ratio > 0.01:
		_was_cocking = true
		var prep_anim := ap.get_animation("prepare")
		var prep_len := prep_anim.length if prep_anim != null else 0.35
		if ap.current_animation != &"prepare":
			ap.play("prepare", 0.0)
		ap.speed_scale = 0.0
		ap.seek(_cock_ratio * prep_len, true)
	elif _was_cocking:
		_was_cocking = false
		if (ap.current_animation == &"prepare" or ap.assigned_animation == &"prepare") and ap.has_animation("idle"):
			ap.speed_scale = 1.0
			ap.play("idle", 0.08)


func get_muzzle_world_position() -> Vector3:
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	var m_node: Node3D = rig.get("muzzle", null)
	if m_node != null and is_instance_valid(m_node) and m_node.is_inside_tree():
		return m_node.global_position
	if _weapon_roots.has(_current_id):
		var root: Node3D = _weapon_roots[_current_id]
		var muzzle := root.get_node_or_null("MuzzlePoint") as Node3D
		if muzzle and muzzle.is_inside_tree():
			return muzzle.global_position
	return global_position if is_inside_tree() else position


func get_shell_eject_world_position() -> Vector3:
	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	var e_node: Node3D = rig.get("eject", null)
	if e_node != null and is_instance_valid(e_node) and e_node.is_inside_tree():
		return e_node.global_position
	return get_muzzle_world_position()


func sync_skins(force: bool = false) -> void:
	var sig := "%s|%s|%.2f" % [CheatConfig.weapon_skin, CheatConfig.knife_skin, CheatConfig.skin_wear]
	if not force and sig == _last_skin_sig:
		return
	_last_skin_sig = sig
	var gun_mat := MaterialLibrary.get_skin_material(CheatConfig.weapon_skin, CheatConfig.skin_wear)
	var knife_mat := MaterialLibrary.get_skin_material(CheatConfig.knife_skin, CheatConfig.skin_wear)
	for wid in _skin_targets:
		var use_mat: Material = knife_mat if String(wid) == "knife" else gun_mat
		var list: Array = _skin_targets[wid]
		for entry in list:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_override = use_mat if use_mat != null else entry["base_mat"]


func _register_skin_mesh(wid: String, mi: MeshInstance3D, base_mat: Material) -> void:
	if not _skin_targets.has(wid):
		_skin_targets[wid] = []
	(_skin_targets[wid] as Array).append({"mesh": mi, "base_mat": base_mat})


func update_rig(dt: float, horiz_speed_hu: float, on_ground: bool, is_scoped: bool, reloading: bool) -> void:
	sync_skins()
	visible = (not is_scoped) and (not CheatConfig.third_person)
	_is_reloading = reloading
	_deploy_progress = minf(_deploy_progress + dt * 4.2, 1.0)

	_recoil_offset = _recoil_offset.lerp(Vector3.ZERO, minf(dt * 15.0, 1.0))
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, minf(dt * 15.0, 1.0))
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, minf(dt * 10.0, 1.0))
	_slide_kick = maxf(_slide_kick - dt * 11.0, 0.0)
	_knife_swing = maxf(_knife_swing - dt * 4.5, 0.0)

	if _muzzle_timer > 0.0:
		_muzzle_timer -= dt
		if _muzzle_flash and is_inside_tree():
			_muzzle_flash.global_position = get_muzzle_world_position()
		if _muzzle_timer <= 0.0 and _muzzle_flash:
			_muzzle_flash.visible = false
			if _muzzle_light:
				_muzzle_light.light_energy = 0.0

	if on_ground and horiz_speed_hu > 15.0:
		_bob_time += dt * (horiz_speed_hu / 22.0)
	var bob_amp := clampf(horiz_speed_hu / 240.0, 0.0, 1.0) * 0.0085
	var bob_vec := Vector3(cos(_bob_time * 0.5) * bob_amp, absf(sin(_bob_time)) * -bob_amp, 0.0)

	var rig: Dictionary = _vm_rigs.get(_current_id, {})
	if bool(rig.get("is_animated", false)):
		var ap: AnimationPlayer = rig["anim_player"]
		if is_instance_valid(ap):
			if not _is_reloading and ap.current_animation == &"reload" and ap.has_animation("idle"):
				ap.speed_scale = 1.0
				ap.play("idle", 0.08)
			elif not ap.is_playing() and not (_current_id == "r8" and _cock_ratio > 0.01) and ap.has_animation("idle"):
				ap.speed_scale = 1.0
				ap.play("idle", 0.08)
		# Animated v_*.glb viewmodels are authored directly in camera space (0,0,0),
		# so apply GameSense viewmodel X/Y/Z sliders as deltas from DEFAULT_VM_OFFSET.
		var slider_delta := Vector3(CheatConfig.viewmodel_x, CheatConfig.viewmodel_y, CheatConfig.viewmodel_z) - DEFAULT_VM_OFFSET
		position = slider_delta + _recoil_offset + bob_vec + Vector3(_sway_offset.x, _sway_offset.y, 0.0)
		rotation = _recoil_rot
		return

	if _deagle_slide and _current_id == "deagle":
		_deagle_slide.position.z = lerpf(0.0, 0.042, _slide_kick)
	if _ak_bolt and _current_id == "ak47":
		_ak_bolt.position.z = lerpf(-0.04, 0.035, _slide_kick)
	if _scar_bolt and _current_id == "scar20":
		_scar_bolt.position.z = lerpf(-0.04, 0.032, _slide_kick)

	var deploy_drop := (1.0 - _deploy_progress) * -0.18
	var reload_drop := -0.14 if _is_reloading else 0.0
	var reload_tilt := deg_to_rad(-28.0) if _is_reloading else 0.0

	var inspect_pos := Vector3.ZERO
	var inspect_rot := Vector3.ZERO
	if _inspect_timer > 0.0:
		_inspect_timer = maxf(_inspect_timer - dt, 0.0)
		var p := sin(clampf(_inspect_timer / 2.6, 0.0, 1.0) * PI)
		inspect_pos = Vector3(-0.08 * p, 0.03 * p, -0.04 * p)
		inspect_rot = Vector3(deg_to_rad(14.0 * p), deg_to_rad(46.0 * p), deg_to_rad(-24.0 * p))

	var knife_pos := Vector3.ZERO
	var knife_rot := Vector3.ZERO
	if _knife_swing > 0.0 and _current_id == "knife":
		var sp := sin(_knife_swing * PI)
		if _knife_heavy:
			knife_pos = Vector3(-0.04 * sp, -0.02 * sp, -0.14 * sp)
			knife_rot = Vector3(deg_to_rad(-38.0 * sp), deg_to_rad(18.0 * sp), deg_to_rad(25.0 * sp))
		else:
			knife_pos = Vector3(-0.14 * sp, -0.03 * sp, -0.07 * sp)
			knife_rot = Vector3(deg_to_rad(-16.0 * sp), deg_to_rad(52.0 * sp), deg_to_rad(42.0 * sp))

	if _r8_hammer and _current_id == "r8":
		_r8_hammer.rotation.x = lerpf(0.0, deg_to_rad(-42.0), _cock_ratio)
	if _r8_cylinder and _current_id == "r8":
		_r8_cylinder.rotation.z = lerpf(0.0, deg_to_rad(45.0), _cock_ratio)

	_base_pos = Vector3(CheatConfig.viewmodel_x, CheatConfig.viewmodel_y, CheatConfig.viewmodel_z)
	position = _base_pos + _recoil_offset + bob_vec + inspect_pos + knife_pos + Vector3(_sway_offset.x, _sway_offset.y + deploy_drop + reload_drop, 0.0)
	rotation = _recoil_rot + inspect_rot + knife_rot + Vector3(reload_tilt + (1.0 - _deploy_progress) * -0.45, 0.0, 0.0)


func _build_muzzle_flash() -> void:
	_muzzle_flash = Node3D.new()
	_muzzle_flash.visible = false
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.85, 0.42, 0.92)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.72, 0.25)
	flash_mat.emission_energy_multiplier = 4.5
	for ang in [0.0, 60.0, 120.0]:
		_add_box(_muzzle_flash, Vector3(0.085, 0.018, 0.025), Vector3.ZERO, flash_mat, Vector3(0.0, 0.0, ang))
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.36)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 4.5
	_muzzle_flash.add_child(_muzzle_light)
	add_child(_muzzle_flash)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3(90.0, 0.0, 0.0), segs: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = height
	cyl.radial_segments = segs
	mi.mesh = cyl
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_extruded_x(parent: Node3D, poly_zy: PackedVector2Array, width_x: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := width_x * 0.5
	var n := poly_zy.size()
	var center := Vector2.ZERO
	for p in poly_zy:
		center += p
	center /= float(n)
	for i in range(n):
		var a := poly_zy[i]
		var b := poly_zy[(i + 1) % n]
		st.add_vertex(Vector3(hx, center.y, center.x))
		st.add_vertex(Vector3(hx, b.y, b.x))
		st.add_vertex(Vector3(hx, a.y, a.x))
		st.add_vertex(Vector3(-hx, center.y, center.x))
		st.add_vertex(Vector3(-hx, a.y, a.x))
		st.add_vertex(Vector3(-hx, b.y, b.x))
		var v1 := Vector3(-hx, a.y, a.x)
		var v2 := Vector3(hx, a.y, a.x)
		var v3 := Vector3(hx, b.y, b.x)
		var v4 := Vector3(-hx, b.y, b.x)
		st.add_vertex(v1); st.add_vertex(v2); st.add_vertex(v3)
		st.add_vertex(v1); st.add_vertex(v3); st.add_vertex(v4)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _lens_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.24, 0.36)
	m.metallic = 0.96
	m.roughness = 0.04
	m.clearcoat = 0.85
	m.emission_enabled = true
	m.emission = Color(0.06, 0.22, 0.32)
	m.emission_energy_multiplier = 0.45
	return m


func _add_muzzle(parent: Node3D, pos: Vector3) -> void:
	var m := Node3D.new()
	m.name = "MuzzlePoint"
	m.position = pos
	parent.add_child(m)


func _build_tactical_hands(parent: Node3D, two_handed_rifle: bool, grip_pos: Vector3, support_pos: Vector3) -> void:
	var glove := MaterialLibrary.get_mat("glove_kevlar")
	var sleeve := MaterialLibrary.get_mat("sleeve_tactical")
	var skin := MaterialLibrary.get_mat("skin_hand")
	var dark := MaterialLibrary.get_mat("weapon_dark")

	_add_box(parent, Vector3(0.046, 0.052, 0.072), grip_pos + Vector3(0.008, 0.012, 0.015), glove, Vector3(14.0, 0.0, 0.0))
	_add_box(parent, Vector3(0.042, 0.016, 0.048), grip_pos + Vector3(0.008, 0.040, 0.014), dark, Vector3(14.0, 0.0, 0.0))
	for fi in range(3):
		_add_box(parent, Vector3(0.038, 0.014, 0.015), grip_pos + Vector3(-0.005, 0.002 - fi * 0.016, -0.022), skin)
	_add_cyl(parent, 0.032, 0.044, 0.28, grip_pos + Vector3(0.065, -0.045, 0.165), sleeve, Vector3(74.0, -22.0, 0.0), 14)

	if two_handed_rifle:
		_add_box(parent, Vector3(0.056, 0.036, 0.074), support_pos, glove, Vector3(0.0, 12.0, 0.0))
		_add_box(parent, Vector3(0.022, 0.020, 0.058), support_pos + Vector3(-0.024, 0.014, -0.006), skin)
		_add_cyl(parent, 0.032, 0.046, 0.34, support_pos + Vector3(-0.145, -0.070, 0.145), sleeve, Vector3(68.0, 38.0, 0.0), 14)
	else:
		_add_box(parent, Vector3(0.050, 0.050, 0.068), support_pos, glove, Vector3(14.0, 18.0, 0.0))
		_add_cyl(parent, 0.030, 0.042, 0.30, support_pos + Vector3(-0.125, -0.065, 0.155), sleeve, Vector3(66.0, 34.0, 0.0), 14)


func _build_scope(parent: Node3D, pos: Vector3, length_scale: float = 1.0) -> void:
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var lens := _lens_mat()

	_add_box(parent, Vector3(0.022, 0.010, 0.21 * length_scale), pos + Vector3(0.0, -0.026, -0.02), dark)
	for i in range(6):
		_add_box(parent, Vector3(0.024, 0.005, 0.010), pos + Vector3(0.0, -0.020, (0.06 - i * 0.032) * length_scale), steel)
	for rz in [-0.075 * length_scale, 0.035 * length_scale]:
		_add_cyl(parent, 0.021, 0.021, 0.020, pos + Vector3(0.0, 0.0, rz), steel, Vector3(90.0, 0.0, 0.0), 16)
		_add_box(parent, Vector3(0.022, 0.026, 0.018), pos + Vector3(0.0, -0.015, rz), dark)

	_add_cyl(parent, 0.017, 0.017, 0.22 * length_scale, pos, dark, Vector3(90.0, 0.0, 0.0), 20)
	_add_cyl(parent, 0.027, 0.018, 0.07 * length_scale, pos + Vector3(0.0, 0.0, -0.135 * length_scale), dark, Vector3(90.0, 0.0, 0.0), 20)
	_add_cyl(parent, 0.023, 0.020, 0.05 * length_scale, pos + Vector3(0.0, 0.0, 0.115 * length_scale), dark, Vector3(90.0, 0.0, 0.0), 20)
	_add_cyl(parent, 0.021, 0.021, 0.006, pos + Vector3(0.0, 0.0, 0.140 * length_scale), lens, Vector3(90.0, 0.0, 0.0), 20)
	_add_cyl(parent, 0.024, 0.024, 0.006, pos + Vector3(0.0, 0.0, -0.170 * length_scale), lens, Vector3(90.0, 0.0, 0.0), 20)
	_add_cyl(parent, 0.009, 0.009, 0.018, pos + Vector3(0.0, 0.021, -0.02), steel, Vector3(0.0, 0.0, 0.0), 12)
	_add_cyl(parent, 0.009, 0.009, 0.018, pos + Vector3(-0.021, 0.0, -0.02), steel, Vector3(0.0, 0.0, 90.0), 12)


func _build_r8() -> void:
	var root := Node3D.new()
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var grip := MaterialLibrary.get_mat("weapon_grip")
	var tritium := MaterialLibrary.get_mat("weapon_tritium")

	var frame_poly := PackedVector2Array([
		Vector2(0.015, 0.038), Vector2(-0.095, 0.044), Vector2(-0.245, 0.044),
		Vector2(-0.252, 0.012), Vector2(-0.095, 0.006), Vector2(0.015, -0.014)
	])
	var r8_frame := _add_extruded_x(root, frame_poly, 0.030, Vector3.ZERO, steel)
	_register_skin_mesh("r8", r8_frame, steel)
	_add_box(root, Vector3(0.028, 0.022, 0.16), Vector3(0.0, 0.028, -0.17), dark)
	_add_box(root, Vector3(0.024, 0.010, 0.24), Vector3(0.0, 0.049, -0.13), dark)
	for v in range(4):
		_add_box(root, Vector3(0.031, 0.007, 0.020), Vector3(0.0, 0.041, -0.12 - v * 0.034), steel)
	var r8_brl := _add_cyl(root, 0.013, 0.013, 0.18, Vector3(0.0, 0.028, -0.175), steel, Vector3(90.0, 0.0, 0.0), 18)
	_register_skin_mesh("r8", r8_brl, steel)

	_r8_cylinder = Node3D.new()
	_r8_cylinder.position = Vector3(0.0, 0.018, -0.048)
	root.add_child(_r8_cylinder)
	var r8_cyl := _add_cyl(_r8_cylinder, 0.027, 0.027, 0.056, Vector3.ZERO, steel, Vector3(90.0, 0.0, 0.0), 20)
	_register_skin_mesh("r8", r8_cyl, steel)
	for f in range(8):
		var ang := float(f) * TAU / 8.0
		_add_cyl(_r8_cylinder, 0.005, 0.005, 0.048, Vector3(cos(ang) * 0.024, sin(ang) * 0.024, 0.0), dark, Vector3(90.0, 0.0, 0.0), 8)

	_add_box(root, Vector3(0.010, 0.005, 0.044), Vector3(0.0, -0.026, -0.024), steel)
	_add_box(root, Vector3(0.008, 0.024, 0.007), Vector3(0.0, -0.015, -0.044), steel, Vector3(18.0, 0.0, 0.0))
	_add_box(root, Vector3(0.006, 0.018, 0.006), Vector3(0.0, -0.012, -0.020), dark, Vector3(-22.0, 0.0, 0.0))

	_r8_hammer = _add_box(root, Vector3(0.011, 0.026, 0.022), Vector3(0.0, 0.046, 0.016), dark)
	_add_box(root, Vector3(0.032, 0.112, 0.050), Vector3(0.0, -0.054, 0.024), grip, Vector3(17.0, 0.0, 0.0))
	_add_box(root, Vector3(0.007, 0.012, 0.016), Vector3(0.0, 0.058, -0.242), dark)
	_add_box(root, Vector3(0.004, 0.004, 0.004), Vector3(0.0, 0.061, -0.240), tritium)
	_add_box(root, Vector3(0.020, 0.010, 0.012), Vector3(0.0, 0.057, -0.010), dark)
	_add_muzzle(root, Vector3(0.0, 0.028, -0.27))

	_build_tactical_hands(root, false, Vector3(0.0, -0.046, 0.020), Vector3(-0.018, -0.054, 0.014))
	add_child(root)
	_weapon_roots["r8"] = root


func _build_ssg08() -> void:
	var root := Node3D.new()
	var stock := MaterialLibrary.get_mat("weapon_ssg_olive")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var rubber := MaterialLibrary.get_mat("weapon_rubber")

	var stock_poly := PackedVector2Array([
		Vector2(0.19, 0.015), Vector2(0.19, -0.075), Vector2(0.06, -0.055),
		Vector2(0.02, -0.105), Vector2(-0.02, -0.105), Vector2(-0.02, -0.042),
		Vector2(-0.31, -0.028), Vector2(-0.31, 0.018), Vector2(0.04, 0.022), Vector2(0.10, 0.032)
	])
	var ssg_body := _add_extruded_x(root, stock_poly, 0.048, Vector3.ZERO, stock)
	_register_skin_mesh("ssg08", ssg_body, stock)
	_add_box(root, Vector3(0.050, 0.092, 0.022), Vector3(0.0, -0.030, 0.195), rubber)
	_add_box(root, Vector3(0.052, 0.024, 0.115), Vector3(0.0, 0.034, 0.11), rubber)
	_add_box(root, Vector3(0.036, 0.022, 0.092), Vector3(0.0, -0.048, -0.14), dark)
	_add_cyl(root, 0.021, 0.021, 0.19, Vector3(0.0, 0.028, -0.06), dark, Vector3(90.0, 0.0, 0.0), 18)
	_add_box(root, Vector3(0.022, 0.014, 0.065), Vector3(0.012, 0.028, -0.04), steel)
	_add_cyl(root, 0.005, 0.005, 0.040, Vector3(0.028, 0.020, -0.015), steel, Vector3(0.0, 0.0, 70.0), 10)
	_add_cyl(root, 0.012, 0.015, 0.50, Vector3(0.0, 0.028, -0.40), dark, Vector3(90.0, 0.0, 0.0), 18)
	_add_box(root, Vector3(0.026, 0.026, 0.048), Vector3(0.0, 0.028, -0.66), steel)

	_build_scope(root, Vector3(0.0, 0.075, -0.08), 0.94)
	_add_muzzle(root, Vector3(0.0, 0.028, -0.69))
	_build_tactical_hands(root, true, Vector3(0.0, -0.065, 0.005), Vector3(0.0, -0.018, -0.23))
	add_child(root)
	_weapon_roots["ssg08"] = root


func _build_awp() -> void:
	var root := Node3D.new()
	var green := MaterialLibrary.get_mat("weapon_awp_green")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var rubber := MaterialLibrary.get_mat("weapon_rubber")

	var aw_lower := PackedVector2Array([
		Vector2(0.21, 0.015), Vector2(0.21, -0.085), Vector2(0.05, -0.078),
		Vector2(0.02, -0.115), Vector2(-0.03, -0.115), Vector2(-0.04, -0.048),
		Vector2(-0.34, -0.038), Vector2(-0.34, 0.020), Vector2(0.04, 0.024)
	])
	var awp_body := _add_extruded_x(root, aw_lower, 0.056, Vector3.ZERO, green)
	_register_skin_mesh("awp", awp_body, green)
	_add_box(root, Vector3(0.058, 0.104, 0.026), Vector3(0.0, -0.035, 0.215), rubber)
	_add_box(root, Vector3(0.058, 0.028, 0.130), Vector3(0.0, 0.032, 0.115), rubber)
	_add_box(root, Vector3(0.040, 0.058, 0.085), Vector3(0.0, -0.062, -0.13), dark)
	_add_cyl(root, 0.008, 0.008, 0.18, Vector3(-0.024, -0.046, -0.25), dark, Vector3(90.0, 0.0, 0.0), 10)
	_add_cyl(root, 0.008, 0.008, 0.18, Vector3(0.024, -0.046, -0.25), dark, Vector3(90.0, 0.0, 0.0), 10)

	_add_box(root, Vector3(0.046, 0.044, 0.22), Vector3(0.0, 0.032, -0.06), dark)
	_add_cyl(root, 0.011, 0.011, 0.06, Vector3(0.018, 0.036, -0.04), steel, Vector3(90.0, 0.0, 0.0), 12)
	_add_cyl(root, 0.006, 0.006, 0.048, Vector3(0.036, 0.024, -0.01), steel, Vector3(0.0, 0.0, 65.0), 10)
	_add_cyl(root, 0.015, 0.018, 0.56, Vector3(0.0, 0.034, -0.44), dark, Vector3(90.0, 0.0, 0.0), 20)
	_add_box(root, Vector3(0.042, 0.034, 0.064), Vector3(0.0, 0.034, -0.74), steel)
	_add_box(root, Vector3(0.044, 0.018, 0.014), Vector3(0.0, 0.034, -0.728), dark)
	_add_box(root, Vector3(0.044, 0.018, 0.014), Vector3(0.0, 0.034, -0.752), dark)

	_build_scope(root, Vector3(0.0, 0.086, -0.085), 1.12)
	_add_muzzle(root, Vector3(0.0, 0.034, -0.78))
	_build_tactical_hands(root, true, Vector3(0.0, -0.068, 0.0), Vector3(0.0, -0.024, -0.25))
	add_child(root)
	_weapon_roots["awp"] = root


func _build_deagle() -> void:
	var root := Node3D.new()
	var chrome := MaterialLibrary.get_mat("weapon_chrome")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var rubber := MaterialLibrary.get_mat("weapon_rubber")
	var tritium := MaterialLibrary.get_mat("weapon_tritium")

	var slide_holder := Node3D.new()
	root.add_child(slide_holder)

	var slide_poly := PackedVector2Array([
		Vector2(0.032, 0.008), Vector2(0.032, 0.046), Vector2(-0.185, 0.046),
		Vector2(-0.198, 0.032), Vector2(-0.198, 0.008)
	])
	_deagle_slide = _add_extruded_x(slide_holder, slide_poly, 0.038, Vector3.ZERO, chrome)
	_register_skin_mesh("deagle", _deagle_slide, chrome)
	var d_top := _add_box(slide_holder, Vector3(0.026, 0.010, 0.21), Vector3(0.0, 0.050, -0.080), chrome)
	_register_skin_mesh("deagle", d_top, chrome)
	_add_box(slide_holder, Vector3(0.024, 0.012, 0.058), Vector3(0.008, 0.044, -0.058), steel)
	for s in range(6):
		_add_box(slide_holder, Vector3(0.040, 0.026, 0.004), Vector3(0.0, 0.026, 0.022 - s * 0.009), steel)

	var d_low := _add_box(root, Vector3(0.034, 0.024, 0.205), Vector3(0.0, -0.006, -0.088), chrome)
	_register_skin_mesh("deagle", d_low, chrome)
	_add_cyl(root, 0.010, 0.010, 0.018, Vector3(0.0, 0.026, -0.198), rubber, Vector3(90.0, 0.0, 0.0), 14)
	_add_box(root, Vector3(0.012, 0.006, 0.046), Vector3(0.0, -0.026, -0.034), chrome)
	_add_box(root, Vector3(0.010, 0.020, 0.008), Vector3(0.0, -0.016, -0.056), chrome, Vector3(15.0, 0.0, 0.0))
	_add_box(root, Vector3(0.007, 0.016, 0.007), Vector3(0.0, -0.012, -0.026), rubber, Vector3(-20.0, 0.0, 0.0))
	_add_box(root, Vector3(0.010, 0.014, 0.016), Vector3(0.0, 0.044, 0.038), steel, Vector3(-25.0, 0.0, 0.0))
	_add_box(root, Vector3(0.038, 0.112, 0.052), Vector3(0.0, -0.054, 0.006), rubber, Vector3(15.0, 0.0, 0.0))
	_add_box(root, Vector3(0.036, 0.010, 0.056), Vector3(0.0, -0.110, 0.020), steel, Vector3(15.0, 0.0, 0.0))
	_add_box(root, Vector3(0.007, 0.009, 0.014), Vector3(0.0, 0.058, -0.175), steel)
	_add_box(root, Vector3(0.004, 0.004, 0.004), Vector3(0.0, 0.060, -0.172), tritium)
	_add_box(root, Vector3(0.022, 0.009, 0.012), Vector3(0.0, 0.058, 0.022), steel)
	_add_box(root, Vector3(0.003, 0.003, 0.003), Vector3(-0.007, 0.060, 0.023), tritium)
	_add_box(root, Vector3(0.003, 0.003, 0.003), Vector3(0.007, 0.060, 0.023), tritium)
	_add_muzzle(root, Vector3(0.0, 0.028, -0.21))

	_build_tactical_hands(root, false, Vector3(0.0, -0.048, 0.006), Vector3(-0.018, -0.056, 0.002))
	add_child(root)
	_weapon_roots["deagle"] = root


func _build_knife() -> void:
	var root := Node3D.new()
	var blade_mat := MaterialLibrary.get_mat("weapon_damascus")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var rubber := MaterialLibrary.get_mat("weapon_rubber")
	var steel := MaterialLibrary.get_mat("weapon_steel")

	var blade_holder := Node3D.new()
	blade_holder.position = Vector3(-0.05, -0.02, -0.03)
	blade_holder.rotation_degrees = Vector3(14.0, 24.0, -12.0)
	root.add_child(blade_holder)

	var blade_poly := PackedVector2Array([
		Vector2(-0.02, 0.016), Vector2(-0.14, 0.016), Vector2(-0.195, 0.002),
		Vector2(-0.155, -0.016), Vector2(-0.02, -0.016)
	])
	var k_blade := _add_extruded_x(blade_holder, blade_poly, 0.005, Vector3.ZERO, blade_mat)
	_register_skin_mesh("knife", k_blade, blade_mat)
	_add_box(blade_holder, Vector3(0.007, 0.005, 0.095), Vector3(0.0, 0.005, -0.088), dark)
	_add_box(blade_holder, Vector3(0.016, 0.050, 0.014), Vector3(0.0, 0.0, -0.016), steel)
	_add_cyl(blade_holder, 0.016, 0.017, 0.115, Vector3(0.0, 0.0, 0.048), rubber, Vector3(90.0, 0.0, 0.0), 14)
	for r in range(4):
		_add_cyl(blade_holder, 0.018, 0.018, 0.006, Vector3(0.0, 0.0, 0.015 + r * 0.022), dark, Vector3(90.0, 0.0, 0.0), 14)
	_add_cyl(blade_holder, 0.018, 0.015, 0.016, Vector3(0.0, 0.0, 0.112), steel, Vector3(90.0, 0.0, 0.0), 14)
	_add_muzzle(root, Vector3(-0.10, 0.0, -0.22))

	_build_tactical_hands(root, false, Vector3(-0.045, -0.028, 0.020), Vector3(-0.14, -0.09, 0.08))
	add_child(root)
	_weapon_roots["knife"] = root


func _build_scar20() -> void:
	var root := Node3D.new()
	var tan_m := MaterialLibrary.get_mat("weapon_scar_tan")
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var rubber := MaterialLibrary.get_mat("weapon_rubber")

	var upper_poly := PackedVector2Array([
		Vector2(0.18, 0.036), Vector2(0.18, -0.028), Vector2(0.02, -0.022),
		Vector2(-0.04, -0.042), Vector2(-0.35, -0.030), Vector2(-0.35, 0.038)
	])
	var scar_body := _add_extruded_x(root, upper_poly, 0.052, Vector3.ZERO, tan_m)
	_register_skin_mesh("scar20", scar_body, tan_m)
	_add_box(root, Vector3(0.056, 0.095, 0.024), Vector3(0.0, -0.015, 0.195), rubber) # Stock buttpad
	var scar_cheek := _add_box(root, Vector3(0.056, 0.024, 0.11), Vector3(0.0, 0.042, 0.10), tan_m) # Cheek riser
	_register_skin_mesh("scar20", scar_cheek, tan_m)
	_add_box(root, Vector3(0.036, 0.092, 0.046), Vector3(0.0, -0.068, 0.005), dark, Vector3(16.0, 0.0, 0.0)) # Grip
	_add_box(root, Vector3(0.038, 0.105, 0.068), Vector3(0.0, -0.082, -0.14), dark) # 20-rd SCAR mag
	_scar_bolt = _add_box(root, Vector3(0.016, 0.014, 0.055), Vector3(0.028, 0.022, -0.04), steel)
	_add_box(root, Vector3(0.046, 0.010, 0.34), Vector3(0.0, 0.044, -0.17), dark) # Top rail
	_add_cyl(root, 0.014, 0.016, 0.38, Vector3(0.0, 0.020, -0.50), dark, Vector3(90.0, 0.0, 0.0), 18)
	_add_box(root, Vector3(0.032, 0.030, 0.055), Vector3(0.0, 0.020, -0.70), steel) # Flash hider

	_build_scope(root, Vector3(0.0, 0.082, -0.09), 1.02)
	_add_muzzle(root, Vector3(0.0, 0.020, -0.74))
	_build_tactical_hands(root, true, Vector3(0.0, -0.062, 0.005), Vector3(0.0, -0.022, -0.24))
	add_child(root)
	_weapon_roots["scar20"] = root


func _build_ak47() -> void:
	var root := Node3D.new()
	var dark := MaterialLibrary.get_mat("weapon_dark")
	var steel := MaterialLibrary.get_mat("weapon_steel")
	var wood := MaterialLibrary.get_mat("weapon_grip")
	var tritium := MaterialLibrary.get_mat("weapon_tritium")

	# Stamped steel receiver + dust cover
	var ak_rec := _add_box(root, Vector3(0.044, 0.058, 0.25), Vector3(0.0, 0.012, -0.06), dark)
	_register_skin_mesh("ak47", ak_rec, dark)
	var ak_cov := _add_box(root, Vector3(0.040, 0.024, 0.22), Vector3(0.0, 0.046, -0.06), steel)
	_register_skin_mesh("ak47", ak_cov, steel)
	_ak_bolt = _add_box(root, Vector3(0.016, 0.014, 0.062), Vector3(0.024, 0.024, -0.04), steel)

	# Iconic AK walnut stock, handguard, pistol grip & curved 30-rd steel mag
	var ak_stk := _add_box(root, Vector3(0.042, 0.072, 0.22), Vector3(0.0, -0.012, 0.16), wood, Vector3(-7.0, 0.0, 0.0))
	_register_skin_mesh("ak47", ak_stk, wood)
	var ak_hg := _add_box(root, Vector3(0.044, 0.054, 0.19), Vector3(0.0, 0.008, -0.28), wood)
	_register_skin_mesh("ak47", ak_hg, wood)
	_add_box(root, Vector3(0.032, 0.095, 0.044), Vector3(0.0, -0.064, 0.01), wood, Vector3(18.0, 0.0, 0.0))
	_add_box(root, Vector3(0.034, 0.095, 0.056), Vector3(0.0, -0.068, -0.13), dark, Vector3(-12.0, 0.0, 0.0))
	_add_box(root, Vector3(0.033, 0.095, 0.054), Vector3(0.0, -0.145, -0.155), dark, Vector3(-28.0, 0.0, 0.0))

	# Gas tube, front sight post, barrel & slant compensator
	_add_cyl(root, 0.011, 0.011, 0.20, Vector3(0.0, 0.034, -0.28), dark, Vector3(90.0, 0.0, 0.0), 14)
	_add_cyl(root, 0.011, 0.012, 0.34, Vector3(0.0, 0.016, -0.44), dark, Vector3(90.0, 0.0, 0.0), 16)
	_add_box(root, Vector3(0.012, 0.038, 0.018), Vector3(0.0, 0.038, -0.56), dark)
	_add_box(root, Vector3(0.004, 0.004, 0.004), Vector3(0.0, 0.056, -0.56), tritium)
	_add_cyl(root, 0.014, 0.014, 0.038, Vector3(0.0, 0.016, -0.62), steel, Vector3(90.0, 0.0, 0.0), 14)
	_add_muzzle(root, Vector3(0.0, 0.016, -0.65))

	_build_tactical_hands(root, true, Vector3(0.0, -0.060, 0.010), Vector3(0.0, -0.016, -0.26))
	add_child(root)
	_weapon_roots["ak47"] = root

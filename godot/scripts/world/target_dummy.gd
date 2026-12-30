class_name TargetDummy
extends Node3D

## CS:GO proportioned target dummy with Head (4x), Chest (1x), Stomach (1.25x), Arms (1x), Legs (0.75x) hitboxes
## and dual-pass Visible + XQZ Chams support.

signal dummy_hit(dummy_name: String, zone: String, damage: int, killed: bool, wallbanged: bool)

@export var dummy_label: String = "Bot Target"
@export var strafe_enabled: bool = false
@export var strafe_amplitude_m: float = 2.6
@export var strafe_speed_hu: float = 200.0

var hp: int = 100
var max_hp: int = 100
var has_kevlar: bool = true
var has_helmet: bool = true
var is_dead: bool = false
var weapon_id: String = "deagle"
var aa_active: bool = false

var _origin_pos: Vector3 = Vector3.ZERO
var _strafe_phase: float = 0.0
var _respawn_timer: float = 0.0
var _flash_timer: float = 0.0
var _last_hit_text: String = ""
var _last_hit_timer: float = 0.0

var _status_label: Label3D = null
var _chams_entries: Array[Dictionary] = []
var _armor_meshes: Array[MeshInstance3D] = []
var _hitboxes: Array[Area3D] = []
var _body_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _armor_mat: StandardMaterial3D
var _chams_vis_mat: StandardMaterial3D = null
var _chams_xqz_mat: StandardMaterial3D = null
var _last_chams_sig: String = ""


func _ready() -> void:
	_origin_pos = position
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.72, 0.62, 0.48)
	_body_mat.roughness = 0.72

	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = Color(0.86, 0.72, 0.58)
	_head_mat.roughness = 0.68

	_armor_mat = StandardMaterial3D.new()
	_armor_mat.albedo_color = Color(0.18, 0.24, 0.34)
	_armor_mat.roughness = 0.55

	_build_dummy_geometry()
	_update_visuals()
	_sync_chams()


func _physics_process(delta: float) -> void:
	_sync_chams()
	if CheatConfig.chams_enabled and CheatConfig.chams_style == "glow" and _chams_vis_mat != null:
		var e := 1.45 + 0.55 * sin(Time.get_ticks_msec() * 0.0055)
		_chams_vis_mat.emission_energy_multiplier = e
		if _chams_xqz_mat != null:
			_chams_xqz_mat.emission_energy_multiplier = e * 0.85

	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			respawn()
		return

	if strafe_enabled:
		var speed_m := CSGOMovement.hu_to_meters(strafe_speed_hu)
		var omega := speed_m / maxf(strafe_amplitude_m, 0.5)
		_strafe_phase += delta * omega
		position.x = _origin_pos.x + sin(_strafe_phase) * strafe_amplitude_m

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_body_mat.emission_enabled = false
			_head_mat.emission_enabled = false

	if _last_hit_timer > 0.0:
		_last_hit_timer -= delta
		if _last_hit_timer <= 0.0:
			_last_hit_text = ""
			_update_label()


func set_armor(kevlar: bool, helmet: bool) -> void:
	has_kevlar = kevlar
	has_helmet = helmet
	_update_visuals()


func respawn() -> void:
	hp = max_hp
	is_dead = false
	_last_hit_text = ""
	visible = true
	for hb in _hitboxes:
		hb.monitorable = true
		hb.monitoring = true
		for child in hb.get_children():
			if child is CollisionShape3D:
				child.disabled = false
	_update_visuals()


func apply_hit(zone: String, damage: int, wallbanged: bool = false, _attacker_weapon: String = "") -> void:
	if is_dead:
		return
	hp = maxi(hp - damage, 0)
	_flash_timer = 0.11
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.9, 0.15, 0.1)
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1.0, 0.65, 0.1) if zone == "head" else Color(0.9, 0.15, 0.1)

	var wb_tag := " [WB]" if wallbanged else ""
	_last_hit_text = "-%d %s%s" % [damage, zone.to_upper(), wb_tag]
	_last_hit_timer = 1.6

	var killed := hp <= 0
	if killed:
		is_dead = true
		_respawn_timer = 1.8
		visible = false
		for hb in _hitboxes:
			for child in hb.get_children():
				if child is CollisionShape3D:
					child.disabled = true

	_update_label()
	dummy_hit.emit(dummy_label, zone, damage, killed, wallbanged)


func _update_visuals() -> void:
	for am in _armor_meshes:
		var is_helmet := am.name == "HelmetMesh"
		am.visible = has_helmet if is_helmet else has_kevlar
	_update_label()


func _update_label() -> void:
	if not _status_label:
		return
	var armor_tag := "K+H" if (has_kevlar and has_helmet) else ("K" if has_kevlar else "NO ARMOR")
	var txt := "%s\n%d HP [%s]" % [dummy_label, hp, armor_tag]
	if _last_hit_text != "":
		txt += "\n" + _last_hit_text
	_status_label.text = txt
	_status_label.modulate = Color(1.0, 0.85, 0.25) if _last_hit_text.contains("HEAD") else Color(0.95, 0.96, 0.98)


func _build_dummy_geometry() -> void:
	_add_hitbox_sphere("head", Vector3(0.0, 1.63, 0.0), 0.135, _head_mat)
	var helmet := MeshInstance3D.new()
	helmet.name = "HelmetMesh"
	var h_mesh := SphereMesh.new()
	h_mesh.radius = 0.145
	h_mesh.height = 0.24
	helmet.mesh = h_mesh
	helmet.position = Vector3(0.0, 1.66, 0.0)
	helmet.material_override = _armor_mat
	add_child(helmet)
	_armor_meshes.append(helmet)
	_chams_entries.append({"mesh": helmet, "base_mat": _armor_mat})

	_add_hitbox_box("chest", Vector3(0.0, 1.28, 0.0), Vector3(0.42, 0.34, 0.24), _body_mat)
	var vest := MeshInstance3D.new()
	vest.name = "VestMesh"
	var v_mesh := BoxMesh.new()
	v_mesh.size = Vector3(0.45, 0.48, 0.27)
	vest.mesh = v_mesh
	vest.position = Vector3(0.0, 1.18, 0.0)
	vest.material_override = _armor_mat
	add_child(vest)
	_armor_meshes.append(vest)
	_chams_entries.append({"mesh": vest, "base_mat": _armor_mat})

	_add_hitbox_box("stomach", Vector3(0.0, 0.96, 0.0), Vector3(0.38, 0.28, 0.22), _body_mat)
	_add_hitbox_box("arm", Vector3(-0.30, 1.18, 0.0), Vector3(0.13, 0.56, 0.14), _body_mat)
	_add_hitbox_box("arm", Vector3(0.30, 1.18, 0.0), Vector3(0.13, 0.56, 0.14), _body_mat)
	_add_hitbox_box("leg", Vector3(-0.11, 0.41, 0.0), Vector3(0.16, 0.82, 0.18), _body_mat)
	_add_hitbox_box("leg", Vector3(0.11, 0.41, 0.0), Vector3(0.16, 0.82, 0.18), _body_mat)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 2.08, 0.0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 32
	_status_label.outline_size = 6
	add_child(_status_label)


func _add_hitbox_box(zone: String, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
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

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	area.add_child(mi)
	_chams_entries.append({"mesh": mi, "base_mat": mat})

	add_child(area)
	_hitboxes.append(area)


func _add_hitbox_sphere(zone: String, pos: Vector3, radius: float, mat: StandardMaterial3D) -> void:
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

	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.material_override = mat
	area.add_child(mi)
	_chams_entries.append({"mesh": mi, "base_mat": mat})

	add_child(area)
	_hitboxes.append(area)


func _sync_chams() -> void:
	var sig := "%s|%s|%s|%s|%s" % [
		str(CheatConfig.chams_enabled),
		str(CheatConfig.chams_xqz),
		CheatConfig.chams_style,
		CheatConfig.chams_color.to_html(),
		CheatConfig.chams_xqz_color.to_html(),
	]
	if sig == _last_chams_sig:
		return
	_last_chams_sig = sig

	if CheatConfig.chams_enabled:
		if _chams_vis_mat == null:
			_chams_vis_mat = StandardMaterial3D.new()
		if _chams_xqz_mat == null:
			_chams_xqz_mat = StandardMaterial3D.new()

		_configure_cham(_chams_vis_mat, CheatConfig.chams_color, CheatConfig.chams_style, false)
		_chams_vis_mat.render_priority = 11

		var final_mat: Material = _chams_vis_mat
		if CheatConfig.chams_xqz:
			_configure_cham(_chams_xqz_mat, CheatConfig.chams_xqz_color, CheatConfig.chams_style, true)
			_chams_xqz_mat.render_priority = 10
			_chams_xqz_mat.next_pass = _chams_vis_mat
			final_mat = _chams_xqz_mat
		else:
			_chams_xqz_mat.next_pass = null

		if CheatConfig.chams_style == "wireframe":
			final_mat = _build_wireframe_cham()

		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_override = final_mat
	else:
		for entry in _chams_entries:
			var mi: MeshInstance3D = entry["mesh"]
			if is_instance_valid(mi):
				mi.material_override = entry["base_mat"]


func _configure_cham(mat: StandardMaterial3D, col: Color, style: String, is_xqz: bool) -> void:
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
		_:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			mat.metallic = 0.0
			mat.roughness = 1.0
			mat.clearcoat = 0.0
			mat.emission_enabled = false
			mat.rim_enabled = false


func _build_wireframe_cham() -> ShaderMaterial:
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

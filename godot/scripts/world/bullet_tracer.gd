class_name BulletTracer
extends Node3D

## Short-lived 3D combat VFX with zero freed-lambda leaks (all lifetimes bound via node-owned Tweens):
## Tracers, dual-layer bullet decals, impact sparks/blood burst, brass shell casings,
## wireframe impact boxes, sound ESP rings, hit matrix ghosts, damage popups, and kill lightning.

static var _active_decals: Array[Node3D] = []
const MAX_DECALS: int = 90


static func _prune_decals() -> void:
	var alive: Array[Node3D] = []
	for d in _active_decals:
		if is_instance_valid(d):
			alive.append(d)
	_active_decals = alive


static func clear_decals() -> void:
	_active_decals.clear()


static func spawn_tracer(parent: Node, start_pos: Vector3, end_pos: Vector3, color: Color = Color(1.0, 0.86, 0.42)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var dist := start_pos.distance_to(end_pos)
	if dist < 0.05:
		return

	var tracer := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.015, 0.015, dist)
	tracer.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.4
	tracer.material_override = mat

	parent.add_child(tracer)
	tracer.global_position = (start_pos + end_pos) * 0.5
	var up := Vector3.UP if absf((end_pos - start_pos).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	tracer.look_at(end_pos, up)

	var tween := tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, 0.24)
	tween.tween_callback(tracer.queue_free)


static func spawn_impact(parent: Node, pos: Vector3, normal: Vector3, is_hit_flesh: bool = false, is_wallbang_exit: bool = false, is_headshot: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return

	_prune_decals()

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + normal * 0.008
	if normal.length_squared() > 0.01:
		var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		root.look_at(root.global_position + normal, up)

	# Outer chip ring + dark inner bullet hole
	var outer := MeshInstance3D.new()
	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = 0.036 if not is_hit_flesh else 0.048
	outer_mesh.bottom_radius = outer_mesh.top_radius
	outer_mesh.height = 0.005
	outer_mesh.radial_segments = 10
	outer.mesh = outer_mesh
	outer.rotation.x = PI * 0.5
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if is_hit_flesh:
		outer_mat.albedo_color = Color(0.75, 0.06, 0.06)
	elif is_wallbang_exit:
		outer_mat.albedo_color = Color(0.95, 0.52, 0.14)
	else:
		outer_mat.albedo_color = Color(0.46, 0.42, 0.36)
	outer.material_override = outer_mat
	root.add_child(outer)

	if not is_hit_flesh:
		var core := MeshInstance3D.new()
		var core_mesh := CylinderMesh.new()
		core_mesh.top_radius = 0.018
		core_mesh.bottom_radius = 0.018
		core_mesh.height = 0.007
		core_mesh.radial_segments = 8
		core.mesh = core_mesh
		core.rotation.x = PI * 0.5
		var core_mat := StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(0.05, 0.05, 0.05)
		core.material_override = core_mat
		root.add_child(core)

	_active_decals.append(root)
	while _active_decals.size() > MAX_DECALS:
		var oldest: Node3D = _active_decals.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	# Node-owned Tween auto-cancels if scene/node frees — ZERO freed lambda errors!
	var tw := root.create_tween()
	tw.tween_interval(12.0)
	tw.tween_callback(root.queue_free)

	# Spawn lively 3D sparks / helmet dink / blood burst
	spawn_impact_sparks(parent, pos, normal, is_hit_flesh, is_headshot)


static func spawn_impact_sparks(parent: Node, pos: Vector3, normal: Vector3, is_flesh: bool, is_headshot: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var spark_count := 7 if is_headshot else (5 if is_flesh else 4)
	var col := Color(1.0, 0.88, 0.25) if is_headshot else (Color(0.92, 0.08, 0.08) if is_flesh else Color(1.0, 0.78, 0.42))
	var n_dir := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP

	for _i in range(spark_count):
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := 0.022 if is_headshot else 0.016
		bm.size = Vector3(sz, sz, sz * 2.2)
		p.mesh = bm

		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 3.0 if is_headshot else 1.8
		p.material_override = mat

		parent.add_child(p)
		p.global_position = pos + n_dir * 0.02
		var scatter := (n_dir + Vector3(randf_range(-0.9, 0.9), randf_range(-0.3, 1.1), randf_range(-0.9, 0.9))).normalized()
		var end_pt := p.global_position + scatter * randf_range(0.25, 0.75) + Vector3(0.0, -0.18, 0.0)
		var life := randf_range(0.14, 0.28)
		var tw := p.create_tween()
		tw.tween_property(p, "global_position", end_pt, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(mat, "albedo_color:a", 0.0, life)
		tw.tween_callback(p.queue_free)


static func spawn_shell_casing(parent: Node, origin: Vector3, right_dir: Vector3, up_dir: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var shell := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0055
	cm.bottom_radius = 0.006
	cm.height = 0.026
	cm.radial_segments = 6
	shell.mesh = cm

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.72, 0.28)
	mat.metallic = 0.92
	mat.roughness = 0.22
	shell.material_override = mat

	parent.add_child(shell)
	shell.global_position = origin
	var peak := origin + right_dir * randf_range(0.22, 0.38) + up_dir * randf_range(0.14, 0.24)
	var drop := peak + right_dir * randf_range(0.18, 0.34) + Vector3(0.0, -1.15, 0.0)
	var spin := Vector3(randf_range(8.0, 16.0), randf_range(6.0, 14.0), randf_range(8.0, 16.0))

	var tw := shell.create_tween()
	tw.tween_property(shell, "global_position", peak, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(shell, "rotation", spin * 0.4, 0.14)
	tw.tween_property(shell, "global_position", drop, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(shell, "rotation", spin, 0.34)
	tw.tween_callback(shell.queue_free)


static func spawn_impact_box(parent: Node, pos: Vector3, color: Color = Color(0.22, 0.65, 1.0, 0.72)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.085, 0.085, 0.085)
	box.mesh = mesh

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 1.6
	box.material_override = mat

	parent.add_child(box)
	box.global_position = pos

	var tw := box.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.tween_callback(box.queue_free)


static func spawn_sound_ring(parent: Node, pos: Vector3, color: Color = Color(0.98, 0.35, 0.65)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.75
	tm.outer_radius = 0.86
	tm.rings = 24
	tm.ring_segments = 8
	ring.mesh = tm

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.albedo_color = Color(color.r, color.g, color.b, 0.75)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	ring.material_override = mat

	parent.add_child(ring)
	ring.global_position = pos + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(0.25, 0.25, 0.25)

	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(2.4, 1.0, 2.4), 0.55)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.tween_callback(ring.queue_free)


static func spawn_hit_matrix(parent: Node, target_pos: Vector3, color: Color = Color(0.25, 0.88, 1.0)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.76
	mi.mesh = cap

	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, wireframe, depth_test_disabled;\nuniform vec4 col : source_color;\nuniform float alpha_val = 0.58;\nvoid fragment() { ALBEDO = col.rgb; ALPHA = alpha_val; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("col", color)
	mat.set_shader_parameter("alpha_val", 0.58)
	mi.material_override = mat

	parent.add_child(mi)
	mi.global_position = target_pos + Vector3(0.0, 0.90, 0.0)

	var tw := mi.create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(mat, "shader_parameter/alpha_val", 0.0, 0.5)
	tw.tween_callback(mi.queue_free)


static func spawn_kill_lightning(parent: Node, pos: Vector3, color: Color = Color(0.45, 0.82, 1.0)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var bolt := Node3D.new()
	parent.add_child(bolt)
	bolt.global_position = pos

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 5.5

	var prev := Vector3(0.0, 0.2, 0.0)
	for seg in range(6):
		var next_p := Vector3(randf_range(-0.45, 0.45), float(seg + 1) * 1.45, randf_range(-0.45, 0.45))
		var seg_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.045, 0.045, prev.distance_to(next_p))
		seg_mi.mesh = bm
		seg_mi.material_override = mat
		bolt.add_child(seg_mi)
		seg_mi.position = (prev + next_p) * 0.5
		seg_mi.look_at(bolt.global_position + next_p, Vector3.UP)
		prev = next_p

	var flash := OmniLight3D.new()
	flash.light_color = color
	flash.light_energy = 5.0
	flash.omni_range = 8.0
	flash.position = Vector3(0.0, 1.8, 0.0)
	bolt.add_child(flash)

	var tw := bolt.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(flash, "light_energy", 0.0, 0.35)
	tw.tween_callback(bolt.queue_free)


static func spawn_damage_popup(parent: Node, world_pos: Vector3, damage: int, is_head: bool, wallbanged: bool) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 44 if is_head else 36
	lbl.outline_size = 8
	var wb := " WB" if wallbanged else ""
	lbl.text = "-%d%s%s" % [damage, " HS!" if is_head else "", wb]
	lbl.modulate = Color(1.0, 0.85, 0.22, 1.0) if is_head else Color(1.0, 0.36, 0.42, 1.0)
	parent.add_child(lbl)
	lbl.global_position = world_pos + Vector3(randf_range(-0.14, 0.14), 0.18, randf_range(-0.14, 0.14))

	var tw := lbl.create_tween()
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.82, 0.82)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.82)
	tw.tween_callback(lbl.queue_free)

class_name MaterialLibrary
extends RefCounted

## Loads 4K Dust2 textures + pre-baked PBR normal maps, builds crisp procedural PBR weapon/character/glove
## materials, and manages Vulkan Forward+ + AMD FSR 2.2 graphics settings.

static var _cache: Dictionary = {}
static var _skin_cache: Dictionary = {}
static var _glb_upgrade_cache: Dictionary = {}
static var _dust2_detail_cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()
	_skin_cache.clear()
	_glb_upgrade_cache.clear()
	_dust2_detail_cache.clear()


static func get_mat(key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]

	var mat: StandardMaterial3D
	match key:
		"sand_ground":
			mat = _build_triplanar("res://assets/textures/dust2_sand_ground.jpg", 0.28, 0.88, 0.0, 2.2, Color(1.0, 0.96, 0.90))
		"sandstone_wall":
			mat = _build_triplanar("res://assets/textures/dust2_sandstone_wall.jpg", 0.25, 0.86, 0.0, 2.5, Color(1.0, 0.97, 0.92))
		"sandstone_trim":
			mat = _build_triplanar("res://assets/textures/dust2_sandstone_wall.jpg", 0.30, 0.82, 0.0, 2.2, Color(0.82, 0.75, 0.65))
		"tunnel_stone":
			mat = _build_triplanar("res://assets/textures/dust2_sandstone_wall.jpg", 0.28, 0.88, 0.0, 2.4, Color(0.68, 0.62, 0.54))
		"wood_door":
			mat = _build_triplanar("res://assets/textures/dust2_wood_door.jpg", 0.38, 0.78, 0.08, 2.4, Color(0.95, 0.90, 0.85))
		"crate":
			mat = _build_crate_material("res://assets/textures/dust2_crate.jpg")
		"concrete_ramp":
			mat = _build_triplanar("res://assets/textures/weapon_gunmetal.jpg", 0.45, 0.88, 0.05, 1.4, Color(0.78, 0.73, 0.64))
		"weapon_steel":
			mat = _build_proc_weapon_mat("brushed", Color(0.68, 0.71, 0.76), 0.90, 0.24, 1.8, 0.15)
		"weapon_chrome":
			mat = _build_proc_weapon_mat("brushed", Color(0.93, 0.95, 0.98), 0.96, 0.13, 1.2, 0.38)
		"weapon_dark":
			mat = _build_proc_weapon_mat("anodized", Color(0.18, 0.19, 0.22), 0.68, 0.40, 1.6, 0.08)
		"weapon_polymer":
			mat = _build_proc_weapon_mat("stipple", Color(0.16, 0.17, 0.19), 0.10, 0.72, 2.4, 0.0)
		"weapon_rubber":
			mat = _build_proc_weapon_mat("knurl", Color(0.14, 0.14, 0.16), 0.05, 0.82, 3.0, 0.0)
		"weapon_awp_green":
			mat = _build_proc_weapon_mat("stipple", Color(0.24, 0.38, 0.24), 0.10, 0.64, 2.0, 0.04)
		"weapon_ssg_olive":
			mat = _build_proc_weapon_mat("stipple", Color(0.32, 0.36, 0.30), 0.12, 0.66, 2.0, 0.04)
		"weapon_scar_tan":
			mat = _build_proc_weapon_mat("anodized", Color(0.74, 0.64, 0.46), 0.35, 0.48, 1.8, 0.06)
		"weapon_grip":
			mat = _build_proc_weapon_mat("walnut", Color(0.42, 0.25, 0.16), 0.05, 0.68, 2.2, 0.12)
		"weapon_damascus":
			mat = _build_proc_weapon_mat("damascus", Color(0.84, 0.87, 0.92), 0.95, 0.16, 2.0, 0.28)
		"weapon_tritium":
			mat = _build_emissive_mat(Color(0.28, 1.0, 0.42), 2.4)
		"glove_kevlar":
			mat = _build_proc_weapon_mat("weave", Color(0.19, 0.20, 0.23), 0.06, 0.78, 2.8, 0.0)
		"sleeve_tactical":
			mat = _build_proc_weapon_mat("weave", Color(0.26, 0.28, 0.24), 0.02, 0.88, 2.4, 0.0)
		"skin_hand":
			mat = _build_proc_weapon_mat("stipple", Color(0.76, 0.60, 0.48), 0.0, 0.78, 0.6, 0.0)
		"ct_uniform":
			mat = _build_proc_weapon_mat("weave", Color(0.20, 0.30, 0.44), 0.04, 0.82, 2.4, 0.0)
		"t_uniform":
			mat = _build_proc_weapon_mat("weave", Color(0.48, 0.36, 0.24), 0.04, 0.84, 2.4, 0.0)
		"ct_kevlar":
			mat = _build_proc_weapon_mat("stipple", Color(0.14, 0.19, 0.28), 0.18, 0.62, 2.6, 0.05)
		"t_kevlar":
			mat = _build_proc_weapon_mat("stipple", Color(0.26, 0.21, 0.17), 0.16, 0.66, 2.6, 0.04)
		"visor_cyan":
			mat = _build_emissive_mat(Color(0.25, 0.85, 1.0), 1.8)
		"visor_amber":
			mat = _build_emissive_mat(Color(1.0, 0.68, 0.20), 1.8)
		_:
			mat = _build_triplanar("res://assets/textures/dust2_sandstone_wall.jpg", 0.25, 0.86, 0.0, 2.0, Color.WHITE)

	_cache[key] = mat
	return mat


static func get_skin_material(skin_id: String, wear: float = 0.02) -> StandardMaterial3D:
	if skin_id == "default" or skin_id == "":
		return null
	var wear_bucket := int(round(clampf(wear, 0.0, 1.0) * 10.0))
	var key := "%s_%d" % [skin_id, wear_bucket]
	if _skin_cache.has(key):
		return _skin_cache[key]

	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rough := clampf(0.14 + wear * 0.62, 0.08, 0.88)
	var metal := 0.86
	var clearcoat := clampf(0.85 - wear * 0.65, 0.05, 1.0)
	var emissive := false
	var emit_col := Color.BLACK

	for y in range(sz):
		for x in range(sz):
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var col := Color(0.7, 0.7, 0.7)
			match skin_id:
				"fade":
					var t := clampf((u * 0.75 + v * 0.25), 0.0, 1.0)
					if t < 0.33:
						col = Color(0.98, 0.78, 0.14).lerp(Color(0.96, 0.25, 0.56), t / 0.33)
					elif t < 0.68:
						col = Color(0.96, 0.25, 0.56).lerp(Color(0.46, 0.22, 0.92), (t - 0.33) / 0.35)
					else:
						col = Color(0.46, 0.22, 0.92).lerp(Color(0.24, 0.65, 0.95), (t - 0.68) / 0.32)
					metal = 0.95
				"dragon_lore":
					var wave := sin((u * 9.0 + sin(v * TAU * 3.0) * 0.45) * PI) * 0.5 + 0.5
					var fire := sin((u * 14.0 - v * 8.0) * PI) * 0.5 + 0.5
					col = Color(0.86, 0.68, 0.22).lerp(Color(0.55, 0.42, 0.12), wave * 0.65)
					if fire > 0.78 and v > 0.35 and v < 0.72:
						col = col.lerp(Color(0.92, 0.28, 0.08), 0.75)
					metal = 0.72
				"asiimov":
					var diag := fmod(u * 2.5 + v * 1.5, 1.0)
					if diag < 0.52:
						col = Color(0.94, 0.95, 0.97)
					elif diag < 0.78:
						col = Color(0.98, 0.42, 0.06)
					else:
						col = Color(0.11, 0.12, 0.14)
					metal = 0.22
				"hyper_beast":
					var sw := sin(u * TAU * 4.0 + cos(v * TAU * 3.0) * 1.8) * 0.5 + 0.5
					var sw2 := cos(v * TAU * 5.0 - sin(u * TAU * 4.0) * 1.4) * 0.5 + 0.5
					col = Color(0.08, 0.85, 0.92).lerp(Color(0.96, 0.16, 0.58), sw).lerp(Color(0.60, 0.95, 0.14), sw2 * 0.35)
					metal = 0.38
				"printstream":
					var pearl := sin((u + v) * TAU * 3.0) * 0.06
					col = Color(0.93 + pearl, 0.94 - pearl * 0.5, 0.97 + pearl * 0.8)
					if int(floor(u * 16.0)) % 4 == 0 and int(floor(v * 16.0)) % 4 == 0:
						col = Color(0.12, 0.13, 0.15)
					metal = 0.55
					clearcoat = 1.0
				"doppler_ruby":
					var swirl := sin((u * 6.0 + v * 4.0 + sin(u * TAU * 2.0) * 0.8) * PI) * 0.5 + 0.5
					col = Color(0.55, 0.02, 0.08).lerp(Color(1.0, 0.12, 0.24), swirl)
					metal = 0.96
					emissive = true
					emit_col = Color(0.75, 0.05, 0.12)
				"doppler_sapphire":
					var swirl := sin((u * 6.0 - v * 5.0 + cos(v * TAU * 2.0) * 0.8) * PI) * 0.5 + 0.5
					col = Color(0.04, 0.08, 0.52).lerp(Color(0.18, 0.52, 1.0), swirl)
					metal = 0.96
					emissive = true
					emit_col = Color(0.08, 0.24, 0.82)
				"crimson_web":
					var web1 := absf(sin((u * 10.0 + v * 10.0) * PI))
					var web2 := absf(sin((u * 10.0 - v * 10.0) * PI))
					var line := minf(web1, web2)
					col = Color(0.08, 0.02, 0.02) if line < 0.07 else Color(0.78, 0.07, 0.09)
					metal = 0.45
				_:
					col = Color(0.72, 0.74, 0.78)

			# Apply skin wear scratches when wear > 0.15
			if wear > 0.15:
				var scratch := _hash2(x >> 1, y >> 1) + 0.5
				if scratch < wear * 0.45:
					col = col.lerp(Color(0.28, 0.29, 0.31), clampf(wear * 0.85, 0.0, 0.8))
			img.set_pixel(x, y, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0), 1.0))

	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.metallic = metal
	m.roughness = rough
	m.clearcoat = clearcoat
	m.clearcoat_roughness = 0.14
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.8, 2.8, 2.8)
	if emissive:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_energy_multiplier = 0.38
	_skin_cache[key] = m
	return m


static func _build_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.2
	return m


static func _build_proc_weapon_mat(
	pattern: String,
	tint: Color,
	metallic: float,
	roughness: float,
	bump_scale: float,
	clearcoat: float
) -> StandardMaterial3D:
	var maps := _generate_weapon_maps(pattern, tint, bump_scale)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.albedo_texture = maps["albedo"]
	m.metallic = metallic
	m.roughness = roughness
	m.clearcoat = clearcoat
	m.clearcoat_roughness = 0.25
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(6.5, 6.5, 6.5)
	if maps["normal"] != null:
		m.normal_enabled = true
		m.normal_texture = maps["normal"]
		m.normal_scale = 0.75
	return m


static func _generate_weapon_maps(pattern: String, tint: Color, bump_scale: float) -> Dictionary:
	var sz := 256
	var albedo := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var height := Image.create(sz, sz, false, Image.FORMAT_RGBA8)

	for y in range(sz):
		for x in range(sz):
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var h_val := 0.5
			var shade := 1.0

			match pattern:
				"brushed":
					var streak := sin(v * TAU * 42.0 + sin(u * TAU * 3.0) * 0.4) * 0.07
					var fine := _hash2(x, y * 7) * 0.06
					h_val = 0.5 + streak + fine
					shade = 0.90 + streak * 1.1 + fine
				"anodized":
					var grain := _hash2(x, y) * 0.09
					var band := sin(u * TAU * 12.0) * 0.015
					h_val = 0.5 + grain + band
					shade = 0.88 + grain * 1.4
				"stipple":
					var cell := _hash2(x >> 1, y >> 1) * 0.14 + _hash2(x, y) * 0.06
					h_val = 0.45 + cell
					shade = 0.86 + cell * 1.3
				"knurl":
					var d1 := absf(sin((u + v) * TAU * 18.0))
					var d2 := absf(sin((u - v) * TAU * 18.0))
					var diamond := minf(d1, d2)
					h_val = 0.25 + diamond * 0.65
					shade = 0.76 + diamond * 0.32
				"walnut":
					var wave := sin(v * TAU * 9.0 + sin(u * TAU * 2.0) * 1.8) * 0.5 + 0.5
					var grain := _hash2(x / 3, y) * 0.08
					h_val = 0.42 + wave * 0.18 + grain
					shade = 0.72 + wave * 0.36 + grain
				"damascus":
					var ripple := sin((u * 8.0 + v * 5.0 + sin(u * TAU * 3.0) * 0.7 + cos(v * TAU * 4.0) * 0.7) * TAU) * 0.5 + 0.5
					h_val = 0.42 + ripple * 0.22
					shade = 0.78 + ripple * 0.28
				"weave":
					var cx := int(floor(u * 24.0))
					var cy := int(floor(v * 24.0))
					var fx := fmod(u * 24.0, 1.0)
					var fy := fmod(v * 24.0, 1.0)
					var warp := ((cx + cy) % 2) == 0
					var strand := sin(fx * PI) if warp else sin(fy * PI)
					h_val = 0.30 + strand * 0.50
					shade = 0.75 + strand * 0.32

			var c := Color(
				clampf(tint.r * shade, 0.0, 1.0),
				clampf(tint.g * shade, 0.0, 1.0),
				clampf(tint.b * shade, 0.0, 1.0),
				1.0
			)
			albedo.set_pixel(x, y, c)
			var hv := clampf(h_val, 0.0, 1.0)
			height.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	albedo.generate_mipmaps()
	height.generate_mipmaps()
	height.bump_map_to_normal_map(bump_scale)

	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(height),
	}


static func _hash2(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) ^ 0x5bf03635
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFF) / 255.0 - 0.5


static func _load_image_pck_safe(path: String) -> Image:
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			var ext := path.get_extension().to_lower()
			var err := ERR_INVALID_DATA
			if ext == "jpg" or ext == "jpeg":
				err = img.load_jpg_from_buffer(bytes)
			elif ext == "png":
				err = img.load_png_from_buffer(bytes)
			elif ext == "webp":
				err = img.load_webp_from_buffer(bytes)
			if err == OK and not img.is_empty():
				return img
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img2 := Image.load_from_file(abs_p)
		if img2 != null and not img2.is_empty():
			return img2
	return null


static func _load_tex_fast(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	var img := _load_image_pck_safe(path)
	if img != null:
		return ImageTexture.create_from_image(img)
	return null


static func _load_tex_and_normal(path: String, bump_scale: float, crop_margin_ratio: float = 0.0) -> Dictionary:
	var albedo_tex := _load_tex_fast(path)
	var norm_path := path.get_basename() + "_normal.jpg"
	var normal_tex: Texture2D = null
	if crop_margin_ratio <= 0.001:
		normal_tex = _load_tex_fast(norm_path)

	var img: Image = null
	if crop_margin_ratio > 0.001 or normal_tex == null or albedo_tex == null:
		if albedo_tex != null:
			img = albedo_tex.get_image()
		else:
			img = _load_image_pck_safe(path)

	if img != null and not img.is_empty():
		if crop_margin_ratio > 0.001:
			var mx := int(float(img.get_width()) * crop_margin_ratio)
			var my := int(float(img.get_height()) * crop_margin_ratio)
			var rect := Rect2i(mx, my, maxi(img.get_width() - mx * 2, 16), maxi(img.get_height() - my * 2, 16))
			img = img.get_region(rect)
			albedo_tex = ImageTexture.create_from_image(img)
		elif albedo_tex == null:
			albedo_tex = ImageTexture.create_from_image(img)

		if normal_tex == null:
			var bump_img := img.duplicate() as Image
			if bump_img.is_compressed():
				bump_img.decompress()
			if bump_img.get_width() > 512:
				bump_img.resize(512, 512, Image.INTERPOLATE_BILINEAR)
			bump_img.generate_mipmaps()
			bump_img.bump_map_to_normal_map(bump_scale)
			normal_tex = ImageTexture.create_from_image(bump_img)

	return {"albedo": albedo_tex, "normal": normal_tex}


static func _build_triplanar(path: String, uv_scale: float, roughness: float, metallic: float, bump_scale: float, tint: Color) -> StandardMaterial3D:
	var maps := _load_tex_and_normal(path, bump_scale, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = roughness
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if maps["albedo"] != null:
		m.albedo_texture = maps["albedo"]
	if maps["normal"] != null:
		m.normal_enabled = true
		m.normal_texture = maps["normal"]
		m.normal_scale = 0.85
	return m


static func _build_crate_material(path: String) -> StandardMaterial3D:
	var maps := _load_tex_and_normal(path, 2.2, 0.06)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.96, 0.92, 0.86)
	m.roughness = 0.80
	m.metallic = 0.04
	if maps["albedo"] != null:
		m.albedo_texture = maps["albedo"]
	if maps["normal"] != null:
		m.normal_enabled = true
		m.normal_texture = maps["normal"]
		m.normal_scale = 0.85
	return m


static func get_dust2_detail_maps() -> Dictionary:
	if not _dust2_detail_cache.is_empty():
		return _dust2_detail_cache

	var alb := _load_tex_fast("res://assets/textures/dust2_detail_4k_albedo.jpg")
	var norm := _load_tex_fast("res://assets/textures/dust2_detail_4k_normal.jpg")
	if alb != null and norm != null:
		_dust2_detail_cache = {"albedo": alb, "normal": norm}
		return _dust2_detail_cache

	# Fallback procedural micro-grit if 4K detail files absent
	var tile_sz := 128
	var full_sz := 1024
	var tile_alb := Image.create(tile_sz, tile_sz, false, Image.FORMAT_RGBA8)
	var tile_h := Image.create(tile_sz, tile_sz, false, Image.FORMAT_RGBA8)

	for y in range(tile_sz):
		for x in range(tile_sz):
			var fine := _hash2(x, y) * 0.16
			var med := _hash2(x >> 1, y >> 1) * 0.12
			var macro := sin(float(x) / float(tile_sz) * TAU * 4.0) * cos(float(y) / float(tile_sz) * TAU * 4.0) * 0.05
			var shade := clampf(0.93 + fine + med + macro, 0.72, 1.0)
			tile_alb.set_pixel(x, y, Color(shade, shade, shade, 1.0))
			var hv := clampf(0.5 + fine * 1.4 + med * 1.2 + macro, 0.0, 1.0)
			tile_h.set_pixel(x, y, Color(hv, hv, hv, 1.0))

	var full_alb := Image.create(full_sz, full_sz, false, Image.FORMAT_RGBA8)
	var full_h := Image.create(full_sz, full_sz, false, Image.FORMAT_RGBA8)
	var src_rect := Rect2i(0, 0, tile_sz, tile_sz)
	for gy in range(8):
		for gx in range(8):
			var dst := Vector2i(gx * tile_sz, gy * tile_sz)
			full_alb.blit_rect(tile_alb, src_rect, dst)
			full_h.blit_rect(tile_h, src_rect, dst)

	full_alb.generate_mipmaps()
	full_h.generate_mipmaps()
	full_h.bump_map_to_normal_map(1.8)

	_dust2_detail_cache = {
		"albedo": ImageTexture.create_from_image(full_alb),
		"normal": ImageTexture.create_from_image(full_h),
	}
	return _dust2_detail_cache


static func prepare_glb_material_variants(mat: StandardMaterial3D) -> Dictionary:
	var key := mat.resource_name if mat.resource_name != "" else str(mat.get_rid().get_id())
	if _glb_upgrade_cache.has(key):
		return _glb_upgrade_cache[key]

	var orig_tex := mat.albedo_texture
	var hd_tex: Texture2D = orig_tex
	var normal_tex: Texture2D = null

	if orig_tex != null:
		var rp := orig_tex.resource_path
		if rp != "" and rp.ends_with(".jpg"):
			var norm_rp := rp.get_basename() + "_normal.jpg"
			normal_tex = _load_tex_fast(norm_rp)

		if normal_tex == null:
			var img := orig_tex.get_image()
			if img != null and not img.is_empty():
				if img.is_compressed():
					img.decompress()
				if img.get_format() != Image.FORMAT_RGBA8:
					img.convert(Image.FORMAT_RGBA8)

				if img.get_width() < 2048:
					var hd_img := img.duplicate() as Image
					hd_img.adjust_bcs(1.03, 1.20, 1.12)
					hd_img.generate_mipmaps()
					hd_tex = ImageTexture.create_from_image(hd_img)

				var bump_img := img.duplicate() as Image
				bump_img.resize(512, 512, Image.INTERPOLATE_BILINEAR)
				bump_img.generate_mipmaps()
				bump_img.bump_map_to_normal_map(2.5)
				normal_tex = ImageTexture.create_from_image(bump_img)

	var res := {
		"orig_tex": orig_tex,
		"hd_tex": hd_tex,
		"normal_tex": normal_tex,
	}
	_glb_upgrade_cache[key] = res
	return res


static func apply_viewport_gfx(vp: Viewport) -> void:
	if vp == null:
		return
	match CheatConfig.gfx_fsr_mode:
		"fsr2_ultra":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.85
		"fsr2_quality":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.77
		"fsr2_balanced":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.67
		"fsr2_perf":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.58
		_:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0

	vp.fsr_sharpness = clampf(CheatConfig.gfx_fsr_sharpness * 2.0, 0.0, 2.0)
	vp.use_taa = CheatConfig.gfx_taa
	match clampi(CheatConfig.gfx_msaa, 0, 3):
		1:
			vp.msaa_3d = Viewport.MSAA_2X
		2:
			vp.msaa_3d = Viewport.MSAA_4X
		3:
			vp.msaa_3d = Viewport.MSAA_8X
		_:
			vp.msaa_3d = Viewport.MSAA_DISABLED


static func apply_world_gfx(env: Environment, sun: DirectionalLight3D, sky_mat: PhysicalSkyMaterial) -> void:
	if env == null:
		return
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.ssao_enabled = CheatConfig.gfx_ssao
	env.ssao_radius = 1.15
	env.ssao_intensity = 1.65
	env.ssil_enabled = CheatConfig.gfx_ssil
	env.ssil_radius = 4.2
	env.ssil_intensity = 0.85
	env.sdfgi_enabled = CheatConfig.gfx_sdfgi
	env.ssr_enabled = CheatConfig.gfx_ssr
	env.ssr_max_steps = 32
	env.glow_enabled = CheatConfig.gfx_glow
	env.glow_intensity = 0.45
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.92
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10

	var nm := clampf(CheatConfig.nightmode_strength, 0.0, 0.85)
	env.fog_enabled = CheatConfig.gfx_fog and not CheatConfig.remove_fog
	env.volumetric_fog_enabled = CheatConfig.gfx_volumetric_fog and not CheatConfig.remove_fog
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = 0.008

	match CheatConfig.sky_preset:
		"sunset":
			if sky_mat:
				sky_mat.rayleigh_coefficient = 2.8
				sky_mat.rayleigh_color = Color(0.92, 0.46, 0.28)
				sky_mat.mie_coefficient = 0.012
				sky_mat.ground_color = Color(0.55, 0.38, 0.25)
			if sun:
				sun.rotation_degrees = Vector3(-18.0, 52.0, 0.0)
				sun.light_color = Color(1.0, 0.72, 0.44)
				sun.light_energy = lerpf(1.35, 0.28, nm)
			env.ambient_light_color = Color(0.95, 0.72, 0.56)
			env.ambient_light_energy = lerpf(0.68, 0.24, nm)
			env.fog_light_color = Color(0.86, 0.62, 0.44)
			env.fog_density = 0.0045
		"night_hvh":
			if sky_mat:
				sky_mat.rayleigh_coefficient = 0.55
				sky_mat.rayleigh_color = Color(0.08, 0.12, 0.28)
				sky_mat.mie_coefficient = 0.002
				sky_mat.ground_color = Color(0.06, 0.07, 0.12)
			if sun:
				sun.rotation_degrees = Vector3(-54.0, -35.0, 0.0)
				sun.light_color = Color(0.42, 0.54, 0.92)
				sun.light_energy = lerpf(0.42, 0.18, nm)
			env.ambient_light_color = Color(0.28, 0.34, 0.62)
			env.ambient_light_energy = lerpf(0.40, 0.20, nm)
			env.fog_light_color = Color(0.10, 0.12, 0.24)
			env.fog_density = 0.0075
			env.glow_intensity = 0.68
		_: # "dust2_day"
			if sky_mat:
				sky_mat.rayleigh_coefficient = 1.4
				sky_mat.rayleigh_color = Color(0.30, 0.55, 0.92)
				sky_mat.mie_coefficient = 0.004
				sky_mat.ground_color = Color(0.74, 0.62, 0.45)
			if sun:
				sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
				sun.light_color = Color(1.0, 0.95, 0.88)
				sun.light_energy = lerpf(1.25, 0.25, nm)
			env.ambient_light_color = Color(0.92, 0.88, 0.82)
			env.ambient_light_energy = lerpf(0.72, 0.22, nm)
			env.fog_light_color = Color(0.82, 0.76, 0.66)
			env.fog_density = 0.0032

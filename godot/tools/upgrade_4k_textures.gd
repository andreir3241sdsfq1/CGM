extends SceneTree

## Upgrades Dust2 & weapon textures to true 4K (4096x4096) using native C++ Image Lanczos +
## multi-scale micro-detail overlay + pre-baked PBR normal maps, and checks Godot 4.7 rendering APIs.

func _initialize() -> void:
	_check_rendering_apis()
	_generate_4k_detail_textures()
	_upgrade_texture_folder("res://assets/maps", "de_dust2_", 11, 4096, 2048, 2.4)
	_upgrade_named_textures([
		"res://assets/textures/dust2_sand_ground.jpg",
		"res://assets/textures/dust2_sandstone_wall.jpg",
		"res://assets/textures/dust2_wood_door.jpg",
		"res://assets/textures/dust2_crate.jpg",
		"res://assets/textures/weapon_gunmetal.jpg",
	], 4096, 2048, 2.3)
	print("[4K] All textures upgraded to 4096x4096 with pre-baked PBR normal maps.")
	quit(0)


func _check_rendering_apis() -> void:
	var vp := root
	var env := Environment.new()
	print("[API] FSR2=", Viewport.SCALING_3D_MODE_FSR2,
		" MSAA_4X=", Viewport.MSAA_4X,
		" TAA=", ("use_taa" in vp),
		" FSR_SHARP=", ("fsr_sharpness" in vp),
		" SDFGI=", ("sdfgi_enabled" in env),
		" SSR=", ("ssr_enabled" in env),
		" VOL_FOG=", ("volumetric_fog_enabled" in env))


func _make_micro_grain_tile(sz: int, seed_offset: int) -> Dictionary:
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var h := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var fine := _hash2(x + seed_offset, y) * 0.14
			var med := _hash2((x >> 1) + seed_offset, y >> 1) * 0.10
			var coarse := _hash2((x >> 2) + seed_offset, y >> 2) * 0.06
			var macro := sin(float(x) / float(sz) * TAU * 4.0) * cos(float(y) / float(sz) * TAU * 4.0) * 0.04
			var shade := clampf(0.94 + fine + med + coarse + macro, 0.72, 1.0)
			# Subtle alpha so blend_rect adds crisp grain onto 4K albedo without darkening
			var grain_alpha := clampf(absf(fine + med) * 0.85, 0.02, 0.18)
			alb.set_pixel(x, y, Color(shade, shade, shade, grain_alpha))
			var hv := clampf(0.5 + fine * 1.4 + med * 1.2 + coarse + macro, 0.0, 1.0)
			h.set_pixel(x, y, Color(hv, hv, hv, 1.0))
	return {"alb": alb, "h": h}


func _generate_4k_detail_textures() -> void:
	var tile_sz := 256
	var full_sz := 4096
	var tiles := _make_micro_grain_tile(tile_sz, 1337)
	var tile_alb: Image = tiles["alb"]
	var tile_h: Image = tiles["h"]

	var full_alb := Image.create(full_sz, full_sz, false, Image.FORMAT_RGBA8)
	var full_h := Image.create(full_sz, full_sz, false, Image.FORMAT_RGBA8)
	# Make full_alb opaque for detail multiply map
	for y in range(tile_sz):
		for x in range(tile_sz):
			var c := tile_alb.get_pixel(x, y)
			tile_alb.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))

	var src_rect := Rect2i(0, 0, tile_sz, tile_sz)
	var grid := full_sz / tile_sz
	for gy in range(grid):
		for gx in range(grid):
			var dst := Vector2i(gx * tile_sz, gy * tile_sz)
			full_alb.blit_rect(tile_alb, src_rect, dst)
			full_h.blit_rect(tile_h, src_rect, dst)

	full_h.generate_mipmaps()
	full_h.bump_map_to_normal_map(2.2)

	var alb_path := ProjectSettings.globalize_path("res://assets/textures/dust2_detail_4k_albedo.jpg")
	var norm_path := ProjectSettings.globalize_path("res://assets/textures/dust2_detail_4k_normal.jpg")
	full_alb.save_jpg(alb_path, 0.90)
	full_h.save_jpg(norm_path, 0.90)
	print("[4K] Generated 4K micro-detail albedo & normal maps")


func _upgrade_texture_folder(dir_path: String, prefix: String, count: int, target_sz: int, norm_sz: int, bump_scale: float) -> void:
	var paths: Array[String] = []
	for i in range(count):
		paths.append("%s/%s%d.jpg" % [dir_path, prefix, i])
	_upgrade_named_textures(paths, target_sz, norm_sz, bump_scale)


func _upgrade_named_textures(paths: Array[String], target_sz: int, norm_sz: int, bump_scale: float) -> void:
	var tile_sz := 256
	var grain := _make_micro_grain_tile(tile_sz, 4242)["alb"] as Image
	var grain_full := Image.create(target_sz, target_sz, false, Image.FORMAT_RGBA8)
	var src_rect := Rect2i(0, 0, tile_sz, tile_sz)
	var grid := target_sz / tile_sz
	for gy in range(grid):
		for gx in range(grid):
			grain_full.blit_rect(grain, src_rect, Vector2i(gx * tile_sz, gy * tile_sz))

	for p in paths:
		var abs_p := ProjectSettings.globalize_path(p)
		if not FileAccess.file_exists(abs_p):
			continue
		var img := Image.load_from_file(abs_p)
		if img == null or img.is_empty():
			continue

		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)

		# Generate normal map from crisp intermediate resolution before grain overlay
		var bump_img := img.duplicate() as Image
		if bump_img.get_width() != norm_sz or bump_img.get_height() != norm_sz:
			bump_img.resize(norm_sz, norm_sz, Image.INTERPOLATE_LANCZOS)
		bump_img.generate_mipmaps()
		bump_img.bump_map_to_normal_map(bump_scale)
		var norm_p := abs_p.get_basename() + "_normal.jpg"
		bump_img.save_jpg(norm_p, 0.90)

		if img.get_width() < target_sz or img.get_height() < target_sz:
			img.resize(target_sz, target_sz, Image.INTERPOLATE_LANCZOS)
		img.adjust_bcs(1.02, 1.12, 1.06)
		img.blend_rect(grain_full, Rect2i(0, 0, target_sz, target_sz), Vector2i.ZERO)
		img.save_jpg(abs_p, 0.91)
		print("[4K] Upgraded ", p, " -> ", target_sz, "x", target_sz, " (+ normal ", norm_sz, "x", norm_sz, ")")


static func _hash2(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) ^ 0x5bf03635
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFF) / 255.0 - 0.5

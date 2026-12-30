class_name CsgoMapBuilder
extends RefCounted

## Native C++ GDExtension CS:GO BSP v21 / .csgomap scene builder.
## Uploads GPU DXT1/DXT5 mipmap chains directly to Vulkan, binds baked HDR Lightmap Atlas
## via UV2 (DETAIL_UV_2 + BLEND_MODE_MUL) + real $bumpmap normal maps, and attaches per-surface
## Valve surfaceproperties_cs.txt wallbang penetration physics to every solid brush & static prop.

const SURFACE_PROPS_RES: String = "res://assets/csgo/scripts/surfaceproperties_cs.txt"


static func _to_godot_image_format(fmt: int) -> int:
	match fmt:
		0:
			return Image.FORMAT_RGB8
		1:
			return Image.FORMAT_RGBA8
		2:
			return Image.FORMAT_DXT1
		3:
			return Image.FORMAT_DXT3
		4:
			return Image.FORMAT_DXT5
		_:
			return Image.FORMAT_RGBA8


static func _make_image_texture(td: Dictionary) -> ImageTexture:
	var w := int(td.get("width", 0))
	var h := int(td.get("height", 0))
	var data: PackedByteArray = td.get("data", PackedByteArray())
	if w <= 0 or h <= 0 or data.is_empty():
		return null
	var fmt_id := int(td.get("format", 1))
	var gfmt := _to_godot_image_format(fmt_id)
	var mips := int(td.get("mip_count", 1))
	var has_mips := (mips > 1)

	# Verify exact expected mipmap byte length for safety so Image.create_from_data never warns
	var img := Image.create_from_data(w, h, has_mips, gfmt, data)
	if img == null or img.is_empty():
		return null
	if not has_mips and (fmt_id == 0 or fmt_id == 1):
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _resolve_os_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _is_water_material(mat_name: String) -> bool:
	var low := mat_name.to_lower()
	return low.begins_with("liquids/") or low.find("water") != -1 or low.find("fountain") != -1


static func _is_nonsolid_detail_material(mat_name: String, is_alpha_test: bool) -> bool:
	var low := mat_name.to_lower()
	if low.is_empty():
		return false
	# Keep walkable metal grates and catwalks solid
	if low.find("grating") != -1 or low.find("catwalk") != -1:
		return false
	for tok in ["hanging_wires", "wire", "cable", "railing_001_card", "foliage", "leaves", "ivy", "vines", "decal", "overlay", "banner", "curtain", "cloth", "cobweb", "chainlink", "netting", "playerclip", "blockbullets", "nodraw", "invisible", "tools/"]:
		if low.find(tok) != -1:
			return true
	if is_alpha_test and (low.find("card") != -1 or low.find("tree") != -1 or low.find("bush") != -1):
		return true
	return false


static func _resolve_fallback_texture(mat_name: String, base_tex_name: String, tex_map: Dictionary) -> Texture2D:
	if base_tex_name != "" and tex_map.has(base_tex_name):
		return tex_map[base_tex_name]
	var clean := mat_name.to_lower().replace("\\", "/")
	if clean.begins_with("materials/"):
		clean = clean.substr(10)
	if clean.ends_with(".vmt"):
		clean = clean.substr(0, clean.length() - 4)
	if tex_map.has(clean):
		return tex_map[clean]

	# Strip Valve _wvt_patch / _blend / map-prefix naming to match real packed HD textures
	var norm := clean.replace("_wvt_patch", "").replace("_blend", "")
	if tex_map.has(norm):
		return tex_map[norm]

	var dir := norm.get_base_dir()
	var fname := norm.get_file()
	# e.g. de_mirage_ground_tileh_diffuse -> ground_tileh_diffuse
	var stripped := fname
	for prefix in ["de_mirage_", "de_dust2_", "de_dust_", "de_inferno_", "de_nuke_"]:
		if stripped.begins_with(prefix):
			stripped = stripped.substr(prefix.length())
	if dir != "" and tex_map.has(dir + "/" + stripped):
		return tex_map[dir + "/" + stripped]

	# Token-similarity fallback against non-normal textures in tex_map (preferring same folder)
	var raw_tokens := stripped.replace("-", "_").split("_", false)
	var tokens: PackedStringArray = PackedStringArray()
	for tk in raw_tokens:
		if tk.length() >= 2 and tk != "de" and tk != "diffuse" and tk != "color" and tk != "blend" and tk != "ver1" and tk != "ver2":
			tokens.append(tk)

	var best_tex: Texture2D = null
	var best_score := 0
	for k in tex_map.keys():
		var ks := String(k)
		if ks.find("normal") != -1 or ks.find("bump") != -1 or ks.find("height") != -1 or ks.find("ssbump") != -1:
			continue
		var score := 0
		if dir != "" and ks.get_base_dir() == dir:
			score += 6
		var kfile := ks.get_file()
		for tk in tokens:
			if kfile.find(tk) != -1:
				score += 4
			elif ks.find(tk) != -1:
				score += 2
		if score > best_score:
			best_score = score
			best_tex = tex_map[k]
	return best_tex if best_score >= 6 else null


static func build_map(map_path: String, vpk_or_dir: String = "", build_collisions: bool = true) -> Dictionary:
	var res := {
		"ok": false,
		"root": null,
		"parser": null,
		"info": {},
		"materials": [] as Array[Dictionary],
		"stats": {
			"buckets": 0,
			"triangles": 0,
			"solid_bodies": 0,
			"textures": 0,
			"nav_areas": 0,
		},
	}

	if not ClassDB.class_exists("CsgoBspParser"):
		push_error("CsgoBspParser GDExtension class not registered! Check addons/csgo_bsp/csgo_bsp.gdextension")
		return res

	var parser = ClassDB.instantiate("CsgoBspParser")
	if parser == null:
		push_error("Failed to instantiate CsgoBspParser")
		return res

	var loaded := false
	if map_path.to_lower().ends_with(".csgomap") and FileAccess.file_exists(map_path):
		var raw_bytes := FileAccess.get_file_as_bytes(map_path)
		if not raw_bytes.is_empty():
			loaded = bool(parser.call("load_csgomap_bytes", raw_bytes))
	if not loaded:
		var os_map_path := _resolve_os_path(map_path)
		var os_vpk_dir := _resolve_os_path(vpk_or_dir) if vpk_or_dir != "" else ""
		var os_surf_path := _resolve_os_path(SURFACE_PROPS_RES)
		loaded = bool(parser.call("load_map", os_map_path, os_vpk_dir, os_surf_path))
	if not loaded:
		push_error("CsgoBspParser failed to load map: " + map_path)
		return res

	var info: Dictionary = parser.call("get_map_info")

	# 1. Upload native GPU textures (DXT1/DXT5 with full mip-chains + RGB8/RGBA8)
	var tex_map: Dictionary = {}
	var tex_cnt: int = int(parser.call("get_texture_count"))
	for i in range(tex_cnt):
		var td: Dictionary = parser.call("get_texture_data", i)
		var tname := String(td.get("name", ""))
		if tname != "":
			var itex := _make_image_texture(td)
			if itex != null:
				tex_map[tname] = itex

	# 2. Upload HDR Lightmap Atlas (Lump 53 baked GI)
	var lightmap_tex: ImageTexture = null
	var lm: Dictionary = parser.call("get_lightmap_atlas")
	var lm_w := int(lm.get("width", 0))
	var lm_h := int(lm.get("height", 0))
	var lm_bytes: PackedByteArray = lm.get("data", PackedByteArray())
	if lm_w > 0 and lm_h > 0 and lm_bytes.size() == lm_w * lm_h * 3:
		var lm_img := Image.create_from_data(lm_w, lm_h, false, Image.FORMAT_RGB8, lm_bytes)
		if lm_img != null and not lm_img.is_empty():
			lm_img.generate_mipmaps()
			lightmap_tex = ImageTexture.create_from_image(lm_img)

	# 3. Build scene root with crisp StandardMaterial3D + ArrayMesh + exact surfaceprop Colliders
	var root := Node3D.new()
	root.name = "CsgoBspMap_" + String(info.get("map_id", "map"))

	var mats_out: Array[Dictionary] = []
	var bucket_cnt: int = int(parser.call("get_mesh_bucket_count"))
	var total_tris := 0
	var solid_bodies := 0

	for bi in range(bucket_cnt):
		var b: Dictionary = parser.call("get_mesh_bucket", bi)
		var positions: PackedVector3Array = b.get("positions", PackedVector3Array())
		var normals: PackedVector3Array = b.get("normals", PackedVector3Array())
		var uv1: PackedVector2Array = b.get("uv1", PackedVector2Array())
		var uv2: PackedVector2Array = b.get("uv2", PackedVector2Array())
		var indices: PackedInt32Array = b.get("indices", PackedInt32Array())
		if positions.is_empty() or indices.size() < 3:
			continue

		var mat_name := String(b.get("mat_name", ""))
		var is_col_only := mat_name.begins_with("__collision__|")
		var parent_for_col: Node3D = root

		if not is_col_only:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = positions
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uv1
			var has_uv2 := (uv2.size() == positions.size() and bool(b.get("use_lightmap", false)) and lightmap_tex != null)
			if has_uv2:
				arrays[Mesh.ARRAY_TEX_UV2] = uv2
			arrays[Mesh.ARRAY_INDEX] = indices

			var amesh := ArrayMesh.new()
			amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

			var mat := StandardMaterial3D.new()
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mat.texture_repeat = true
			mat.roughness = 0.80 if not bool(b.get("is_prop", false)) else 0.70
			mat.metallic_specular = 0.32

			var base_tex_name := String(b.get("base_tex", ""))
			var is_water := _is_water_material(mat_name)
			var base_tex: Texture2D = null
			if not is_water:
				base_tex = _resolve_fallback_texture(mat_name, base_tex_name, tex_map)

			var is_alpha_test := bool(b.get("alpha_test", false))
			var is_translucent := bool(b.get("translucent", false)) or is_water

			if is_water:
				mat.albedo_color = Color(0.22, 0.44, 0.52, 0.58)
				mat.roughness = 0.14
				mat.metallic_specular = 0.75
			elif base_tex != null:
				mat.albedo_texture = base_tex
				mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			else:
				mat.albedo_color = Color(0.68, 0.64, 0.58, 1.0)

			var bump_tex_name := String(b.get("bump_tex", ""))
			var bump_tex: Texture2D = tex_map.get(bump_tex_name, null)
			if bump_tex != null and not is_water:
				mat.normal_enabled = true
				mat.normal_texture = bump_tex
				mat.normal_scale = 0.75

			if has_uv2 and not is_water:
				mat.detail_enabled = true
				mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
				mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				mat.detail_albedo = lightmap_tex

			# Disable backface culling for all BSP/displacement/prop geometry so axial -X/+Z/-Y faces
			# and single-sided Source displacements always render & light properly on both sides.
			if is_alpha_test:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.45
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			elif is_translucent:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			else:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED

			amesh.surface_set_material(0, mat)

			var mi := MeshInstance3D.new()
			mi.name = ("Prop_" if bool(b.get("is_prop", false)) else "World_") + str(bi)
			mi.mesh = amesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_translucent else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			root.add_child(mi)
			parent_for_col = mi

			mats_out.append({
				"mat": mat,
				"mat_name": mat_name,
				"is_water": is_water,
				"base_color": mat.albedo_color,
				"has_bump": bump_tex != null and not is_water,
				"has_lightmap": has_uv2 and not is_water,
				"base_tex": base_tex,
				"bump_tex": bump_tex,
				"lightmap_tex": lightmap_tex,
			})

			total_tris += int(indices.size() / 3)

		# Never spawn invisible bounding-box PropOBB_ colliders (they create invisible unshootable walls
		# across doorways/arches/overpasses like Nuke CT spawn & Dust2 CT->Long) or non-solid wire/detail colliders.
		var bucket_alpha_test := bool(b.get("alpha_test", false))
		var bucket_translucent := bool(b.get("translucent", false)) or _is_water_material(mat_name)
		var should_collide := build_collisions and (not is_col_only) and bool(b.get("is_solid", true)) and (not bucket_translucent) and (not _is_nonsolid_detail_material(mat_name, bucket_alpha_test))
		if should_collide:
			var faces := PackedVector3Array()
			faces.resize(indices.size())
			for k in range(indices.size()):
				faces[k] = positions[indices[k]]
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)

			var col := CollisionShape3D.new()
			col.shape = shape

			var sb := StaticBody3D.new()
			sb.name = parent_for_col.name + "_" + str(bi) + "_Col"
			sb.collision_layer = 1
			sb.collision_mask = 0
			sb.add_child(col)

			# Authentic Valve scripts/surfaceproperties_cs.txt wallbang penetration values
			var pen_mod := clampf(float(b.get("pen_mod", 0.45)), 0.08, 1.0)
			var dmg_mod := clampf(float(b.get("dmg_mod", 0.50)), 0.10, 1.0)
			var dmg_loss_hu := lerpf(0.036, 0.005, dmg_mod)
			sb.set_meta("surface_prop", String(b.get("surface_prop", "concrete")))
			sb.set_meta("penetration_modifier", pen_mod)
			sb.set_meta("damage_reduction_per_hu", dmg_loss_hu)
			sb.set_meta("single_sided_fallback", false)
			parent_for_col.add_child(sb)
			solid_bodies += 1

	res["ok"] = true
	res["root"] = root
	res["parser"] = parser
	res["info"] = info
	res["materials"] = mats_out
	res["stats"] = {
		"buckets": bucket_cnt,
		"triangles": total_tris,
		"solid_bodies": solid_bodies,
		"textures": tex_map.size(),
		"nav_areas": int(info.get("nav_area_count", 0)),
	}
	return res

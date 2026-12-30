class_name EspOverlay
extends Control

## Enhanced 2D Screen-space HvH ESP Overlay:
## Glow/Corner/Full Boxes, Smooth Lerped Health Bars, Bottom Ammo Bars,
## Right-side Target Flags (HK/AA/RES/DT), Skeleton with Joints, Distance, Snaplines, and Pulsing OOF Arrows.

var _targets: Array = []
var _lerped_hp: Dictionary = {}


func set_targets(targets: Array) -> void:
	_targets = targets


func _process(delta: float) -> void:
	visible = CheatConfig.esp_enabled
	if visible:
		for t in _targets:
			if is_instance_valid(t):
				var id: int = t.get_instance_id()
				var raw_hp: Variant = t.get("hp")
				var cur := float(raw_hp) if raw_hp != null else 100.0
				var prev := float(_lerped_hp.get(id, cur))
				_lerped_hp[id] = lerpf(prev, cur, minf(delta * 10.0, 1.0))
		queue_redraw()


func _draw() -> void:
	if not CheatConfig.esp_enabled:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return

	var font := ThemeDB.fallback_font
	var screen_bottom := Vector2(size.x * 0.5, size.y)
	var screen_center := size * 0.5
	var esp_col := CheatConfig.esp_color

	for t in _targets:
		if not is_instance_valid(t) or t.get("is_dead") == true:
			continue
		var n3d := t as Node3D
		if n3d == null:
			continue

		var pos := n3d.global_position
		var dist_m := cam.global_position.distance_to(pos)
		var crouching: bool = (t.get("_is_crouching") == true) or (t.get("is_crouching") == true)
		var h_scale := 0.74 if crouching else 1.0
		var box_h := 1.82 * h_scale
		var corners := [
			pos + Vector3(-0.36, 0.0, -0.36),
			pos + Vector3(0.36, 0.0, -0.36),
			pos + Vector3(-0.36, 0.0, 0.36),
			pos + Vector3(0.36, 0.0, 0.36),
			pos + Vector3(-0.36, box_h, -0.36),
			pos + Vector3(0.36, box_h, -0.36),
			pos + Vector3(-0.36, box_h, 0.36),
			pos + Vector3(0.36, box_h, 0.36),
		]

		var min_x := INF
		var min_y := INF
		var max_x := -INF
		var max_y := -INF
		var any_front := false

		for c in corners:
			if cam.is_position_behind(c):
				continue
			any_front = true
			var sp := cam.unproject_position(c)
			min_x = minf(min_x, sp.x)
			min_y = minf(min_y, sp.y)
			max_x = maxf(max_x, sp.x)
			max_y = maxf(max_y, sp.y)

		var offscreen := (not any_front) or max_x < 0.0 or min_x > size.x or max_y < 0.0 or min_y > size.y
		if offscreen:
			if CheatConfig.esp_oof_arrows:
				_draw_oof_arrow(cam, pos + Vector3(0.0, 1.15 * h_scale, 0.0), screen_center, esp_col, dist_m)
			continue

		if (max_y - min_y) < 6.0:
			continue

		var box_w := maxf(max_x - min_x, (max_y - min_y) * 0.42)
		var cx := (min_x + max_x) * 0.5
		var rect := Rect2(cx - box_w * 0.5, min_y, box_w, max_y - min_y)

		if CheatConfig.esp_box:
			match CheatConfig.esp_box_style:
				"corner":
					_draw_corner_box(rect, esp_col)
				"glow":
					draw_rect(Rect2(rect.position - Vector2(3, 3), rect.size + Vector2(6, 6)), Color(esp_col.r, esp_col.g, esp_col.b, 0.24), false, 4.0)
					draw_rect(Rect2(rect.position - Vector2(1, 1), rect.size + Vector2(2, 2)), Color(0, 0, 0, 0.85), false, 2.0)
					draw_rect(rect, esp_col, false, 1.5)
				_:
					draw_rect(Rect2(rect.position - Vector2(1, 1), rect.size + Vector2(2, 2)), Color(0, 0, 0, 0.78), false, 2.0)
					draw_rect(rect, esp_col, false, 1.3)

		var live_bones: Dictionary = _get_live_skeleton_points(n3d)
		if CheatConfig.esp_skeleton:
			_draw_skeleton(cam, n3d, pos, h_scale, Color(0.95, 0.96, 1.0, 0.84), live_bones)

		if CheatConfig.esp_head_dot:
			var head_pos: Vector3 = live_bones["head"] if live_bones.has("head") else (pos + Vector3(0.0, 1.63 * h_scale, 0.0))
			if not cam.is_position_behind(head_pos):
				var hs := cam.unproject_position(head_pos)
				draw_circle(hs, 4.0, Color(0.0, 0.0, 0.0, 0.85))
				draw_circle(hs, 2.4, esp_col)

		var raw_hp: Variant = t.get("hp")
		var hp := clampi(int(raw_hp) if raw_hp != null else 100, 0, 100)
		var smooth_hp := clampf(float(_lerped_hp.get(t.get_instance_id(), float(hp))), 0.0, 100.0)
		if CheatConfig.esp_health:
			var hp_ratio := float(hp) / 100.0
			var trail_ratio := smooth_hp / 100.0
			var bar_x := rect.position.x - 6.0
			draw_rect(Rect2(bar_x - 1.0, rect.position.y - 1.0, 4.5, rect.size.y + 2.0), Color(0, 0, 0, 0.82), true)
			if trail_ratio > hp_ratio:
				var th := rect.size.y * trail_ratio
				draw_rect(Rect2(bar_x, rect.end.y - th, 2.5, th), Color(1.0, 0.92, 0.92, 0.85), true)
			var fill_h := rect.size.y * hp_ratio
			var hp_col := Color(1.0 - hp_ratio, hp_ratio, 0.22)
			draw_rect(Rect2(bar_x, rect.end.y - fill_h, 2.5, fill_h), hp_col, true)
			if hp < 100:
				draw_string(font, Vector2(bar_x - 20.0, rect.end.y - fill_h + 4.0), str(hp), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)

		var raw_weap: Variant = t.get("weapon_id")
		var weap := String(raw_weap) if raw_weap != null else ""

		if CheatConfig.esp_ammo_bar and weap != "" and weap != "knife":
			var w_dict := WeaponData.get_weapon(weap)
			var clip_max := maxf(float(w_dict.get("clip_size", 10)), 1.0)
			var cur_clip_v: Variant = t.get("_clip_ammo")
			var cur_clip := float(cur_clip_v) if cur_clip_v != null else clip_max
			var ammo_ratio := clampf(cur_clip / clip_max, 0.0, 1.0)
			var bar_y := rect.end.y + 4.0
			draw_rect(Rect2(rect.position.x - 1.0, bar_y - 1.0, rect.size.x + 2.0, 4.0), Color(0, 0, 0, 0.82), true)
			draw_rect(Rect2(rect.position.x, bar_y, rect.size.x * ammo_ratio, 2.0), Color(0.32, 0.78, 1.0), true)

		if CheatConfig.esp_name:
			var raw_lbl: Variant = t.get("dummy_label")
			var label := String(raw_lbl) if raw_lbl != null else "Target"
			var raw_ctag: Variant = t.get("clantag")
			var ctag := (String(raw_ctag) + " ") if (raw_ctag != null and String(raw_ctag) != "" and CheatConfig.bots_hvh_enabled) else ""
			var full_txt := "%s%s [%s] %dm" % [ctag, label, weap.to_upper(), int(round(dist_m))] if weap != "" else "%s%s %dm" % [ctag, label, int(round(dist_m))]
			draw_string(font, Vector2(rect.position.x, rect.position.y - 5.0), full_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.97, 1.0))

		if CheatConfig.esp_flags:
			var fy := rect.position.y + 9.0
			var fx := rect.end.x + 5.0
			if t.has_method("get_profile_flags"):
				var pflags: Array = t.call("get_profile_flags")
				for pf in pflags:
					var fs := String(pf)
					var fcol := Color(0.584, 0.88, 0.14) if fs in ["SKEET", "NL", "FT", "PRIM", "OT", "AW", "EV0", "NIX", "PLG", "RIFK"] else (Color(1.0, 0.42, 0.72) if fs.begins_with("AA:") else Color(0.95, 0.82, 0.30))
					draw_string(font, Vector2(fx, fy), fs, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fcol)
					fy += 10.0
			var kev: bool = (t.get("has_kevlar") == true)
			var helm: bool = (t.get("has_helmet") == true)
			if kev or helm:
				draw_string(font, Vector2(fx, fy), "HK" if (kev and helm) else "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.45, 0.86, 1.0))
				fy += 10.0
			if CheatConfig.resolver_enabled and t.get("aa_active") == true:
				draw_string(font, Vector2(fx, fy), "RES", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.40, 1.0, 0.55))
				fy += 10.0
			var sp_prot: Variant = t.get("spawn_protect_timer")
			if sp_prot != null and float(sp_prot) > 0.0:
				draw_string(font, Vector2(fx, fy), "PRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.86, 0.25))

		if CheatConfig.esp_snaplines:
			draw_line(screen_bottom, Vector2(cx, rect.end.y), Color(esp_col.r, esp_col.g, esp_col.b, 0.55), 1.0)


func _draw_corner_box(rect: Rect2, col: Color) -> void:
	var cw := minf(rect.size.x * 0.28, 16.0)
	var ch := minf(rect.size.y * 0.22, 18.0)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	var segs: Array[Array] = [
		[Vector2(x0, y0), Vector2(x0 + cw, y0)],
		[Vector2(x0, y0), Vector2(x0, y0 + ch)],
		[Vector2(x1, y0), Vector2(x1 - cw, y0)],
		[Vector2(x1, y0), Vector2(x1, y0 + ch)],
		[Vector2(x0, y1), Vector2(x0 + cw, y1)],
		[Vector2(x0, y1), Vector2(x0, y1 - ch)],
		[Vector2(x1, y1), Vector2(x1 - cw, y1)],
		[Vector2(x1, y1), Vector2(x1, y1 - ch)],
	]
	var outline := Color(0.0, 0.0, 0.0, 0.85)
	for s in segs:
		draw_line(s[0], s[1], outline, 3.0)
	for s in segs:
		draw_line(s[0], s[1], col, 1.4)


func _get_live_skeleton_points(target: Node3D) -> Dictionary:
	var vis := target.get_node_or_null("VisualRoot")
	var rig: Node = vis.get_node_or_null("CharacterRig") if vis != null else target.get_node_or_null("CharacterRig")
	if rig != null and rig.has_method("get_skeleton_world_points"):
		var pts: Variant = rig.call("get_skeleton_world_points")
		if pts is Dictionary and not (pts as Dictionary).is_empty():
			return pts as Dictionary
	return {}


func _draw_skeleton(cam: Camera3D, target: Node3D, base: Vector3, h_scale: float, col: Color, live_bones: Dictionary = {}) -> void:
	var bones: Array = []
	if live_bones.has("head") and live_bones.has("neck") and live_bones.has("pelvis"):
		var head: Vector3 = live_bones["head"]
		var neck: Vector3 = live_bones["neck"]
		var pelvis: Vector3 = live_bones["pelvis"]
		bones.append([head, neck])
		bones.append([neck, pelvis])
		if live_bones.has("l_sh"):
			bones.append([neck, live_bones["l_sh"]])
			if live_bones.has("l_elbow"):
				bones.append([live_bones["l_sh"], live_bones["l_elbow"]])
				if live_bones.has("l_hand"):
					bones.append([live_bones["l_elbow"], live_bones["l_hand"]])
		if live_bones.has("r_sh"):
			bones.append([neck, live_bones["r_sh"]])
			if live_bones.has("r_elbow"):
				bones.append([live_bones["r_sh"], live_bones["r_elbow"]])
				if live_bones.has("r_hand"):
					bones.append([live_bones["r_elbow"], live_bones["r_hand"]])
		if live_bones.has("l_hip") and live_bones.has("l_knee"):
			bones.append([pelvis, live_bones["l_hip"]])
			bones.append([live_bones["l_hip"], live_bones["l_knee"]])
			if live_bones.has("l_foot"):
				bones.append([live_bones["l_knee"], live_bones["l_foot"]])
		if live_bones.has("r_hip") and live_bones.has("r_knee"):
			bones.append([pelvis, live_bones["r_hip"]])
			bones.append([live_bones["r_hip"], live_bones["r_knee"]])
			if live_bones.has("r_foot"):
				bones.append([live_bones["r_knee"], live_bones["r_foot"]])
	else:
		var vis := target.get_node_or_null("VisualRoot") as Node3D
		var basis := vis.global_transform.basis if vis != null else target.global_transform.basis
		var head := base + basis * Vector3(0.0, 1.63 * h_scale, 0.0)
		var neck := base + basis * Vector3(0.0, 1.42 * h_scale, 0.0)
		var pelvis := base + basis * Vector3(0.0, 0.88 * h_scale, 0.0)
		var l_sh := base + basis * Vector3(-0.23, 1.36 * h_scale, 0.0)
		var r_sh := base + basis * Vector3(0.23, 1.36 * h_scale, 0.0)
		var l_hand := base + basis * Vector3(-0.28, 0.94 * h_scale, -0.10)
		var r_hand := base + basis * Vector3(0.28, 0.94 * h_scale, -0.14)
		var l_knee := base + basis * Vector3(-0.11, 0.48 * h_scale, 0.0)
		var r_knee := base + basis * Vector3(0.11, 0.48 * h_scale, 0.0)
		var l_foot := base + basis * Vector3(-0.11, 0.04, 0.0)
		var r_foot := base + basis * Vector3(0.11, 0.04, 0.0)
		bones = [
			[head, neck], [neck, pelvis],
			[neck, l_sh], [l_sh, l_hand],
			[neck, r_sh], [r_sh, r_hand],
			[pelvis, l_knee], [l_knee, l_foot],
			[pelvis, r_knee], [r_knee, r_foot],
		]

	for b in bones:
		var a: Vector3 = b[0]
		var p: Vector3 = b[1]
		if cam.is_position_behind(a) or cam.is_position_behind(p):
			continue
		var pa := cam.unproject_position(a)
		var pp := cam.unproject_position(p)
		draw_line(pa, pp, col, 1.3)
		draw_circle(pp, 2.0, col)


func _draw_oof_arrow(cam: Camera3D, world_pt: Vector3, screen_center: Vector2, col: Color, dist_m: float) -> void:
	var local_v := cam.global_transform.basis.inverse() * (world_pt - cam.global_position)
	var dir_2d := Vector2(local_v.x, -local_v.y)
	if dir_2d.length_squared() < 0.0001:
		dir_2d = Vector2.UP
	else:
		dir_2d = dir_2d.normalized()

	var pulse := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.008)
	var radius := minf(size.x, size.y) * 0.25
	var tip := screen_center + dir_2d * radius
	var perp := Vector2(-dir_2d.y, dir_2d.x)
	var base_l := tip - dir_2d * 15.0 + perp * 8.0
	var base_r := tip - dir_2d * 15.0 - perp * 8.0
	var pts := PackedVector2Array([tip, base_l, base_r])
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.92 * pulse))
	draw_polyline(PackedVector2Array([tip, base_l, base_r, tip]), Color(0.0, 0.0, 0.0, 0.95), 1.5)
	draw_string(ThemeDB.fallback_font, tip - dir_2d * 24.0 - Vector2(10, 0), "%dm" % int(round(dist_m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.85))

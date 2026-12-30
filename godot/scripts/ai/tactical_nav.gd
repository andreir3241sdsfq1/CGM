class_name TacticalNav
extends RefCounted

## Native C++ Full CS:GO .NAV v16.1 Tactical Navigation & Fast A* Wrapper.
## Delegates all pathfinding, callouts, and tactical zone queries to CsgoBspParser
## (100% un-pruned 900-1400+ CS:GO nav areas with connected-component bridging so bots NEVER get stuck at spawn!).

const TAG_A_SITE: int = 1
const TAG_B_SITE: int = 2
const TAG_MID: int = 4
const TAG_T_SPAWN: int = 8
const TAG_CT_SPAWN: int = 16
const TAG_CHOKE: int = 32

var map_id: String = "de_dust2"
var nodes: Dictionary = {} # Tactical anchor nodes (for legacy queries / site pickers)
var _bsp_parser: Object = null
var _duel_arenas: Array[Dictionary] = []
var _dm_spawns: Array[Vector3] = []
var _t_spawns: Array[Vector3] = []
var _ct_spawns: Array[Vector3] = []
var _map_meta: Dictionary = {}


func _init(p_map_id: String = "de_dust2", auto_load: bool = true) -> void:
	map_id = p_map_id
	if auto_load:
		load_for_map(p_map_id)


func load_for_map(p_map_id: String) -> void:
	map_id = p_map_id
	_clear_state()

	var info := GameSession.get_map_info(p_map_id)
	var csgomap_path := String(info.get("csgomap", ""))
	if csgomap_path != "" and ClassDB.class_exists("CsgoBspParser"):
		if FileAccess.file_exists(csgomap_path):
			var parser = ClassDB.instantiate("CsgoBspParser")
			if parser != null:
				var ok := false
				var raw_bytes := FileAccess.get_file_as_bytes(csgomap_path)
				if not raw_bytes.is_empty():
					ok = bool(parser.call("load_csgomap_bytes", raw_bytes))
				if not ok:
					var os_path := ProjectSettings.globalize_path(csgomap_path)
					ok = bool(parser.call("load_map", os_path, "", ""))
				if ok:
					bind_bsp_parser(parser, parser.call("get_map_info"))
					return

	_build_fallback_nodes()


func bind_bsp_parser(parser: Object, info: Dictionary) -> void:
	_clear_state()
	_bsp_parser = parser
	map_id = String(info.get("map_id", map_id))
	_map_meta = {
		"map_id": map_id,
		"radar": {
			"pos_x": float(info.get("radar_pos_x", -2476.0)),
			"pos_y": float(info.get("radar_pos_y", 3239.0)),
			"scale": float(info.get("radar_scale", 4.4)),
			"lower_z": float(info.get("radar_lower_z", -9999.0)),
		},
		"lights": info.get("lights", []),
		"sun": {
			"color": info.get("sun_color", Vector3(1.0, 0.94, 0.84)),
			"pitch": float(info.get("sun_pitch", -55.0)),
			"yaw": float(info.get("sun_yaw", 35.0)),
		},
		"showcase_agent_pos": info.get("showcase_agent_pos", Vector3.ZERO),
		"showcase_cam_focus": info.get("showcase_cam_focus", Vector3(0.0, 1.4, 0.0)),
		"nav_area_count": int(info.get("nav_area_count", 0)),
	}

	var t_arr: PackedVector3Array = info.get("t_spawns", PackedVector3Array())
	for p in t_arr:
		_t_spawns.append(p)
	var ct_arr: PackedVector3Array = info.get("ct_spawns", PackedVector3Array())
	for p in ct_arr:
		_ct_spawns.append(p)
	var dm_arr: PackedVector3Array = info.get("dm_spawns", PackedVector3Array())
	for p in dm_arr:
		_dm_spawns.append(p)

	for a in info.get("duel_arenas", []):
		if a is Dictionary:
			_duel_arenas.append(a as Dictionary)

	if _t_spawns.is_empty():
		_t_spawns.append(Vector3(0.0, 1.0, 0.0))
	if _ct_spawns.is_empty():
		_ct_spawns.append(Vector3(0.0, 1.0, -20.0))
	if _dm_spawns.is_empty():
		_dm_spawns.append_array(_t_spawns)
		_dm_spawns.append_array(_ct_spawns)
	if _duel_arenas.is_empty():
		_duel_arenas.append({
			"name": map_id.to_upper() + " DUEL",
			"t_pos": _t_spawns[0],
			"ct_pos": _ct_spawns[0],
			"t_yaw": 0.0,
			"ct_yaw": PI,
		})

	# Populate rich tactical anchor dictionary from C++ full .nav for tag-based objective selection
	_populate_tactical_anchors()


func _clear_state() -> void:
	nodes.clear()
	_duel_arenas.clear()
	_dm_spawns.clear()
	_t_spawns.clear()
	_ct_spawns.clear()
	_map_meta.clear()
	_bsp_parser = null


func _populate_tactical_anchors() -> void:
	if _bsp_parser == null:
		return
	var specs := [
		{"prefix": "a_site", "mask": TAG_A_SITE, "tags": ["a_site", "site", "anchor"], "count": 4},
		{"prefix": "b_site", "mask": TAG_B_SITE, "tags": ["b_site", "site", "anchor"], "count": 4},
		{"prefix": "mid", "mask": TAG_MID, "tags": ["mid", "sniper_lane"], "count": 4},
		{"prefix": "choke", "mask": TAG_CHOKE, "tags": ["choke", "flank"], "count": 6},
		{"prefix": "spawn_t", "mask": TAG_T_SPAWN, "tags": ["spawn_t", "t_route"], "count": 2},
		{"prefix": "spawn_ct", "mask": TAG_CT_SPAWN, "tags": ["spawn_ct", "ct_route"], "count": 2},
	]
	for sp in specs:
		var mask := int(sp["mask"])
		var cnt := int(sp["count"])
		var seen: Array[Vector3] = []
		for k in range(cnt * 3):
			if seen.size() >= cnt:
				break
			var pt: Vector3 = _bsp_parser.call("nav_get_random_point_by_tag", mask, 1337 + k * 7919 + mask * 97)
			var dup := false
			for s in seen:
				if s.distance_squared_to(pt) < 4.0:
					dup = true
					break
			if dup:
				continue
			seen.append(pt)
			var id := "%s_%d" % [String(sp["prefix"]), seen.size() - 1]
			var tags_arr: Array[String] = []
			for t in sp["tags"]:
				tags_arr.append(String(t))
			add_node(id, pt, get_callout_at(pt), tags_arr)

	# Ensure spawn anchors always exist
	if get_nodes_with_tag("spawn_t").is_empty() and not _t_spawns.is_empty():
		add_node("spawn_t_fallback", _t_spawns[0], get_callout_at(_t_spawns[0]), ["spawn_t", "t_route"])
	if get_nodes_with_tag("spawn_ct").is_empty() and not _ct_spawns.is_empty():
		add_node("spawn_ct_fallback", _ct_spawns[0], get_callout_at(_ct_spawns[0]), ["spawn_ct", "ct_route"])


func _build_fallback_nodes() -> void:
	_t_spawns = [Vector3(-13.0, 3.3, 20.0)]
	_ct_spawns = [Vector3(5.0, -3.1, -57.5)]
	_dm_spawns = [_t_spawns[0], _ct_spawns[0]]
	_duel_arenas = [{"name": "MID DUEL", "t_pos": _t_spawns[0], "ct_pos": _ct_spawns[0], "t_yaw": 0.0, "ct_yaw": PI}]
	add_node("spawn_t_0", _t_spawns[0], "T SPAWN", ["spawn_t"])
	add_node("spawn_ct_0", _ct_spawns[0], "CT SPAWN", ["spawn_ct"])
	connect_nodes("spawn_t_0", "spawn_ct_0")


func get_bsp_parser() -> Object:
	return _bsp_parser


func get_nav_area_count() -> int:
	if _bsp_parser != null:
		return int(_bsp_parser.call("nav_get_area_count"))
	return nodes.size()


func get_map_meta() -> Dictionary:
	return _map_meta


func get_t_spawns() -> Array[Vector3]:
	return _t_spawns


func get_ct_spawns() -> Array[Vector3]:
	return _ct_spawns


func get_duel_arenas() -> Array[Dictionary]:
	return _duel_arenas


func get_dm_spawns() -> Array[Vector3]:
	return _dm_spawns


func add_node(id: String, pos: Vector3, callout: String, tags: Array[String]) -> void:
	nodes[id] = {
		"id": id,
		"pos": pos,
		"callout": callout,
		"tags": tags,
		"edges": [] as Array[String],
	}


func connect_nodes(a: String, b: String) -> void:
	if not nodes.has(a) or not nodes.has(b):
		return
	var ea: Array = nodes[a]["edges"]
	if b not in ea:
		ea.append(b)
	var eb: Array = nodes[b]["edges"]
	if a not in eb:
		eb.append(a)


func get_nearest_node_id(pos: Vector3) -> String:
	var best_id := ""
	var best_d2 := INF
	for id in nodes:
		var p: Vector3 = nodes[id]["pos"]
		var d2 := p.distance_squared_to(pos)
		if d2 < best_d2:
			best_d2 = d2
			best_id = id
	return best_id


func get_callout_at(pos: Vector3) -> String:
	if _bsp_parser != null:
		var c: String = String(_bsp_parser.call("nav_get_callout", pos))
		if c != "":
			return c
	var id := get_nearest_node_id(pos)
	if id == "":
		return map_id.to_upper()
	return String(nodes[id]["callout"])


func get_nodes_with_tag(tag: String) -> Array[String]:
	var res: Array[String] = []
	for id in nodes:
		var tags: Array = nodes[id]["tags"]
		if tag in tags:
			res.append(id)
	return res


func get_random_point_by_tag_mask(tag_mask: int, rng: RandomNumberGenerator) -> Vector3:
	if _bsp_parser != null:
		return _bsp_parser.call("nav_get_random_point_by_tag", tag_mask, rng.randi())
	if not nodes.is_empty():
		var keys := nodes.keys()
		return nodes[keys[rng.randi() % keys.size()]]["pos"]
	return Vector3.ZERO


func find_path_positions(from_pos: Vector3, to_pos: Vector3, rng: RandomNumberGenerator) -> Array[Vector3]:
	if _bsp_parser != null:
		var packed: PackedVector3Array = _bsp_parser.call("nav_find_path", from_pos, to_pos, rng.randi())
		var pts: Array[Vector3] = []
		pts.resize(packed.size())
		for i in range(packed.size()):
			pts[i] = packed[i]
		if not pts.is_empty():
			return pts
	return [to_pos]


func find_path(start_id: String, goal_id: String, rng: RandomNumberGenerator, _edge_jitter: float = 0.45) -> Array[Vector3]:
	if not nodes.has(start_id) or not nodes.has(goal_id):
		return []
	var from_pos: Vector3 = nodes[start_id]["pos"]
	var to_pos: Vector3 = nodes[goal_id]["pos"]
	if _bsp_parser != null:
		return find_path_positions(from_pos, to_pos, rng)
	return [to_pos]

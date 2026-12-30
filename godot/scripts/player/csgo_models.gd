class_name CsgoModels
extends RefCounted

## Cached loader for authentic CS:GO StudioMDL -> glTF (.glb) 3D weapon, animated viewmodel,
## and skinned skeletal player models located in res://assets/models/csgo/.

const WEAPON_PATHS: Dictionary = {
	"ak47": "res://assets/models/csgo/ak47.glb",
	"awp": "res://assets/models/csgo/awp.glb",
	"ssg08": "res://assets/models/csgo/ssg08.glb",
	"scar20": "res://assets/models/csgo/scar20.glb",
	"deagle": "res://assets/models/csgo/deagle.glb",
	"r8": "res://assets/models/csgo/r8.glb",
	"knife": "res://assets/models/csgo/knife.glb",
}

const VIEWMODEL_PATHS: Dictionary = {
	"ak47": "res://assets/models/csgo/v_ak47.glb",
	"awp": "res://assets/models/csgo/v_awp.glb",
	"ssg08": "res://assets/models/csgo/v_ssg08.glb",
	"scar20": "res://assets/models/csgo/v_scar20.glb",
	"deagle": "res://assets/models/csgo/v_deagle.glb",
	"r8": "res://assets/models/csgo/v_r8.glb",
	"knife": "res://assets/models/csgo/v_knife.glb",
}

const PLAYER_PATHS: Dictionary = {
	"CT": "res://assets/models/csgo/ctm_sas.glb",
	"T": "res://assets/models/csgo/tm_phoenix.glb",
}

static var _cache: Dictionary = {}


static func _load_scene(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path] as PackedScene
	var scn: PackedScene = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is PackedScene:
			scn = res as PackedScene
	_cache[path] = scn
	return scn


static func instantiate_weapon(weapon_id: String) -> Node3D:
	if not WEAPON_PATHS.has(weapon_id):
		return null
	var scn := _load_scene(String(WEAPON_PATHS[weapon_id]))
	if scn == null:
		return null
	return scn.instantiate() as Node3D


static func instantiate_viewmodel(weapon_id: String) -> Node3D:
	if not VIEWMODEL_PATHS.has(weapon_id):
		return null
	var scn := _load_scene(String(VIEWMODEL_PATHS[weapon_id]))
	if scn == null:
		return null
	return scn.instantiate() as Node3D


static func instantiate_player(team: String) -> Node3D:
	var key := "CT" if team == "CT" else "T"
	var scn := _load_scene(String(PLAYER_PATHS[key]))
	if scn == null:
		return null
	return scn.instantiate() as Node3D


static func collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		collect_meshes(c, out)


static func find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := find_skeleton(c)
		if found != null:
			return found
	return null


static func find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := find_animation_player(c)
		if found != null:
			return found
	return null


static func set_animation_loop(anim_player: AnimationPlayer, anim_name: String, loop: bool) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	var anim := anim_player.get_animation(anim_name)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE


static func get_loaded_count() -> int:
	var cnt := 0
	for k in _cache:
		if _cache[k] != null:
			cnt += 1
	return cnt


static func clear_cache() -> void:
	_cache.clear()

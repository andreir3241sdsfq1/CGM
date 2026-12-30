class_name MainMenu
extends Node3D

## Authentic Valve CS:GO Panorama Main Menu v10.0
## - Far-left expandable Panorama icon rail with real SVG icons & Valve UI audio
## - Live switchable 3D Active Duty map backdrop (Dust II, Mirage, Nuke, Inferno)
## - Interactive 3D Vanity Operative (drag to rotate) + bottom-center Scenery/Loadout bar
## - Real CS:GO mainmenu.mp3 music & per-map ambient soundscapes
## - Authentic HOME, PLAY CS:GO (4 Active Duty Map Cards + GO button), INVENTORY, STATS, SETTINGS, GAMESENSE pages.

const PANORAMA_MUSIC_PATH: String = "res://assets/audio/csgo/panorama/mainmenu.mp3"
const RAIL_COLLAPSED_W: float = 68.0
const RAIL_EXPANDED_W: float = 216.0

const COL_PANORAMA_BLUE := Color(0.196, 0.506, 0.675, 1.0)      # #3281AC
const COL_PANORAMA_BLUE_HI := Color(0.282, 0.647, 0.855, 1.0)   # #48A5DA
const COL_PANORAMA_GREEN := Color(0.298, 0.686, 0.314, 1.0)     # #4CAF50
const COL_PANORAMA_GREEN_HI := Color(0.376, 0.780, 0.392, 1.0)
const COL_STEAM_ONLINE := Color(0.502, 0.643, 0.220, 1.0)       # #80A438
const COL_PANORAMA_RED := Color(0.761, 0.106, 0.106, 1.0)       # #C21B1B
const COL_TEXT_BRIGHT := Color(0.95, 0.97, 0.99, 1.0)
const COL_TEXT_MUTED := Color(0.74, 0.80, 0.86, 1.0)

var _selected_mode: int = GameSession.Mode.DUEL_1V1
var _selected_map: String = "de_dust2"
var _selected_side: String = "T"
var _selected_weapon: String = "ak47"
var _selected_bot_mode: String = "hvh"
var _active_page: String = "HOME"

var _cam: Camera3D
var _env: Environment
var _sun: DirectionalLight3D
var _sky_mat: PhysicalSkyMaterial
var _map_root: Node3D
var _showcase_rig: CharacterRig
var _hero_light: OmniLight3D

var _showcase_agent_pos: Vector3 = Vector3(17.5, 0.25, -51.5)
var _showcase_cam_focus: Vector3 = Vector3(17.5, 1.42, -51.5)
var _cam_time: float = 0.0
var _rig_yaw: float = 0.35
var _dragging_rig: bool = false
var _last_drag_x: float = 0.0
var _rotate_sfx_cd: float = 0.0

var _rail: PanelContainer
var _rail_width: float = RAIL_COLLAPSED_W
var _rail_expanded: bool = false
var _rail_brand_lbl: Label
var _rail_sub_lbl: Label
var _nav_buttons: Dictionary = {}
var _nav_labels: Dictionary = {}
var _music_btn: Button
var _music_lbl: Label
var _quit_lbl: Label

var _pages: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _map_card_panels: Dictionary = {}
var _map_check_icons: Dictionary = {}
var _scenery_buttons: Dictionary = {}

var _home_map_img: TextureRect
var _home_map_title: Label
var _home_map_sub: Label
var _vanity_side_btn: Button
var _vanity_weap_btn: Button

var _rank_badge_lbl: Label
var _rank_icon_rect: TextureRect
var _elo_summary_lbl: Label
var _selected_info_lbl: Label
var _elo_detail_box: VBoxContainer
var _skin_status_lbl: Label
var _wear_lbl: Label

var _sfx: SfxSynth
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _ambient_enabled: bool = true
var _exiting: bool = false

const WEAPON_CYCLE: Array[String] = ["ak47", "awp", "ssg08", "scar20", "deagle", "r8", "knife"]


func _ready() -> void:
	tree_exiting.connect(_stop_menu_audio)
	CheatConfig.menu_open = false
	_selected_map = GameSession.map_id if GameSession.MAP_CATALOG.has(GameSession.map_id) else "de_dust2"
	_selected_side = GameSession.player_team if GameSession.player_team in ["T", "CT"] else "T"
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_sfx = SfxSynth.new()
	add_child(_sfx)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Master"
	add_child(_music_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Master"
	add_child(_ambient_player)

	_setup_3d_environment()
	_load_3d_map(_selected_map)
	_build_ui()
	_start_menu_music()
	_play_map_ambient(_selected_map)

	select_page("HOME", false)
	_select_mode(_selected_mode, false)
	_refresh_map_ui()
	_refresh_elo_views()


func _process(delta: float) -> void:
	_cam_time += delta
	if _rotate_sfx_cd > 0.0:
		_rotate_sfx_cd = maxf(0.0, _rotate_sfx_cd - delta)

	# Smoothly expand/collapse far-left Valve Panorama NavBar on mouse hover
	if is_instance_valid(_rail):
		var mpos := get_viewport().get_mouse_position()
		var vrect := get_viewport().get_visible_rect()
		var hover_zone := _rail_width + 6.0
		var want_expand := (
			vrect.size.x > 100.0
			and mpos.x >= 0.0
			and mpos.x <= hover_zone
			and mpos.y >= 0.0
			and mpos.y <= vrect.size.y
		)
		if want_expand != _rail_expanded:
			_rail_expanded = want_expand
			if _sfx:
				_sfx.play("panorama_slidein" if _rail_expanded else "panorama_slideout", -10.0, 0.0)
		var target_w := RAIL_EXPANDED_W if _rail_expanded else RAIL_COLLAPSED_W
		_rail_width = lerpf(_rail_width, target_w, clampf(delta * 16.0, 0.0, 1.0))
		_rail.offset_right = _rail_width
		var show_lbls := _rail_width > 118.0
		if is_instance_valid(_rail_brand_lbl):
			_rail_brand_lbl.visible = show_lbls
		if is_instance_valid(_rail_sub_lbl):
			_rail_sub_lbl.visible = show_lbls
		for k in _nav_labels:
			(_nav_labels[k] as Control).visible = show_lbls
		if is_instance_valid(_music_lbl):
			_music_lbl.visible = show_lbls
		if is_instance_valid(_quit_lbl):
			_quit_lbl.visible = show_lbls

	# Live CS:GO Panorama vanity camera with subtle parallax breathing
	if is_instance_valid(_cam):
		var cam_dist := 3.55 if _active_page in ["HOME", "SKINS"] else 5.2
		var cam_side_shift := 0.85 if _active_page == "SKINS" else 0.0
		var sway_x := sin(_cam_time * 0.28) * 0.22
		var sway_y := sin(_cam_time * 0.45) * 0.05
		var base_offset := Vector3(sin(0.32) * cam_dist + sway_x, 0.28 + sway_y, cos(0.32) * cam_dist)
		_cam.position = _showcase_cam_focus + base_offset
		var look_target := _showcase_cam_focus + Vector3(-cam_side_shift, -0.08, 0.0)
		_cam.look_at(look_target, Vector3.UP)

	if is_instance_valid(_showcase_rig):
		if not _dragging_rig:
			_rig_yaw += delta * 0.14
		_showcase_rig.rotation.y = _rig_yaw
		_showcase_rig.update_pose(delta, 0.0, true, false, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _active_page not in ["HOME", "SKINS"]:
		_dragging_rig = false
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_rig = true
				_last_drag_x = mb.position.x
			else:
				_dragging_rig = false
	elif event is InputEventMouseMotion and _dragging_rig:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_drag_x
		_last_drag_x = mm.position.x
		_rig_yaw += dx * 0.011
		if absf(dx) > 4.0 and _rotate_sfx_cd <= 0.0 and _sfx:
			_sfx.play("panorama_rotate", -12.0, 0.04)
			_rotate_sfx_cd = 0.24


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_menu_audio()
		_cleanup_static_caches()


func _exit_tree() -> void:
	_stop_menu_audio()


func _stop_menu_audio() -> void:
	_exiting = true
	if is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null
	if is_instance_valid(_ambient_player):
		_ambient_player.stop()
		_ambient_player.stream = null


func _cleanup_static_caches() -> void:
	CsgoModels.clear_cache()
	CsgoIcons.clear_cache()
	MaterialLibrary.clear_cache()
	BulletTracer.clear_decals()


func get_selected_mode() -> int:
	return _selected_mode


func get_selected_map() -> String:
	return _selected_map


func get_active_page() -> String:
	return _active_page


func select_page(page_id: String, play_sfx: bool = true) -> void:
	_select_page(page_id, play_sfx)


func _select_page(page_id: String, play_sfx: bool = true) -> void:
	_active_page = page_id
	for k in _pages:
		(_pages[k] as Control).visible = (String(k) == page_id)
	for k in _nav_buttons:
		_style_rail_btn(_nav_buttons[k] as Button, String(k) == page_id)
	if play_sfx and _sfx:
		match page_id:
			"HOME":
				_sfx.play("panorama_home", -5.0, 0.0)
			"PLAY":
				_sfx.play("panorama_play", -5.0, 0.0)
			"SKINS":
				_sfx.play("panorama_inventory", -5.0, 0.0)
			"ELO":
				_sfx.play("panorama_stats", -5.0, 0.0)
			"GFX":
				_sfx.play("panorama_settings", -5.0, 0.0)
			_:
				_sfx.play("panorama_sidemenu_click", -5.0, 0.0)


func select_map(map_id: String, play_sfx: bool = true) -> void:
	if not GameSession.MAP_CATALOG.has(map_id):
		return
	var changed := (map_id != _selected_map)
	_selected_map = map_id
	GameSession.set_map(map_id)
	if changed:
		_load_3d_map(map_id)
		_play_map_ambient(map_id)
	if play_sfx and _sfx:
		_sfx.play("panorama_map_select", -5.0, 0.0)
	_refresh_map_ui()
	_update_selected_info()


func _select_mode(m: int, play_sfx: bool = true) -> void:
	_selected_mode = m
	for k in _mode_buttons:
		_style_mode_tab(_mode_buttons[k] as Button, int(k) == m)
	if play_sfx and _sfx:
		_sfx.play("ui_click", -6.0, 0.02)
	_update_selected_info()


func _refresh_map_ui() -> void:
	var info := GameSession.get_map_info(_selected_map)
	for mid in GameSession.MAP_ORDER:
		var is_sel := (mid == _selected_map)
		if _map_card_panels.has(mid):
			_style_map_card(_map_card_panels[mid] as PanelContainer, is_sel)
		if _map_check_icons.has(mid):
			(_map_check_icons[mid] as Control).visible = is_sel
		if _scenery_buttons.has(mid):
			_style_scenery_btn(_scenery_buttons[mid] as Button, is_sel)
	if is_instance_valid(_home_map_img):
		_home_map_img.texture = CsgoIcons.get_map_card(_selected_map)
	if is_instance_valid(_home_map_title):
		_home_map_title.text = String(info["name"]).to_upper()
	if is_instance_valid(_home_map_sub):
		_home_map_sub.text = String(info["subtitle"])


func _update_selected_info() -> void:
	if not is_instance_valid(_selected_info_lbl):
		return
	var map_info := GameSession.get_map_info(_selected_map)
	var map_name := String(map_info["name"])
	var title := "1v1 DUEL (RANKED)"
	var desc := "Best of 16 rounds on %s duel arenas. Ranked ELO enabled." % map_name
	match _selected_mode:
		GameSession.Mode.WINGMAN_2V2:
			title = "2v2 WINGMAN (RANKED)"
			desc = "2v2 tactical squad match on %s with full CS:GO economy & ELO." % map_name
		GameSession.Mode.COMP_5V5:
			title = "5v5 COMPETITIVE (RANKED)"
			desc = "Classic 5v5 %s match — $800 pistol start, buy menu, halftime swap & ELO." % map_name
		GameSession.Mode.DEATHMATCH:
			title = "DEATHMATCH FFA"
			desc = "10-player Free-For-All on %s with $16,000 buy budget & instant respawn." % map_name
		GameSession.Mode.SANDBOX:
			title = "HVH SANDBOX"
			desc = "Open HvH playground on %s — $4,000 start, 5 bots, GameSense [PgUp/Ins]." % map_name
		GameSession.Mode.TEST_RANGE:
			title = "BALLISTICS TEST RANGE"
			desc = "Precision 10m-40m lanes, penetrable wood doors & all 7 weapons unlocked."

	var ranked_key := ""
	if _selected_mode == GameSession.Mode.DUEL_1V1:
		ranked_key = "duel_1v1"
	elif _selected_mode == GameSession.Mode.WINGMAN_2V2:
		ranked_key = "wingman_2v2"
	elif _selected_mode == GameSession.Mode.COMP_5V5:
		ranked_key = "comp_5v5"

	var elo_line := "MAP: %s  |  UNRANKED / PRACTICE" % String(map_info["upper"])
	if ranked_key != "":
		var elo := EloSystem.get_elo(ranked_key)
		var rinfo := EloSystem.get_rank_info(elo)
		elo_line = "MAP: %s  |  SKILL GROUP: %s (%d ELO)" % [
			String(map_info["upper"]),
			String(rinfo["name"]).to_upper(),
			elo,
		]
	_selected_info_lbl.text = "%s\n%s\n%s" % [title, desc, elo_line]


func _launch_selected_match() -> void:
	if _sfx:
		_sfx.play("ui_go", -3.0, 0.0)
	_stop_menu_audio()
	GameSession.set_map(_selected_map)
	GameSession.configure_mode(_selected_mode)
	GameSession.player_team = _selected_side
	GameSession.start_weapon = _selected_weapon
	match _selected_bot_mode:
		"normal":
			CheatConfig.bots_hvh_enabled = false
			GameSession.bot_skill = 0.60
		"hard":
			CheatConfig.bots_hvh_enabled = false
			GameSession.bot_skill = 0.95
		_:
			CheatConfig.bots_hvh_enabled = true
			GameSession.bot_skill = 1.0

	if _selected_mode == GameSession.Mode.TEST_RANGE:
		get_tree().change_scene_to_file("res://scenes/TestRange.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/Main.tscn")


func _is_audio_active() -> bool:
	if _exiting:
		return false
	if AudioServer.get_driver_name().to_lower() == "dummy":
		return false
	if DisplayServer.get_name().to_lower().contains("headless"):
		return false
	return true


func _start_menu_music() -> void:
	if not is_instance_valid(_music_player):
		return
	if not GameSession.menu_music_enabled or not _is_audio_active():
		_music_player.stop()
		return
	if _music_player.stream == null and ResourceLoader.exists(PANORAMA_MUSIC_PATH):
		var res := ResourceLoader.load(PANORAMA_MUSIC_PATH)
		if res is AudioStream:
			if res is AudioStreamMP3:
				(res as AudioStreamMP3).loop = true
			_music_player.stream = res as AudioStream
	_music_player.volume_db = GameSession.menu_music_volume_db
	if _music_player.stream != null and not _music_player.playing:
		_music_player.play()


func _play_map_ambient(map_id: String) -> void:
	if not is_instance_valid(_ambient_player):
		return
	if not _ambient_enabled or not _is_audio_active():
		_ambient_player.stop()
		return
	var info := GameSession.get_map_info(map_id)
	var amb_path := String(info.get("ambient", ""))
	if amb_path == "" or not ResourceLoader.exists(amb_path):
		_ambient_player.stop()
		return
	var res := ResourceLoader.load(amb_path)
	if res is AudioStream:
		if res is AudioStreamOggVorbis:
			(res as AudioStreamOggVorbis).loop = true
		_ambient_player.stop()
		_ambient_player.stream = res as AudioStream
		_ambient_player.volume_db = -17.0
		_ambient_player.play()


func _toggle_menu_music() -> void:
	GameSession.menu_music_enabled = not GameSession.menu_music_enabled
	if GameSession.menu_music_enabled:
		_start_menu_music()
	elif is_instance_valid(_music_player):
		_music_player.stop()
	if is_instance_valid(_music_btn):
		_music_btn.modulate = Color(1.0, 1.0, 1.0) if GameSession.menu_music_enabled else Color(0.50, 0.55, 0.62)
	if is_instance_valid(_music_lbl):
		_music_lbl.text = "MUSIC: ON" if GameSession.menu_music_enabled else "MUSIC: OFF"
	if _sfx:
		_sfx.play("panorama_sidemenu_click", -6.0, 0.0)


func _setup_3d_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = PhysicalSkyMaterial.new()
	sky.sky_material = _sky_mat
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(_sun)

	MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)
	MaterialLibrary.apply_viewport_gfx(get_viewport())

	_cam = Camera3D.new()
	_cam.fov = 48.0
	_cam.near = 0.1
	_cam.far = 350.0
	_cam.current = true
	add_child(_cam)

	_showcase_rig = CharacterRig.new()
	_showcase_rig.scale = Vector3(1.08, 1.08, 1.08)
	_showcase_rig.build(_selected_side, false)
	_showcase_rig.set_weapon(_selected_weapon)
	_showcase_rig.set_weapon_skin(CheatConfig.weapon_skin, CheatConfig.skin_wear)
	add_child(_showcase_rig)

	_hero_light = OmniLight3D.new()
	_hero_light.light_color = Color(0.92, 0.96, 1.0)
	_hero_light.light_energy = 1.25
	_hero_light.omni_range = 8.5
	add_child(_hero_light)


func _load_3d_map(map_id: String) -> void:
	if is_instance_valid(_map_root):
		_map_root.queue_free()
		_map_root = null

	var info := GameSession.get_map_info(map_id)
	var csgomap_path := String(info.get("csgomap", "res://assets/maps/de_dust2.csgomap"))

	_showcase_agent_pos = Vector3(0.0, 0.5, 0.0)
	_showcase_cam_focus = Vector3(0.0, 1.85, 0.0)

	var built := CsgoMapBuilder.build_map(csgomap_path, "", false)
	if bool(built.get("ok", false)):
		_map_root = built["root"] as Node3D
		_map_root.name = "MenuBackdropMap"
		add_child(_map_root)
		var binfo: Dictionary = built["info"]
		_showcase_agent_pos = binfo.get("showcase_agent_pos", Vector3.ZERO)
		_showcase_cam_focus = binfo.get("showcase_cam_focus", _showcase_agent_pos + Vector3(0.0, 1.35, 0.0))
		if is_instance_valid(_sun):
			var scol: Vector3 = binfo.get("sun_color", Vector3(1.0, 0.94, 0.84))
			_sun.light_color = Color(scol.x, scol.y, scol.z)
			_sun.rotation_degrees = Vector3(float(binfo.get("sun_pitch", -52.0)), float(binfo.get("sun_yaw", 35.0)), 0.0)
	else:
		if is_instance_valid(_sun):
			MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)

	if is_instance_valid(_showcase_rig):
		_showcase_rig.position = _showcase_agent_pos
	if is_instance_valid(_hero_light):
		_hero_light.position = _showcase_agent_pos + Vector3(1.6, 2.3, 2.4)


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	# Subtle Valve Panorama edge gradient scrim (unobstructed center for 3D map & operative)
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.color = Color(0.025, 0.042, 0.065, 0.22)
	canvas.add_child(scrim)

	# Host container for all pages (HOME, PLAY, SKINS, ELO, GFX, HVH)
	var page_host := Control.new()
	page_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	page_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(page_host)

	_build_home_page(page_host)
	_build_play_page(page_host)
	_build_skins_page(page_host)
	_build_elo_page(page_host)
	_build_gfx_page(page_host)
	_build_hvh_page(page_host)

	# Far-left expandable Valve CS:GO Panorama NavBar (drawn above pages)
	_build_panorama_navbar(canvas)


func _build_panorama_navbar(canvas: CanvasLayer) -> void:
	_rail = PanelContainer.new()
	_rail.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_rail.offset_left = 0.0
	_rail.offset_right = RAIL_COLLAPSED_W
	_rail.clip_contents = true
	var rail_sb := StyleBoxFlat.new()
	rail_sb.bg_color = Color(0.045, 0.066, 0.094, 0.90)
	rail_sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	rail_sb.border_width_right = 1
	rail_sb.content_margin_top = 14
	rail_sb.content_margin_bottom = 14
	_rail.add_theme_stylebox_override("panel", rail_sb)
	canvas.add_child(_rail)

	var rail_vb := VBoxContainer.new()
	rail_vb.add_theme_constant_override("separation", 4)
	_rail.add_child(rail_vb)

	# Top CS:GO Home Brand Row
	var brand_btn := Button.new()
	brand_btn.custom_minimum_size = Vector2(0, 56)
	brand_btn.focus_mode = Control.FOCUS_NONE
	brand_btn.tooltip_text = "CS:GO Home"
	brand_btn.pressed.connect(func(): select_page("HOME"))
	brand_btn.mouse_entered.connect(func():
		if _sfx:
			_sfx.play("panorama_sidemenu_hover", -11.0, 0.0))
	_style_rail_btn(brand_btn, true)
	rail_vb.add_child(brand_btn)
	_nav_buttons["HOME"] = brand_btn

	var b_hb := HBoxContainer.new()
	b_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	b_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hb.add_theme_constant_override("separation", 12)
	brand_btn.add_child(b_hb)

	var logo_pad := MarginContainer.new()
	logo_pad.add_theme_constant_override("margin_left", 14)
	logo_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hb.add_child(logo_pad)

	var logo_ic := TextureRect.new()
	logo_ic.texture = CsgoIcons.get_panorama_icon("csgo_logo")
	logo_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_ic.custom_minimum_size = Vector2(34, 34)
	logo_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_pad.add_child(logo_ic)

	var b_txt_vb := VBoxContainer.new()
	b_txt_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	b_txt_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hb.add_child(b_txt_vb)

	_rail_brand_lbl = Label.new()
	_rail_brand_lbl.text = "CS:GO"
	_rail_brand_lbl.visible = false
	_rail_brand_lbl.add_theme_font_size_override("font_size", 18)
	_rail_brand_lbl.modulate = COL_TEXT_BRIGHT
	_rail_brand_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_txt_vb.add_child(_rail_brand_lbl)

	_rail_sub_lbl = Label.new()
	_rail_sub_lbl.text = "PANORAMA UI"
	_rail_sub_lbl.visible = false
	_rail_sub_lbl.add_theme_font_size_override("font_size", 9)
	_rail_sub_lbl.modulate = COL_PANORAMA_BLUE_HI
	_rail_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_txt_vb.add_child(_rail_sub_lbl)

	var sep := HSeparator.new()
	sep.modulate = Color(1.0, 1.0, 1.0, 0.18)
	rail_vb.add_child(sep)

	# Main Panorama Navigation Rail Items
	var nav_items := [
		["PLAY", "play", "PLAY CS:GO"],
		["SKINS", "inventory", "INVENTORY"],
		["ELO", "stats", "WATCH & ELO"],
		["GFX", "settings", "SETTINGS"],
		["HVH", "hvh", "GAMESENSE"],
	]
	for item in nav_items:
		var page_key := String(item[0])
		var icon_key := String(item[1])
		var title := String(item[2])
		var btn := _make_rail_item_button(icon_key, title, func(): select_page(page_key))
		rail_vb.add_child(btn)
		_nav_buttons[page_key] = btn

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_vb.add_child(spacer)

	var sep2 := HSeparator.new()
	sep2.modulate = Color(1.0, 1.0, 1.0, 0.16)
	rail_vb.add_child(sep2)

	# Bottom Music Toggle
	_music_btn = Button.new()
	_music_btn.custom_minimum_size = Vector2(0, 46)
	_music_btn.focus_mode = Control.FOCUS_NONE
	_music_btn.tooltip_text = "Toggle Main Menu Music"
	_style_rail_btn(_music_btn, false)
	_music_btn.pressed.connect(_toggle_menu_music)
	_music_btn.mouse_entered.connect(func():
		if _sfx:
			_sfx.play("panorama_sidemenu_hover", -11.0, 0.0))
	rail_vb.add_child(_music_btn)

	var m_hb := HBoxContainer.new()
	m_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	m_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_hb.add_theme_constant_override("separation", 14)
	_music_btn.add_child(m_hb)

	var m_pad := MarginContainer.new()
	m_pad.add_theme_constant_override("margin_left", 18)
	m_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_hb.add_child(m_pad)

	var m_ic := TextureRect.new()
	m_ic.texture = CsgoIcons.get_panorama_icon("music")
	m_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	m_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	m_ic.custom_minimum_size = Vector2(24, 24)
	m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_pad.add_child(m_ic)

	_music_lbl = Label.new()
	_music_lbl.text = "MUSIC: ON" if GameSession.menu_music_enabled else "MUSIC: OFF"
	_music_lbl.visible = false
	_music_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_music_lbl.add_theme_font_size_override("font_size", 12)
	_music_lbl.modulate = COL_TEXT_MUTED
	_music_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_hb.add_child(_music_lbl)

	# Bottom Quit Button
	var quit_btn := Button.new()
	quit_btn.custom_minimum_size = Vector2(0, 46)
	quit_btn.focus_mode = Control.FOCUS_NONE
	quit_btn.tooltip_text = "Quit to Desktop"
	_style_rail_btn(quit_btn, false)
	quit_btn.mouse_entered.connect(func():
		if _sfx:
			_sfx.play("panorama_sidemenu_hover", -11.0, 0.0))
	quit_btn.pressed.connect(func():
		if _sfx:
			_sfx.play("panorama_quit", -5.0, 0.0)
		_stop_menu_audio()
		_cleanup_static_caches()
		get_tree().quit()
	)
	rail_vb.add_child(quit_btn)

	var q_hb := HBoxContainer.new()
	q_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	q_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_hb.add_theme_constant_override("separation", 14)
	quit_btn.add_child(q_hb)

	var q_pad := MarginContainer.new()
	q_pad.add_theme_constant_override("margin_left", 18)
	q_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_hb.add_child(q_pad)

	var q_ic := TextureRect.new()
	q_ic.texture = CsgoIcons.get_panorama_icon("quit")
	q_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	q_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	q_ic.custom_minimum_size = Vector2(24, 24)
	q_ic.modulate = Color(1.0, 0.52, 0.52)
	q_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_pad.add_child(q_ic)

	_quit_lbl = Label.new()
	_quit_lbl.text = "QUIT GAME"
	_quit_lbl.visible = false
	_quit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quit_lbl.add_theme_font_size_override("font_size", 12)
	_quit_lbl.modulate = Color(1.0, 0.58, 0.58)
	_quit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_hb.add_child(_quit_lbl)


func _make_rail_item_button(icon_key: String, title: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 50)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = title
	btn.pressed.connect(cb)
	btn.mouse_entered.connect(func():
		if _sfx:
			_sfx.play("panorama_sidemenu_hover", -11.0, 0.0))
	_style_rail_btn(btn, false)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 14)
	btn.add_child(hb)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad)

	var ic := TextureRect.new()
	ic.texture = CsgoIcons.get_panorama_icon(icon_key)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(26, 26)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(ic)

	var lbl := Label.new()
	lbl.text = title
	lbl.visible = false
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = COL_TEXT_BRIGHT
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)
	_nav_labels[title] = lbl
	return btn


func _build_home_page(host: Control) -> void:
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(root_ctrl)
	_pages["HOME"] = root_ctrl

	# 1. LEFT PANORAMA NEWS & FEATURED MAP CARD (unobstructed center operative!)
	var news_card := PanelContainer.new()
	news_card.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	news_card.offset_left = 88
	news_card.offset_right = 416
	news_card.offset_top = 26
	news_card.offset_bottom = -96
	news_card.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.68))
	root_ctrl.add_child(news_card)

	var n_vb := VBoxContainer.new()
	n_vb.add_theme_constant_override("separation", 10)
	news_card.add_child(n_vb)

	var n_tag := Label.new()
	n_tag.text = "COUNTER-STRIKE: GLOBAL OFFENSIVE"
	n_tag.add_theme_font_size_override("font_size", 11)
	n_tag.modulate = COL_PANORAMA_BLUE_HI
	n_vb.add_child(n_tag)

	var n_title := Label.new()
	n_title.text = "ACTIVE DUTY MAP POOL"
	n_title.add_theme_font_size_override("font_size", 19)
	n_title.modulate = COL_TEXT_BRIGHT
	n_vb.add_child(n_title)

	# Featured Active Map Hero Card
	var map_frame := PanelContainer.new()
	map_frame.custom_minimum_size = Vector2(0, 168)
	var mf_sb := StyleBoxFlat.new()
	mf_sb.bg_color = Color(0.03, 0.05, 0.08, 0.9)
	mf_sb.border_color = COL_PANORAMA_BLUE
	mf_sb.set_border_width_all(1)
	mf_sb.set_corner_radius_all(2)
	map_frame.add_theme_stylebox_override("panel", mf_sb)
	n_vb.add_child(map_frame)

	var mf_overlay := Control.new()
	mf_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_frame.add_child(mf_overlay)

	_home_map_img = TextureRect.new()
	_home_map_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_map_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_map_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mf_overlay.add_child(_home_map_img)

	var grad_bar := ColorRect.new()
	grad_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grad_bar.offset_top = -54
	grad_bar.color = Color(0.02, 0.04, 0.06, 0.80)
	mf_overlay.add_child(grad_bar)

	var g_vb := VBoxContainer.new()
	g_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	g_vb.offset_left = 10
	g_vb.offset_top = 6
	grad_bar.add_child(g_vb)

	_home_map_title = Label.new()
	_home_map_title.text = "DUST II"
	_home_map_title.add_theme_font_size_override("font_size", 16)
	_home_map_title.modulate = COL_TEXT_BRIGHT
	g_vb.add_child(_home_map_title)

	_home_map_sub = Label.new()
	_home_map_sub.text = "ACTIVE DUTY  •  MOROCCO"
	_home_map_sub.add_theme_font_size_override("font_size", 10)
	_home_map_sub.modulate = COL_TEXT_MUTED
	g_vb.add_child(_home_map_sub)

	var news_sep := HSeparator.new()
	news_sep.modulate = Color(1.0, 1.0, 1.0, 0.18)
	n_vb.add_child(news_sep)

	var feed_hdr := Label.new()
	feed_hdr.text = "RELEASE NOTES  —  PANORAMA v10.0"
	feed_hdr.add_theme_font_size_override("font_size", 11)
	feed_hdr.modulate = Color(1.0, 0.84, 0.36)
	n_vb.add_child(feed_hdr)

	var feed_body := Label.new()
	feed_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feed_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feed_body.add_theme_font_size_override("font_size", 12)
	feed_body.modulate = COL_TEXT_MUTED
	feed_body.text = (
		"• 4 Real CS:GO Maps: Dust II, Mirage, Nuke & Inferno with real BSP geometry, textures, props & bot .nav callouts.\n\n"
		+ "• Real CS:GO Panorama Radar overviews (including Nuke upper/lower auto-switch).\n\n"
		+ "• Authentic CS:GO Panorama Audio, Main Menu Music & Per-Map Ambients.\n\n"
		+ "• Drag anywhere on your 3D operative to inspect loadout & weapon skins."
	)
	n_vb.add_child(feed_body)

	var open_play_btn := Button.new()
	open_play_btn.text = "SELECT MAP & PLAY"
	open_play_btn.custom_minimum_size = Vector2(0, 42)
	open_play_btn.focus_mode = Control.FOCUS_NONE
	open_play_btn.add_theme_font_size_override("font_size", 13)
	_style_panorama_cta(open_play_btn, COL_PANORAMA_BLUE, COL_PANORAMA_BLUE_HI)
	open_play_btn.pressed.connect(func(): select_page("PLAY"))
	n_vb.add_child(open_play_btn)

	# 2. TOP-RIGHT VALVE CS:GO PROFILE, SKILL GROUP & LOBBY CARD
	var profile_card := PanelContainer.new()
	profile_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	profile_card.offset_left = -356
	profile_card.offset_right = -20
	profile_card.offset_top = 26
	profile_card.offset_bottom = 310
	profile_card.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.72))
	root_ctrl.add_child(profile_card)

	var p_vb := VBoxContainer.new()
	p_vb.add_theme_constant_override("separation", 8)
	profile_card.add_child(p_vb)

	var p_hdr := HBoxContainer.new()
	p_hdr.add_theme_constant_override("separation", 10)
	p_vb.add_child(p_hdr)

	var av_frame := PanelContainer.new()
	var av_sb := StyleBoxFlat.new()
	av_sb.bg_color = Color(0.08, 0.12, 0.16, 1.0)
	av_sb.border_color = COL_STEAM_ONLINE
	av_sb.set_border_width_all(2)
	av_frame.add_theme_stylebox_override("panel", av_sb)
	p_hdr.add_child(av_frame)

	var avatar := TextureRect.new()
	avatar.texture = CsgoIcons.get_map_icon("de_dust2")
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.custom_minimum_size = Vector2(44, 44)
	av_frame.add_child(avatar)

	var name_vb := VBoxContainer.new()
	name_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_hdr.add_child(name_vb)

	var pname := Label.new()
	pname.text = "[gamesense.cc] PLAYER"
	pname.add_theme_font_size_override("font_size", 15)
	pname.modulate = COL_TEXT_BRIGHT
	name_vb.add_child(pname)

	var status_lbl := Label.new()
	status_lbl.text = "● ONLINE  •  PRIME ACCOUNT ENABLED"
	status_lbl.add_theme_font_size_override("font_size", 10)
	status_lbl.modulate = COL_STEAM_ONLINE
	name_vb.add_child(status_lbl)

	var rank_row := HBoxContainer.new()
	rank_row.add_theme_constant_override("separation", 8)
	p_vb.add_child(rank_row)

	_rank_icon_rect = TextureRect.new()
	_rank_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rank_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rank_icon_rect.custom_minimum_size = Vector2(64, 26)
	rank_row.add_child(_rank_icon_rect)

	_rank_badge_lbl = Label.new()
	_rank_badge_lbl.text = "GOLD NOVA I  (1000)"
	_rank_badge_lbl.add_theme_font_size_override("font_size", 12)
	_rank_badge_lbl.modulate = Color(1.0, 0.84, 0.32)
	rank_row.add_child(_rank_badge_lbl)

	var p_sep := HSeparator.new()
	p_sep.modulate = Color(1.0, 1.0, 1.0, 0.16)
	p_vb.add_child(p_sep)

	_elo_summary_lbl = Label.new()
	_elo_summary_lbl.add_theme_font_size_override("font_size", 12)
	_elo_summary_lbl.modulate = COL_TEXT_MUTED
	p_vb.add_child(_elo_summary_lbl)

	var quick_go := Button.new()
	quick_go.text = "QUICK PLAY"
	quick_go.custom_minimum_size = Vector2(0, 42)
	quick_go.focus_mode = Control.FOCUS_NONE
	quick_go.add_theme_font_size_override("font_size", 15)
	_style_panorama_cta(quick_go, COL_PANORAMA_GREEN, COL_PANORAMA_GREEN_HI)
	quick_go.pressed.connect(_launch_selected_match)
	p_vb.add_child(quick_go)

	# 3. BOTTOM-CENTER VALVE PANORAMA VANITY & SCENERY BAR
	var vanity_bar := PanelContainer.new()
	vanity_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	vanity_bar.offset_left = 88
	vanity_bar.offset_right = -20
	vanity_bar.offset_top = -74
	vanity_bar.offset_bottom = -20
	vanity_bar.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.74, 10))
	root_ctrl.add_child(vanity_bar)

	var v_hb := HBoxContainer.new()
	v_hb.add_theme_constant_override("separation", 8)
	vanity_bar.add_child(v_hb)

	var sc_lbl := Label.new()
	sc_lbl.text = "BACKGROUND SCENERY:"
	sc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sc_lbl.add_theme_font_size_override("font_size", 11)
	sc_lbl.modulate = COL_TEXT_MUTED
	v_hb.add_child(sc_lbl)

	for mid in GameSession.MAP_ORDER:
		var info := GameSession.get_map_info(mid)
		var m_btn := Button.new()
		m_btn.text = String(info["name"]).to_upper()
		m_btn.custom_minimum_size = Vector2(92, 32)
		m_btn.focus_mode = Control.FOCUS_NONE
		m_btn.add_theme_font_size_override("font_size", 11)
		var capture_mid := mid
		m_btn.mouse_entered.connect(func():
			if _sfx:
				_sfx.play("panorama_map_hover", -12.0, 0.0))
		m_btn.pressed.connect(func(): select_map(capture_mid, true))
		v_hb.add_child(m_btn)
		_scenery_buttons[mid] = m_btn

	var v_sp := Control.new()
	v_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_hb.add_child(v_sp)

	var drag_hint := Label.new()
	drag_hint.text = "DRAG AGENT TO ROTATE"
	drag_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	drag_hint.add_theme_font_size_override("font_size", 10)
	drag_hint.modulate = Color(0.62, 0.72, 0.82, 0.85)
	v_hb.add_child(drag_hint)

	_vanity_side_btn = Button.new()
	_vanity_side_btn.text = "AGENT: " + _selected_side
	_vanity_side_btn.custom_minimum_size = Vector2(104, 32)
	_vanity_side_btn.focus_mode = Control.FOCUS_NONE
	_vanity_side_btn.add_theme_font_size_override("font_size", 11)
	_style_scenery_btn(_vanity_side_btn, false)
	_vanity_side_btn.pressed.connect(func():
		_selected_side = "CT" if _selected_side == "T" else "T"
		_vanity_side_btn.text = "AGENT: " + _selected_side
		_rebuild_showcase_rig()
		if _sfx:
			_sfx.play("panorama_item_select", -6.0, 0.0)
	)
	v_hb.add_child(_vanity_side_btn)

	_vanity_weap_btn = Button.new()
	_vanity_weap_btn.text = "WEAPON: " + String(WeaponData.get_weapon(_selected_weapon)["name"])
	_vanity_weap_btn.custom_minimum_size = Vector2(146, 32)
	_vanity_weap_btn.focus_mode = Control.FOCUS_NONE
	_vanity_weap_btn.add_theme_font_size_override("font_size", 11)
	_style_scenery_btn(_vanity_weap_btn, false)
	_vanity_weap_btn.pressed.connect(func():
		var idx := WEAPON_CYCLE.find(_selected_weapon)
		_selected_weapon = WEAPON_CYCLE[(idx + 1) % WEAPON_CYCLE.size()]
		_vanity_weap_btn.text = "WEAPON: " + String(WeaponData.get_weapon(_selected_weapon)["name"])
		if is_instance_valid(_showcase_rig):
			_showcase_rig.set_weapon(_selected_weapon)
		if _sfx:
			_sfx.play("panorama_item_select", -6.0, 0.0)
	)
	v_hb.add_child(_vanity_weap_btn)


func _build_play_page(host: Control) -> void:
	var overlay := PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.offset_left = 84
	overlay.offset_right = -20
	overlay.offset_top = 20
	overlay.offset_bottom = -20
	overlay.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.88, 20))
	host.add_child(overlay)
	_pages["PLAY"] = overlay

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	overlay.add_child(vb)

	# Header Row
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 12)
	vb.add_child(hdr_hb)

	var play_ic := TextureRect.new()
	play_ic.texture = CsgoIcons.get_panorama_icon("play")
	play_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	play_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	play_ic.custom_minimum_size = Vector2(26, 26)
	play_ic.modulate = COL_PANORAMA_BLUE_HI
	hdr_hb.add_child(play_ic)

	var hdr_lbl := Label.new()
	hdr_lbl.text = "PLAY CS:GO"
	hdr_lbl.add_theme_font_size_override("font_size", 22)
	hdr_lbl.modulate = COL_TEXT_BRIGHT
	hdr_hb.add_child(hdr_lbl)

	var pool_lbl := Label.new()
	pool_lbl.text = "OFFICIAL MATCHMAKING  •  ACTIVE DUTY GROUP  •  64-TICK"
	pool_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pool_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pool_lbl.add_theme_font_size_override("font_size", 11)
	pool_lbl.modulate = COL_TEXT_MUTED
	hdr_hb.add_child(pool_lbl)

	# Horizontal Valve Panorama Game Mode Tab Strip
	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 6)
	vb.add_child(mode_hb)

	var modes := [
		[GameSession.Mode.DUEL_1V1, "1v1 DUEL [RANKED]"],
		[GameSession.Mode.WINGMAN_2V2, "2v2 WINGMAN"],
		[GameSession.Mode.COMP_5V5, "5v5 COMPETITIVE"],
		[GameSession.Mode.DEATHMATCH, "DEATHMATCH"],
		[GameSession.Mode.SANDBOX, "HVH SANDBOX"],
		[GameSession.Mode.TEST_RANGE, "TEST RANGE"],
	]
	for entry in modes:
		var m_id := int(entry[0])
		var btn := Button.new()
		btn.text = String(entry[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		btn.mouse_entered.connect(func():
			if _sfx:
				_sfx.play("panorama_hover", -12.0, 0.0))
		btn.pressed.connect(func(): _select_mode(m_id))
		mode_hb.add_child(btn)
		_mode_buttons[m_id] = btn

	var sep1 := HSeparator.new()
	sep1.modulate = Color(1.0, 1.0, 1.0, 0.16)
	vb.add_child(sep1)

	# Active Duty Map Selector Grid (4 large Panorama Map Cards)
	var maps_lbl := Label.new()
	maps_lbl.text = "ACTIVE DUTY MAP POOL  (CLICK A MAP TO SELECT & PREVIEW LIVE 3D BACKDROP)"
	maps_lbl.add_theme_font_size_override("font_size", 11)
	maps_lbl.modulate = COL_TEXT_MUTED
	vb.add_child(maps_lbl)

	var map_grid := GridContainer.new()
	map_grid.columns = 4
	map_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_grid.add_theme_constant_override("h_separation", 12)
	map_grid.add_theme_constant_override("v_separation", 12)
	vb.add_child(map_grid)

	for mid in GameSession.MAP_ORDER:
		var info := GameSession.get_map_info(mid)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(180, 230)
		map_grid.add_child(card)
		_map_card_panels[mid] = card

		var holder := Control.new()
		holder.set_anchors_preset(Control.PRESET_FULL_RECT)
		card.add_child(holder)

		var img := TextureRect.new()
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.texture = CsgoIcons.get_map_card(mid)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(img)

		# Subtle top-right authentic Panorama green checkmark badge
		var check_bg := PanelContainer.new()
		check_bg.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		check_bg.offset_left = -40
		check_bg.offset_right = -10
		check_bg.offset_top = 10
		check_bg.offset_bottom = 40
		check_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cb_sb := StyleBoxFlat.new()
		cb_sb.bg_color = COL_PANORAMA_GREEN
		cb_sb.set_corner_radius_all(15)
		cb_sb.set_content_margin_all(5)
		check_bg.add_theme_stylebox_override("panel", cb_sb)
		holder.add_child(check_bg)
		_map_check_icons[mid] = check_bg

		var chk := TextureRect.new()
		chk.texture = CsgoIcons.get_panorama_icon("check")
		chk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		chk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		check_bg.add_child(chk)

		# Bottom title bar overlay
		var footer := ColorRect.new()
		footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		footer.offset_top = -66
		footer.color = Color(0.025, 0.042, 0.065, 0.84)
		footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(footer)

		var f_vb := VBoxContainer.new()
		f_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		f_vb.offset_left = 12
		f_vb.offset_top = 10
		f_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footer.add_child(f_vb)

		var m_name := Label.new()
		m_name.text = String(info["name"]).to_upper()
		m_name.add_theme_font_size_override("font_size", 18)
		m_name.modulate = COL_TEXT_BRIGHT
		m_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f_vb.add_child(m_name)

		var m_sub := Label.new()
		m_sub.text = String(info["subtitle"])
		m_sub.add_theme_font_size_override("font_size", 10)
		m_sub.modulate = COL_TEXT_MUTED
		m_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f_vb.add_child(m_sub)

		# Transparent hit button covering full card
		var hit_btn := Button.new()
		hit_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		hit_btn.flat = true
		hit_btn.focus_mode = Control.FOCUS_NONE
		hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cap_mid := mid
		hit_btn.mouse_entered.connect(func():
			if _sfx:
				_sfx.play("panorama_map_hover", -11.0, 0.0))
		hit_btn.pressed.connect(func(): select_map(cap_mid, true))
		holder.add_child(hit_btn)

	# Match Settings Row
	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation", 12)
	vb.add_child(opts)

	var side_opt := OptionButton.new()
	side_opt.custom_minimum_size = Vector2(210, 36)
	side_opt.add_item("Side: Terrorist (T)", 0)
	side_opt.add_item("Side: Counter-Terrorist (CT)", 1)
	side_opt.selected = 0 if _selected_side == "T" else 1
	side_opt.item_selected.connect(func(idx: int):
		_selected_side = "T" if idx == 0 else "CT"
		if is_instance_valid(_vanity_side_btn):
			_vanity_side_btn.text = "AGENT: " + _selected_side
		_rebuild_showcase_rig()
		if _sfx:
			_sfx.play("panorama_dropdown_select", -7.0, 0.0)
	)
	opts.add_child(side_opt)

	var weap_opt := OptionButton.new()
	weap_opt.custom_minimum_size = Vector2(220, 36)
	var weaps := ["ak47", "scar20", "awp", "ssg08", "deagle", "r8"]
	for i in range(weaps.size()):
		weap_opt.add_item("Showcase: " + String(WeaponData.get_weapon(weaps[i])["name"]), i)
	weap_opt.item_selected.connect(func(idx: int):
		_selected_weapon = weaps[idx]
		if is_instance_valid(_vanity_weap_btn):
			_vanity_weap_btn.text = "WEAPON: " + String(WeaponData.get_weapon(_selected_weapon)["name"])
		if is_instance_valid(_showcase_rig):
			_showcase_rig.set_weapon(_selected_weapon)
		if _sfx:
			_sfx.play("panorama_dropdown_select", -7.0, 0.0)
	)
	opts.add_child(weap_opt)

	var bot_opt := OptionButton.new()
	bot_opt.custom_minimum_size = Vector2(220, 36)
	bot_opt.add_item("Bots: HvH Ultra Rage", 0)
	bot_opt.add_item("Bots: Competitive Hard", 1)
	bot_opt.add_item("Bots: Normal Tactical", 2)
	bot_opt.item_selected.connect(func(idx: int):
		_selected_bot_mode = "hvh" if idx == 0 else ("hard" if idx == 1 else "normal")
		if _sfx:
			_sfx.play("panorama_dropdown_select", -7.0, 0.0)
	)
	opts.add_child(bot_opt)

	var sep2 := HSeparator.new()
	sep2.modulate = Color(1.0, 1.0, 1.0, 0.16)
	vb.add_child(sep2)

	# Bottom Valve Panorama Match Info + Iconic Green GO Button
	var bottom_hb := HBoxContainer.new()
	bottom_hb.add_theme_constant_override("separation", 16)
	vb.add_child(bottom_hb)

	_selected_info_lbl = Label.new()
	_selected_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selected_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_info_lbl.add_theme_font_size_override("font_size", 13)
	_selected_info_lbl.modulate = COL_TEXT_BRIGHT
	bottom_hb.add_child(_selected_info_lbl)

	var go_btn := Button.new()
	go_btn.text = "GO"
	go_btn.custom_minimum_size = Vector2(220, 58)
	go_btn.focus_mode = Control.FOCUS_NONE
	go_btn.add_theme_font_size_override("font_size", 26)
	_style_panorama_cta(go_btn, COL_PANORAMA_GREEN, COL_PANORAMA_GREEN_HI)
	go_btn.mouse_entered.connect(func():
		if _sfx:
			_sfx.play("panorama_hover", -9.0, 0.0))
	go_btn.pressed.connect(_launch_selected_match)
	bottom_hb.add_child(go_btn)


func _build_skins_page(host: Control) -> void:
	# Left-docked frosted Inventory panel so the 3D operative stays visible & rotatable on the right!
	var drawer := PanelContainer.new()
	drawer.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	drawer.offset_left = 84
	drawer.offset_right = 680
	drawer.offset_top = 20
	drawer.offset_bottom = -20
	drawer.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.86, 18))
	host.add_child(drawer)
	_pages["SKINS"] = drawer

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	drawer.add_child(vb)

	var hdr := Label.new()
	hdr.text = "INVENTORY  —  LIVE 3D SKIN CHANGER"
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.modulate = Color(1.0, 0.84, 0.34)
	vb.add_child(hdr)

	_skin_status_lbl = Label.new()
	_skin_status_lbl.add_theme_font_size_override("font_size", 12)
	_skin_status_lbl.modulate = COL_STEAM_ONLINE
	_refresh_skin_status()
	vb.add_child(_skin_status_lbl)

	var w_lbl := Label.new()
	w_lbl.text = "WEAPON FINISHES:"
	w_lbl.add_theme_font_size_override("font_size", 11)
	w_lbl.modulate = COL_TEXT_MUTED
	vb.add_child(w_lbl)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var skin_defs := [
		["Dragon Lore", "dragon_lore", Color(0.92, 0.30, 0.30)],
		["Full Fade", "fade", Color(0.92, 0.30, 0.30)],
		["Asiimov", "asiimov", Color(0.92, 0.30, 0.30)],
		["Hyper Beast", "hyper_beast", Color(0.83, 0.17, 0.90)],
		["Printstream", "printstream", Color(0.92, 0.30, 0.30)],
		["Doppler Ruby", "doppler_ruby", Color(0.90, 0.68, 0.22)],
		["Doppler Sapphire", "doppler_sapphire", Color(0.28, 0.65, 0.96)],
		["Crimson Web", "crimson_web", Color(0.83, 0.17, 0.90)],
		["Default Stock", "default", Color(0.55, 0.62, 0.70)],
	]
	for pair in skin_defs:
		var btn := Button.new()
		btn.text = String(pair[0])
		btn.custom_minimum_size = Vector2(0, 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 12)
		_style_inventory_tile(btn, pair[2] as Color)
		var s_id := String(pair[1])
		btn.mouse_entered.connect(func():
			if _sfx:
				_sfx.play("panorama_item_hover", -12.0, 0.0))
		btn.pressed.connect(func():
			CheatConfig.weapon_skin = s_id
			if is_instance_valid(_showcase_rig):
				_showcase_rig.set_weapon_skin(CheatConfig.weapon_skin, CheatConfig.skin_wear)
			_refresh_skin_status()
			if _sfx:
				_sfx.play("panorama_item_select", -6.0, 0.0)
		)
		grid.add_child(btn)

	vb.add_child(HSeparator.new())
	var k_lbl := Label.new()
	k_lbl.text = "KNIFE FINISH (KARAMBIT / M9):"
	k_lbl.add_theme_font_size_override("font_size", 11)
	k_lbl.modulate = COL_TEXT_MUTED
	vb.add_child(k_lbl)

	var k_hb := HBoxContainer.new()
	k_hb.add_theme_constant_override("separation", 8)
	vb.add_child(k_hb)

	for pair in [
		["Ruby", "doppler_ruby", Color(0.92, 0.20, 0.28)],
		["Sapphire", "doppler_sapphire", Color(0.25, 0.56, 0.96)],
		["Fade", "fade", Color(0.90, 0.62, 0.24)],
		["Crimson Web", "crimson_web", Color(0.82, 0.18, 0.24)],
		["Vanilla", "default", Color(0.60, 0.66, 0.74)],
	]:
		var kb := Button.new()
		kb.text = String(pair[0])
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kb.custom_minimum_size = Vector2(0, 40)
		kb.focus_mode = Control.FOCUS_NONE
		_style_inventory_tile(kb, pair[2] as Color)
		var k_id := String(pair[1])
		kb.mouse_entered.connect(func():
			if _sfx:
				_sfx.play("panorama_item_hover", -12.0, 0.0))
		kb.pressed.connect(func():
			CheatConfig.knife_skin = k_id
			_refresh_skin_status()
			if _sfx:
				_sfx.play("panorama_item_select", -6.0, 0.0)
		)
		k_hb.add_child(kb)

	vb.add_child(HSeparator.new())
	_wear_lbl = Label.new()
	_wear_lbl.text = "SKIN FLOAT WEAR: %.2f (FACTORY NEW)" % CheatConfig.skin_wear
	_wear_lbl.add_theme_font_size_override("font_size", 12)
	_wear_lbl.modulate = COL_TEXT_BRIGHT
	vb.add_child(_wear_lbl)

	var wear_slider := HSlider.new()
	wear_slider.min_value = 0.0
	wear_slider.max_value = 0.85
	wear_slider.step = 0.01
	wear_slider.value = CheatConfig.skin_wear
	wear_slider.value_changed.connect(func(v: float):
		CheatConfig.skin_wear = v
		var tier := "FACTORY NEW" if v < 0.07 else ("MINIMAL WEAR" if v < 0.15 else ("FIELD-TESTED" if v < 0.38 else ("WELL-WORN" if v < 0.45 else "BATTLE-SCARRED")))
		_wear_lbl.text = "SKIN FLOAT WEAR: %.2f (%s)" % [v, tier]
		if is_instance_valid(_showcase_rig):
			_showcase_rig.set_weapon_skin(CheatConfig.weapon_skin, CheatConfig.skin_wear)
		_refresh_skin_status()
	)
	vb.add_child(wear_slider)

	var hint := Label.new()
	hint.text = "TIP: Drag horizontally on the right viewport to rotate the 3D operative & inspect weapon finish."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = COL_TEXT_MUTED
	vb.add_child(hint)


func _refresh_skin_status() -> void:
	if is_instance_valid(_skin_status_lbl):
		_skin_status_lbl.text = "Equipped Weapon: %s   |   Knife: %s   |   Float: %.2f" % [
			CheatConfig.weapon_skin.replace("_", " ").to_upper(),
			CheatConfig.knife_skin.replace("_", " ").to_upper(),
			CheatConfig.skin_wear,
		]


func _build_elo_page(host: Control) -> void:
	var overlay := PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	overlay.offset_left = 84
	overlay.offset_right = 760
	overlay.offset_top = 20
	overlay.offset_bottom = -20
	overlay.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.86, 18))
	host.add_child(overlay)
	_pages["ELO"] = overlay

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	overlay.add_child(vb)

	var hdr := Label.new()
	hdr.text = "WATCH & RANKED ELO  —  CS:GO SKILL GROUPS"
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.modulate = Color(1.0, 0.85, 0.35)
	vb.add_child(hdr)

	_elo_detail_box = VBoxContainer.new()
	_elo_detail_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_elo_detail_box.add_theme_constant_override("separation", 12)
	vb.add_child(_elo_detail_box)

	var reset_elo_btn := Button.new()
	reset_elo_btn.text = "Reset All Ranked ELO Stats to 1000"
	reset_elo_btn.custom_minimum_size = Vector2(0, 38)
	reset_elo_btn.focus_mode = Control.FOCUS_NONE
	reset_elo_btn.pressed.connect(func():
		EloSystem.reset_all()
		_refresh_elo_views()
		_update_selected_info()
		if _sfx:
			_sfx.play("ui_click", -6.0, 0.0)
	)
	vb.add_child(reset_elo_btn)


func _build_gfx_page(host: Control) -> void:
	var overlay := PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	overlay.offset_left = 84
	overlay.offset_right = 760
	overlay.offset_top = 20
	overlay.offset_bottom = -20
	overlay.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.86, 18))
	host.add_child(overlay)
	_pages["GFX"] = overlay

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	overlay.add_child(vb)

	var hdr := Label.new()
	hdr.text = "SETTINGS  —  VIDEO (VULKAN + FSR 2.2) & AUDIO"
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.modulate = COL_PANORAMA_BLUE_HI
	vb.add_child(hdr)

	var p_hb := HBoxContainer.new()
	p_hb.add_theme_constant_override("separation", 10)
	vb.add_child(p_hb)

	var ultra_btn := Button.new()
	ultra_btn.text = "ULTRA FSR2 + SDFGI + SSR + 4K"
	ultra_btn.custom_minimum_size = Vector2(0, 38)
	ultra_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ultra_btn.focus_mode = Control.FOCUS_NONE
	ultra_btn.pressed.connect(func():
		CheatConfig.gfx_fsr_mode = "fsr2_ultra"
		CheatConfig.gfx_ssao = true
		CheatConfig.gfx_ssil = true
		CheatConfig.gfx_sdfgi = true
		CheatConfig.gfx_ssr = true
		CheatConfig.gfx_volumetric_fog = true
		CheatConfig.gfx_glow = true
		CheatConfig.hd_map_textures = true
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)
		MaterialLibrary.apply_viewport_gfx(get_viewport())
		if _sfx:
			_sfx.play("ui_click", -6.0, 0.0)
	)
	p_hb.add_child(ultra_btn)

	var fps_btn := Button.new()
	fps_btn.text = "COMPETITIVE HIGH FPS (FSR2 QUAL)"
	fps_btn.custom_minimum_size = Vector2(0, 38)
	fps_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_btn.focus_mode = Control.FOCUS_NONE
	fps_btn.pressed.connect(func():
		CheatConfig.gfx_fsr_mode = "fsr2_quality"
		CheatConfig.gfx_ssao = true
		CheatConfig.gfx_ssil = false
		CheatConfig.gfx_sdfgi = false
		CheatConfig.gfx_ssr = false
		CheatConfig.gfx_volumetric_fog = false
		CheatConfig.hd_map_textures = true
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat)
		MaterialLibrary.apply_viewport_gfx(get_viewport())
		if _sfx:
			_sfx.play("ui_click", -6.0, 0.0)
	)
	p_hb.add_child(fps_btn)

	_add_toggle(vb, "Vulkan SSAO Ultra", CheatConfig.gfx_ssao, func(v: bool):
		CheatConfig.gfx_ssao = v
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat))
	_add_toggle(vb, "Vulkan SSIL (Indirect Light Bounce)", CheatConfig.gfx_ssil, func(v: bool):
		CheatConfig.gfx_ssil = v
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat))
	_add_toggle(vb, "Vulkan SDFGI (Real-Time Global Illumination)", CheatConfig.gfx_sdfgi, func(v: bool):
		CheatConfig.gfx_sdfgi = v
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat))
	_add_toggle(vb, "Screen-Space Reflections (SSR)", CheatConfig.gfx_ssr, func(v: bool):
		CheatConfig.gfx_ssr = v
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat))
	_add_toggle(vb, "Volumetric 3D Fog", CheatConfig.gfx_volumetric_fog, func(v: bool):
		CheatConfig.gfx_volumetric_fog = v
		MaterialLibrary.apply_world_gfx(_env, _sun, _sky_mat))
	_add_toggle(vb, "4K Map Textures & PBR Normals", CheatConfig.hd_map_textures, func(v: bool):
		CheatConfig.hd_map_textures = v)

	vb.add_child(HSeparator.new())
	var a_hdr := Label.new()
	a_hdr.text = "PANORAMA AUDIO"
	a_hdr.add_theme_font_size_override("font_size", 13)
	a_hdr.modulate = COL_PANORAMA_BLUE_HI
	vb.add_child(a_hdr)

	_add_toggle(vb, "CS:GO Main Menu Theme Music (mainmenu.mp3)", GameSession.menu_music_enabled, func(v: bool):
		GameSession.menu_music_enabled = v
		if v:
			_start_menu_music()
		elif is_instance_valid(_music_player):
			_music_player.stop())
	_add_toggle(vb, "Map Background Scenery Ambient Audio", _ambient_enabled, func(v: bool):
		_ambient_enabled = v
		if v:
			_play_map_ambient(_selected_map)
		elif is_instance_valid(_ambient_player):
			_ambient_player.stop())

	var vol_lbl := Label.new()
	vol_lbl.text = "Main Menu Music Volume: %d dB" % int(round(GameSession.menu_music_volume_db))
	vol_lbl.add_theme_font_size_override("font_size", 12)
	vb.add_child(vol_lbl)

	var vol_slider := HSlider.new()
	vol_slider.min_value = -32.0
	vol_slider.max_value = 0.0
	vol_slider.step = 1.0
	vol_slider.value = GameSession.menu_music_volume_db
	vol_slider.value_changed.connect(func(v: float):
		GameSession.menu_music_volume_db = v
		vol_lbl.text = "Main Menu Music Volume: %d dB" % int(round(v))
		if is_instance_valid(_music_player):
			_music_player.volume_db = v
	)
	vb.add_child(vol_slider)


func _build_hvh_page(host: Control) -> void:
	var overlay := PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	overlay.offset_left = 84
	overlay.offset_right = 760
	overlay.offset_top = 20
	overlay.offset_bottom = -20
	overlay.add_theme_stylebox_override("panel", _make_panorama_panel_sb(0.86, 18))
	host.add_child(overlay)
	_pages["HVH"] = overlay

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	overlay.add_child(vb)

	var hdr := Label.new()
	hdr.text = "GAMESENSE (SKEET.CC) PRESETS  [IN-GAME: PgUp / Insert]"
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.modulate = Color(0.584, 0.85, 0.14)
	vb.add_child(hdr)

	var p_hb := HBoxContainer.new()
	p_hb.add_theme_constant_override("separation", 8)
	vb.add_child(p_hb)

	for p_name in ["Skeet Rage", "Scout Jump", "Semi-Rage", "Legit"]:
		var btn := Button.new()
		btn.text = p_name
		btn.custom_minimum_size = Vector2(0, 38)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		var pname := String(p_name)
		btn.pressed.connect(func():
			CheatConfig.apply_preset(pname)
			if _sfx:
				_sfx.play("ui_click", -6.0, 0.0)
		)
		p_hb.add_child(btn)

	_add_toggle(vb, "Ragebot Enabled (pSilent + Safe AutoWall)", CheatConfig.aimbot_enabled, func(v: bool): CheatConfig.aimbot_enabled = v)
	_add_toggle(vb, "Double Tap (DT Offensive/Defensive)", CheatConfig.dt_enabled, func(v: bool): CheatConfig.dt_enabled = v)
	_add_toggle(vb, "Remove Scope Overlay (No-Scope)", CheatConfig.remove_scope_overlay, func(v: bool): CheatConfig.remove_scope_overlay = v)
	_add_toggle(vb, "Force Sniper Crosshair", CheatConfig.noscope_crosshair, func(v: bool): CheatConfig.noscope_crosshair = v)
	_add_toggle(vb, "Anti-Aim + Desync + Fake Lag", CheatConfig.anti_aim_enabled, func(v: bool): CheatConfig.anti_aim_enabled = v)
	_add_toggle(vb, "Dual-Pass Chams XQZ (Glow / Glass / Pearl)", CheatConfig.chams_enabled, func(v: bool): CheatConfig.chams_enabled = v)
	_add_toggle(vb, "Enhanced 2D/3D Skeet ESP Overlay", CheatConfig.esp_enabled, func(v: bool): CheatConfig.esp_enabled = v)


func _rebuild_showcase_rig() -> void:
	if not is_instance_valid(_showcase_rig):
		return
	_showcase_rig.build(_selected_side, false)
	_showcase_rig.set_weapon(_selected_weapon)
	_showcase_rig.set_weapon_skin(CheatConfig.weapon_skin, CheatConfig.skin_wear)


func _refresh_elo_views() -> void:
	var st := EloSystem.get_overall_stats()
	var peak := int(st["peak_elo"])
	var peak_rank := EloSystem.get_rank_info(peak)
	var kd := float(st["kills"]) / maxf(float(st["deaths"]), 1.0)
	if is_instance_valid(_rank_icon_rect):
		_rank_icon_rect.texture = CsgoIcons.get_skillgroup_icon(int(peak_rank["tier"]))
	if is_instance_valid(_rank_badge_lbl):
		_rank_badge_lbl.text = "%s (%d)" % [String(peak_rank["name"]).to_upper(), peak]
		_rank_badge_lbl.modulate = peak_rank["color"]
	if is_instance_valid(_elo_summary_lbl):
		_elo_summary_lbl.text = "1v1 Duel: %d ELO\n2v2 Wingman: %d ELO\n5v5 Comp: %d ELO\n\nRecord: %dW - %dL   |   K/D: %.2f" % [
			EloSystem.get_elo("duel_1v1"),
			EloSystem.get_elo("wingman_2v2"),
			EloSystem.get_elo("comp_5v5"),
			int(st["wins"]),
			int(st["losses"]),
			kd,
		]

	if is_instance_valid(_elo_detail_box):
		for c in _elo_detail_box.get_children():
			c.queue_free()
		for mode_pair in [["duel_1v1", "1v1 Duel Ranked"], ["wingman_2v2", "2v2 Wingman Ranked"], ["comp_5v5", "5v5 Competitive Ranked"]]:
			var m_key := String(mode_pair[0])
			var m_title := String(mode_pair[1])
			var elo := EloSystem.get_elo(m_key)
			var rinfo := EloSystem.get_rank_info(elo)
			var m_data := EloSystem.get_mode_stats(m_key)
			var row_hb := HBoxContainer.new()
			row_hb.add_theme_constant_override("separation", 12)
			var badge := TextureRect.new()
			badge.texture = CsgoIcons.get_skillgroup_icon(int(rinfo["tier"]))
			badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			badge.custom_minimum_size = Vector2(96, 38)
			row_hb.add_child(badge)
			var row := Label.new()
			row.text = "%s\nRank: %s  |  ELO: %d  |  W/L: %d/%d  |  Next Tier: %d%%" % [
				m_title,
				String(rinfo["name"]),
				elo,
				int(m_data["wins"]),
				int(m_data["losses"]),
				int(round(float(rinfo["progress"]) * 100.0)),
			]
			row.modulate = rinfo["color"]
			row.add_theme_font_size_override("font_size", 13)
			row_hb.add_child(row)
			_elo_detail_box.add_child(row_hb)


func _make_panorama_panel_sb(alpha: float, pad: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.052, 0.078, 0.110, alpha)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(pad)
	return sb


func _style_rail_btn(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.196, 0.506, 0.675, 0.28)
		sb.border_color = COL_PANORAMA_BLUE_HI
		sb.border_width_left = 4
	else:
		sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		sb.border_color = Color(0.0, 0.0, 0.0, 0.0)
		sb.border_width_left = 4
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.196, 0.506, 0.675, 0.22 if not active else 0.34)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)


func _style_mode_tab(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.196, 0.506, 0.675, 0.30)
		sb.border_color = COL_PANORAMA_BLUE_HI
		sb.border_width_bottom = 3
	else:
		sb.bg_color = Color(0.075, 0.110, 0.155, 0.65)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.10)
		sb.border_width_bottom = 2
	sb.set_corner_radius_all(2)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.196, 0.506, 0.675, 0.24 if not active else 0.36)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT if active else COL_TEXT_MUTED)


func _style_map_card(card: PanelContainer, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.08, 0.92)
	if selected:
		sb.border_color = COL_PANORAMA_BLUE_HI
		sb.set_border_width_all(3)
	else:
		sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	card.add_theme_stylebox_override("panel", sb)


func _style_scenery_btn(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.196, 0.506, 0.675, 0.50)
		sb.border_color = COL_PANORAMA_BLUE_HI
		sb.set_border_width_all(1)
	else:
		sb.bg_color = Color(0.08, 0.12, 0.17, 0.72)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.196, 0.506, 0.675, 0.35 if not active else 0.62)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT if active else COL_TEXT_MUTED)


func _style_inventory_tile(btn: Button, rarity_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.115, 0.155, 0.85)
	sb.border_color = rarity_col
	sb.border_width_top = 3
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.14, 0.20, 0.27, 0.94)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)


func _style_panorama_cta(btn: Button, base_col: Color, hi_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = base_col
	sb.border_color = hi_col
	sb.border_width_top = 2
	sb.set_corner_radius_all(2)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = hi_col
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))


func _add_toggle(parent: Control, text: String, init_v: bool, cb: Callable) -> void:
	var ck := CheckBox.new()
	ck.text = text
	ck.button_pressed = init_v
	ck.focus_mode = Control.FOCUS_NONE
	ck.add_theme_font_size_override("font_size", 13)
	ck.toggled.connect(func(v: bool):
		cb.call(v)
		if _sfx:
			_sfx.play("ui_click", -8.0, 0.0)
	)
	parent.add_child(ck)

class_name CheatMenu
extends CanvasLayer

## Authentic GameSense (skeet.cc) Draggable Cheat Menu v7.5.
## Toggled with PageUp or Insert; drag top header/rainbow bar to move anywhere on screen.

signal menu_toggled(is_open: bool)

const TAB_ORDER: Array[String] = ["RAGEBOT", "ANTI-AIM", "VISUALS", "WORLD & GFX", "MISC", "SKINS", "CONFIG"]
const TAB_LABELS: Dictionary = {
	"RAGEBOT": "A  RAGE",
	"ANTI-AIM": "B  AA",
	"VISUALS": "C  VISUALS",
	"WORLD & GFX": "D  WORLD",
	"MISC": "E  MISC",
	"SKINS": "F  SKINS",
	"CONFIG": "G  CONFIG",
}
const MENU_SIZE: Vector2 = Vector2(920.0, 620.0)

var _panel: PanelContainer
var _drag_bar: Control
var _rainbow_bar: _SkeetRainbowBar
var _status_hint: Label
var _cfg_status_lbl: Label
var _wear_grade_lbl: Label
var _content_host: Control
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "RAGEBOT"

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _saved_pos: Vector2 = Vector2(-1.0, -1.0)


func _ready() -> void:
	layer = 20
	_build_menu()
	_center_panel()
	_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PAGEUP or event.keycode == KEY_INSERT:
			toggle_menu()
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not CheatConfig.menu_open or _panel == null or not _panel.visible:
		_dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		set_panel_position(event.position - _drag_offset)
		get_viewport().set_input_as_handled()


func toggle_menu() -> void:
	CheatConfig.menu_open = not CheatConfig.menu_open
	_dragging = false
	_panel.visible = CheatConfig.menu_open
	if CheatConfig.menu_open:
		_clamp_panel_to_viewport()
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if CheatConfig.menu_open else Input.MOUSE_MODE_CAPTURED
	menu_toggled.emit(CheatConfig.menu_open)


func get_panel_position() -> Vector2:
	return _panel.position if _panel != null else Vector2.ZERO


func set_panel_position(pos: Vector2) -> void:
	if _panel == null:
		return
	_panel.position = _clamp_position(pos)
	_saved_pos = _panel.position


func _center_panel() -> void:
	if _panel == null:
		return
	if _saved_pos.x >= 0.0 and _saved_pos.y >= 0.0:
		set_panel_position(_saved_pos)
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x < 100.0 or vp_size.y < 100.0:
		vp_size = Vector2(1280.0, 720.0)
	var centered := (vp_size - MENU_SIZE) * 0.5
	set_panel_position(centered)


func _clamp_panel_to_viewport() -> void:
	if _panel == null:
		return
	_panel.position = _clamp_position(_panel.position)


func _clamp_position(pos: Vector2) -> Vector2:
	var vp_size := Vector2(1280.0, 720.0)
	if get_viewport() != null:
		var r := get_viewport().get_visible_rect().size
		if r.x >= 320.0 and r.y >= 240.0:
			vp_size = r
	var max_x := maxf(vp_size.x - MENU_SIZE.x, 0.0)
	var max_y := maxf(vp_size.y - MENU_SIZE.y, 0.0)
	return Vector2(clampf(pos.x, 0.0, max_x), clampf(pos.y, 0.0, max_y))


func _on_drag_bar_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_offset = event.global_position - _panel.position
			get_viewport().set_input_as_handled()
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		set_panel_position(event.global_position - _drag_offset)
		get_viewport().set_input_as_handled()


func select_tab(tab_name: String) -> void:
	if not _tab_pages.has(tab_name):
		return
	_active_tab = tab_name
	for page_key in _tab_pages:
		var page: Control = _tab_pages[page_key]
		page.visible = (String(page_key) == tab_name)
	for btn_key in _tab_buttons:
		var btn: Button = _tab_buttons[btn_key]
		var active: bool = (String(btn_key) == tab_name)
		_style_tab_button(btn, active)


func get_active_tab() -> String:
	return _active_tab


func _rebuild_keeping_state() -> void:
	var was_open := CheatConfig.menu_open
	var cur_tab := _active_tab
	var cur_pos := get_panel_position()
	for c in get_children():
		c.queue_free()
	_tab_buttons.clear()
	_tab_pages.clear()
	_build_menu()
	_saved_pos = cur_pos
	set_panel_position(cur_pos)
	CheatConfig.menu_open = was_open
	_panel.visible = was_open
	select_tab(cur_tab)


func _reset_and_rebuild() -> void:
	var was_open := CheatConfig.menu_open
	CheatConfig.reset_defaults()
	CheatConfig.menu_open = was_open
	_rebuild_keeping_state()


func _build_menu() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 0.0
	_panel.size = MENU_SIZE
	_panel.custom_minimum_size = MENU_SIZE

	# Authentic GameSense double dark frame (#000 / #383838 / #121212)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.075, 0.075, 0.078, 0.985)
	bg.border_color = Color(0.24, 0.24, 0.26, 1.0)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(0)
	bg.content_margin_left = 2
	bg.content_margin_right = 2
	bg.content_margin_top = 2
	bg.content_margin_bottom = 4
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 0)
	_panel.add_child(root_vb)

	# Signature GameSense animated rainbow gradient strip across top
	_rainbow_bar = _SkeetRainbowBar.new()
	_rainbow_bar.custom_minimum_size = Vector2(0, 3)
	_rainbow_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_rainbow_bar.gui_input.connect(_on_drag_bar_gui_input)
	root_vb.add_child(_rainbow_bar)

	# Draggable Top Header Bar
	var hdr_panel := PanelContainer.new()
	var hdr_sb := StyleBoxFlat.new()
	hdr_sb.bg_color = Color(0.055, 0.055, 0.060, 1.0)
	hdr_sb.border_color = Color(0.16, 0.16, 0.18, 1.0)
	hdr_sb.border_width_bottom = 1
	hdr_sb.content_margin_left = 12
	hdr_sb.content_margin_right = 10
	hdr_sb.content_margin_top = 5
	hdr_sb.content_margin_bottom = 5
	hdr_panel.add_theme_stylebox_override("panel", hdr_sb)
	hdr_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE
	hdr_panel.gui_input.connect(_on_drag_bar_gui_input)
	root_vb.add_child(hdr_panel)
	_drag_bar = hdr_panel

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	hdr_panel.add_child(header)

	var title_box := HBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title_box)

	var t_game := Label.new()
	t_game.text = "game"
	t_game.add_theme_font_size_override("font_size", 15)
	t_game.modulate = Color(0.92, 0.92, 0.94)
	title_box.add_child(t_game)

	var t_sense := Label.new()
	t_sense.text = "sense"
	t_sense.add_theme_font_size_override("font_size", 15)
	t_sense.modulate = CheatConfig.menu_accent
	title_box.add_child(t_sense)

	var t_sub := Label.new()
	t_sub.text = "   |   skeet.cc  v8.0   [drag titlebar to move]"
	t_sub.add_theme_font_size_override("font_size", 11)
	t_sub.modulate = Color(0.54, 0.56, 0.60)
	title_box.add_child(t_sub)

	var reset_btn := _make_skeet_button("Reset", 64)
	reset_btn.pressed.connect(_reset_and_rebuild)
	header.add_child(reset_btn)

	var close_btn := _make_skeet_button("X [PgUp]", 78)
	close_btn.pressed.connect(toggle_menu)
	header.add_child(close_btn)

	# Body: Left vertical Skeet tab rail + Right two-column groupboxes
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 0)
	root_vb.add_child(body_hb)

	var rail_panel := PanelContainer.new()
	rail_panel.custom_minimum_size = Vector2(124, 0)
	var rail_sb := StyleBoxFlat.new()
	rail_sb.bg_color = Color(0.047, 0.047, 0.050, 1.0)
	rail_sb.border_color = Color(0.16, 0.16, 0.18, 1.0)
	rail_sb.border_width_right = 1
	rail_sb.content_margin_left = 0
	rail_sb.content_margin_right = 0
	rail_sb.content_margin_top = 10
	rail_sb.content_margin_bottom = 10
	rail_panel.add_theme_stylebox_override("panel", rail_sb)
	body_hb.add_child(rail_panel)

	var rail_vb := VBoxContainer.new()
	rail_vb.add_theme_constant_override("separation", 4)
	rail_panel.add_child(rail_vb)

	for t_name in TAB_ORDER:
		var t_btn := Button.new()
		t_btn.text = String(TAB_LABELS.get(t_name, t_name))
		t_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		t_btn.custom_minimum_size = Vector2(124, 46)
		t_btn.add_theme_font_size_override("font_size", 12)
		t_btn.focus_mode = Control.FOCUS_NONE
		t_btn.pressed.connect(func(): select_tab(t_name))
		rail_vb.add_child(t_btn)
		_tab_buttons[t_name] = t_btn

	var rail_spacer := Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_vb.add_child(rail_spacer)

	var uid_lbl := Label.new()
	uid_lbl.text = "  UID: 0001\n  BUILD: HVH"
	uid_lbl.add_theme_font_size_override("font_size", 10)
	uid_lbl.modulate = Color(0.42, 0.44, 0.48)
	rail_vb.add_child(uid_lbl)

	# Content Host
	var content_margin := MarginContainer.new()
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_theme_constant_override("margin_left", 12)
	content_margin.add_theme_constant_override("margin_right", 12)
	content_margin.add_theme_constant_override("margin_top", 10)
	content_margin.add_theme_constant_override("margin_bottom", 8)
	body_hb.add_child(content_margin)

	_content_host = Control.new()
	_content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_child(_content_host)

	_build_tab_ragebot()
	_build_tab_antiaim()
	_build_tab_visuals()
	_build_tab_world_gfx()
	_build_tab_misc()
	_build_tab_skins()
	_build_tab_config()

	select_tab(_active_tab)

	# Footer bar
	var foot_margin := MarginContainer.new()
	foot_margin.add_theme_constant_override("margin_left", 10)
	foot_margin.add_theme_constant_override("margin_right", 10)
	foot_margin.add_theme_constant_override("margin_top", 2)
	foot_margin.add_theme_constant_override("margin_bottom", 2)
	root_vb.add_child(foot_margin)

	_status_hint = Label.new()
	_status_hint.text = "[PgUp/Ins] Menu  |  [Alt] Min Dmg Override  |  [V] 3rd-Person  |  [X] Quick Peek  |  [Z/C] Manual AA  |  [B] Buy  |  [F2] Dust2<->Range"
	_status_hint.add_theme_font_size_override("font_size", 10)
	_status_hint.modulate = Color(0.56, 0.58, 0.62)
	foot_margin.add_child(_status_hint)


func _style_tab_button(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(0.085, 0.085, 0.090, 1.0)
		sb.border_color = CheatConfig.menu_accent
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_bottom = 1
	else:
		sb.bg_color = Color(0.047, 0.047, 0.050, 1.0)
		sb.border_color = Color(0.047, 0.047, 0.050, 1.0)
		sb.border_width_left = 3
	sb.content_margin_left = 10
	sb.content_margin_right = 6
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(0.96, 0.96, 0.98) if active else Color(0.55, 0.57, 0.62))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))


func _make_skeet_button(text: String, min_w: float = 0.0) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		btn.custom_minimum_size = Vector2(min_w, 24)
	btn.add_theme_font_size_override("font_size", 11)
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.13, 0.13, 0.145, 1.0)
	sb_n.border_color = Color(0.24, 0.24, 0.27, 1.0)
	sb_n.set_border_width_all(1)
	sb_n.content_margin_left = 8
	sb_n.content_margin_right = 8
	sb_n.content_margin_top = 3
	sb_n.content_margin_bottom = 3
	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.18, 0.18, 0.20, 1.0)
	sb_h.border_color = CheatConfig.menu_accent
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_color_override("font_color", Color(0.88, 0.89, 0.92))
	return btn


func _create_tab_columns(tab_name: String, left_title: String, right_title: String) -> Array[VBoxContainer]:
	var page := HBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 12)
	_content_host.add_child(page)
	_tab_pages[tab_name] = page
	return [_make_groupbox(page, left_title), _make_groupbox(page, right_title)]


func _build_tab_ragebot() -> void:
	var cols := _create_tab_columns("RAGEBOT", "Aimbot", "Other / Accuracy")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_check(c1, "Enabled", CheatConfig.aimbot_enabled, func(v: bool): CheatConfig.aimbot_enabled = v)
	_add_option(c1, "Target selection", [
		["Highest damage", "damage"],
		["Best hitchance", "hitchance"],
		["Near crosshair", "crosshair"],
		["Cycle", "cycle"],
	], CheatConfig.target_selection, func(val: String): CheatConfig.target_selection = val)
	_add_check(c1, "Silent aim (pSilent)", CheatConfig.silent_aim, func(v: bool): CheatConfig.silent_aim = v)
	_add_check(c1, "Automatic fire (R8 auto-cock)", CheatConfig.auto_fire, func(v: bool): CheatConfig.auto_fire = v)
	_add_check(c1, "Automatic penetration (AutoWall)", CheatConfig.auto_wall, func(v: bool): CheatConfig.auto_wall = v)
	_add_check(c1, "Quick stop (Counter-strafe)", CheatConfig.auto_stop, func(v: bool): CheatConfig.auto_stop = v)
	_add_check(c1, "Automatic scope", CheatConfig.auto_scope, func(v: bool): CheatConfig.auto_scope = v)
	_add_sep(c1)
	_add_slider(c1, "Maximum FOV", 1.0, 180.0, 1.0, CheatConfig.aimbot_fov, "°", func(v: float): CheatConfig.aimbot_fov = v)
	_add_slider(c1, "Minimum hit chance", 0.0, 100.0, 1.0, CheatConfig.hitchance, "%", func(v: float): CheatConfig.hitchance = v)
	_add_slider(c1, "Minimum damage", 1.0, 105.0, 1.0, CheatConfig.min_damage, " hp", func(v: float): CheatConfig.min_damage = v)
	_add_check(c1, "Min damage override [Alt]", CheatConfig.min_dmg_override_active, func(v: bool): CheatConfig.min_dmg_override_active = v)
	_add_slider(c1, "Override damage", 1.0, 100.0, 1.0, CheatConfig.min_dmg_override, " hp", func(v: float): CheatConfig.min_dmg_override = v)
	_add_sep(c1)
	_add_check(c1, "Hitbox: Head (4.0x)", CheatConfig.hitbox_head, func(v: bool): CheatConfig.hitbox_head = v)
	_add_check(c1, "Hitbox: Stomach (1.25x)", CheatConfig.hitbox_stomach, func(v: bool): CheatConfig.hitbox_stomach = v)
	_add_check(c1, "Hitbox: Chest (1.0x)", CheatConfig.hitbox_chest, func(v: bool): CheatConfig.hitbox_chest = v)
	_add_check(c1, "Hitbox: Legs (0.75x)", CheatConfig.hitbox_legs, func(v: bool): CheatConfig.hitbox_legs = v)

	_add_option(c2, "Accuracy boost", [
		["High (Backtrack)", "high"],
		["Medium", "medium"],
		["Low", "low"],
		["Off", "off"],
	], CheatConfig.accuracy_boost, func(val: String): CheatConfig.accuracy_boost = val)
	_add_check(c2, "Anti-aim correction (Resolver)", CheatConfig.resolver_enabled, func(v: bool): CheatConfig.resolver_enabled = v)
	_add_check(c2, "Prefer safe point", CheatConfig.prefer_safe_point, func(v: bool): CheatConfig.prefer_safe_point = v)
	_add_check(c2, "Force safe point", CheatConfig.safe_point, func(v: bool): CheatConfig.safe_point = v)
	_add_check(c2, "Prefer body aim", CheatConfig.prefer_baim, func(v: bool): CheatConfig.prefer_baim = v)
	_add_check(c2, "Force body aim if lethal", CheatConfig.baim_lethal, func(v: bool): CheatConfig.baim_lethal = v)
	_add_check(c2, "Force body aim in air", CheatConfig.baim_in_air, func(v: bool): CheatConfig.baim_in_air = v)
	_add_sep(c2)
	_add_check(c2, "Double tap (DT burst)", CheatConfig.dt_enabled, func(v: bool): CheatConfig.dt_enabled = v)
	_add_option(c2, "Double tap mode", [
		["Offensive (Fast)", "offensive"],
		["Defensive (Safe)", "defensive"],
	], CheatConfig.dt_mode, func(val: String): CheatConfig.dt_mode = val)
	_add_slider(c2, "Double tap hitchance", 0.0, 100.0, 1.0, CheatConfig.dt_hitchance, "%", func(v: float): CheatConfig.dt_hitchance = v)
	_add_check(c2, "On shot anti-aim (Hide Shots)", CheatConfig.hide_shots, func(v: bool): CheatConfig.hide_shots = v)
	_add_check(c2, "Quick peek assist [Key: X]", CheatConfig.quick_peek_enabled, func(v: bool): CheatConfig.quick_peek_enabled = v)
	_add_sep(c2)
	_add_slider(c2, "Head multi-point scale", 0.0, 100.0, 5.0, CheatConfig.head_scale * 100.0, "%", func(v: float): CheatConfig.head_scale = v / 100.0)
	_add_slider(c2, "Body multi-point scale", 0.0, 100.0, 5.0, CheatConfig.body_scale * 100.0, "%", func(v: float): CheatConfig.body_scale = v / 100.0)
	_add_sep(c2)
	_add_check(c2, "Recoil control system (RCS)", CheatConfig.rcs_enabled, func(v: bool): CheatConfig.rcs_enabled = v)
	_add_slider(c2, "RCS strength", 0.0, 100.0, 5.0, CheatConfig.rcs_strength, "%", func(v: float): CheatConfig.rcs_strength = v)


func _build_tab_antiaim() -> void:
	var cols := _create_tab_columns("ANTI-AIM", "Anti-aimbot angles", "Fake lag & Other")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_check(c1, "Enabled", CheatConfig.anti_aim_enabled, func(v: bool): CheatConfig.anti_aim_enabled = v)
	_add_option(c1, "Pitch", [
		["Down (+89°)", "down"],
		["Up (-89°)", "up"],
		["Minimal / Zero", "zero"],
		["Random", "random"],
		["Off", "none"],
	], CheatConfig.aa_pitch, func(val: String): CheatConfig.aa_pitch = val)
	_add_option(c1, "Yaw base", [
		["At targets", "at_targets"],
		["Local view", "local"],
	], CheatConfig.aa_yaw_base, func(val: String):
		CheatConfig.aa_yaw_base = val
		CheatConfig.aa_at_targets = (val == "at_targets")
	)
	_add_option(c1, "Yaw", [
		["180 (Backward)", "backward"],
		["180 Z / Jitter", "jitter"],
		["Spin", "spin"],
		["Side Left (-90°)", "side_l"],
		["Side Right (+90°)", "side_r"],
	], CheatConfig.aa_yaw, func(val: String): CheatConfig.aa_yaw = val)
	_add_option(c1, "Yaw jitter", [
		["Center", "center"],
		["Offset", "offset"],
		["Random", "random"],
	], CheatConfig.aa_jitter_type, func(val: String): CheatConfig.aa_jitter_type = val)
	_add_slider(c1, "Jitter range", 0.0, 180.0, 5.0, CheatConfig.aa_jitter_range, "°", func(v: float): CheatConfig.aa_jitter_range = v)
	_add_slider(c1, "Yaw add", -180.0, 180.0, 5.0, CheatConfig.aa_yaw_add, "°", func(v: float): CheatConfig.aa_yaw_add = v)
	_add_slider(c1, "Spin speed", 1.0, 32.0, 1.0, CheatConfig.aa_spin_speed, " rad/s", func(v: float): CheatConfig.aa_spin_speed = v)
	_add_sep(c1)
	_add_option(c1, "Body yaw", [
		["Jitter", "jitter"],
		["Opposite", "opposite"],
		["Static", "static"],
		["Off", "off"],
	], CheatConfig.aa_body_yaw, func(val: String): CheatConfig.aa_body_yaw = val)
	_add_check(c1, "Freestanding (Edge hide)", CheatConfig.aa_freestanding, func(v: bool): CheatConfig.aa_freestanding = v)
	_add_check(c1, "Desync / Fake yaw ghost", CheatConfig.aa_desync, func(v: bool): CheatConfig.aa_desync = v)
	_add_slider(c1, "Fake yaw limit", 0.0, 58.0, 1.0, CheatConfig.aa_desync_amount, "°", func(v: float): CheatConfig.aa_desync_amount = v)
	_add_check(c1, "Invert desync side", CheatConfig.aa_desync_invert, func(v: bool): CheatConfig.aa_desync_invert = v)

	_add_check(c2, "Fake lag enabled", CheatConfig.fakelag_enabled, func(v: bool): CheatConfig.fakelag_enabled = v)
	_add_option(c2, "Amount / Trigger", [
		["Dynamic (Peek)", "peek"],
		["Fluctuate (Air)", "air"],
		["Maximum (Always)", "always"],
	], CheatConfig.fakelag_trigger, func(val: String): CheatConfig.fakelag_trigger = val)
	_add_slider(c2, "Limit", 1.0, 14.0, 1.0, float(CheatConfig.fakelag_limit), " ticks", func(v: float): CheatConfig.fakelag_limit = int(v))
	_add_slider(c2, "Variance", 0.0, 100.0, 5.0, CheatConfig.fakelag_variance, "%", func(v: float): CheatConfig.fakelag_variance = v)
	_add_sep(c2)
	_add_check(c2, "Slow motion (Slow Walk) [Shift]", CheatConfig.slow_walk_enabled, func(v: bool): CheatConfig.slow_walk_enabled = v)
	_add_slider(c2, "Slow walk speed", 45.0, 130.0, 5.0, CheatConfig.slow_walk_speed, " u/s", func(v: float): CheatConfig.slow_walk_speed = v)
	_add_check(c2, "Duck peek assist (Fake Duck) [Ctrl]", CheatConfig.fake_duck, func(v: bool): CheatConfig.fake_duck = v)
	_add_option(c2, "Leg movement", [
		["Never slide", "never_slide"],
		["Always slide", "always_slide"],
		["Default", "default"],
	], CheatConfig.leg_movement, func(val: String): CheatConfig.leg_movement = val)
	_add_sep(c2)
	_add_check(c2, "Force third person [Key: V]", CheatConfig.third_person, func(v: bool): CheatConfig.third_person = v)
	_add_slider(c2, "Third person distance", 1.8, 6.0, 0.1, CheatConfig.third_person_dist, "m", func(v: float): CheatConfig.third_person_dist = v, true)


func _build_tab_visuals() -> void:
	var cols := _create_tab_columns("VISUALS", "Player ESP", "Colored Models & Effects")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_check(c1, "Enabled", CheatConfig.esp_enabled, func(v: bool): CheatConfig.esp_enabled = v)
	_add_check(c1, "Bounding box", CheatConfig.esp_box, func(v: bool): CheatConfig.esp_box = v)
	_add_option(c1, "Box style", [
		["Corner (Skeet)", "corner"],
		["Glow Box", "glow"],
		["Full 2D Box", "full"],
	], CheatConfig.esp_box_style, func(val: String): CheatConfig.esp_box_style = val)
	_add_check(c1, "Skeleton", CheatConfig.esp_skeleton, func(v: bool): CheatConfig.esp_skeleton = v)
	_add_check(c1, "Head dot marker", CheatConfig.esp_head_dot, func(v: bool): CheatConfig.esp_head_dot = v)
	_add_check(c1, "Out of FOV arrow", CheatConfig.esp_oof_arrows, func(v: bool): CheatConfig.esp_oof_arrows = v)
	_add_check(c1, "Name, weapon & distance", CheatConfig.esp_name, func(v: bool): CheatConfig.esp_name = v)
	_add_check(c1, "Health bar", CheatConfig.esp_health, func(v: bool): CheatConfig.esp_health = v)
	_add_check(c1, "Ammo bar", CheatConfig.esp_ammo_bar, func(v: bool): CheatConfig.esp_ammo_bar = v)
	_add_check(c1, "Flags (HK / AA / RES)", CheatConfig.esp_flags, func(v: bool): CheatConfig.esp_flags = v)
	_add_check(c1, "Dormant ESP", CheatConfig.esp_dormant, func(v: bool): CheatConfig.esp_dormant = v)
	_add_check(c1, "Snaplines", CheatConfig.esp_snaplines, func(v: bool): CheatConfig.esp_snaplines = v)
	_add_color_row(c1, "ESP color:", [
		["Skeet", Color(0.584, 0.722, 0.024)],
		["Cyan", Color(0.18, 0.90, 1.0)],
		["Pink", Color(0.95, 0.28, 0.62)],
		["White", Color(0.95, 0.96, 1.0)],
	], func(col: Color): CheatConfig.esp_color = col)
	_add_sep(c1)
	_add_check(c1, "Bullet tracers", CheatConfig.bullet_tracers, func(v: bool): CheatConfig.bullet_tracers = v)
	_add_check(c1, "Bullet impacts (3D boxes)", CheatConfig.esp_bullet_impacts, func(v: bool): CheatConfig.esp_bullet_impacts = v)
	_add_check(c1, "Hit matrix ghost", CheatConfig.esp_hit_matrix, func(v: bool): CheatConfig.esp_hit_matrix = v)
	_add_check(c1, "Visualize sounds (3D rings)", CheatConfig.esp_sound_rings, func(v: bool): CheatConfig.esp_sound_rings = v)
	_add_check(c1, "Damage popups", CheatConfig.damage_indicators, func(v: bool): CheatConfig.damage_indicators = v)
	_add_check(c1, "Kill effect (Lightning)", CheatConfig.kill_effect, func(v: bool): CheatConfig.kill_effect = v)
	_add_color_row(c1, "Tracer:", [
		["Skeet", Color(0.584, 0.722, 0.024)],
		["Gold", Color(1.0, 0.86, 0.42)],
		["Ice", Color(0.25, 0.88, 1.0)],
		["Neon", Color(0.96, 0.26, 0.86)],
	], func(col: Color): CheatConfig.tracer_color = col)

	_add_check(c2, "Player chams", CheatConfig.chams_enabled, func(v: bool): CheatConfig.chams_enabled = v)
	_add_check(c2, "Player behind wall (XQZ)", CheatConfig.chams_xqz, func(v: bool): CheatConfig.chams_xqz = v)
	_add_option(c2, "Chams material", [
		["Glow Pulse", "glow"],
		["Glass (Skeet)", "glass"],
		["Pearlescent", "pearlescent"],
		["Metallic Chrome", "metallic"],
		["Wireframe Grid", "wireframe"],
		["Flat Unshaded", "flat"],
	], CheatConfig.chams_style, func(val: String): CheatConfig.chams_style = val)
	_add_color_row(c2, "Chams Vis:", [
		["Skeet", Color(0.584, 0.722, 0.024)],
		["Pink", Color(0.95, 0.18, 0.58)],
		["Cyan", Color(0.15, 0.88, 0.96)],
		["Gold", Color(1.0, 0.78, 0.16)],
	], func(col: Color): CheatConfig.chams_color = col)
	_add_color_row(c2, "Chams XQZ:", [
		["Blue", Color(0.24, 0.62, 1.0)],
		["Purp", Color(0.68, 0.26, 1.0)],
		["Red", Color(1.0, 0.22, 0.26)],
		["Mint", Color(0.20, 0.95, 0.68)],
	], func(col: Color): CheatConfig.chams_xqz_color = col)
	_add_sep(c2)
	_add_check(c2, "Remove scope overlay (No-Scope)", CheatConfig.remove_scope_overlay, func(v: bool): CheatConfig.remove_scope_overlay = v)
	_add_check(c2, "Force sniper crosshair", CheatConfig.noscope_crosshair, func(v: bool): CheatConfig.noscope_crosshair = v)
	_add_check(c2, "Follow recoil crosshair (CS:GO)", CheatConfig.follow_recoil_crosshair, func(v: bool): CheatConfig.follow_recoil_crosshair = v)
	_add_check(c2, "Remove visual recoil", CheatConfig.remove_visual_recoil, func(v: bool): CheatConfig.remove_visual_recoil = v)
	_add_check(c2, "Remove fog", CheatConfig.remove_fog, func(v: bool): CheatConfig.remove_fog = v)
	_add_sep(c2)
	_add_slider(c2, "Override FOV", 65.0, 115.0, 1.0, CheatConfig.viewmodel_fov, "°", func(v: float): CheatConfig.viewmodel_fov = v)
	_add_slider(c2, "Viewmodel X", -0.05, 0.45, 0.01, CheatConfig.viewmodel_x, "", func(v: float): CheatConfig.viewmodel_x = v, true)
	_add_slider(c2, "Viewmodel Y", -0.45, 0.05, 0.01, CheatConfig.viewmodel_y, "", func(v: float): CheatConfig.viewmodel_y = v, true)
	_add_slider(c2, "Viewmodel Z", -0.65, -0.15, 0.01, CheatConfig.viewmodel_z, "", func(v: float): CheatConfig.viewmodel_z = v, true)


func _build_tab_world_gfx() -> void:
	var cols := _create_tab_columns("WORLD & GFX", "World modulation & FSR2", "Vulkan Forward+ Ultra")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_option(c1, "Skybox / Atmosphere", [
		["Dust2 Daylight", "dust2_day"],
		["Golden Sunset", "sunset"],
		["HvH Nightmode", "night_hvh"],
	], CheatConfig.sky_preset, func(val: String):
		CheatConfig.sky_preset = val
		if val == "night_hvh" and CheatConfig.nightmode_strength < 0.4:
			CheatConfig.nightmode_strength = 0.68
		elif val != "night_hvh" and CheatConfig.nightmode_strength > 0.5:
			CheatConfig.nightmode_strength = 0.0
	)
	_add_slider(c1, "Brightness adjustment (Night)", 0.0, 85.0, 1.0, CheatConfig.nightmode_strength * 100.0, "%", func(v: float): CheatConfig.nightmode_strength = v / 100.0)
	_add_check(c1, "Remove map fog", CheatConfig.remove_fog, func(v: bool): CheatConfig.remove_fog = v)
	_add_color_row(c1, "World tint:", [
		["Natural", Color(1.0, 1.0, 1.0)],
		["Sand", Color(1.0, 0.92, 0.80)],
		["Violet", Color(0.68, 0.62, 0.96)],
		["Cold", Color(0.70, 0.86, 1.0)],
	], func(col: Color): CheatConfig.world_tint = col)
	_add_sep(c1)
	_add_option(c1, "AMD FSR 2.2 mode", [
		["Ultra Quality (85%)", "fsr2_ultra"],
		["Quality (77%)", "fsr2_quality"],
		["Balanced (67%)", "fsr2_balanced"],
		["Performance (58%)", "fsr2_perf"],
		["Native 100%", "native"],
	], CheatConfig.gfx_fsr_mode, func(val: String): CheatConfig.gfx_fsr_mode = val)
	_add_slider(c1, "FSR2 sharpness", 0.0, 100.0, 5.0, CheatConfig.gfx_fsr_sharpness * 100.0, "%", func(v: float): CheatConfig.gfx_fsr_sharpness = v / 100.0)
	_add_option(c1, "MSAA anti-aliasing", [
		["Off (FSR2/TAA)", "0"],
		["2x MSAA", "1"],
		["4x MSAA", "2"],
		["8x MSAA", "3"],
	], str(CheatConfig.gfx_msaa), func(val: String): CheatConfig.gfx_msaa = int(val))
	_add_check(c1, "Temporal AA (TAA)", CheatConfig.gfx_taa, func(v: bool): CheatConfig.gfx_taa = v)

	_add_check(c2, "Vulkan SSAO Ultra", CheatConfig.gfx_ssao, func(v: bool): CheatConfig.gfx_ssao = v)
	_add_check(c2, "Vulkan SSIL (Indirect bounce)", CheatConfig.gfx_ssil, func(v: bool): CheatConfig.gfx_ssil = v)
	_add_check(c2, "Vulkan SDFGI (Global illum)", CheatConfig.gfx_sdfgi, func(v: bool): CheatConfig.gfx_sdfgi = v)
	_add_check(c2, "Screen-space reflections (SSR)", CheatConfig.gfx_ssr, func(v: bool): CheatConfig.gfx_ssr = v)
	_add_check(c2, "Vulkan bloom / HDR glow", CheatConfig.gfx_glow, func(v: bool): CheatConfig.gfx_glow = v)
	_add_check(c2, "Atmospheric depth fog", CheatConfig.gfx_fog, func(v: bool): CheatConfig.gfx_fog = v)
	_add_check(c2, "Volumetric 3D fog", CheatConfig.gfx_volumetric_fog, func(v: bool): CheatConfig.gfx_volumetric_fog = v)
	_add_sep(c2)
	_add_check(c2, "4K Dust2 textures & normals", CheatConfig.hd_map_textures, func(v: bool): CheatConfig.hd_map_textures = v)
	_add_slider(c2, "4K normal relief", 0.0, 100.0, 5.0, CheatConfig.sharpen_strength * 100.0, "%", func(v: float): CheatConfig.sharpen_strength = v / 100.0)


func _build_tab_misc() -> void:
	var cols := _create_tab_columns("MISC", "Movement", "Miscellaneous & Settings")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_check(c1, "Bunny hop (Hold Space)", CheatConfig.bhop_enabled, func(v: bool): CheatConfig.bhop_enabled = v)
	_add_check(c1, "Air strafe (Auto-Strafe)", CheatConfig.auto_strafe, func(v: bool): CheatConfig.auto_strafe = v)
	_add_option(c1, "Air strafe direction", [
		["Directional (Straight WASD)", "directional"],
		["Mouse flick only", "mouse"],
	], CheatConfig.autostrafe_mode, func(val: String): CheatConfig.autostrafe_mode = val)
	_add_check(c1, "Fast stop (Instant counter)", CheatConfig.fast_stop, func(v: bool): CheatConfig.fast_stop = v)
	_add_check(c1, "Jump at edge (Edge Jump)", CheatConfig.edge_jump, func(v: bool): CheatConfig.edge_jump = v)
	_add_check(c1, "Air duck (Crouch in mid-air)", CheatConfig.air_duck, func(v: bool): CheatConfig.air_duck = v)
	_add_sep(c1)
	_add_option(c1, "Hit sound", [
		["Skeet Tick", "skeet"],
		["Bell (HvH)", "bell"],
		["COD Hit", "cod"],
		["Laser", "laser"],
		["Off", "off"],
	], CheatConfig.hitsound_style, func(val: String): CheatConfig.hitsound_style = val)
	_add_check(c1, "GameSense watermark", CheatConfig.watermark_enabled, func(v: bool): CheatConfig.watermark_enabled = v)
	_add_check(c1, "Keybinds list HUD", CheatConfig.keybinds_hud, func(v: bool): CheatConfig.keybinds_hud = v)

	_add_check(c2, "Clan tag spammer (gamesense.cc)", CheatConfig.clantag_enabled, func(v: bool): CheatConfig.clantag_enabled = v)
	_add_check(c2, "Kill say (HvH chat)", CheatConfig.killsay_enabled, func(v: bool): CheatConfig.killsay_enabled = v)
	_add_check(c2, "Bots HvH mode (Rage + AA)", CheatConfig.bots_hvh_enabled, func(v: bool): CheatConfig.bots_hvh_enabled = v)
	_add_check(c2, "Sandbox infinite money ($16k)", CheatConfig.infinite_money_sandbox, func(v: bool): CheatConfig.infinite_money_sandbox = v)
	_add_sep(c2)
	_add_color_row(c2, "Menu color:", [
		["Skeet", Color(0.584, 0.722, 0.024)],
		["Cyan", Color(0.18, 0.85, 1.0)],
		["Pink", Color(0.95, 0.28, 0.62)],
		["Gold", Color(1.0, 0.76, 0.22)],
	], func(col: Color):
		CheatConfig.menu_accent = col
		_rebuild_keeping_state()
	)
	_add_sep(c2)
	var legend := Label.new()
	legend.text = "Hotkeys:\n• 1-7: Equip Owned Weapons  |  B: CS:GO Buy Menu\n• Alt: Min Dmg Override  |  Shift: Slow Walk\n• V: 3rd-Person  |  X: Quick Peek  |  Z/C: Manual AA\n• Tab: Scoreboard  |  F: Inspect  |  F2: Dust2 <-> Range"
	legend.add_theme_font_size_override("font_size", 11)
	legend.modulate = Color(0.72, 0.75, 0.80)
	c2.add_child(legend)


func _build_tab_skins() -> void:
	var cols := _create_tab_columns("SKINS", "Weapon skin changer", "Knife skin & Float wear")
	var c1 := cols[0]
	var c2 := cols[1]

	_add_option(c1, "Weapon paint kit", [
		["Default Factory", "default"],
		["AWP | Dragon Lore", "dragon_lore"],
		["Fade (100% Full Fade)", "fade"],
		["Asiimov (Sci-Fi)", "asiimov"],
		["Hyper Beast", "hyper_beast"],
		["Printstream (Pearl)", "printstream"],
		["Doppler Ruby", "doppler_ruby"],
		["Doppler Sapphire", "doppler_sapphire"],
		["Crimson Web", "crimson_web"],
	], CheatConfig.weapon_skin, func(val: String): CheatConfig.weapon_skin = val)

	_add_sep(c1)
	var quick_lbl := Label.new()
	quick_lbl.text = "Quick apply weapon finish:"
	quick_lbl.add_theme_font_size_override("font_size", 11)
	quick_lbl.modulate = Color(0.72, 0.74, 0.78)
	c1.add_child(quick_lbl)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	c1.add_child(grid)

	for pair in [
		["Dragon Lore", "dragon_lore"],
		["Full Fade", "fade"],
		["Asiimov", "asiimov"],
		["Printstream", "printstream"],
		["Hyper Beast", "hyper_beast"],
		["Doppler Ruby", "doppler_ruby"],
		["Doppler Sapphire", "doppler_sapphire"],
		["Default", "default"],
	]:
		var b := _make_skeet_button(String(pair[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var skin_id := String(pair[1])
		b.pressed.connect(func():
			CheatConfig.weapon_skin = skin_id
			_rebuild_keeping_state()
		)
		grid.add_child(b)

	_add_option(c2, "Knife finish (Bayonet)", [
		["Doppler Ruby", "doppler_ruby"],
		["Doppler Sapphire", "doppler_sapphire"],
		["Fade (Full)", "fade"],
		["Crimson Web", "crimson_web"],
		["Default Damascus", "default"],
	], CheatConfig.knife_skin, func(val: String): CheatConfig.knife_skin = val)

	_add_sep(c2)
	_wear_grade_lbl = Label.new()
	_wear_grade_lbl.add_theme_font_size_override("font_size", 12)
	_wear_grade_lbl.modulate = CheatConfig.menu_accent
	_update_wear_label()
	c2.add_child(_wear_grade_lbl)

	_add_slider(c2, "Wear / Float value", 0.0, 1.0, 0.01, CheatConfig.skin_wear, "", func(v: float):
		CheatConfig.skin_wear = v
		_update_wear_label()
	, true)

	var note := Label.new()
	note.text = "Skins apply live to your 3D viewmodel\nreceiver, slide, scope & knife blade."
	note.add_theme_font_size_override("font_size", 11)
	note.modulate = Color(0.62, 0.65, 0.70)
	c2.add_child(note)


func _update_wear_label() -> void:
	if not is_instance_valid(_wear_grade_lbl):
		return
	var w := CheatConfig.skin_wear
	var grade := "Factory New (FN)"
	if w >= 0.45:
		grade = "Battle-Scarred (BS)"
	elif w >= 0.38:
		grade = "Well-Worn (WW)"
	elif w >= 0.15:
		grade = "Field-Tested (FT)"
	elif w >= 0.07:
		grade = "Minimal Wear (MW)"
	_wear_grade_lbl.text = "Condition: %s  (Float %.2f)" % [grade, w]


func _build_tab_config() -> void:
	var cols := _create_tab_columns("CONFIG", "Presets", "Config Slots (user://)")
	var c1 := cols[0]
	var c2 := cols[1]

	var p_info := Label.new()
	p_info.text = "One-click GameSense HvH configurations:"
	p_info.add_theme_font_size_override("font_size", 11)
	p_info.modulate = Color(0.72, 0.75, 0.80)
	c1.add_child(p_info)

	for p_name in ["Skeet Rage", "Scout Jump", "Semi-Rage", "Legit"]:
		var btn := _make_skeet_button("Load Preset: " + p_name)
		btn.custom_minimum_size = Vector2(0, 30)
		var pname := String(p_name)
		btn.pressed.connect(func():
			CheatConfig.apply_preset(pname)
			_rebuild_keeping_state()
		)
		c1.add_child(btn)

	_add_sep(c1)
	var reset_all := _make_skeet_button("Restore Default Config")
	reset_all.custom_minimum_size = Vector2(0, 30)
	reset_all.pressed.connect(_reset_and_rebuild)
	c1.add_child(reset_all)

	_cfg_status_lbl = Label.new()
	_cfg_status_lbl.text = "Active profile: " + CheatConfig.active_config_slot
	_cfg_status_lbl.add_theme_font_size_override("font_size", 12)
	_cfg_status_lbl.modulate = CheatConfig.menu_accent
	c2.add_child(_cfg_status_lbl)
	_add_sep(c2)

	for slot in ["Slot 1 - Rage", "Slot 2 - Scout", "Slot 3 - Semi", "Slot 4 - Custom"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		c2.add_child(row)

		var sl_lbl := Label.new()
		sl_lbl.text = slot
		sl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(sl_lbl)

		var s_name := String(slot)
		var save_b := _make_skeet_button("Save", 58)
		save_b.pressed.connect(func():
			var ok := CheatConfig.save_config_slot(s_name)
			if is_instance_valid(_cfg_status_lbl):
				_cfg_status_lbl.text = ("Saved " + s_name) if ok else ("Save failed: " + s_name)
		)
		row.add_child(save_b)

		var load_b := _make_skeet_button("Load", 58)
		load_b.pressed.connect(func():
			var ok := CheatConfig.load_config_slot(s_name)
			if ok:
				_rebuild_keeping_state()
			elif is_instance_valid(_cfg_status_lbl):
				_cfg_status_lbl.text = "No saved file for " + s_name
		)
		row.add_child(load_b)


func _make_groupbox(parent: Control, heading: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.090, 0.090, 0.096, 1.0)
	sb.border_color = Color(0.18, 0.18, 0.20, 1.0)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.set_content_margin_all(10)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 6)
	pc.add_child(outer_vb)

	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 6)
	outer_vb.add_child(hdr_hb)

	var accent_bar := ColorRect.new()
	accent_bar.color = CheatConfig.menu_accent
	accent_bar.custom_minimum_size = Vector2(3, 14)
	hdr_hb.add_child(accent_bar)

	var lbl := Label.new()
	lbl.text = heading
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = Color(0.92, 0.92, 0.95)
	hdr_hb.add_child(lbl)

	var div := ColorRect.new()
	div.color = Color(0.17, 0.17, 0.19, 1.0)
	div.custom_minimum_size = Vector2(0, 1)
	outer_vb.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vb.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	scroll.add_child(vb)
	return vb


func _add_check(parent: Control, text: String, initial: bool, cb: Callable) -> void:
	var ck := CheckBox.new()
	ck.text = text
	ck.button_pressed = initial
	ck.focus_mode = Control.FOCUS_NONE
	ck.add_theme_font_size_override("font_size", 12)
	ck.add_theme_color_override("font_color", Color(0.84, 0.85, 0.88))
	ck.add_theme_color_override("font_pressed_color", Color(0.98, 0.99, 1.0))
	ck.add_theme_color_override("font_hover_color", CheatConfig.menu_accent)
	ck.toggled.connect(cb)
	parent.add_child(ck)


func _add_slider(parent: Control, title: String, min_v: float, max_v: float, step: float, init_v: float, suffix: String, cb: Callable, float_fmt: bool = false) -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	parent.add_child(vb)

	var hb := HBoxContainer.new()
	vb.add_child(hb)
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = Color(0.78, 0.80, 0.84)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = ("%.2f%s" % [init_v, suffix]) if float_fmt else ("%d%s" % [int(round(init_v)), suffix])
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.modulate = CheatConfig.menu_accent
	hb.add_child(val_lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step
	sl.value = init_v
	sl.focus_mode = Control.FOCUS_NONE
	sl.custom_minimum_size = Vector2(0, 14)
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color(0.16, 0.16, 0.18, 1.0)
	track_sb.border_color = Color(0.06, 0.06, 0.07, 1.0)
	track_sb.set_border_width_all(1)
	track_sb.content_margin_top = 3
	track_sb.content_margin_bottom = 3
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = CheatConfig.menu_accent
	fill_sb.content_margin_top = 3
	fill_sb.content_margin_bottom = 3
	sl.add_theme_stylebox_override("slider", track_sb)
	sl.add_theme_stylebox_override("grabber_area", fill_sb)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	sl.value_changed.connect(func(val: float):
		val_lbl.text = ("%.2f%s" % [val, suffix]) if float_fmt else ("%d%s" % [int(round(val)), suffix])
		cb.call(val)
	)
	vb.add_child(sl)


func _add_option(parent: Control, title: String, items: Array, current_val: String, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	parent.add_child(hb)
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = Color(0.78, 0.80, 0.84)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(168, 24)
	opt.focus_mode = Control.FOCUS_NONE
	opt.add_theme_font_size_override("font_size", 11)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.13, 0.15, 1.0)
	sb.border_color = Color(0.22, 0.22, 0.25, 1.0)
	sb.set_border_width_all(1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	opt.add_theme_stylebox_override("normal", sb)
	opt.add_theme_stylebox_override("hover", sb)
	var sel_idx := 0
	for i in range(items.size()):
		var pair: Array = items[i]
		opt.add_item(String(pair[0]), i)
		if String(pair[1]) == current_val:
			sel_idx = i
	opt.selected = sel_idx
	opt.item_selected.connect(func(idx: int):
		var pair: Array = items[idx]
		cb.call(String(pair[1]))
	)
	hb.add_child(opt)


func _add_sep(parent: Control) -> void:
	var div := ColorRect.new()
	div.color = Color(0.17, 0.17, 0.19, 1.0)
	div.custom_minimum_size = Vector2(0, 1)
	parent.add_child(div)


func _add_color_row(parent: Control, title: String, presets: Array, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	parent.add_child(hb)
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = Color(0.78, 0.80, 0.84)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lbl)

	for p in presets:
		var btn := _make_skeet_button(String(p[0]), 44)
		var col: Color = p[1]
		btn.modulate = col
		btn.pressed.connect(func(): cb.call(col))
		hb.add_child(btn)


class _SkeetRainbowBar extends Control:
	var _phase: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_phase = fmod(_phase + delta * 0.22, 1.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 0.5:
			return
		var segs := 32
		var seg_w := w / float(segs)
		for i in range(segs):
			var t := fmod((float(i) / float(segs)) + _phase, 1.0)
			# Classic GameSense Cyan -> Magenta -> Lime/Yellow gradient
			var col: Color
			if t < 0.333:
				col = Color(0.22, 0.82, 0.96).lerp(Color(0.84, 0.24, 0.78), t * 3.0)
			elif t < 0.666:
				col = Color(0.84, 0.24, 0.78).lerp(Color(0.78, 0.92, 0.18), (t - 0.333) * 3.0)
			else:
				col = Color(0.78, 0.92, 0.18).lerp(Color(0.22, 0.82, 0.96), (t - 0.666) * 3.0)
			draw_rect(Rect2(float(i) * seg_w, 0.0, seg_w + 1.0, h), col, true)

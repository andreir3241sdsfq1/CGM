class_name GameHUD
extends CanvasLayer

## Authentic Valve CS:GO Panorama HUD + GameSense (skeet.cc) Overlays v7.5.
## Includes Live $ Money & Armor, Category Buy Menu [B], No-Scope Overlay & Sniper Crosshair,
## Top Panorama Score/Timer Bar, Dust2 Radar, Skeet Watermark/Keybinds/Clantag/KillSay,
## Tab Scoreboard, and Ranked ELO Post-Match Screen.

const CLANTAG_FRAMES: Array[String] = [
	"g", "ga", "gam", "game", "games", "gamese", "gamesen", "gamesens", "gamesense",
	"gamesense.", "gamesense.c", "gamesense.cc", "gamesense.cc", "gamesense.cc",
	"gamesense.c", "gamesense.", "gamesense", "gamesens", "gamesen", "gamese",
	"games", "game", "gam", "ga", "g", ""
]
const KILLSAY_LINES: Array[String] = [
	"1  |  gamesense.cc",
	"sit down — resolved by skeet.cc",
	"ez tap  |  get good get gamesense",
	"missed due to spread? couldn't be me",
	"1wayed by gamesense.pub",
	"buy skeet or stay mad",
]

var _esp_overlay: EspOverlay
var _crosshair_control: Control
var _scope_overlay: Control
var _radar_control: _RadarDraw
var _damage_vignette: ColorRect
var _cock_bar: ProgressBar

var _money_label: Label
var _hp_label: Label
var _armor_icon_rect: TextureRect
var _armor_label: Label
var _speed_label: Label
var _exploit_label: Label
var _weapon_icon_rect: TextureRect
var _ammo_label: Label
var _weapon_label: Label
var _slots_label: Label
var _telemetry_label: Label
var _callout_label: Label
var _killfeed_box: VBoxContainer
var _chat_label: Label
var _watermark_panel: PanelContainer
var _watermark_label: Label
var _keybinds_panel: PanelContainer
var _keybinds_label: Label
var _top_score_panel: PanelContainer
var _ct_score_lbl: Label
var _t_score_lbl: Label
var _timer_lbl: Label
var _ct_alive_lbl: Label
var _t_alive_lbl: Label
var _round_banner_lbl: Label
var _streak_banner_lbl: Label
var _spectator_panel: PanelContainer
var _spectator_lbl: Label
var _controls_panel: PanelContainer
var _pause_banner: Label

var _scoreboard_panel: PanelContainer
var _scoreboard_rows_box: VBoxContainer
var _buy_panel: PanelContainer
var _buy_money_lbl: Label
var _buy_feedback_lbl: Label
var _buy_weapon_buttons: Dictionary = {}
var _buy_kevlar_btn: Button
var _buy_helmet_btn: Button

var _match_end_panel: PanelContainer
var _match_title_lbl: Label
var _match_summary_lbl: Label
var _match_rank_icon: TextureRect
var _match_elo_lbl: Label

var _mode_banner_text: String = "TEST RANGE  |  F2: de_dust2"
var _hud_state: Dictionary = {
	"weapon_id": "r8",
	"weapon_name": "R8 Revolver",
	"clip": 8,
	"reserve": 8,
	"is_reloading": false,
	"is_scoped": false,
	"zoom_level": 0,
	"speed_hu": 0.0,
	"is_accurate": true,
	"inaccuracy": 0.002,
	"cock_ratio": 0.0,
	"on_ground": true,
	"is_crouching": false,
	"mouse_captured": true,
	"money": 4000,
	"armor": 100,
	"has_kevlar": true,
	"has_helmet": true,
	"owned_weapons": {"knife": true, "r8": true},
	"min_dmg_override": false,
}

var _hitmarker_timer: float = 0.0
var _hitmarker_head: bool = false
var _vignette_timer: float = 0.0
var _round_banner_timer: float = 0.0
var _streak_banner_timer: float = 0.0
var _clantag_time: float = 0.0
var _killsay_idx: int = 0
var _killfeed_lines: Array[String] = []
var _killfeed_entries: Array[Dictionary] = []
var _last_plaque_info: Dictionary = {}
var _chat_lines: Array[String] = []
var _armor_status: String = "Kevlar + Helmet"
var _moving_bots_status: String = "ON"

const KF_COLOR_T: Color = Color(0.902, 0.722, 0.298)   # #E6B84C
const KF_COLOR_CT: Color = Color(0.373, 0.659, 0.902)  # #5FA8E6
const KF_COLOR_FFA: Color = Color(0.94, 0.89, 0.74)
const KF_MAX_PLAQUES: int = 5
const KF_LIFETIME: float = 6.0
const KF_FADE_DURATION: float = 0.85

var _buy_cb: Callable = Callable()
var _armor_cb: Callable = Callable()
var _menu_cb: Callable = Callable()
var _replay_cb: Callable = Callable()


func _ready() -> void:
	_build_ui()


func set_callbacks(buy_cb: Callable, armor_cb: Callable, menu_cb: Callable, replay_cb: Callable) -> void:
	_buy_cb = buy_cb
	_armor_cb = armor_cb
	_menu_cb = menu_cb
	_replay_cb = replay_cb


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			_controls_panel.visible = not _controls_panel.visible
		elif event.is_action("buy_menu"):
			toggle_buy_menu()
			get_viewport().set_input_as_handled()


func toggle_buy_menu() -> void:
	if _match_end_panel.visible:
		return
	_buy_panel.visible = not _buy_panel.visible
	if _buy_panel.visible:
		if is_instance_valid(_buy_feedback_lbl):
			_buy_feedback_lbl.text = "Select weapon or gear — owned items equip for free."
			_buy_feedback_lbl.modulate = Color(0.75, 0.82, 0.90)
		_refresh_buy_menu_state()
	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _buy_panel.visible else Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_clantag_time += delta
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
	if _vignette_timer > 0.0:
		_vignette_timer = maxf(_vignette_timer - delta, 0.0)
		_damage_vignette.color = Color(0.85, 0.08, 0.08, _vignette_timer * 0.65)
	if _round_banner_timer > 0.0:
		_round_banner_timer = maxf(_round_banner_timer - delta, 0.0)
		if _round_banner_timer <= 0.0:
			_round_banner_lbl.visible = false
	if _streak_banner_timer > 0.0:
		_streak_banner_timer = maxf(_streak_banner_timer - delta, 0.0)
		if _streak_banner_timer <= 0.0 and is_instance_valid(_streak_banner_lbl):
			_streak_banner_lbl.visible = false

	_scoreboard_panel.visible = Input.is_action_pressed("scoreboard") and not _match_end_panel.visible
	_crosshair_control.queue_redraw()
	if _scope_overlay.visible:
		_scope_overlay.queue_redraw()
	_update_watermark_and_keybinds()
	_step_killfeed_plaques(delta)


func _get_clantag() -> String:
	if not CheatConfig.clantag_enabled:
		return ""
	var idx := int(_clantag_time * 3.6) % CLANTAG_FRAMES.size()
	var tag := CLANTAG_FRAMES[idx]
	return ("[%s] " % tag) if tag != "" else ""


func set_targets(targets: Array) -> void:
	if _esp_overlay:
		_esp_overlay.set_targets(targets)


func update_radar(player: Node3D, bots: Array) -> void:
	if _radar_control:
		_radar_control.update_actors(player, bots)


func set_radar_map(map_id: String, radar_cfg: Dictionary = {}) -> void:
	if _radar_control:
		_radar_control.set_map(map_id, radar_cfg)


func trigger_damage_vignette() -> void:
	_vignette_timer = 0.35


func show_round_banner(text: String, col: Color, duration: float = 2.4) -> void:
	_round_banner_lbl.text = text
	_round_banner_lbl.modulate = col
	_round_banner_lbl.visible = true
	_round_banner_timer = duration


func show_kill_streak(streak: int, victim_info: String = "") -> void:
	if not is_instance_valid(_streak_banner_lbl):
		return
	var title := ""
	var col := Color(0.95, 0.90, 0.40)
	match streak:
		2:
			title = "DOUBLE KILL!"
			col = Color(0.45, 0.92, 1.0)
		3:
			title = "TRIPLE KILL!"
			col = Color(0.65, 1.0, 0.35)
		4:
			title = "QUADRA KILL!"
			col = Color(1.0, 0.68, 0.20)
		_:
			if streak >= 5:
				title = "ACE!  (%d KILLS)" % streak
				col = Color(1.0, 0.26, 0.42)
			else:
				title = "ELIMINATED  %s" % victim_info
				col = Color(0.92, 0.95, 1.0)
	if streak >= 2 and victim_info != "":
		title += "\n" + victim_info
	_streak_banner_lbl.text = title
	_streak_banner_lbl.modulate = col
	_streak_banner_lbl.visible = true
	_streak_banner_timer = 2.2 if streak >= 2 else 1.2


func set_spectator_target(bot_name: String, clantag_str: String, weapon_str: String, bot_hp: int) -> void:
	if not is_instance_valid(_spectator_panel):
		return
	if bot_name == "":
		_spectator_panel.visible = false
		return
	_spectator_panel.visible = true
	_spectator_lbl.text = "SPECTATING:  %s %s  [%s]  |  %d HP   —   [LMB / SPACE] Next Bot" % [clantag_str, bot_name, weapon_str.to_upper(), bot_hp]


func show_match_result(player_won: bool, summary: String, elo_res: Dictionary) -> void:
	_buy_panel.visible = false
	_scoreboard_panel.visible = false
	_match_title_lbl.text = "MATCH VICTORY" if player_won else "MATCH DEFEAT"
	_match_title_lbl.modulate = Color(0.32, 0.92, 0.52) if player_won else Color(1.0, 0.35, 0.35)
	_match_summary_lbl.text = summary
	if String(elo_res.get("mode", "")) != "":
		var delta_val := int(elo_res.get("delta", 0))
		var new_elo := int(elo_res.get("new_elo", 1000))
		var sign_str := "+" if delta_val >= 0 else ""
		_match_elo_lbl.text = "RANKED ELO: %d -> %d (%s%d)  |  %s" % [
			int(elo_res.get("old_elo", 1000)),
			new_elo,
			sign_str,
			delta_val,
			String(elo_res.get("rank_name", "Gold Nova I")),
		]
		if is_instance_valid(_match_rank_icon):
			var rinfo := EloSystem.get_rank_info(new_elo)
			_match_rank_icon.texture = CsgoIcons.get_skillgroup_icon(int(rinfo["tier"]))
			_match_rank_icon.visible = true
	else:
		_match_elo_lbl.text = "UNRANKED / PRACTICE MODE"
		if is_instance_valid(_match_rank_icon):
			_match_rank_icon.visible = false
	_match_end_panel.visible = true


func update_scoreboard(rows: Array[Dictionary]) -> void:
	if not is_instance_valid(_scoreboard_rows_box):
		return
	for c in _scoreboard_rows_box.get_children():
		c.queue_free()

	var sorted := rows.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary):
		if String(a["team"]) != String(b["team"]):
			return String(a["team"]) < String(b["team"])
		return int(a["kills"]) > int(b["kills"])
	)

	var ctag := _get_clantag()
	for r in sorted:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var t_str := String(r["team"])
		var alive_mark := "" if bool(r["alive"]) else " [DEAD]"
		var disp_name := (ctag + String(r["name"])) if bool(r["is_player"]) else String(r["name"])
		var name_lbl := Label.new()
		name_lbl.text = "[%s] %s%s" % [t_str, disp_name, alive_mark]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		if bool(r["is_player"]):
			name_lbl.modulate = Color(0.95, 0.92, 0.44)
		elif t_str == "CT":
			name_lbl.modulate = Color(0.42, 0.72, 0.98)
		elif t_str == "T":
			name_lbl.modulate = Color(0.96, 0.72, 0.30)
		hb.add_child(name_lbl)

		for val in [String(r["weapon"]).to_upper(), str(r["kills"]), str(r["deaths"]), str(r["mvps"]), str(r["score"])]:
			var cl := Label.new()
			cl.text = val
			cl.custom_minimum_size = Vector2(58, 0)
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cl.add_theme_font_size_override("font_size", 13)
			hb.add_child(cl)
		_scoreboard_rows_box.add_child(hb)


func update_state(state: Dictionary) -> void:
	_hud_state = state
	_scope_overlay.visible = bool(state.get("is_scoped", false))
	_crosshair_control.visible = not _scope_overlay.visible
	_pause_banner.visible = (not bool(state.get("mouse_captured", true))) and (not bool(state.get("menu_open", false))) and (not _buy_panel.visible) and (not _match_end_panel.visible)

	var cock := float(state.get("cock_ratio", 0.0))
	_cock_bar.visible = cock > 0.01
	_cock_bar.value = cock * 100.0

	var spd := float(state.get("speed_hu", 0.0))
	var acc := bool(state.get("is_accurate", true))
	_speed_label.text = "VEL %3d u/s  |  64 TICK  |  %s" % [int(round(spd)), "ACCURATE" if acc else "MOVING INACC"]
	_speed_label.modulate = Color(0.55, 0.92, 0.45) if acc else Color(0.96, 0.65, 0.30)

	var ex_parts: Array[String] = []
	if bool(state.get("dt_enabled", false)):
		var dt_pct := int(round(float(state.get("dt_charge", 0.0)) * 100.0))
		ex_parts.append("DT:%s" % ("READY" if dt_pct >= 99 else "%d%%" % dt_pct))
	if bool(state.get("min_dmg_override", false)):
		ex_parts.append("DMG:%d" % int(round(CheatConfig.min_dmg_override)))
	if bool(state.get("fakelag_enabled", false)):
		ex_parts.append("FL:%d/%d" % [int(state.get("fakelag_choke", 0)), int(state.get("fakelag_limit", 6))])
	if bool(state.get("quick_peek", false)):
		ex_parts.append("QP")
	if bool(state.get("fake_duck", false)):
		ex_parts.append("FD")
	_exploit_label.text = "  |  ".join(ex_parts)

	var skin_tag := ""
	if CheatConfig.weapon_skin != "default" and String(state.get("weapon_id", "")) != "knife":
		skin_tag = "  |  " + CheatConfig.weapon_skin.replace("_", " ").to_upper()
	elif CheatConfig.knife_skin != "default" and String(state.get("weapon_id", "")) == "knife":
		skin_tag = "  |  " + CheatConfig.knife_skin.replace("_", " ").to_upper()
	_weapon_label.text = String(state.get("weapon_name", "")) + skin_tag

	if bool(state.get("is_reloading", false)):
		_ammo_label.text = "RELOADING..."
	elif String(state.get("weapon_id", "")) == "knife":
		_ammo_label.text = "MELEE"
	else:
		_ammo_label.text = "%d / %d" % [int(state.get("clip", 0)), int(state.get("reserve", 0))]

	var money := int(state.get("money", 4000))
	var hp := int(state.get("player_hp", 100))
	var arm := int(state.get("armor", 100))
	var has_k := bool(state.get("has_kevlar", true))
	var has_h := bool(state.get("has_helmet", true))
	var arm_tag := "K+H" if (has_k and has_h) else ("K" if has_k else "NONE")

	_money_label.text = "$ %d" % money
	_hp_label.text = "+ %d" % hp
	_hp_label.modulate = Color(1.0, 0.34, 0.30) if hp <= 30 else Color(0.95, 0.97, 1.0)
	_armor_label.text = "ARM %d (%s)" % [arm, arm_tag]
	_armor_label.modulate = Color(0.55, 0.80, 1.0) if arm > 0 else Color(0.55, 0.58, 0.64)
	if is_instance_valid(_armor_icon_rect):
		_armor_icon_rect.texture = CsgoIcons.get_armor_icon(has_k, has_h)
		_armor_icon_rect.modulate = Color(0.65, 0.88, 1.0, 0.95) if arm > 0 else Color(0.45, 0.48, 0.52, 0.45)

	var wid := String(state.get("weapon_id", "r8"))
	if is_instance_valid(_weapon_icon_rect):
		_weapon_icon_rect.texture = CsgoIcons.get_weapon_icon(wid)
	var owned_raw: Variant = state.get("owned_weapons", [])
	_slots_label.text = _format_slots(wid, owned_raw)

	if _buy_panel.visible:
		_refresh_buy_menu_state()

	var callout := String(state.get("callout", ""))
	if callout != "":
		var alive := int(state.get("alive_bots", 0))
		var total := int(state.get("total_bots", 0))
		_callout_label.text = "%s  |  BOTS %d/%d  |  %s" % [callout, alive, total, _mode_banner_text]
	else:
		_callout_label.text = _mode_banner_text

	# Top Valve CS:GO Panorama Round Timer & Score Header
	var show_match_hdr := (GameSession.mode != GameSession.Mode.SANDBOX)
	_top_score_panel.visible = show_match_hdr
	if show_match_hdr:
		_ct_score_lbl.text = str(int(state.get("ct_score", 0)))
		_t_score_lbl.text = str(int(state.get("t_score", 0)))
		var rem_sec := maxi(int(ceil(float(state.get("round_timer", 0.0)))), 0)
		_timer_lbl.text = "%d:%02d" % [rem_sec / 60, rem_sec % 60]
		_ct_alive_lbl.text = "CT %d" % int(state.get("ct_alive", 0))
		_t_alive_lbl.text = "T %d" % int(state.get("t_alive", 0))

	var rage_txt := String(state.get("rage_status", ""))
	var hvh_tags: Array[String] = []
	if CheatConfig.aimbot_enabled:
		hvh_tags.append("RAGE")
	if CheatConfig.auto_wall:
		hvh_tags.append("AW")
	if CheatConfig.dt_enabled:
		hvh_tags.append("DT")
	if CheatConfig.remove_scope_overlay:
		hvh_tags.append("NOSCOPE")
	if CheatConfig.esp_enabled:
		hvh_tags.append("ESP")
	if CheatConfig.chams_enabled:
		hvh_tags.append("CHAMS")
	if bool(state.get("anti_aim", false)):
		hvh_tags.append("AA:" + String(state.get("aa_info", "ON")))
	var tag_str := " | ".join(hvh_tags) if not hvh_tags.is_empty() else "LEGIT"
	_telemetry_label.text = "Spread: %.4f  |  Armor: %s (H)  |  Move: %s (M)  |  [%s]%s" % [
		float(state.get("inaccuracy", 0.0)),
		_armor_status,
		_moving_bots_status,
		tag_str,
		("  ->  " + rage_txt) if rage_txt != "" else "",
	]


func set_mode_banner(txt: String) -> void:
	_mode_banner_text = txt


func set_range_flags(armor_text: String, moving_text: String) -> void:
	_armor_status = armor_text
	_moving_bots_status = moving_text


func _team_killfeed_color(team_str: String) -> Color:
	if team_str == "T":
		return KF_COLOR_T
	if team_str == "CT":
		return KF_COLOR_CT
	return KF_COLOR_FFA


func _make_killfeed_icon(tex: Texture2D, sz: Vector2, tint: Color = Color(0.96, 0.97, 0.99, 0.96)) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func push_kill_plaque(
	attacker: String,
	attacker_team: String,
	victim: String,
	victim_team: String,
	weapon_id: String,
	is_head: bool,
	wallbanged: bool,
	is_noscope: bool = false,
	is_inair: bool = false,
	is_local_involved: bool = false,
	is_smoke: bool = false
) -> void:
	var atk_disp := (_get_clantag() + attacker) if attacker == "YOU" else attacker
	var hs_txt := " [HS]" if is_head else ""
	var wb_txt := " [WB]" if wallbanged else ""
	var line := "%s [%s%s%s] %s" % [atk_disp, weapon_id.to_upper(), hs_txt, wb_txt, victim]
	_killfeed_lines.push_front(line)
	if _killfeed_lines.size() > 6:
		_killfeed_lines.resize(6)

	var mods: Array[String] = []
	if is_noscope:
		mods.append("noscope")
	if is_inair:
		mods.append("inair")
	if is_smoke:
		mods.append("smoke")
	if wallbanged:
		mods.append("penetrate")
	if is_head:
		mods.append("headshot")

	_last_plaque_info = {
		"attacker": atk_disp,
		"attacker_team": attacker_team,
		"victim": victim,
		"victim_team": victim_team,
		"weapon_id": weapon_id,
		"is_head": is_head,
		"wallbanged": wallbanged,
		"is_noscope": is_noscope,
		"is_inair": is_inair,
		"is_smoke": is_smoke,
		"is_local_involved": is_local_involved,
		"border_width": 2 if is_local_involved else 1,
		"modifiers": mods,
	}

	if not is_instance_valid(_killfeed_box):
		return

	# Right-aligned row wrapper so plaque shrinks to fit its exact content
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var plaque := PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	if is_local_involved:
		sb.bg_color = Color(0.085, 0.042, 0.052, 0.90)
		sb.border_color = Color(0.90, 0.20, 0.20, 0.98)
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.045, 0.062, 0.088, 0.80)
		sb.border_color = Color(0.20, 0.27, 0.36, 0.50)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	plaque.add_theme_stylebox_override("panel", sb)
	row.add_child(plaque)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(hb)

	var atk_lbl := Label.new()
	atk_lbl.text = atk_disp
	atk_lbl.add_theme_font_size_override("font_size", 13)
	atk_lbl.add_theme_color_override("font_color", _team_killfeed_color(attacker_team))
	atk_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	atk_lbl.add_theme_constant_override("shadow_offset_x", 1)
	atk_lbl.add_theme_constant_override("shadow_offset_y", 1)
	atk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(atk_lbl)

	var w_tex := CsgoIcons.get_weapon_icon(weapon_id)
	if w_tex != null:
		var w_sz := Vector2(36, 17) if weapon_id in ["deagle", "r8", "knife"] else Vector2(52, 18)
		hb.add_child(_make_killfeed_icon(w_tex, w_sz, Color(0.96, 0.97, 0.99, 0.96)))
	else:
		var w_lbl := Label.new()
		w_lbl.text = "[%s]" % weapon_id.to_upper()
		w_lbl.add_theme_font_size_override("font_size", 12)
		w_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
		w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(w_lbl)

	for mod_key in mods:
		var m_tex := CsgoIcons.get_killfeed_icon(mod_key)
		if m_tex != null:
			var m_tint := Color(1.0, 0.94, 0.82, 0.98) if mod_key == "headshot" else Color(0.95, 0.96, 0.98, 0.95)
			hb.add_child(_make_killfeed_icon(m_tex, Vector2(17, 17), m_tint))

	var vic_lbl := Label.new()
	vic_lbl.text = victim
	vic_lbl.add_theme_font_size_override("font_size", 13)
	vic_lbl.add_theme_color_override("font_color", _team_killfeed_color(victim_team))
	vic_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	vic_lbl.add_theme_constant_override("shadow_offset_x", 1)
	vic_lbl.add_theme_constant_override("shadow_offset_y", 1)
	vic_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vic_lbl)

	row.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_killfeed_box.add_child(row)
	_killfeed_entries.append({
		"node": row,
		"age": 0.0,
		"lifetime": KF_LIFETIME,
		"is_local": is_local_involved,
	})

	while _killfeed_entries.size() > KF_MAX_PLAQUES:
		var oldest: Dictionary = _killfeed_entries.pop_front()
		var old_node: Node = oldest.get("node") as Node
		if is_instance_valid(old_node):
			old_node.queue_free()


func _step_killfeed_plaques(delta: float) -> void:
	if _killfeed_entries.is_empty():
		return
	var i := _killfeed_entries.size() - 1
	while i >= 0:
		var entry: Dictionary = _killfeed_entries[i]
		var age := float(entry["age"]) + delta
		entry["age"] = age
		var life := float(entry["lifetime"])
		var row: Control = entry.get("node") as Control
		if age >= life or not is_instance_valid(row):
			if is_instance_valid(row):
				row.queue_free()
			_killfeed_entries.remove_at(i)
		else:
			var alpha := 1.0
			if age < 0.14:
				alpha = clampf(age / 0.14, 0.0, 1.0)
			elif age > life - KF_FADE_DURATION:
				alpha = clampf((life - age) / KF_FADE_DURATION, 0.0, 1.0)
			row.modulate = Color(1.0, 1.0, 1.0, alpha)
		i -= 1


func step_killfeed_for_test(dt: float) -> void:
	_step_killfeed_plaques(dt)


func get_killfeed_plaque_count() -> int:
	return _killfeed_entries.size()


func get_last_killfeed_plaque_info() -> Dictionary:
	return _last_plaque_info.duplicate(true)


func push_hit(zone: String, _damage: int, killed: bool, wallbanged: bool, dummy_name: String, weapon_id: String = "", attacker_name: String = "YOU", emit_plaque: bool = true) -> void:
	_hitmarker_timer = 0.22
	_hitmarker_head = (zone == "head")
	if killed and emit_plaque:
		var is_local := (attacker_name == "YOU" or dummy_name == "YOU")
		var local_team := String(_hud_state.get("player_team", "T"))
		var other_team := "CT" if local_team == "T" else "T"
		var atk_team := local_team if attacker_name == "YOU" else other_team
		var vic_team := local_team if dummy_name == "YOU" else other_team
		push_kill_plaque(attacker_name, atk_team, dummy_name, vic_team, weapon_id, zone == "head", wallbanged, false, false, is_local)
	if killed and attacker_name == "YOU" and CheatConfig.killsay_enabled:
		_push_killsay_chat()


func push_kill_event(attacker: String, victim: String, weapon_id: String, is_head: bool, wallbanged: bool, is_player: bool, attacker_team: String = "T", victim_team: String = "CT", is_noscope: bool = false, is_inair: bool = false) -> void:
	var is_local := is_player or attacker == "YOU" or victim == "YOU"
	push_kill_plaque(attacker, attacker_team, victim, victim_team, weapon_id, is_head, wallbanged, is_noscope, is_inair, is_local)
	if is_player and CheatConfig.killsay_enabled:
		_push_killsay_chat()


func _push_killsay_chat() -> void:
	var msg := KILLSAY_LINES[_killsay_idx % KILLSAY_LINES.size()]
	_killsay_idx += 1
	_chat_lines.push_back("[ALL] %sYOU: %s" % [_get_clantag(), msg])
	if _chat_lines.size() > 3:
		_chat_lines.pop_front()
	if is_instance_valid(_chat_label):
		_chat_label.text = "\n".join(_chat_lines)


func _update_watermark_and_keybinds() -> void:
	_watermark_panel.visible = CheatConfig.watermark_enabled
	if _watermark_panel.visible:
		var fps := Engine.get_frames_per_second()
		var rank_tag := " | elo %d" % EloSystem.get_elo(GameSession.get_mode_key()) if GameSession.is_ranked() else ""
		_watermark_label.text = "gamesense  |  %s  |  %d fps  |  64 tick%s" % [GameSession.get_mode_title().to_lower(), fps, rank_tag]

	_keybinds_panel.visible = CheatConfig.keybinds_hud
	if _keybinds_panel.visible:
		var lines: Array[String] = ["keybinds"]
		if CheatConfig.aimbot_enabled:
			lines.append("ragebot          [on]")
		if CheatConfig.dt_enabled:
			lines.append("double tap       [%s]" % CheatConfig.dt_mode.substr(0, 3))
		if CheatConfig.min_dmg_override_active:
			lines.append("min dmg ovr      [%d]" % int(round(CheatConfig.min_dmg_override)))
		if CheatConfig.hide_shots:
			lines.append("on shot aa       [on]")
		if CheatConfig.quick_peek_enabled:
			lines.append("quick peek       [x]")
		if CheatConfig.fakelag_enabled:
			lines.append("fake lag         [%dt]" % CheatConfig.fakelag_limit)
		if CheatConfig.fake_duck:
			lines.append("duck peek        [ctrl]")
		if CheatConfig.anti_aim_enabled:
			lines.append("anti-aim         [on]")
		if CheatConfig.third_person:
			lines.append("third person     [v]")
		_keybinds_label.text = "\n".join(lines)


func _is_weapon_owned(owned_raw: Variant, wid: String) -> bool:
	if owned_raw is Array:
		var arr: Array = owned_raw
		return arr.is_empty() or arr.has(wid)
	if owned_raw is Dictionary:
		var d: Dictionary = owned_raw
		return d.is_empty() or bool(d.get(wid, false))
	return false


func _format_slots(active_id: String, owned_raw: Variant) -> String:
	var labels := [
		["r8", "1:R8"],
		["ssg08", "2:SSG"],
		["awp", "3:AWP"],
		["deagle", "4:DEAG"],
		["knife", "5:KNIFE"],
		["scar20", "6:SCAR"],
		["ak47", "7:AK47"],
	]
	var parts: Array[String] = []
	for pair in labels:
		var wid := String(pair[0])
		var lbl := String(pair[1])
		var is_owned := _is_weapon_owned(owned_raw, wid)
		if wid == active_id:
			parts.append("[%s]" % lbl)
		elif is_owned:
			parts.append(lbl)
		else:
			parts.append("(%s)" % lbl)
	return "  ".join(parts)


func _refresh_buy_menu_state() -> void:
	var money := int(_hud_state.get("money", 0))
	var owned_raw: Variant = _hud_state.get("owned_weapons", [])
	var has_k := bool(_hud_state.get("has_kevlar", false))
	var has_h := bool(_hud_state.get("has_helmet", false))
	var arm := int(_hud_state.get("armor", 0))
	var inf := CheatConfig.infinite_money_sandbox and GameSession.mode == GameSession.Mode.SANDBOX

	if is_instance_valid(_buy_money_lbl):
		_buy_money_lbl.text = "$ %d%s" % [money, "  (INF)" if inf else ""]

	for wid_key in _buy_weapon_buttons:
		var wid := String(wid_key)
		var btn: Button = _buy_weapon_buttons[wid_key]
		var w := WeaponData.get_weapon(wid)
		var price := int(w.get("price", 0))
		var is_owned := _is_weapon_owned(owned_raw, wid)
		if is_owned:
			btn.text = "%s   [OWNED — EQUIP]" % String(w["name"])
			btn.modulate = Color(0.55, 0.96, 0.62)
		elif money >= price or inf:
			btn.text = "%s   —   $%d" % [String(w["name"]), price]
			btn.modulate = Color(0.94, 0.96, 1.0)
		else:
			btn.text = "%s   —   $%d  (LOW $)" % [String(w["name"]), price]
			btn.modulate = Color(0.52, 0.54, 0.58)

	if is_instance_valid(_buy_kevlar_btn):
		var k_price := 650
		if has_k and arm >= 100:
			_buy_kevlar_btn.text = "Kevlar Vest   [100 ARMOR]"
			_buy_kevlar_btn.modulate = Color(0.55, 0.85, 1.0)
		else:
			_buy_kevlar_btn.text = "Kevlar Vest   —   $%d" % k_price
			_buy_kevlar_btn.modulate = Color(0.94, 0.96, 1.0) if (money >= k_price or inf) else Color(0.52, 0.54, 0.58)

	if is_instance_valid(_buy_helmet_btn):
		var h_price := 350 if (has_k and arm >= 100 and not has_h) else 1000
		if has_k and has_h and arm >= 100:
			_buy_helmet_btn.text = "Kevlar + Helmet   [FULL]"
			_buy_helmet_btn.modulate = Color(0.55, 0.96, 0.62)
		else:
			_buy_helmet_btn.text = "Kevlar + Helmet   —   $%d" % h_price
			_buy_helmet_btn.modulate = Color(0.94, 0.96, 1.0) if (money >= h_price or inf) else Color(0.52, 0.54, 0.58)


func _make_panorama_box(bg_col: Color, top_accent: Color = Color(0, 0, 0, 0), pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	if top_accent.a > 0.01:
		sb.border_color = top_accent
		sb.border_width_top = 2
	else:
		sb.border_color = Color(0.26, 0.34, 0.44, 0.45)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	_damage_vignette = ColorRect.new()
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.color = Color(0.85, 0.08, 0.08, 0.0)
	add_child(_damage_vignette)

	_esp_overlay = EspOverlay.new()
	_esp_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_esp_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_esp_overlay)

	_scope_overlay = _ScopeOverlay.new()
	_scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope_overlay.visible = false
	add_child(_scope_overlay)

	_crosshair_control = _CrosshairDraw.new(self)
	_crosshair_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_control)

	_cock_bar = ProgressBar.new()
	_cock_bar.set_anchors_preset(Control.PRESET_CENTER)
	_cock_bar.offset_left = -52
	_cock_bar.offset_right = 52
	_cock_bar.offset_top = 24
	_cock_bar.offset_bottom = 32
	_cock_bar.show_percentage = false
	_cock_bar.visible = false
	add_child(_cock_bar)

	# Top-Center Valve CS:GO Panorama Score & Round Timer Bar
	_top_score_panel = PanelContainer.new()
	_top_score_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_top_score_panel.offset_top = 8
	_top_score_panel.offset_left = -162
	_top_score_panel.offset_right = 162
	_top_score_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.055, 0.082, 0.118, 0.84), Color(0.29, 0.62, 1.0, 0.85), 6))
	_top_score_panel.visible = false
	add_child(_top_score_panel)

	var sc_hb := HBoxContainer.new()
	sc_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	sc_hb.add_theme_constant_override("separation", 14)
	_top_score_panel.add_child(sc_hb)

	_ct_alive_lbl = Label.new()
	_ct_alive_lbl.text = "CT 5"
	_ct_alive_lbl.add_theme_font_size_override("font_size", 12)
	_ct_alive_lbl.modulate = Color(0.36, 0.64, 0.96)
	sc_hb.add_child(_ct_alive_lbl)

	_ct_score_lbl = Label.new()
	_ct_score_lbl.text = "0"
	_ct_score_lbl.add_theme_font_size_override("font_size", 22)
	_ct_score_lbl.modulate = Color(0.42, 0.72, 1.0)
	sc_hb.add_child(_ct_score_lbl)

	_timer_lbl = Label.new()
	_timer_lbl.text = "1:55"
	_timer_lbl.add_theme_font_size_override("font_size", 18)
	_timer_lbl.modulate = Color(0.96, 0.97, 0.99)
	sc_hb.add_child(_timer_lbl)

	_t_score_lbl = Label.new()
	_t_score_lbl.text = "0"
	_t_score_lbl.add_theme_font_size_override("font_size", 22)
	_t_score_lbl.modulate = Color(0.95, 0.68, 0.24)
	sc_hb.add_child(_t_score_lbl)

	_t_alive_lbl = Label.new()
	_t_alive_lbl.text = "T 5"
	_t_alive_lbl.add_theme_font_size_override("font_size", 12)
	_t_alive_lbl.modulate = Color(0.95, 0.68, 0.24)
	sc_hb.add_child(_t_alive_lbl)

	# Top-Left Valve Panorama Radar + Callout + Telemetry
	var tl := VBoxContainer.new()
	tl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl.offset_left = 14
	tl.offset_top = 12
	tl.offset_right = 680
	tl.add_theme_constant_override("separation", 4)
	add_child(tl)

	var radar_box := HBoxContainer.new()
	radar_box.add_theme_constant_override("separation", 10)
	tl.add_child(radar_box)

	_radar_control = _RadarDraw.new()
	_radar_control.custom_minimum_size = Vector2(142, 142)
	_radar_control.clip_contents = true
	radar_box.add_child(_radar_control)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 3)
	radar_box.add_child(info_vb)

	_callout_label = Label.new()
	_callout_label.add_theme_font_size_override("font_size", 13)
	_callout_label.modulate = Color(0.98, 0.85, 0.36)
	info_vb.add_child(_callout_label)

	_telemetry_label = Label.new()
	_telemetry_label.add_theme_font_size_override("font_size", 12)
	_telemetry_label.modulate = Color(0.84, 0.88, 0.94)
	info_vb.add_child(_telemetry_label)

	_controls_panel = PanelContainer.new()
	_controls_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.05, 0.08, 0.11, 0.68), Color(0, 0, 0, 0), 6))
	info_vb.add_child(_controls_panel)

	var help_lbl := Label.new()
	help_lbl.text = "PgUp/Ins: GAMESENSE MENU | B: Buy ($) | V: 3P | Alt: MinDmg | Tab: Score\n1:R8 2:SSG 3:AWP 4:Deagle 5:Knife 6:SCAR 7:AK | X: QuickPeek | Z/C: AA | F1: Hide"
	help_lbl.add_theme_font_size_override("font_size", 10)
	help_lbl.modulate = Color(0.76, 0.82, 0.90)
	_controls_panel.add_child(help_lbl)

	# GameSense Skeet Watermark Top-Right
	_watermark_panel = PanelContainer.new()
	_watermark_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_watermark_panel.offset_right = -16
	_watermark_panel.offset_top = 12
	_watermark_panel.offset_left = -450
	var wm_sb := StyleBoxFlat.new()
	wm_sb.bg_color = Color(0.065, 0.065, 0.072, 0.92)
	wm_sb.border_color = Color(0.22, 0.22, 0.24, 0.95)
	wm_sb.set_border_width_all(1)
	wm_sb.content_margin_left = 0
	wm_sb.content_margin_right = 0
	wm_sb.content_margin_top = 0
	wm_sb.content_margin_bottom = 4
	_watermark_panel.add_theme_stylebox_override("panel", wm_sb)
	add_child(_watermark_panel)

	var wm_vb := VBoxContainer.new()
	wm_vb.add_theme_constant_override("separation", 4)
	_watermark_panel.add_child(wm_vb)

	var wm_bar := _MiniRainbowStrip.new()
	wm_bar.custom_minimum_size = Vector2(0, 2)
	wm_vb.add_child(wm_bar)

	var wm_pad := MarginContainer.new()
	wm_pad.add_theme_constant_override("margin_left", 10)
	wm_pad.add_theme_constant_override("margin_right", 10)
	wm_vb.add_child(wm_pad)

	_watermark_label = Label.new()
	_watermark_label.add_theme_font_size_override("font_size", 12)
	_watermark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_watermark_label.modulate = Color(0.92, 0.94, 0.90)
	wm_pad.add_child(_watermark_label)

	# Authentic CS:GO Panorama Top-Right Killfeed Plaques below Watermark
	_killfeed_box = VBoxContainer.new()
	_killfeed_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_killfeed_box.offset_right = -18
	_killfeed_box.offset_top = 48
	_killfeed_box.offset_left = -560
	_killfeed_box.offset_bottom = 260
	_killfeed_box.add_theme_constant_override("separation", 5)
	_killfeed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_killfeed_box)

	# GameSense Active Keybinds List (Center-Left)
	_keybinds_panel = PanelContainer.new()
	_keybinds_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_keybinds_panel.offset_left = 14
	_keybinds_panel.offset_top = -78
	_keybinds_panel.offset_right = 186
	var kb_sb := StyleBoxFlat.new()
	kb_sb.bg_color = Color(0.065, 0.065, 0.072, 0.86)
	kb_sb.border_color = Color(0.22, 0.22, 0.24, 0.9)
	kb_sb.set_border_width_all(1)
	kb_sb.content_margin_left = 0
	kb_sb.content_margin_right = 0
	kb_sb.content_margin_top = 0
	kb_sb.content_margin_bottom = 6
	_keybinds_panel.add_theme_stylebox_override("panel", kb_sb)
	add_child(_keybinds_panel)

	var kb_vb := VBoxContainer.new()
	kb_vb.add_theme_constant_override("separation", 4)
	_keybinds_panel.add_child(kb_vb)
	var kb_bar := _MiniRainbowStrip.new()
	kb_bar.custom_minimum_size = Vector2(0, 2)
	kb_vb.add_child(kb_bar)
	var kb_pad := MarginContainer.new()
	kb_pad.add_theme_constant_override("margin_left", 8)
	kb_pad.add_theme_constant_override("margin_right", 8)
	kb_vb.add_child(kb_pad)

	_keybinds_label = Label.new()
	_keybinds_label.add_theme_font_size_override("font_size", 11)
	_keybinds_label.modulate = Color(0.86, 0.88, 0.90)
	kb_pad.add_child(_keybinds_label)

	# Chat / KillSay strip above bottom-left HUD
	_chat_label = Label.new()
	_chat_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_label.offset_left = 20
	_chat_label.offset_bottom = -142
	_chat_label.offset_top = -205
	_chat_label.offset_right = 520
	_chat_label.add_theme_font_size_override("font_size", 12)
	_chat_label.modulate = Color(0.95, 0.88, 0.45)
	add_child(_chat_label)

	# Bottom-left Valve CS:GO Panorama Status Card ($ Money, HP, Armor, Velocity)
	var bl_card := PanelContainer.new()
	bl_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl_card.offset_left = 18
	bl_card.offset_bottom = -16
	bl_card.offset_top = -132
	bl_card.offset_right = 430
	bl_card.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.055, 0.082, 0.118, 0.82), Color(0.46, 0.82, 0.34, 0.85), 10))
	add_child(bl_card)

	var bl := VBoxContainer.new()
	bl.add_theme_constant_override("separation", 3)
	bl_card.add_child(bl)

	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 12)
	bl.add_child(money_row)

	_money_label = Label.new()
	_money_label.text = "$ 4000"
	_money_label.add_theme_font_size_override("font_size", 20)
	_money_label.modulate = Color(0.50, 0.88, 0.36)
	money_row.add_child(_money_label)

	_exploit_label = Label.new()
	_exploit_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exploit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_exploit_label.add_theme_font_size_override("font_size", 12)
	_exploit_label.modulate = Color(0.584, 0.78, 0.10)
	money_row.add_child(_exploit_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 12)
	bl.add_child(hp_row)

	_hp_label = Label.new()
	_hp_label.text = "+ 100"
	_hp_label.add_theme_font_size_override("font_size", 28)
	hp_row.add_child(_hp_label)

	_armor_icon_rect = TextureRect.new()
	_armor_icon_rect.texture = CsgoIcons.get_armor_icon(true, true)
	_armor_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_armor_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_armor_icon_rect.custom_minimum_size = Vector2(24, 24)
	hp_row.add_child(_armor_icon_rect)

	_armor_label = Label.new()
	_armor_label.text = "ARM 100 (K+H)"
	_armor_label.add_theme_font_size_override("font_size", 16)
	_armor_label.modulate = Color(0.55, 0.80, 1.0)
	hp_row.add_child(_armor_label)

	_speed_label = Label.new()
	_speed_label.text = "VEL 0 u/s  |  64 TICK"
	_speed_label.add_theme_font_size_override("font_size", 12)
	bl.add_child(_speed_label)

	# Bottom-right Valve CS:GO Panorama Weapon + SVG Icon + Ammo + 7 Inventory Slots Card
	var br_card := PanelContainer.new()
	br_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br_card.offset_right = -18
	br_card.offset_bottom = -16
	br_card.offset_left = -520
	br_card.offset_top = -134
	br_card.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.055, 0.082, 0.118, 0.82), Color(0.29, 0.62, 1.0, 0.85), 10))
	add_child(br_card)

	var br := VBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_END
	br.add_theme_constant_override("separation", 2)
	br_card.add_child(br)

	var w_hdr_row := HBoxContainer.new()
	w_hdr_row.alignment = BoxContainer.ALIGNMENT_END
	w_hdr_row.add_theme_constant_override("separation", 10)
	br.add_child(w_hdr_row)

	_weapon_icon_rect = TextureRect.new()
	_weapon_icon_rect.texture = CsgoIcons.get_weapon_icon("r8")
	_weapon_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon_icon_rect.custom_minimum_size = Vector2(72, 26)
	_weapon_icon_rect.modulate = Color(0.95, 0.98, 1.0, 0.92)
	w_hdr_row.add_child(_weapon_icon_rect)

	_weapon_label = Label.new()
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 15)
	_weapon_label.modulate = Color(0.86, 0.90, 0.96)
	w_hdr_row.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 30)
	br.add_child(_ammo_label)

	_slots_label = Label.new()
	_slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slots_label.add_theme_font_size_override("font_size", 11)
	_slots_label.modulate = Color(0.80, 0.85, 0.92)
	br.add_child(_slots_label)

	# Round Banner & Pause Hint
	_round_banner_lbl = Label.new()
	_round_banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_round_banner_lbl.offset_top = 115
	_round_banner_lbl.offset_left = -360
	_round_banner_lbl.offset_right = 360
	_round_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_banner_lbl.add_theme_font_size_override("font_size", 24)
	_round_banner_lbl.visible = false
	add_child(_round_banner_lbl)

	_streak_banner_lbl = Label.new()
	_streak_banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_streak_banner_lbl.offset_top = 152
	_streak_banner_lbl.offset_left = -320
	_streak_banner_lbl.offset_right = 320
	_streak_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak_banner_lbl.add_theme_font_size_override("font_size", 20)
	_streak_banner_lbl.visible = false
	add_child(_streak_banner_lbl)

	_spectator_panel = PanelContainer.new()
	_spectator_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spectator_panel.offset_left = -310
	_spectator_panel.offset_right = 310
	_spectator_panel.offset_bottom = -148
	_spectator_panel.offset_top = -188
	_spectator_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.055, 0.082, 0.118, 0.90), Color(1.0, 0.72, 0.24, 0.95), 8))
	_spectator_panel.visible = false
	add_child(_spectator_panel)

	_spectator_lbl = Label.new()
	_spectator_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectator_lbl.add_theme_font_size_override("font_size", 13)
	_spectator_lbl.modulate = Color(0.96, 0.94, 0.84)
	_spectator_panel.add_child(_spectator_lbl)

	_pause_banner = Label.new()
	_pause_banner.text = "CURSOR RELEASED — CLICK GAME WINDOW TO RESUME AIM"
	_pause_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pause_banner.offset_top = 74
	_pause_banner.offset_left = -280
	_pause_banner.offset_right = 280
	_pause_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_banner.add_theme_font_size_override("font_size", 14)
	_pause_banner.modulate = Color(1.0, 0.86, 0.3)
	_pause_banner.visible = false
	add_child(_pause_banner)

	_build_scoreboard_ui()
	_build_buy_menu_ui()
	_build_match_end_ui()


func _build_scoreboard_ui() -> void:
	_scoreboard_panel = PanelContainer.new()
	_scoreboard_panel.set_anchors_preset(Control.PRESET_CENTER)
	_scoreboard_panel.offset_left = -350
	_scoreboard_panel.offset_right = 350
	_scoreboard_panel.offset_top = -220
	_scoreboard_panel.offset_bottom = 220
	_scoreboard_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.05, 0.075, 0.11, 0.94), Color(0.29, 0.62, 1.0, 0.95), 14))
	_scoreboard_panel.visible = false
	add_child(_scoreboard_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_scoreboard_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)
	var sb_map_ic := TextureRect.new()
	sb_map_ic.texture = CsgoIcons.get_map_icon("de_dust2")
	sb_map_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sb_map_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sb_map_ic.custom_minimum_size = Vector2(24, 24)
	hdr.add_child(sb_map_ic)
	var title := Label.new()
	title.text = "CS:GO MATCH SCOREBOARD  |  DE_DUST2"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.modulate = Color(0.95, 0.86, 0.42)
	hdr.add_child(title)
	for col_t in ["WEAPON", "K", "D", "MVP", "SCORE"]:
		var cl := Label.new()
		cl.text = col_t
		cl.custom_minimum_size = Vector2(58, 0)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cl.add_theme_font_size_override("font_size", 12)
		hdr.add_child(cl)

	vb.add_child(HSeparator.new())
	_scoreboard_rows_box = VBoxContainer.new()
	_scoreboard_rows_box.add_theme_constant_override("separation", 4)
	vb.add_child(_scoreboard_rows_box)


func _build_buy_menu_ui() -> void:
	_buy_panel = PanelContainer.new()
	_buy_panel.set_anchors_preset(Control.PRESET_CENTER)
	_buy_panel.offset_left = -360
	_buy_panel.offset_right = 360
	_buy_panel.offset_top = -245
	_buy_panel.offset_bottom = 245
	_buy_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.055, 0.082, 0.120, 0.96), Color(0.29, 0.62, 1.0, 0.95), 16))
	_buy_panel.visible = false
	add_child(_buy_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_buy_panel.add_child(vb)

	var top_hb := HBoxContainer.new()
	vb.add_child(top_hb)

	var hdr := Label.new()
	hdr.text = "BUY MENU  —  VALVE PANORAMA  [B]"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_font_size_override("font_size", 17)
	hdr.modulate = Color(0.92, 0.95, 1.0)
	top_hb.add_child(hdr)

	_buy_money_lbl = Label.new()
	_buy_money_lbl.text = "$ 4000"
	_buy_money_lbl.add_theme_font_size_override("font_size", 20)
	_buy_money_lbl.modulate = Color(0.50, 0.90, 0.38)
	top_hb.add_child(_buy_money_lbl)

	vb.add_child(HSeparator.new())

	# 3 CS:GO Buy Columns: Pistols | Rifles & Snipers | Gear
	var cols_hb := HBoxContainer.new()
	cols_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols_hb.add_theme_constant_override("separation", 12)
	vb.add_child(cols_hb)

	var pistols_vb := _make_buy_column(cols_hb, "1. PISTOLS")
	var rifles_vb := _make_buy_column(cols_hb, "2. RIFLES & SNIPERS")
	var gear_vb := _make_buy_column(cols_hb, "3. GEAR")

	for wid in ["deagle", "r8"]:
		_add_buy_weapon_btn(pistols_vb, wid)
	for wid in ["ak47", "ssg08", "awp", "scar20"]:
		_add_buy_weapon_btn(rifles_vb, wid)

	_buy_kevlar_btn = _make_panorama_btn("Kevlar Vest   —   $650", CsgoIcons.get_weapon_icon("armor"))
	_buy_kevlar_btn.pressed.connect(func(): _handle_armor_purchase(false))
	gear_vb.add_child(_buy_kevlar_btn)

	_buy_helmet_btn = _make_panorama_btn("Kevlar + Helmet   —   $1000", CsgoIcons.get_weapon_icon("armor_helmet"))
	_buy_helmet_btn.pressed.connect(func(): _handle_armor_purchase(true))
	gear_vb.add_child(_buy_helmet_btn)

	var eco_tip := Label.new()
	eco_tip.text = "Economy:\n• Kill: +$300 (Knife +$1500)\n• Round Win: +$3250\n• Round Loss: +$1900..+$3400"
	eco_tip.add_theme_font_size_override("font_size", 11)
	eco_tip.modulate = Color(0.66, 0.74, 0.84)
	gear_vb.add_child(eco_tip)

	_buy_feedback_lbl = Label.new()
	_buy_feedback_lbl.text = "Select weapon or gear — owned items equip for free."
	_buy_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_buy_feedback_lbl.modulate = Color(0.76, 0.84, 0.92)
	vb.add_child(_buy_feedback_lbl)

	vb.add_child(HSeparator.new())
	var hb_nav := HBoxContainer.new()
	hb_nav.add_theme_constant_override("separation", 10)
	vb.add_child(hb_nav)

	var menu_btn := _make_panorama_btn("EXIT TO MAIN MENU")
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_btn.pressed.connect(func():
		if _menu_cb.is_valid():
			_menu_cb.call()
	)
	hb_nav.add_child(menu_btn)

	var close_btn := _make_panorama_btn("RESUME MATCH [B]")
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.modulate = Color(0.55, 0.95, 0.60)
	close_btn.pressed.connect(toggle_buy_menu)
	hb_nav.add_child(close_btn)


func _make_buy_column(parent: Control, heading: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.08, 0.115, 0.165, 0.90), Color(0, 0, 0, 0), 10))
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)
	var lbl := Label.new()
	lbl.text = heading
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = Color(0.45, 0.76, 1.0)
	vb.add_child(lbl)
	return vb


func _make_panorama_btn(text: String, icon_tex: Texture2D = null) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 40)
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if icon_tex != null else HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_font_size_override("font_size", 12)
	if icon_tex != null:
		btn.icon = icon_tex
		btn.expand_icon = true
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.11, 0.16, 0.22, 0.92)
	sb_n.border_color = Color(0.24, 0.34, 0.46, 0.90)
	sb_n.set_border_width_all(1)
	sb_n.content_margin_left = 10
	sb_n.content_margin_right = 10
	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.16, 0.24, 0.34, 0.98)
	sb_h.border_color = Color(0.32, 0.68, 1.0, 1.0)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	return btn


func _add_buy_weapon_btn(parent: Control, wid: String) -> void:
	var w := WeaponData.get_weapon(wid)
	var btn := _make_panorama_btn("%s   —   $%d" % [String(w["name"]), int(w.get("price", 0))], CsgoIcons.get_weapon_icon(wid))
	btn.pressed.connect(func(): _handle_weapon_purchase(wid))
	parent.add_child(btn)
	_buy_weapon_buttons[wid] = btn


func _handle_weapon_purchase(wid: String) -> void:
	if not _buy_cb.is_valid():
		return
	var res = _buy_cb.call(wid)
	if res is Dictionary:
		var ok := bool(res.get("ok", false))
		var reason := String(res.get("reason", ""))
		_buy_feedback_lbl.text = reason
		_buy_feedback_lbl.modulate = Color(0.45, 0.95, 0.52) if ok else Color(1.0, 0.40, 0.38)
		_refresh_buy_menu_state()
		if ok:
			toggle_buy_menu()
	else:
		toggle_buy_menu()


func _handle_armor_purchase(with_helmet: bool) -> void:
	if not _armor_cb.is_valid():
		return
	var res = _armor_cb.call(with_helmet)
	if res is Dictionary:
		var ok := bool(res.get("ok", false))
		var reason := String(res.get("reason", ""))
		_buy_feedback_lbl.text = reason
		_buy_feedback_lbl.modulate = Color(0.45, 0.95, 0.52) if ok else Color(1.0, 0.40, 0.38)
		_refresh_buy_menu_state()
		if ok:
			toggle_buy_menu()
	else:
		toggle_buy_menu()


func _build_match_end_ui() -> void:
	_match_end_panel = PanelContainer.new()
	_match_end_panel.set_anchors_preset(Control.PRESET_CENTER)
	_match_end_panel.offset_left = -300
	_match_end_panel.offset_right = 300
	_match_end_panel.offset_top = -155
	_match_end_panel.offset_bottom = 155
	_match_end_panel.add_theme_stylebox_override("panel", _make_panorama_box(Color(0.05, 0.08, 0.12, 0.96), Color(0.29, 0.62, 1.0, 0.98), 18))
	_match_end_panel.visible = false
	add_child(_match_end_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	_match_end_panel.add_child(vb)

	_match_title_lbl = Label.new()
	_match_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_title_lbl.add_theme_font_size_override("font_size", 32)
	vb.add_child(_match_title_lbl)

	_match_summary_lbl = Label.new()
	_match_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_summary_lbl.add_theme_font_size_override("font_size", 16)
	vb.add_child(_match_summary_lbl)

	var elo_row := HBoxContainer.new()
	elo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	elo_row.add_theme_constant_override("separation", 12)
	vb.add_child(elo_row)

	_match_rank_icon = TextureRect.new()
	_match_rank_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_match_rank_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_match_rank_icon.custom_minimum_size = Vector2(84, 34)
	_match_rank_icon.visible = false
	elo_row.add_child(_match_rank_icon)

	_match_elo_lbl = Label.new()
	_match_elo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_elo_lbl.add_theme_font_size_override("font_size", 16)
	_match_elo_lbl.modulate = Color(1.0, 0.86, 0.35)
	elo_row.add_child(_match_elo_lbl)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)

	var replay_btn := _make_panorama_btn("PLAY AGAIN")
	replay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replay_btn.custom_minimum_size = Vector2(0, 40)
	replay_btn.modulate = Color(0.45, 0.95, 0.55)
	replay_btn.pressed.connect(func():
		if _replay_cb.is_valid():
			_replay_cb.call()
	)
	hb.add_child(replay_btn)

	var mm_btn := _make_panorama_btn("MAIN MENU")
	mm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mm_btn.custom_minimum_size = Vector2(0, 40)
	mm_btn.pressed.connect(func():
		if _menu_cb.is_valid():
			_menu_cb.call()
	)
	hb.add_child(mm_btn)


class _MiniRainbowStrip extends Control:
	var _phase: float = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_phase = fmod(_phase + delta * 0.25, 1.0)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0 or h <= 0.5:
			return
		var segs := 20
		var seg_w := w / float(segs)
		for i in range(segs):
			var t := fmod((float(i) / float(segs)) + _phase, 1.0)
			var col: Color
			if t < 0.333:
				col = Color(0.22, 0.82, 0.96).lerp(Color(0.84, 0.24, 0.78), t * 3.0)
			elif t < 0.666:
				col = Color(0.84, 0.24, 0.78).lerp(Color(0.78, 0.92, 0.18), (t - 0.333) * 3.0)
			else:
				col = Color(0.78, 0.92, 0.18).lerp(Color(0.22, 0.82, 0.96), (t - 0.666) * 3.0)
			draw_rect(Rect2(float(i) * seg_w, 0.0, seg_w + 1.0, h), col, true)


class _RadarDraw extends Control:
	var _player: Node3D = null
	var _bots: Array = []
	var _map_id: String = "de_dust2"
	var _radar_tex: Texture2D = null
	var _radar_lower_tex: Texture2D = null
	var _pos_x: float = -2476.0
	var _pos_y: float = 3239.0
	var _ov_scale: float = 4.4
	var _lower_z: float = -9999.0

	func set_map(map_id: String, cfg: Dictionary) -> void:
		_map_id = map_id
		_radar_tex = CsgoIcons.get_radar_texture(map_id, false)
		_radar_lower_tex = CsgoIcons.get_radar_texture(map_id, true) if map_id == "de_nuke" else null
		if cfg.has("pos_x"):
			_pos_x = float(cfg["pos_x"])
			_pos_y = float(cfg["pos_y"])
			_ov_scale = maxf(float(cfg.get("scale", 5.0)), 1.0)
			_lower_z = float(cfg.get("lower_z", -9999.0))
		else:
			_pos_x = -2476.0
			_pos_y = 3239.0
			_ov_scale = 4.4
			_lower_z = -9999.0
		queue_redraw()

	func _world_to_uv(wpos: Vector3) -> Vector2:
		# Exact Source Engine coordinates from Godot (40 HU/m) for all 4 native BSP maps (including HD de_dust2!)
		var sx := wpos.x * 40.0
		var sy := -wpos.z * 40.0
		var denom := _ov_scale * 1024.0
		return Vector2((sx - _pos_x) / denom, (_pos_y - sy) / denom)

	func update_actors(p: Node3D, bots: Array) -> void:
		_player = p
		_bots = bots
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.045, 0.068, 0.098, 0.88), true)
		var c := size * 0.5

		if _player == null or not is_instance_valid(_player):
			if _radar_tex != null:
				draw_texture_rect(_radar_tex, r, false, Color(1, 1, 1, 0.85))
			draw_rect(r, Color(0.29, 0.62, 0.95, 0.80), false, 1.5)
			return

		var p_pos := _player.global_position
		var p_yaw := float(_player.get("_yaw")) if _player.get("_yaw") != null else 0.0
		var p_team := String(_player.get("team")) if _player.get("team") != null else "T"

		var tex := _radar_tex
		if _radar_lower_tex != null and p_pos.y < _lower_z:
			tex = _radar_lower_tex

		if tex != null:
			# Draw zoomed, player-centered & yaw-rotated CS:GO radar texture cleanly inside radar box
			var p_uv := _world_to_uv(p_pos)
			var map_px := size.x * 2.15
			draw_set_transform(c, p_yaw, Vector2.ONE)
			var offset := -p_uv * map_px
			draw_texture_rect(tex, Rect2(offset, Vector2(map_px, map_px)), false, Color(0.92, 0.96, 1.0, 0.92))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_circle(c, size.x * 0.44, Color(0.14, 0.22, 0.30, 0.32))

		# FOV cone
		var cone := PackedVector2Array([c, c + Vector2(-24, -42), c + Vector2(24, -42)])
		draw_colored_polygon(cone, Color(0.35, 0.82, 1.0, 0.16))

		var px_per_m := (size.x * 2.15) * (40.0 / maxf(_ov_scale * 1024.0, 1.0))
		for b in _bots:
			if not is_instance_valid(b) or b.get("is_dead") == true:
				continue
			var b3d := b as Node3D
			if b3d == null:
				continue
			var rel := b3d.global_position - p_pos
			var rx := rel.x * cos(-p_yaw) - rel.z * sin(-p_yaw)
			var rz := rel.x * sin(-p_yaw) + rel.z * cos(-p_yaw)
			var pt := c + Vector2(rx, rz) * px_per_m
			pt.x = clampf(pt.x, 6.0, size.x - 6.0)
			pt.y = clampf(pt.y, 6.0, size.y - 6.0)
			var b_team := String(b.get("team")) if b.get("team") != null else "CT"
			var is_ally := (p_team != "FFA" and b_team == p_team)
			var col := Color(0.32, 0.76, 1.0) if is_ally else Color(1.0, 0.28, 0.28)
			draw_circle(pt, 4.2, Color(0, 0, 0, 0.88))
			draw_circle(pt, 2.9, col)

		draw_circle(c, 4.5, Color(0, 0, 0, 0.9))
		draw_circle(c, 3.2, Color(0.32, 0.96, 0.48))
		draw_rect(r, Color(0.29, 0.62, 0.95, 0.82), false, 1.5)


class _CrosshairDraw extends Control:
	var _hud: GameHUD

	func _init(hud: GameHUD) -> void:
		_hud = hud

	func _draw() -> void:
		var c := size * 0.5
		var wid := String(_hud._hud_state.get("weapon_id", "r8"))
		var is_sniper := (wid == "ssg08" or wid == "awp" or wid == "scar20")

		# Follow-Recoil Crosshair (CS:GO dynamic spray feedback!)
		var ch := c
		if CheatConfig.follow_recoil_crosshair and not CheatConfig.rcs_enabled and not is_sniper:
			var ap_pitch := float(_hud._hud_state.get("aim_punch_pitch", 0.0))
			var ap_yaw := float(_hud._hud_state.get("aim_punch_yaw", 0.0))
			var px_per_deg := size.y / maxf(CheatConfig.viewmodel_fov, 60.0)
			ch += Vector2(-ap_yaw * px_per_deg * 1.45, -ap_pitch * px_per_deg * 1.45)

		# Bug #5: Respect Force Sniper Crosshair when unscoped with snipers
		if not is_sniper or CheatConfig.noscope_crosshair:
			var inacc := float(_hud._hud_state.get("inaccuracy", 0.002))
			var gap := clampf(4.0 + inacc * 520.0, 3.0, 44.0)
			var length := 7.0 if is_sniper else 8.0
			var thick := 1.6 if is_sniper else 2.0
			var col := Color(0.584, 0.95, 0.12, 0.95) if is_sniper else Color(0.25, 1.0, 0.35, 0.92)
			if float(_hud._hud_state.get("cock_ratio", 0.0)) > 0.01:
				col = Color(1.0, 0.85, 0.2, 0.95)

			draw_line(ch + Vector2(-gap - length, 0), ch + Vector2(-gap, 0), col, thick)
			draw_line(ch + Vector2(gap, 0), ch + Vector2(gap + length, 0), col, thick)
			draw_line(ch + Vector2(0, -gap - length), ch + Vector2(0, -gap), col, thick)
			draw_line(ch + Vector2(0, gap), ch + Vector2(0, gap + length), col, thick)
			draw_rect(Rect2(ch - Vector2(1, 1), Vector2(2, 2)), col, true)

		if _hud._hitmarker_timer > 0.0:
			var hcol := Color(1.0, 0.25, 0.2, 0.95) if _hud._hitmarker_head else Color(1.0, 1.0, 1.0, 0.9)
			var d1 := 6.0
			var d2 := 13.0
			draw_line(c + Vector2(-d2, -d2), c + Vector2(-d1, -d1), hcol, 2.0)
			draw_line(c + Vector2(d2, -d2), c + Vector2(d1, -d1), hcol, 2.0)
			draw_line(c + Vector2(-d2, d2), c + Vector2(-d1, d1), hcol, 2.0)
			draw_line(c + Vector2(d2, d2), c + Vector2(d1, d1), hcol, 2.0)


class _ScopeOverlay extends Control:
	func _draw() -> void:
		var c := size * 0.5
		if CheatConfig.remove_scope_overlay:
			# Authentic GameSense No-Scope Overlay: full visibility with razor-sharp scope lines
			var line_dark := Color(0.0, 0.0, 0.0, 0.82)
			var line_glow := Color(CheatConfig.menu_accent.r, CheatConfig.menu_accent.g, CheatConfig.menu_accent.b, 0.35)
			draw_line(Vector2(0.0, c.y), Vector2(size.x, c.y), line_dark, 1.2)
			draw_line(Vector2(c.x, 0.0), Vector2(c.x, size.y), line_dark, 1.2)
			# Crisp center Skeet gradient accent ticks
			draw_line(Vector2(c.x - 18.0, c.y), Vector2(c.x + 18.0, c.y), line_glow, 1.0)
			draw_line(Vector2(c.x, c.y - 18.0), Vector2(c.x, c.y + 18.0), line_glow, 1.0)
			draw_rect(Rect2(c - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), CheatConfig.menu_accent, true)
			return

		# Classic CS:GO black scope mask when Remove Scope Overlay is OFF
		var radius := minf(size.x, size.y) * 0.43
		var black := Color(0.0, 0.0, 0.0, 0.98)

		draw_rect(Rect2(0, 0, c.x - radius, size.y), black, true)
		draw_rect(Rect2(c.x + radius, 0, size.x - (c.x + radius), size.y), black, true)
		draw_rect(Rect2(c.x - radius, 0, radius * 2.0, c.y - radius), black, true)
		draw_rect(Rect2(c.x - radius, c.y + radius, radius * 2.0, size.y - (c.y + radius)), black, true)
		draw_arc(c, radius * 1.18, 0.0, TAU, 96, black, radius * 0.36)

		draw_line(Vector2(c.x - radius, c.y), Vector2(c.x + radius, c.y), Color(0.05, 0.05, 0.05, 0.95), 1.5)
		draw_line(Vector2(c.x, c.y - radius), Vector2(c.x, c.y + radius), Color(0.05, 0.05, 0.05, 0.95), 1.5)
		for i in range(1, 5):
			var step := i * 32.0
			draw_line(Vector2(c.x - 5, c.y + step), Vector2(c.x + 5, c.y + step), Color(0.05, 0.05, 0.05, 0.9), 2.0)
			draw_line(Vector2(c.x + step, c.y - 4), Vector2(c.x + step, c.y + 4), Color(0.05, 0.05, 0.05, 0.9), 2.0)
			draw_line(Vector2(c.x - step, c.y - 4), Vector2(c.x - step, c.y + 4), Color(0.05, 0.05, 0.05, 0.9), 2.0)

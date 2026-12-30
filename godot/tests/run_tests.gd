extends SceneTree

## Headless Godot 4.7.2 verification suite (v7.0) for CS:GO Legacy 64-tick physics, ballistics,
## ELO System, 7-weapon roster, CharacterRig + Dual-Pass Chams, 4K PBR textures, FSR2,
## TacticalNav de_dust2 graph, BotAgent team AI, Game Modes (1v1/2v2/5v5/DM), and MainMenu/Main/TestRange.

var _failures: Array[String] = []
var _passed: int = 0


func _initialize() -> void:
	await _run_all()


func _run_all() -> void:
	print("=== CSGO Legacy Godot 4.7 Test Suite (v10.0 Real CS:GO Skeletal Animations + Viewmodels + Audio + Panorama) ===")
	_test_project_settings()
	_test_weapon_roster()
	_test_elo_system()
	_test_game_session()
	_test_movement_and_counterstrafe()
	_test_ballistics_and_signatures()
	_test_csgo_spray_and_spread()
	_test_wallbang_penetration()
	_test_pbr_textures()
	await _test_csgo_real_assets()
	_test_skins_and_noscope_config()
	_test_character_rig_and_chams()
	_test_tactical_nav_graph()
	_test_ragebot_math()
	await _test_main_menu_smoke()
	await _test_all_csgo_maps_and_panorama()
	await _test_dust2_scene_smoke()
	await _test_dust2_game_modes()
	await _test_unique_bot_profiles_and_vfx_cleanup()
	await _test_csgo_anim_graph()
	_test_per_bot_cheat_engines()
	await _test_smarter_hvh_bots_all_maps()
	await _test_csgo_killfeed_plaques()
	_test_map_culling_and_textures()
	await _test_range_scene_smoke()

	CsgoIcons.clear_cache()
	CsgoModels.clear_cache()
	for _i in range(6):
		await process_frame

	print("=== Result: %d passed, %d failed ===" % [_passed, _failures.size()])
	if not _failures.is_empty():
		for f in _failures:
			push_error("FAIL: " + f)
		quit(1)
	else:
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failures.append(msg)
		print("FAIL: " + msg)


func _test_project_settings() -> void:
	var tick := int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))
	var renderer := String(ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	var fsr_mode := int(ProjectSettings.get_setting("rendering/scaling_3d/mode"))
	var main_scn := String(ProjectSettings.get_setting("application/run/main_scene"))
	_assert(tick == 64, "Expected 64 tickrate, got %d" % tick)
	_assert(renderer == "forward_plus", "Expected forward_plus Vulkan renderer, got %s" % renderer)
	_assert(fsr_mode == 2, "Expected AMD FSR2 scaling_3d/mode=2, got %d" % fsr_mode)
	_assert(main_scn == "res://scenes/MainMenu.tscn", "Main scene launches CS:GO MainMenu.tscn")


func _test_weapon_roster() -> void:
	for id in ["r8", "ssg08", "awp", "deagle", "knife", "scar20", "ak47"]:
		var w := WeaponData.get_weapon(id)
		_assert(w["id"] == id, "Weapon %s exists" % id)
	_assert(int(WeaponData.get_weapon("r8")["clip_size"]) == 8, "R8 has 8 rounds")
	_assert(int(WeaponData.get_weapon("ssg08")["clip_size"]) == 10, "SSG08 has 10 rounds")
	_assert(int(WeaponData.get_weapon("awp")["clip_size"]) == 10, "AWP has 10 rounds")
	_assert(int(WeaponData.get_weapon("deagle")["clip_size"]) == 7, "Deagle has 7 rounds")
	_assert(int(WeaponData.get_weapon("scar20")["clip_size"]) == 20 and bool(WeaponData.get_weapon("scar20")["is_auto"]), "SCAR-20 has 20 rounds and full auto")
	_assert(int(WeaponData.get_weapon("ak47")["clip_size"]) == 30 and bool(WeaponData.get_weapon("ak47")["is_auto"]), "AK-47 has 30 rounds and full auto")


func _test_elo_system() -> void:
	EloSystem.reset_all()
	_assert(EloSystem.RANKS.size() == 18, "EloSystem defines all 18 CS:GO rank tiers")
	var r_start := EloSystem.get_rank_info(1000)
	_assert(String(r_start["name"]).contains("Gold Nova"), "1000 ELO maps to Gold Nova tier (got %s)" % String(r_start["name"]))
	var r_global := EloSystem.get_rank_info(2600)
	_assert(String(r_global["name"]) == "The Global Elite", "2600 ELO maps to The Global Elite")
	var win_res := EloSystem.record_match("duel_1v1", true, 12, 4, 5)
	_assert(int(win_res["delta"]) > 0 and int(win_res["new_elo"]) > 1000, "Winning a ranked 1v1 gains ELO (+%d)" % int(win_res["delta"]))
	var loss_res := EloSystem.record_match("duel_1v1", false, 3, 12, 0)
	_assert(int(loss_res["delta"]) < 0, "Losing a ranked 1v1 deducts ELO (%d)" % int(loss_res["delta"]))
	EloSystem.reset_all()


func _test_game_session() -> void:
	GameSession.configure_mode(GameSession.Mode.DUEL_1V1)
	_assert(GameSession.is_ranked() and GameSession.get_mode_key() == "duel_1v1", "1v1 Duel is ranked")
	GameSession.configure_mode(GameSession.Mode.WINGMAN_2V2)
	_assert(GameSession.is_ranked() and GameSession.get_mode_key() == "wingman_2v2", "2v2 Wingman is ranked")
	GameSession.configure_mode(GameSession.Mode.COMP_5V5)
	_assert(GameSession.is_ranked() and GameSession.get_mode_key() == "comp_5v5", "5v5 Competitive is ranked")
	GameSession.configure_mode(GameSession.Mode.DEATHMATCH)
	_assert(not GameSession.is_ranked(), "Deathmatch FFA is unranked")
	GameSession.configure_mode(GameSession.Mode.SANDBOX)
	_assert(GameSession.mode == GameSession.Mode.SANDBOX, "GameSession resets cleanly to SANDBOX")


func _test_movement_and_counterstrafe() -> void:
	var dt := CSGOMovement.TICK_DT
	var vel := Vector3.ZERO
	for _i in range(32):
		vel = CSGOMovement.step_velocity_hu(vel, Vector3(0, 0, 1), 250.0, true, false, dt)
	_assert(vel.z > 220.0 and vel.z <= 250.5, "Knife accelerates close to 250 u/s (got %.1f)" % vel.z)

	var v_friction := vel
	var v_counter := vel
	for _i in range(6):
		v_friction = CSGOMovement.step_velocity_hu(v_friction, Vector3.ZERO, 250.0, true, false, dt)
		v_counter = CSGOMovement.step_velocity_hu(v_counter, Vector3(0, 0, -1), 250.0, true, false, dt)
	_assert(v_counter.z < v_friction.z * 0.5, "Counter-strafe stops faster than friction")

	var v_jump := CSGOMovement.step_velocity_hu(Vector3.ZERO, Vector3.ZERO, 250.0, true, true, dt)
	_assert(absf(v_jump.y - CSGOMovement.JUMP_VELOCITY_HU) < 0.01, "Jump velocity matches CS:GO 301.993 HU/s")


func _test_ballistics_and_signatures() -> void:
	var r8 := WeaponData.get_weapon("r8")
	_assert(Ballistics.compute_inaccuracy(r8, 220.0, 0.0, true, false, false, 0.0, false) < 0.006, "R8 LMB accurate while moving")
	_assert(Ballistics.compute_inaccuracy(r8, 0.0, 0.0, true, false, false, 0.0, true) > 0.05, "R8 RMB fan has wide spread")
	_assert(Ballistics.compute_hitbox_damage(r8, "head", 600.0, true, true) >= 100, "R8 headshot kills through helmet")

	var scout := WeaponData.get_weapon("ssg08")
	var scout_ground := Ballistics.compute_inaccuracy(scout, 0.0, 0.0, true, false, true, 0.0, false)
	var scout_apex := Ballistics.compute_inaccuracy(scout, 120.0, 20.0, false, false, true, 0.0, false)
	var scout_fall := Ballistics.compute_inaccuracy(scout, 120.0, -200.0, false, false, true, 0.0, false)
	_assert(scout_ground < 0.002, "SSG08 pinpoint accurate when scoped & grounded (got %.4f)" % scout_ground)
	_assert(scout_apex > 0.08, "SSG08 has realistic heavy jump inaccuracy even at apex (got %.4f)" % scout_apex)
	_assert(scout_fall > 0.12, "SSG08 has even higher inaccuracy while falling (got %.4f)" % scout_fall)
	var jump_rng := RandomNumberGenerator.new()
	jump_rng.seed = 9001
	var angle_sum := 0.0
	for _s in range(50):
		var jdir := Ballistics.apply_csgo_spread_and_recoil(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), float(scout["base_spread"]), scout_apex, Vector2.ZERO, 1.0, jump_rng)
		angle_sum += acos(clampf(jdir.dot(Vector3(0, 0, -1)), -1.0, 1.0))
	var mean_jump_rad := angle_sum / 50.0
	_assert(mean_jump_rad > 0.045, "SSG08 jumping shots scatter widely off-center (mean=%.4f rad)" % mean_jump_rad)
	_assert(Ballistics.compute_hitbox_damage(scout, "head", 800.0, true, true) >= 100, "SSG08 headshot kills through helmet")

	var awp := WeaponData.get_weapon("awp")
	_assert(Ballistics.compute_hitbox_damage(awp, "chest", 1000.0, true, true) >= 100, "AWP chest kills through Kevlar")
	var awp_leg := Ballistics.compute_hitbox_damage(awp, "leg", 1000.0, true, true)
	_assert(awp_leg > 75 and awp_leg < 100, "AWP leg shot leaves target alive (%d dmg)" % awp_leg)

	var ak := WeaponData.get_weapon("ak47")
	_assert(Ballistics.compute_hitbox_damage(ak, "head", 600.0, true, true) >= 100, "AK-47 1-taps through helmet")

	var deagle := WeaponData.get_weapon("deagle")
	_assert(Ballistics.compute_hitbox_damage(deagle, "head", 500.0, true, true) >= 100, "Deagle 1-taps helmet")
	_assert(Ballistics.decay_fire_inaccuracy(0.05, deagle, true, 0.25) < Ballistics.decay_fire_inaccuracy(0.05, deagle, false, 0.25), "Deagle crouch recovery faster")


func _test_wallbang_penetration() -> void:
	var res_wood := Ballistics.compute_wallbang_attenuation(2.5, 6.4, 0.85, 0.008)
	_assert(res_wood["penetrated"] == true, "Penetrates Dust2 wood door")
	var res_wall := Ballistics.compute_wallbang_attenuation(2.5, 40.0, 0.20, 0.02)
	_assert(res_wall["penetrated"] == false, "Thick concrete blocks bullet")


func _test_pbr_textures() -> void:
	for key in ["sand_ground", "sandstone_wall", "wood_door", "crate", "weapon_steel", "weapon_awp_green", "weapon_scar_tan", "weapon_chrome", "weapon_rubber", "weapon_damascus", "glove_kevlar", "sleeve_tactical", "ct_uniform", "t_uniform"]:
		var mat := MaterialLibrary.get_mat(key)
		_assert(mat != null, "MaterialLibrary built %s" % key)
		_assert(mat.albedo_texture != null, "Material %s has albedo_texture" % key)
		_assert(mat.normal_enabled and mat.normal_texture != null, "Material %s has normal map" % key)
	_assert(MaterialLibrary.get_mat("weapon_chrome").uv1_triplanar, "Weapon materials use triplanar UV mapping")
	var d2_detail := MaterialLibrary.get_dust2_detail_maps()
	_assert(d2_detail.get("albedo") != null and d2_detail.get("normal") != null, "Dust2 4K micro-detail albedo & normal maps loaded")
	var sand_img := MaterialLibrary.get_mat("sand_ground").albedo_texture.get_image()
	_assert(sand_img != null and sand_img.get_width() >= 2048, "Dust2 textures upgraded to 4K (width=%d)" % (sand_img.get_width() if sand_img else 0))


func _test_skins_and_noscope_config() -> void:
	CheatConfig.reset_defaults()
	_assert(CheatConfig.remove_scope_overlay == true and CheatConfig.noscope_crosshair == true, "Bug #5: No-Scope Overlay & Sniper Crosshair enabled by default")
	CheatConfig.remove_scope_overlay = false
	_assert(not CheatConfig.remove_scope_overlay, "No-Scope Overlay toggles cleanly")
	for skin_id in ["dragon_lore", "fade", "asiimov", "hyper_beast", "printstream", "doppler_ruby", "doppler_sapphire", "crimson_web"]:
		var sm := MaterialLibrary.get_skin_material(skin_id, 0.05)
		_assert(sm != null, "Skin Changer builds material for %s" % skin_id)
	CheatConfig.apply_preset("Scout Jump")
	_assert(CheatConfig.air_duck and CheatConfig.min_damage >= 80.0, "GameSense preset Scout Jump applies settings")
	_assert(CheatConfig.save_config_slot("Slot 1 - Rage"), "GameSense config save works headlessly")
	CheatConfig.apply_preset("Legit")
	_assert(not CheatConfig.aimbot_enabled, "Legit preset disables ragebot")
	_assert(CheatConfig.load_config_slot("Slot 1 - Rage") and CheatConfig.aimbot_enabled, "GameSense config load restores saved slot")
	CheatConfig.reset_defaults()


func _test_character_rig_and_chams() -> void:
	var rig := CharacterRig.new()
	rig.build("CT", false)
	_assert(rig._weapon_models.size() == 7, "CharacterRig builds all 7 3D weapons")
	rig.set_weapon("scar20")
	_assert(rig._weapon_models["scar20"].visible and not rig._weapon_models["ak47"].visible, "CharacterRig switches active 3D weapon")
	CheatConfig.chams_enabled = true
	CheatConfig.chams_xqz = true
	for style in ["glow", "glass", "pearlescent", "metallic", "wireframe", "flat"]:
		CheatConfig.chams_style = style
		rig.sync_chams(true)
	_assert(rig._chams_xqz_mat != null and rig._chams_xqz_mat.next_pass == rig._chams_vis_mat, "CharacterRig dual-pass Visible+XQZ Chams wired cleanly")
	CheatConfig.reset_defaults()
	rig.free()


func _test_tactical_nav_graph() -> void:
	var parser: Object = ClassDB.instantiate(&"CsgoBspParser")
	_assert(parser != null, "C++ GDExtension CsgoBspParser class instantiates cleanly")
	if parser == null:
		return
	var os_path := ProjectSettings.globalize_path("res://assets/maps/de_dust2.csgomap")
	var ok_load: bool = bool(parser.call("load_map", os_path, "", ""))
	_assert(ok_load, "CsgoBspParser loads HD de_dust2.csgomap natively")
	var nav_areas: int = int(parser.call("nav_get_area_count"))
	_assert(nav_areas >= 900, "Full Valve de_dust2.nav loaded in C++ (%d areas)" % nav_areas)
	var nav := TacticalNav.new("de_dust2", false)
	var minfo: Dictionary = parser.call("get_map_info")
	nav.bind_bsp_parser(parser, minfo)
	_assert(nav.get_duel_arenas().size() >= 4, "TacticalNav provides 1v1 duel arenas from BSP/NAV")
	_assert(nav.get_dm_spawns().size() >= 10, "TacticalNav provides Deathmatch FFA spawns from BSP/NAV")
	var t_spawns := nav.get_t_spawns()
	var ct_spawns := nav.get_ct_spawns()
	_assert(t_spawns.size() >= 5 and ct_spawns.size() >= 5, "Real HD Dust2 BSP T (%d) and CT (%d) spawns parsed" % [t_spawns.size(), ct_spawns.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var path_pts := nav.find_path_positions(t_spawns[0], ct_spawns[0], rng)
	_assert(path_pts.size() >= 8, "C++ A* finds full T->CT nav path across HD Dust2 (%d waypoints)" % path_pts.size())
	var callout := nav.get_callout_at(t_spawns[0])
	_assert(not callout.is_empty(), "C++ NAV returns real Valve callout at T Spawn ('%s')" % callout)


func _test_main_menu_smoke() -> void:
	var packed := load("res://scenes/MainMenu.tscn") as PackedScene
	_assert(packed != null, "MainMenu.tscn loads cleanly")
	if packed == null:
		return
	var menu_scn := packed.instantiate()
	_assert(menu_scn is MainMenu, "MainMenu.tscn root is MainMenu")
	root.add_child(menu_scn)
	await process_frame
	await process_frame
	var mm := menu_scn as MainMenu
	mm._select_mode(GameSession.Mode.COMP_5V5)
	_assert(mm.get_selected_mode() == GameSession.Mode.COMP_5V5, "MainMenu mode selection updates to 5v5 Competitive")
	for page_id in ["HOME", "PLAY", "SKINS", "ELO", "GFX", "HVH", "HOME"]:
		mm.select_page(page_id, false)
		_assert(mm.get_active_page() == page_id, "Panorama MainMenu switches to page %s" % page_id)
	for mid in GameSession.MAP_ORDER:
		mm.select_map(mid, false)
		await process_frame
		_assert(mm.get_selected_map() == mid and GameSession.map_id == mid, "Panorama MainMenu switches live 3D BSP map to %s" % mid)
	mm.select_map("de_dust2", false)
	await process_frame
	menu_scn.queue_free()
	await process_frame


func _test_all_csgo_maps_and_panorama() -> void:
	# 1. Verify all 10 Panorama SVG icons, 5 Real CS:GO Radars, 4 Map Cards, Panorama Music & 4 Native .csgomap Maps
	for ikey in ["home", "play", "inventory", "stats", "settings", "hvh", "quit", "music", "check", "csgo_logo"]:
		_assert(CsgoIcons.get_panorama_icon(ikey) != null, "Panorama SVG icon loaded: %s" % ikey)
	_assert(ResourceLoader.exists(MainMenu.PANORAMA_MUSIC_PATH), "CS:GO Panorama mainmenu.mp3 exists")

	for mid in GameSession.MAP_ORDER:
		var info := GameSession.get_map_info(mid)
		var cmap_path := String(info.get("csgomap", ""))
		_assert(FileAccess.file_exists(cmap_path), "Native .csgomap exists for %s (%s)" % [mid, cmap_path])
		_assert(ResourceLoader.exists(String(info["ambient"])), "Map ambient OGG exists for %s" % mid)
		_assert(CsgoIcons.get_map_card(mid) != null, "Map preview card PNG loaded for %s" % mid)
		_assert(CsgoIcons.get_radar_texture(mid, false) != null, "Real CS:GO radar PNG loaded for %s" % mid)
		var p: Object = ClassDB.instantiate(&"CsgoBspParser")
		var cmap_os := ProjectSettings.globalize_path(cmap_path)
		_assert(p != null and bool(p.call("load_map", cmap_os, "", "")), "C++ CsgoBspParser loads %s" % mid)
		if p != null:
			var nb := int(p.call("get_mesh_bucket_count"))
			var nt := int(p.call("get_texture_count"))
			var na := int(p.call("nav_get_area_count"))
			var sky_faces: Array = p.call("get_skybox_faces")
			_assert(nb >= 50 and nt >= 80, "%s has rich BSP buckets (%d) and DXT textures (%d)" % [mid, nb, nt])
			_assert(na >= 800, "%s has full Valve NAV graph (%d areas)" % [mid, na])
			_assert(sky_faces.size() == 6, "%s has all 6 Skybox faces (%d)" % [mid, sky_faces.size()])
			# Verify real Valve surfaceproperties_cs.txt penetration_modifier diversity
			var pen_set: Dictionary = {}
			for bi in range(nb):
				var bdict: Dictionary = p.call("get_mesh_bucket", bi)
				var pm := snappedf(float(bdict.get("pen_mod", 0.5)), 0.05)
				pen_set[pm] = true
			_assert(pen_set.size() >= 4, "%s embeds distinct Valve surfaceprop penetration modifiers (%d values)" % [mid, pen_set.size()])
	_assert(CsgoIcons.get_radar_texture("de_nuke", true) != null, "Real CS:GO de_nuke lower-level radar PNG loaded")

	# 2. Verify Mirage, Nuke, Inferno instantiate cleanly with solid floor & bots inside Main.tscn
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed != null:
		for mid in ["de_mirage", "de_nuke", "de_inferno"]:
			GameSession.set_map(mid)
			GameSession.configure_mode(GameSession.Mode.DUEL_1V1)
			var scene := packed.instantiate()
			root.add_child(scene)
			await process_frame
			await physics_frame
			var world := scene as Dust2Map
			var geo := world.get_node_or_null("CsgoBspMap_" + mid)
			var bots := world.get_bots()
			_assert(geo != null, "Native C++ BSP %s instantiated inside Main.tscn" % mid)
			_assert(bots.size() == 1, "%s 1v1 Duel spawned opponent bot cleanly (got %d)" % [mid, bots.size()])
			var pl: PlayerController = null
			for ch in world.get_children():
				if ch is PlayerController:
					pl = ch as PlayerController
					break
			if pl != null:
				var sp := world.get_world_3d().direct_space_state
				var rq := PhysicsRayQueryParameters3D.create(pl.global_position + Vector3(0, 1.0, 0), pl.global_position - Vector3(0, 2.5, 0), 1)
				var rhit := sp.intersect_ray(rq)
				_assert(not rhit.is_empty(), "%s player spawn stands on solid BSP floor" % mid)
				if not rhit.is_empty() and rhit.collider is StaticBody3D:
					_assert((rhit.collider as StaticBody3D).has_meta("penetration_modifier"), "%s BSP floor collider carries Valve surfaceprop penetration metadata" % mid)
			scene.queue_free()
			await process_frame

	GameSession.set_map("de_dust2")
	GameSession.configure_mode(GameSession.Mode.SANDBOX)


func _test_dust2_scene_smoke() -> void:
	GameSession.set_map("de_dust2")
	GameSession.configure_mode(GameSession.Mode.SANDBOX)
	var packed := load("res://scenes/Main.tscn") as PackedScene
	_assert(packed != null, "Main.tscn (HD Dust2 BSP) loads cleanly")
	if packed == null:
		return

	var scene := packed.instantiate()
	_assert(scene is Dust2Map, "Main.tscn root is Dust2Map")
	root.add_child(scene)

	for _i in range(6):
		await process_frame
	await physics_frame

	var dust2 := scene as Dust2Map
	var bsp_root := dust2.get_node_or_null("CsgoBspMap_de_dust2")
	_assert(bsp_root != null, "Real HD de_dust2.csgomap instantiated as CsgoBspMap_de_dust2")
	var mstats := dust2.get_map_stats()
	_assert(int(mstats.get("nav_areas", 0)) >= 1000, "HD Dust2 has >=1000 Valve NAV areas (got %d)" % int(mstats.get("nav_areas", 0)))

	var bots := dust2.get_bots()
	_assert(bots.size() == 5, "Dust2 Sandbox spawned 5 smart bots (got %d)" % bots.size())

	var t_spawns := dust2._nav.get_t_spawns()
	var ct_spawns := dust2._nav.get_ct_spawns()
	var ct_center := Vector3.ZERO
	for sp in ct_spawns:
		ct_center += sp
	ct_center /= maxf(float(ct_spawns.size()), 1.0)
	var t_center := Vector3.ZERO
	for sp in t_spawns:
		t_center += sp
	t_center /= maxf(float(t_spawns.size()), 1.0)

	var ct_spawn_ok := true
	var bot_starts: Array[Vector3] = []
	for b in bots:
		bot_starts.append(b.global_position)
		if b.global_position.distance_to(ct_center) > 12.0:
			ct_spawn_ok = false
	_assert(ct_spawn_ok, "All 5 enemy bots spawn at real HD Dust2 CT Spawn when player is T")

	for _t in range(96):
		await physics_frame
	var total_moved := 0.0
	for i in range(bots.size()):
		total_moved += bots[i].global_position.distance_to(bot_starts[i])
	var avg_moved := total_moved / maxf(float(bots.size()), 1.0)
	_assert(avg_moved > 4.0, "Bots navigate smoothly across HD Dust2 using C++ NAV (avg %.2fm in 1.5s)" % avg_moved)

	var menu := dust2.get_cheat_menu()
	_assert(menu != null, "CheatMenu instantiated inside Dust2Map")
	if menu:
		_assert(not CheatConfig.menu_open, "CheatMenu starts closed")
		_assert(menu.get_active_tab() == "RAGEBOT", "CheatMenu starts on RAGEBOT tab")
		for tab_name in ["ANTI-AIM", "VISUALS", "WORLD & GFX", "MISC", "SKINS", "CONFIG", "RAGEBOT"]:
			menu.select_tab(tab_name)
			_assert(menu.get_active_tab() == tab_name, "GameSense CheatMenu switches to tab %s" % tab_name)
		menu.toggle_menu()
		_assert(CheatConfig.menu_open, "CheatMenu opens via toggle_menu()")
		menu.set_panel_position(Vector2(180.0, 64.0))
		var moved_pos := menu.get_panel_position()
		_assert(moved_pos.distance_to(Vector2(180.0, 64.0)) < 1.0, "Bug #2: GameSense menu moves freely to dragged position (got %s)" % str(moved_pos))
		menu.toggle_menu()
		_assert(not CheatConfig.menu_open, "CheatMenu closes via toggle_menu()")

	var player: PlayerController = null
	var hud_node: GameHUD = null
	for child in dust2.get_children():
		if child is PlayerController:
			player = child
		elif child is GameHUD:
			hud_node = child
	_assert(player != null, "PlayerController spawned on Dust2")
	_assert(hud_node != null, "GameHUD spawned on Dust2")

	if player:
		var space := dust2.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.0, 0), player.global_position - Vector3(0, 2.0, 0), 1)
		var hit := space.intersect_ray(q)
		_assert(not hit.is_empty(), "Player T Spawn sits on solid BSP floor in HD de_dust2.csgomap")

		# Bug #1: Verify AutoWall does NOT shoot across solid Dust2 buildings from T Spawn to CT Spawn!
		if not bots.is_empty():
			var awp_w := WeaponData.get_weapon("awp")
			var t_eye := t_spawns[0] + Vector3(0.0, 1.62, 0.0)
			var ct_head := ct_spawns[0] + Vector3(0.0, 1.62, 0.0)
			var sim_cross_map := Ragebot.simulate_shot_to_point(space, t_eye, ct_head, awp_w, bots[0], "head", true, true, true)
			_assert(not bool(sim_cross_map.get("hit", true)), "Bug #1: AutoWall blocked by solid HD Dust2 buildings (no map-wide wallbang)")

		# Bug #3: Verify CS:GO Money & Weapon Ownership Gating (not all weapons unlocked on spawn!)
		_assert(player.money == 4000, "Bug #3: Sandbox starts with $4000 (got $%d)" % player.money)
		_assert(player.has_weapon("knife") and not player.has_weapon("awp"), "Bug #3: Player does NOT spawn with unbought AWP")
		var before_wid := player._current_weapon_id
		player._try_equip_owned("awp")
		_assert(player._current_weapon_id == before_wid, "Bug #3: Key-equip rejects unowned AWP")
		var fail_buy := player.buy_weapon("awp")
		_assert(not bool(fail_buy.get("ok", true)) and player.money == 4000, "Bug #3: Buying $4750 AWP with $4000 fails without deducting money")
		player.add_money(1500)
		var ok_buy := player.buy_weapon("awp")
		_assert(bool(ok_buy.get("ok", false)) and player.has_weapon("awp") and player.money == 750, "Bug #3: Buying AWP deducts $4750 (rem $%d) and grants ownership" % player.money)
		player.armor = 0
		player.has_kevlar = false
		player.has_helmet = false
		var kev_buy := player.buy_armor(false)
		_assert(bool(kev_buy.get("ok", false)) and player.has_kevlar and not player.has_helmet and player.money == 100, "Bug #3: Buying Kevlar deducts $650 (rem $%d)" % player.money)
		player.add_money(400)
		var helm_buy := player.buy_armor(true)
		_assert(bool(helm_buy.get("ok", false)) and player.has_helmet and player.money == 150, "Bug #3: Upgrading Helmet deducts $350 (rem $%d)" % player.money)

		# Verify SCAR-20 and AK-47 equip cleanly via internal equip
		player._equip_weapon("scar20", false)
		_assert(player._current_weapon_id == "scar20", "Player equips SCAR-20 cleanly")
		player._equip_weapon("ak47", false)
		_assert(player._current_weapon_id == "ak47", "Player equips AK-47 cleanly")

	dust2._swap_player_spawn()
	var t_spawn_ok := player.position.distance_to(ct_center) < 12.0
	for b in bots:
		if b.global_position.distance_to(t_center) > 12.0:
			t_spawn_ok = false
	_assert(t_spawn_ok, "Team swap moves player to HD CT Spawn and bots to HD T Spawn")

	_assert(dust2.get_dust2_materials_count() >= 50, "HD Dust2 BSP built rich native PBR+Lightmap materials (%d)" % dust2.get_dust2_materials_count())
	var env := dust2.get_environment_ref()
	_assert(env != null and env.ssao_enabled and env.ssil_enabled and env.glow_enabled, "Vulkan Forward+ Environment enables SSAO, SSIL, and Glow")
	CheatConfig.sky_preset = "night_hvh"
	CheatConfig.nightmode_strength = 0.72
	await process_frame
	await process_frame
	_assert(env.fog_density > 0.005, "HvH Nightmode preset adjusts atmospheric fog & lighting")

	if player:
		CheatConfig.third_person = true
		CheatConfig.anti_aim_enabled = true
		CheatConfig.aa_at_targets = false
		CheatConfig.aa_freestanding = false
		CheatConfig.aa_pitch = "down"
		CheatConfig.aa_yaw = "backward"
		CheatConfig.aa_desync = true
		CheatConfig.aa_desync_amount = 48.0
		await physics_frame
		await physics_frame
		_assert(player.is_third_person_active(), "Third-Person activates when toggled")
		_assert(player.get_tp_root() != null and player.get_tp_root().visible, "Third-Person articulated character becomes visible")
		var desync_node := player.get_node_or_null("DesyncGhost") as Node3D
		_assert(desync_node != null and desync_node.visible, "Third-Person Desync Ghost renders when AA + Desync enabled")
		var aa := player.get_aa_state()
		_assert(absf(float(aa.get("pitch_deg", 0.0)) + 89.0) < 1.0 and absf(absf(float(aa.get("real_yaw_deg", 0.0))) - 180.0) < 1.0, "Anti-Aim Down+Backward angles applied to character")
		CheatConfig.third_person = false
		await physics_frame
		await physics_frame
		_assert(not player.is_third_person_active() and not player.get_tp_root().visible, "Restores First-Person camera cleanly")

	for style in ["glow", "pearlescent", "metallic", "wireframe", "flat"]:
		CheatConfig.chams_style = style
		CheatConfig.chams_enabled = true
		CheatConfig.chams_xqz = true
		await physics_frame
	CheatConfig.esp_box_style = "glow"
	CheatConfig.esp_skeleton = true
	CheatConfig.esp_head_dot = true
	CheatConfig.esp_oof_arrows = true
	CheatConfig.bots_hvh_enabled = true
	await physics_frame
	await process_frame

	if not bots.is_empty():
		var b := bots[0]
		b.hear_gunshot(Vector3(-11.2, 0.0, -5.0))
		b.apply_hit("head", 120, false)
		_assert(b.is_dead and b.hp == 0, "BotAgent dies on lethal head hit")
		b.respawn()
		_assert(not b.is_dead and b.hp == 100, "BotAgent respawns at 100 HP")

	CheatConfig.reset_defaults()
	scene.queue_free()
	await process_frame


func _test_dust2_game_modes() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		return

	var expected := [
		[GameSession.Mode.DUEL_1V1, 1, "DUEL_1V1"],
		[GameSession.Mode.WINGMAN_2V2, 3, "WINGMAN_2V2"],
		[GameSession.Mode.COMP_5V5, 9, "COMP_5V5"],
		[GameSession.Mode.DEATHMATCH, 9, "DEATHMATCH"],
	]
	for spec in expected:
		var m_id := int(spec[0])
		var want_bots := int(spec[1])
		var label := String(spec[2])
		GameSession.configure_mode(m_id)
		var scene := packed.instantiate()
		root.add_child(scene)
		await process_frame
		await physics_frame
		var d2 := scene as Dust2Map
		var bots := d2.get_bots()
		_assert(bots.size() == want_bots, "Mode %s spawns %d bots (got %d)" % [label, want_bots, bots.size()])
		if m_id == GameSession.Mode.COMP_5V5:
			var allies := 0
			var enemies := 0
			for b in bots:
				if b.team == "T":
					allies += 1
				elif b.team == "CT":
					enemies += 1
			_assert(allies == 4 and enemies == 5, "5v5 Comp has 4 allied bots + 5 enemy bots (got %d vs %d)" % [allies, enemies])
		elif m_id == GameSession.Mode.DEATHMATCH:
			_assert(bots[0].team == "FFA" and bots[0].is_enemy_of(bots[1]), "Deathmatch bots are FFA hostile to each other")
		scene.queue_free()
		await process_frame

	GameSession.configure_mode(GameSession.Mode.SANDBOX)


func _test_ragebot_math() -> void:
	var hc_static := Ragebot.compute_hitchance(0.002, 25.0, "head")
	var hc_running := Ragebot.compute_hitchance(0.035, 25.0, "head")
	_assert(hc_static > 85.0 and hc_running < 40.0, "Hitchance high when accurate (%.1f%%) and low while running (%.1f%%)" % [hc_static, hc_running])

	var strafe_dir := Ragebot.compute_autostrafe_wish_dir(Vector3(0.0, 0.0, -6.0), 0.0, Vector2.ZERO, 12.0, 0)
	_assert(absf(strafe_dir.dot(Vector3(0.0, 0.0, -1.0))) < 0.05 and strafe_dir.length() > 0.9, "Auto-Strafe generates pure perpendicular air wish vector")

	# Bug #4: Straight-Line Directional Auto-Strafe accelerates straight along W without drifting sideways!
	CheatConfig.autostrafe_mode = "directional"
	var vel_hu := Vector3(0.0, 200.0, -250.0)
	for tick in range(48):
		var wdir := Ragebot.compute_autostrafe_wish_dir(CSGOMovement.vec_hu_to_meters(vel_hu), 0.0, Vector2(0.0, -1.0), 0.0, tick)
		vel_hu = CSGOMovement.air_accelerate_hu(vel_hu, wdir, 250.0, CSGOMovement.SV_AIRACCELERATE, CSGOMovement.TICK_DT)
	var final_horiz_hu := Vector2(vel_hu.x, vel_hu.z).length()
	_assert(final_horiz_hu > 305.0, "Bug #4: Straight Auto-Strafe accelerates from 250 to >305 HU/s in air (got %.1f HU/s)" % final_horiz_hu)
	_assert(absf(vel_hu.x) < 18.0 and vel_hu.z < -300.0, "Bug #4: Straight Auto-Strafe keeps lateral drift near zero (vx=%.2f, vz=%.1f)" % [vel_hu.x, vel_hu.z])


func _test_range_scene_smoke() -> void:
	var packed := load("res://scenes/TestRange.tscn") as PackedScene
	_assert(packed != null, "TestRange.tscn loads cleanly")
	if packed == null:
		return

	var scene := packed.instantiate()
	_assert(scene is TestRangeWorld, "TestRange.tscn root is TestRangeWorld")
	root.add_child(scene)

	for _i in range(4):
		await process_frame
	await physics_frame

	var dummies: Array = []
	var door_dummy: TargetDummy = null
	for child in scene.get_children():
		if child is TargetDummy:
			dummies.append(child)
			if child.dummy_label == "Door Wallbang":
				door_dummy = child
	_assert(dummies.size() == 6, "TestRange spawned 6 target dummies (got %d)" % dummies.size())

	if door_dummy != null:
		var range_world := scene as TestRangeWorld
		var space: PhysicsDirectSpaceState3D = range_world.get_world_3d().direct_space_state
		var eye_front_of_door := Vector3(8.5, 1.6, -7.5)
		var awp := WeaponData.get_weapon("awp")
		var zones := {"head": true, "stomach": true, "chest": true, "leg": false}
		var scan_no_aw := Ragebot.scan_best_target(space, eye_front_of_door, Vector3(0.28, 0, -0.96).normalized(), awp, [door_dummy], false, 180.0, 20.0, zones)
		var scan_with_aw := Ragebot.scan_best_target(space, eye_front_of_door, Vector3(0.28, 0, -0.96).normalized(), awp, [door_dummy], true, 180.0, 20.0, zones)
		_assert(not bool(scan_no_aw.get("found", false)), "Ragebot skips Door Wallbang dummy when Auto Wall is OFF")
		_assert(bool(scan_with_aw.get("found", false)) and bool(scan_with_aw.get("wallbanged", false)), "Ragebot penetrates wood door when Auto Wall is ON (dmg=%d)" % int(scan_with_aw.get("damage", 0)))

	scene.queue_free()
	await process_frame


func _test_csgo_spray_and_spread() -> void:
	var ak := WeaponData.get_weapon("ak47")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var k0 := Ballistics.get_recoil_kick(ak, 0, false, false, rng)
	var k4 := Ballistics.get_recoil_kick(ak, 4, false, false, rng)
	var k10 := Ballistics.get_recoil_kick(ak, 10, false, false, rng)
	var k18 := Ballistics.get_recoil_kick(ak, 18, false, false, rng)
	_assert(k0.x > 0.5 and k4.x > 0.8, "CS:GO AK-47 early spray shots climb vertically (k0=%.2f, k4=%.2f)" % [k0.x, k4.x])
	_assert(k10.y < -0.3 and k18.y > 0.3, "CS:GO AK-47 mid/late spray swings horizontally in T-pattern (k10.y=%.2f, k18.y=%.2f)" % [k10.y, k18.y])

	var fwd := Vector3(0.0, 0.0, -1.0)
	var right := Vector3(1.0, 0.0, 0.0)
	var up := Vector3(0.0, 1.0, 0.0)
	var punch := Vector2(3.2, 0.0)
	var dir_no_rcs := Ballistics.apply_csgo_spread_and_recoil(fwd, right, up, 0.001, 0.002, punch, 0.0, rng)
	var dir_full_rcs := Ballistics.apply_csgo_spread_and_recoil(fwd, right, up, 0.001, 0.002, punch, 1.0, rng)
	_assert(dir_no_rcs.y > 0.08, "CS:GO weapon_recoil_scale=2.0 shifts bullets up when RCS=0 (y=%.3f)" % dir_no_rcs.y)
	_assert(absf(dir_full_rcs.y) < 0.02, "RCS=100%% compensates aim_punch cleanly (y=%.3f)" % dir_full_rcs.y)

	var p := Vector2(3.5, -1.2)
	var pv := Vector2(8.0, -3.0)
	for _t in range(45):
		var step := Ballistics.step_aim_punch(p, pv, CSGOMovement.TICK_DT)
		p = step[0]
		pv = step[1]
	_assert(p.length() < 0.25, "CS:GO spring-damped aim_punch decays back toward zero (len=%.3f)" % p.length())

	var inacc_stand := Ballistics.compute_inaccuracy(ak, 0.0, 0.0, true, false, false, 0.0, false, 0.0)
	var inacc_land := Ballistics.compute_inaccuracy(ak, 0.0, 0.0, true, false, false, 0.0, false, 0.030)
	var inacc_run := Ballistics.compute_inaccuracy(ak, 215.0, 0.0, true, false, false, 0.0, false, 0.0)
	_assert(inacc_land > inacc_stand + 0.02, "CS:GO landing inaccuracy adds spread penalty (stand=%.4f, land=%.4f)" % [inacc_stand, inacc_land])
	_assert(inacc_run > inacc_stand * 8.0, "CS:GO AK-47 running inaccuracy spikes strongly (stand=%.4f, run=%.4f)" % [inacc_stand, inacc_run])


func _test_unique_bot_profiles_and_vfx_cleanup() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		return

	# Verify 5v5 bots all have 9 completely unique HvH cheat configs!
	GameSession.configure_mode(GameSession.Mode.COMP_5V5)
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await physics_frame

	var d2 := scene as Dust2Map
	var bots := d2.get_bots()
	var seen_tags: Dictionary = {}
	var seen_aa: Dictionary = {}
	for b in bots:
		seen_tags[b.cheat_tag] = true
		seen_aa[String(b.hvh_profile.get("aa_yaw", "")) + "_" + String(b.hvh_profile.get("aa_pitch", ""))] = true
		b.freeze_timer = 0.0
		b.round_urgent = true
	_assert(seen_tags.size() == bots.size(), "All %d bots in 5v5 have unique HvH cheat configs (unique=%d)" % [bots.size(), seen_tags.size()])
	_assert(seen_aa.size() >= 4, "Bots use diverse Anti-Aim styles across the match (unique AA=%d)" % seen_aa.size())

	# Verify active hunting & anti-stuck movement over 96 ticks (~1.5s)
	var start_positions: Array[Vector3] = []
	for b in bots:
		start_positions.append(b.global_position)
	for _tick in range(96):
		await physics_frame
	var active_movers := 0
	for i in range(bots.size()):
		if is_instance_valid(bots[i]) and bots[i].global_position.distance_to(start_positions[i]) > 2.5:
			active_movers += 1
	_assert(active_movers >= 7, "Bots actively push & hunt instead of stalling (movers=%d/%d)" % [active_movers, bots.size()])

	# Stress-test VFX decals/shells/sparks eviction & early scene free (0 freed-lambda errors!)
	var fx := Node3D.new()
	scene.add_child(fx)
	for i in range(48):
		BulletTracer.spawn_impact(fx, Vector3(float(i) * 0.2, 1.0, 0.0), Vector3.UP, i % 3 == 0, false, i % 6 == 0)
		BulletTracer.spawn_shell_casing(fx, Vector3(0.0, 1.5, 0.0), Vector3.RIGHT, Vector3.UP)
	BulletTracer.spawn_hit_matrix(fx, Vector3(0.0, 0.0, 0.0), Color.CYAN)
	await process_frame
	fx.queue_free()
	scene.queue_free()
	for _f in range(4):
		await process_frame
	GameSession.configure_mode(GameSession.Mode.SANDBOX)


func _test_csgo_real_assets() -> void:
	var sfx := SfxSynth.new()
	root.add_child(sfx)
	await process_frame
	var wav_cnt := sfx.get_real_wav_count()
	_assert(wav_cnt >= 70, "SfxSynth loaded real CS:GO WAV assets (loaded=%d)" % wav_cnt)
	sfx.play("ak47")
	sfx.play_draw("awp")
	sfx.play_reload_start("deagle")
	sfx.play_reload_finish("deagle")
	sfx.play_round_radio("CT", true)
	sfx.play_death()
	sfx.queue_free()
	await process_frame

	for wid in ["ak47", "awp", "ssg08", "scar20", "deagle", "r8", "knife", "armor", "armor_helmet"]:
		_assert(CsgoIcons.get_weapon_icon(wid) != null, "CS:GO Panorama SVG loaded for %s" % wid)
	for tier in range(18):
		_assert(CsgoIcons.get_skillgroup_icon(tier) != null, "CS:GO SkillGroup PNG loaded for tier %d" % (tier + 1))
	for mkey in ["de_dust2", "competitive", "deathmatch"]:
		_assert(CsgoIcons.get_map_icon(mkey) != null, "CS:GO Map/Mode PNG loaded for %s" % mkey)

	# Authentic CS:GO Animated First-Person Viewmodels (v_*.glb with CS:GO Gloves & Skeleton3D/AnimationPlayer)
	var vm := ViewmodelRig.new()
	root.add_child(vm)
	await process_frame
	for wid in ["ak47", "awp", "ssg08", "scar20", "deagle", "r8", "knife"]:
		_assert(vm.is_using_csgo_model(wid), "ViewmodelRig mounted real CS:GO 3D GLB for %s" % wid)
		_assert(vm.is_using_animated_viewmodel(wid), "ViewmodelRig mounted real animated CS:GO v_%s.glb" % wid)
		var anims := vm.get_viewmodel_animations(wid)
		_assert("idle" in anims and "draw" in anims and "fire" in anims and "inspect" in anims,
			"v_%s.glb has core animations (idle/draw/fire/inspect): %s" % [wid, str(anims)])
		if wid != "knife":
			_assert("reload" in anims, "v_%s.glb has reload animation" % wid)
		if wid == "r8":
			_assert("prepare" in anims and "alt_fire" in anims, "v_r8.glb has prepare + alt_fire animations")
		if wid == "knife":
			_assert("alt_fire" in anims, "v_knife.glb has alt_fire animation")

		vm.set_weapon(wid)
		_assert(vm.get_current_anim_name() == "draw", "set_weapon(%s) plays draw animation" % wid)
		vm.trigger_fire_kick(1.0, wid == "knife", wid == "r8")
		var expected_fire := "alt_fire" if (wid == "r8" or wid == "knife") else "fire"
		_assert(vm.get_current_anim_name() == expected_fire, "%s fire plays %s animation" % [wid, expected_fire])
		if wid != "knife":
			vm.trigger_reload(2.0)
			_assert(vm.get_current_anim_name() == "reload", "%s trigger_reload plays reload animation" % wid)
			vm.update_rig(0.016, 0.0, true, false, false)
		vm.trigger_inspect()
		_assert(vm.get_current_anim_name() == "inspect", "%s trigger_inspect plays inspect animation" % wid)
		var mpos := vm.get_muzzle_world_position()
		_assert(mpos.is_finite() and mpos.z < -0.1, "v_%s.glb live muzzle BoneAttachment3D in front of camera (%s)" % [wid, str(mpos)])

		# Scrub every animation clip end-to-end and verify ZERO exploded/flying bones (< 2.1m from camera; AWP muzzle tip is 1.805m)
		var vrig: Dictionary = vm._vm_rigs[wid]
		var vap: AnimationPlayer = vrig["anim_player"]
		var vskel: Skeleton3D = vrig["skeleton"]
		var max_bone_dist := 0.0
		for clip_name in anims:
			var ares := vap.get_animation(clip_name)
			if ares == null:
				continue
			vap.play(clip_name, 0.0)
			vap.speed_scale = 0.0
			for si in range(9):
				var frac := float(si) / 8.0
				vap.seek(frac * ares.length, true)
				for bi in range(vskel.get_bone_count()):
					var bp := vskel.global_transform * vskel.get_bone_global_pose(bi).origin
					max_bone_dist = maxf(max_bone_dist, bp.length())
		vap.speed_scale = 1.0
		vap.play("idle", 0.0)
		_assert(max_bone_dist < 2.1, "v_%s.glb all animations keep bones bounded (<2.1m, max=%.3fm)" % [wid, max_bone_dist])

		if wid == "knife":
			vap.play("idle", 0.0)
			vap.seek(0.0, true)
			var rf_i := vskel.find_bone("v_weapon.Bip01_R_Forearm")
			var rt_i := vskel.find_bone("v_weapon.Bip01_R_ForeTwist")
			var rh_i := vskel.find_bone("v_weapon.Bip01_R_Hand")
			var lf_i := vskel.find_bone("v_weapon.Bip01_L_Forearm")
			var lt_i := vskel.find_bone("v_weapon.Bip01_L_ForeTwist")
			var lh_i := vskel.find_bone("v_weapon.Bip01_L_Hand")
			var rf_p := vskel.global_transform * vskel.get_bone_global_pose(rf_i).origin
			var rt_p := vskel.global_transform * vskel.get_bone_global_pose(rt_i).origin
			var rh_p := vskel.global_transform * vskel.get_bone_global_pose(rh_i).origin
			var lf_p := vskel.global_transform * vskel.get_bone_global_pose(lf_i).origin
			var lt_p := vskel.global_transform * vskel.get_bone_global_pose(lt_i).origin
			var lh_p := vskel.global_transform * vskel.get_bone_global_pose(lh_i).origin
			_assert(rf_p.distance_to(rt_p) < 0.01, "v_knife.glb R_ForeTwist synced to R_Forearm (d=%.4f)" % rf_p.distance_to(rt_p))
			_assert(lf_p.distance_to(lt_p) < 0.01, "v_knife.glb L_ForeTwist synced to L_Forearm (d=%.4f)" % lf_p.distance_to(lt_p))
			_assert(rh_p.z < rf_p.z - 0.12, "v_knife.glb right forearm reaches forward (elbow_z=%.3f hand_z=%.3f)" % [rf_p.z, rh_p.z])
			_assert(lh_p.z < lf_p.z - 0.12, "v_knife.glb left forearm reaches forward (elbow_z=%.3f hand_z=%.3f)" % [lf_p.z, lh_p.z])

	# Verify R8 prepare cocking animation scrubbing
	vm.set_weapon("r8")
	vm.set_cock_ratio(0.55)
	_assert(vm.get_current_anim_name() == "prepare", "R8 set_cock_ratio scrubs prepare animation")
	vm.set_cock_ratio(0.0)
	_assert(vm.get_current_anim_name() == "idle", "R8 release returns prepare to idle")

	# Verify 3D Skin Changer applies ONLY to WeaponMesh and preserves authentic CS:GO GloveMesh
	CheatConfig.weapon_skin = "dragon_lore"
	vm.sync_skins(true)
	var ak_root: Node3D = vm._weapon_roots["ak47"]
	var ak_meshes: Array[MeshInstance3D] = []
	CsgoModels.collect_meshes(ak_root, ak_meshes)
	var found_weapon_skinned := false
	var found_glove_preserved := false
	for mi in ak_meshes:
		var mn := String(mi.name).to_lower()
		if mn.contains("glove"):
			found_glove_preserved = (mi.material_override == null)
		else:
			found_weapon_skinned = (mi.material_override != null)
	_assert(found_weapon_skinned, "Skin Changer skins WeaponMesh on animated v_ak47.glb")
	_assert(found_glove_preserved, "Skin Changer preserves CS:GO GloveMesh on animated v_ak47.glb")
	CheatConfig.weapon_skin = "default"
	vm.sync_skins(true)
	vm.queue_free()
	await process_frame

	# Authentic CS:GO Skinned Skeletal Player Models (CT SAS + T Phoenix) + 10 Clips + Anti-Aim Pitch + ESP Bones
	for tm in ["CT", "T"]:
		var cr := CharacterRig.new()
		root.add_child(cr)
		cr.build(tm, false)
		await process_frame
		_assert(cr.uses_csgo_model, "CharacterRig mounted authentic CS:GO 3D player model for %s" % tm)
		_assert(cr.uses_skeletal_anim, "CharacterRig uses real Skeleton3D + AnimationPlayer for %s" % tm)
		_assert(cr._uses_csgo_weapons, "CharacterRig mounted all 7 authentic CS:GO world weapons for %s" % tm)
		var canims := cr.get_available_animations()
		for req_anim in ["idle", "run", "walk", "crouch_idle", "crouch_walk", "jump", "pistol_idle", "pistol_run", "knife_run", "death"]:
			_assert(req_anim in canims, "%s CharacterRig has '%s' skeletal animation" % [tm, req_anim])

		# Verify upright standing pose & real head height (1.45m..1.85m)
		cr.set_weapon("ak47")
		cr.set_weapon_skin("asiimov", 0.05)
		cr.update_pose(0.05, 0.0, true, false, 0.0)
		await process_frame
		_assert(cr.get_current_anim_name() == "idle", "%s standing rifle plays idle" % tm)
		var stand_head := cr.get_head_world_position()
		_assert(stand_head.y > 1.45 and stand_head.y < 1.85, "%s upright head_0 height valid (y=%.3f)" % [tm, stand_head.y])

		# Verify live ESP skeleton bone export
		var esp_pts := cr.get_skeleton_world_points()
		_assert(esp_pts.size() >= 15 and esp_pts.has("head") and esp_pts.has("pelvis") and esp_pts.has("l_foot"),
			"%s CharacterRig exports all 15 live ESP bone world points (count=%d)" % [tm, esp_pts.size()])

		# Verify BoneAttachment3D weapon mount counter-scale restores ~1.0m world scale
		if cr._weapon_mount != null:
			var w_scale := cr._weapon_mount.global_transform.basis.get_scale()
			_assert(absf(w_scale.x - 1.0) < 0.05 and absf(w_scale.y - 1.0) < 0.05,
				"%s weapon_hand_R BoneAttachment3D world weapon scale is ~1.0 (%s)" % [tm, str(w_scale)])

		# Verify locomotion, crouch, jump, pistol, knife, Anti-Aim pitch bending, and death transitions
		cr.update_pose(0.05, 4.8, true, false, 0.0)
		_assert(cr.get_current_anim_name() == "run", "%s rifle running plays run" % tm)
		cr.update_pose(0.05, 1.8, true, false, 0.0)
		_assert(cr.get_current_anim_name() == "walk", "%s rifle walking plays walk" % tm)
		cr.update_pose(0.05, 0.0, true, true, 0.0)
		_assert(cr.get_current_anim_name() == "crouch_idle", "%s crouching plays crouch_idle" % tm)
		for _step in range(4):
			cr.update_pose(0.05, 0.0, true, true, 0.0)
		var crouch_head := cr.get_head_world_position()
		_assert(crouch_head.y < stand_head.y - 0.25, "%s crouch lowers head_0 (stand=%.2f crouch=%.2f)" % [tm, stand_head.y, crouch_head.y])
		cr.update_pose(0.05, 1.5, true, true, 0.0)
		_assert(cr.get_current_anim_name() == "crouch_walk", "%s crouch moving plays crouch_walk" % tm)
		cr.update_pose(0.05, 4.0, false, false, 0.0)
		_assert(cr.get_current_anim_name() == "jump", "%s airborne plays jump" % tm)

		# Verify Anti-Aim Down (-89 deg) visibly bends head_0 forward/down vs settled neutral idle
		for _step in range(4):
			cr.update_pose(0.05, 0.0, true, false, 0.0)
		var neutral_head := cr.get_head_world_position()
		cr.update_pose(0.05, 0.0, true, false, deg_to_rad(-89.0))
		var aa_down_head := cr.get_head_world_position()
		_assert(aa_down_head.distance_to(neutral_head) > 0.10 and aa_down_head.y < neutral_head.y - 0.08,
			"%s Anti-Aim Down visibly bends skeleton head_0 (neutral=%s aa_down=%s)" % [tm, str(neutral_head), str(aa_down_head)])

		cr.set_weapon("deagle")
		cr.update_pose(0.05, 0.0, true, false, 0.0)
		_assert(cr.get_current_anim_name() == "pistol_idle", "%s pistol idle plays pistol_idle" % tm)
		cr.update_pose(0.05, 4.5, true, false, 0.0)
		_assert(cr.get_current_anim_name() == "pistol_run", "%s pistol running plays pistol_run" % tm)
		cr.set_weapon("knife")
		cr.update_pose(0.05, 5.2, true, false, 0.0)
		_assert(cr.get_current_anim_name() == "knife_run", "%s knife running plays knife_run" % tm)

		cr.trigger_death_side(1.0)
		cr.update_pose(0.15, 0.0, true, false, 0.0, 0.0, 0.0, true)
		_assert(cr.get_current_anim_name() == "death", "%s death plays death clip" % tm)
		cr.reset_death()
		_assert(cr.get_current_anim_name() == "idle", "%s reset_death restores idle clip" % tm)

		cr.flash_hit(true)
		cr.clear_flash()
		CheatConfig.chams_enabled = true
		CheatConfig.chams_xqz = true
		cr.sync_chams(true)
		CheatConfig.chams_enabled = false
		cr.sync_chams(true)
		cr.queue_free()
	await process_frame
	_assert(CsgoModels.get_loaded_count() == 16, "All 16 CS:GO 3D GLB scenes cached (7 world weapons + 7 animated viewmodels + CT SAS + T Phoenix, got %d)" % CsgoModels.get_loaded_count())


func _test_csgo_anim_graph() -> void:
	# Stage 2: Verify CSGOAnimGraph (CCSGOPlayerAnimState) on AnimationTree + SkeletonModifier3D + real WAVs
	var sfx := SfxSynth.new()
	root.add_child(sfx)
	await process_frame
	for pool_key in ["land_light", "land_heavy", "damage_flinch"]:
		_assert(sfx._variants.has(pool_key) and (sfx._variants[pool_key] as Array).size() >= 1,
			"Stage 2: SfxSynth loaded real CS:GO WAV pool '%s'" % pool_key)
	sfx.queue_free()

	var cr := CharacterRig.new()
	root.add_child(cr)
	cr.build("CT", false)
	await process_frame

	var ag := cr.get_anim_graph()
	_assert(ag != null, "Stage 2: CharacterRig mounts active CSGOAnimGraph")
	if ag != null:
		var dbg0 := ag.get_debug_state()
		_assert(bool(dbg0.get("has_anim_tree", false)) and ag._anim_tree.active, "Stage 2: CSGOAnimGraph runs native Godot 4.7 AnimationTree")
		_assert(bool(dbg0.get("has_modifier", false)) and ag._modifier is SkeletonModifier3D, "Stage 2: CSGOAnimGraph mounts SkeletonModifier3D overlay")

		# 1. Smooth duck_amount ramp (0 -> 1)
		cr.set_weapon("ak47")
		cr.update_pose(0.02, 0.0, true, false, 0.0, 0.0, 0.0, false, Vector3.ZERO, 0.0, false)
		var d0 := float(ag.get_debug_state().get("duck_amount", -1.0))
		for _i in range(12):
			cr.update_pose(0.02, 0.0, true, true, 0.0, 0.0, 0.0, false, Vector3.ZERO, 0.0, false)
		var d1 := float(ag.get_debug_state().get("duck_amount", 0.0))
		_assert(d0 < 0.15 and d1 > 0.75, "Stage 2: CSGOAnimGraph smoothly ramps duck_amount (%.2f -> %.2f)" % [d0, d1])

		# 2. LBY GoalFeetYaw lag (up to +-58 deg) when rotating eye yaw while standing still
		for _i in range(10):
			cr.update_pose(0.02, 0.0, true, false, 0.0, 0.0, 0.0, false, Vector3.ZERO, 0.0, false)
		cr.update_pose(0.016, 0.0, true, false, 0.0, 0.0, 0.0, false, Vector3.ZERO, deg_to_rad(45.0), false)
		var feet_delta_deg := absf(float(ag.get_debug_state().get("lby_delta_deg", 0.0)))
		_assert(feet_delta_deg > 18.0 and feet_delta_deg <= 59.0,
			"Stage 2: LBY GoalFeetYaw lags eye yaw within +-58 deg clamp (delta=%.1f deg)" % feet_delta_deg)

		# 3. Spring-damped landing compression dip on air -> ground transition
		for _i in range(18):
			cr.update_pose(0.02, 4.0, false, false, 0.0, 0.0, 0.0, false, Vector3(0.0, -5.5, -4.0), 0.0, false)
		cr.update_pose(0.02, 4.0, true, false, 0.0, 0.0, 0.0, false, Vector3(0.0, 0.0, -4.0), 0.0, false)
		cr.update_pose(0.02, 4.0, true, false, 0.0, 0.0, 0.0, false, Vector3(0.0, 0.0, -4.0), 0.0, false)
		var land_dip := float(ag.get_debug_state().get("land_dip", 0.0))
		_assert(land_dip > 0.02, "Stage 2: Landing shock spring creates visible crouch dip (land_dip=%.3f)" % land_dip)

		# 4. Upper-body fire / flinch / reload procedural triggers
		cr.trigger_fire_anim()
		cr.trigger_flinch_anim(true)
		var dbg_after := ag.get_debug_state()
		_assert(float(dbg_after.get("fire_recoil", 0.0)) > 0.5 and float(dbg_after.get("flinch", 0.0)) > 0.5,
			"Stage 2: Upper-body fire recoil & damage flinch layers trigger cleanly")

	cr.queue_free()
	await process_frame


func _test_per_bot_cheat_engines() -> void:
	# Stage 3: Verify 9 distinct per-cheat subclasses with genuine resolver, multipoint, and tier differences
	var ids: Array[String] = ["gamesense", "neverlose", "fatality", "primordial", "onetap", "pandora", "aimware", "nixware", "legendware"]
	var engines: Dictionary = {}
	for cid in ids:
		var eng: BotCheatEngine = BotCheatEngine.create_by_id(cid)
		_assert(eng != null and eng.cheat_id == cid, "Stage 3: BotCheatEngine.create_by_id('%s') returns valid subclass" % cid)
		engines[cid] = eng

	var gs: BotCheatEngine = engines["gamesense"]
	var nl: BotCheatEngine = engines["neverlose"]
	var aw: BotCheatEngine = engines["aimware"]
	var nx: BotCheatEngine = engines["nixware"]
	var lw: BotCheatEngine = engines["legendware"]

	_assert(gs.tier == "S" and nl.tier == "S" and (nx.tier == "C" or nx.tier == "C+") and lw.tier == "C",
		"Stage 3: Cheat skill tiers match HvH hierarchy (GS=%s NL=%s NX=%s LW=%s)" % [gs.tier, nl.tier, nx.tier, lw.tier])
	_assert(gs.get_multipoint_offsets("head").size() >= 3 and nl.get_multipoint_offsets("head").size() >= 3,
		"Stage 3: S-tier cheats scan multi-point head offsets (GS=%d NL=%d)" % [gs.get_multipoint_offsets("head").size(), nl.get_multipoint_offsets("head").size()])
	_assert(aw.get_multipoint_offsets("head").size() == 1 and nx.get_multipoint_offsets("head").size() == 1,
		"Stage 3: Budget/Legacy cheats scan single-point head only (AW=%d NX=%d)" % [aw.get_multipoint_offsets("head").size(), nx.get_multipoint_offsets("head").size()])
	_assert(gs.auto_peek and gs.fake_duck and not nx.auto_peek and not lw.fake_duck,
		"Stage 3: Feature gating differentiates S-tier (Auto-Peek + Fake-Duck) from C-tier cheats")

	# 400-trial seeded resolver simulation against 58-degree Desync AA
	var rng := RandomNumberGenerator.new()
	rng.seed = 42069
	var dummy_targets: Array[RefCounted] = [RefCounted.new(), RefCounted.new(), RefCounted.new(), RefCounted.new()]
	var gs_hits := 0
	var nl_hits := 0
	var nx_hits := 0
	var lw_hits := 0
	for i in range(400):
		var tgt: Object = dummy_targets[i % 4]
		var res_gs := gs.compute_resolver_hit_prob(tgt, true, 58.0, rng)
		var hit_gs := bool(res_gs.get("resolved", false))
		gs.record_shot_outcome(tgt, hit_gs)
		if hit_gs:
			gs_hits += 1

		var res_nl := nl.compute_resolver_hit_prob(tgt, true, 58.0, rng)
		var hit_nl := bool(res_nl.get("resolved", false))
		nl.record_shot_outcome(tgt, hit_nl)
		if hit_nl:
			nl_hits += 1

		var res_nx := nx.compute_resolver_hit_prob(tgt, true, 58.0, rng)
		var hit_nx := bool(res_nx.get("resolved", false))
		nx.record_shot_outcome(tgt, hit_nx)
		if hit_nx:
			nx_hits += 1

		var res_lw := lw.compute_resolver_hit_prob(tgt, true, 58.0, rng)
		var hit_lw := bool(res_lw.get("resolved", false))
		lw.record_shot_outcome(tgt, hit_lw)
		if hit_lw:
			lw_hits += 1

	_assert(gs_hits > nx_hits + 60 and nl_hits > lw_hits + 60,
		"Stage 3: S-tier resolvers decisively outperform C-tier vs 58 deg desync (GS=%d NL=%d vs NX=%d LW=%d / 400)" % [gs_hits, nl_hits, nx_hits, lw_hits])


func _test_smarter_hvh_bots_all_maps() -> void:
	# Stage 4: Verify bots actively navigate out of spawn on ALL 4 maps (no frozen spawn bots!) + round economy
	var packed := load("res://scenes/Main.tscn") as PackedScene
	if packed == null:
		return

	for mid in ["de_mirage", "de_nuke", "de_inferno"]:
		GameSession.set_map(mid)
		GameSession.configure_mode(GameSession.Mode.SANDBOX)
		var scene := packed.instantiate()
		root.add_child(scene)
		await process_frame
		await physics_frame

		var world := scene as Dust2Map
		var bots := world.get_bots()
		var starts: Array[Vector3] = []
		for b in bots:
			starts.append(b.global_position)
		for _t in range(72):
			await physics_frame
		var moved_sum := 0.0
		var movers := 0
		for i in range(bots.size()):
			var d := bots[i].global_position.distance_to(starts[i])
			moved_sum += d
			if d > 1.5:
				movers += 1
		var avg_d := moved_sum / maxf(float(bots.size()), 1.0)
		_assert(avg_d > 2.2 and movers >= 3,
			"Stage 4: Bots actively push out of spawn on %s via C++ NAV (avg=%.2fm, movers=%d/%d)" % [mid, avg_d, movers, bots.size()])

		# Verify round economy weapon selection on first bot
		if not bots.is_empty():
			var b0: BotAgent = bots[0]
			b0.choose_round_weapon(1)
			var r1_w := b0.weapon_id
			_assert(r1_w in ["deagle", "r8"], "Stage 4: Pistol round chooses sidearm (%s)" % r1_w)
			b0.choose_round_weapon(4)
			var r4_w := b0.weapon_id
			_assert(r4_w in ["ak47", "awp", "ssg08", "scar20"], "Stage 4: Buy round equips rifle/sniper (%s)" % r4_w)

		scene.queue_free()
		await process_frame

	GameSession.set_map("de_dust2")
	GameSession.configure_mode(GameSession.Mode.SANDBOX)


func _test_csgo_killfeed_plaques() -> void:
	# Stage 5: Verify CS:GO Panorama Top-Right Killfeed SVGs, plaques, 2px red local border, and smooth fade-out
	for kkey in ["headshot", "penetrate", "noscope", "inair", "smoke"]:
		_assert(CsgoIcons.get_killfeed_icon(kkey) != null, "Stage 5: Killfeed modifier SVG loaded: %s" % kkey)

	var hud := GameHUD.new()
	root.add_child(hud)
	await process_frame

	_assert(hud.get_killfeed_plaque_count() == 0, "Stage 5: Killfeed starts empty")

	# Push a local player kill with all modifiers -> must have red 2px border
	hud.push_kill_plaque("YOU", "T", "[nixware] Bot1", "CT", "awp", true, true, true, true, true)
	_assert(hud.get_killfeed_plaque_count() == 1, "Stage 5: Local kill creates top-right plaque")
	var info_local := hud.get_last_killfeed_plaque_info()
	_assert(bool(info_local.get("is_local_involved", false)) and int(info_local.get("border_width", 0)) == 2,
		"Stage 5: Local player kill plaque uses authentic 2px red highlight border")
	var mods: Array = info_local.get("modifiers", [])
	_assert("headshot" in mods and "penetrate" in mods and "noscope" in mods and "inair" in mods,
		"Stage 5: Killfeed plaque attaches headshot + penetrate + noscope + inair modifier icons")

	# Push a bot-vs-bot kill -> standard 1px border (no red highlight)
	hud.push_kill_plaque("[neverlose] BotA", "CT", "[aimware] BotB", "T", "scar20", false, true, false, false, false)
	_assert(hud.get_killfeed_plaque_count() == 2, "Stage 5: Bot-vs-bot kill appends 2nd plaque")
	var info_bot := hud.get_last_killfeed_plaque_info()
	_assert(not bool(info_bot.get("is_local_involved", true)) and int(info_bot.get("border_width", 0)) == 1,
		"Stage 5: Bot-vs-bot plaque uses standard 1px dark border")

	# Push 5 more plaques -> capped at KF_MAX_PLAQUES (5)
	for i in range(5):
		hud.push_kill_plaque("BotX", "T", "BotY", "CT", "ak47", true, false, false, false, false)
	_assert(hud.get_killfeed_plaque_count() == GameHUD.KF_MAX_PLAQUES,
		"Stage 5: Killfeed caps simultaneous plaques at %d (got %d)" % [GameHUD.KF_MAX_PLAQUES, hud.get_killfeed_plaque_count()])

	# Advance past lifetime -> all plaques fade out and clean up cleanly
	hud.step_killfeed_for_test(GameHUD.KF_LIFETIME + 0.5)
	_assert(hud.get_killfeed_plaque_count() == 0, "Stage 5: Killfeed plaques expire and free cleanly after lifetime")

	hud.queue_free()
	await process_frame


func _test_map_culling_and_textures() -> void:
	for mid in ["de_dust2", "de_mirage", "de_nuke", "de_inferno"]:
		var map_path := "res://assets/maps/%s.csgomap" % mid
		# Verify PCK-safe memory loading via FileAccess.get_file_as_bytes + load_csgomap_bytes
		var raw_bytes := FileAccess.get_file_as_bytes(map_path)
		var mem_parser: Object = ClassDB.instantiate(&"CsgoBspParser")
		_assert(mem_parser != null and not raw_bytes.is_empty() and bool(mem_parser.call("load_csgomap_bytes", raw_bytes)),
			"MapRender: %s loads from PackedByteArray via load_csgomap_bytes (PCK-safe)" % mid)

		var built := CsgoMapBuilder.build_map(map_path, "", true)
		_assert(bool(built.get("ok", false)), "MapRender: %s builds cleanly" % mid)
		var map_root: Node3D = built.get("root", null) as Node3D
		var mats: Array = built.get("materials", [])
		var culled_cnt := 0
		var missing_tex_cnt := 0
		var water_cnt := 0
		for entry in mats:
			var sm: StandardMaterial3D = entry["mat"]
			if sm.cull_mode != BaseMaterial3D.CULL_DISABLED:
				culled_cnt += 1
			var is_water := bool(entry.get("is_water", false))
			if is_water:
				water_cnt += 1
				_assert(sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "MapRender: %s water uses alpha transparency" % mid)
			elif sm.albedo_texture == null:
				missing_tex_cnt += 1
		var single_sided_shadow := 0
		var obb_wall_cnt := 0
		var wire_col_cnt := 0
		if map_root != null:
			for ch in map_root.get_children():
				if ch is StaticBody3D and String(ch.name).begins_with("PropOBB_"):
					obb_wall_cnt += 1
				elif ch is MeshInstance3D:
					var mi: MeshInstance3D = ch
					var mat: StandardMaterial3D = mi.mesh.surface_get_material(0) as StandardMaterial3D
					if mat != null and mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
						if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED:
							single_sided_shadow += 1
					for sub in mi.get_children():
						if sub is StaticBody3D:
							if String(sub.name).begins_with("PropOBB_"):
								obb_wall_cnt += 1
			for bi_idx in range(mats.size()):
				var mn_low := String(mats[bi_idx].get("mat_name", "")).to_lower()
				if mn_low.find("hanging_wires") != -1 or mn_low.find("railing_001_card") != -1:
					if CsgoMapBuilder._is_nonsolid_detail_material(mn_low, true) == false:
						wire_col_cnt += 1
			map_root.free()
		_assert(obb_wall_cnt == 0, "MapRender: %s creates zero invisible PropOBB_ wall colliders (found=%d)" % [mid, obb_wall_cnt])
		_assert(wire_col_cnt == 0, "MapRender: %s filters hanging wires/railing cards from solid collision" % mid)
		_assert(culled_cnt == 0, "MapRender: %s disables backface culling on all %d materials (culled=%d)" % [mid, mats.size(), culled_cnt])
		_assert(single_sided_shadow == 0, "MapRender: %s uses double-sided shadows on all opaque meshes (bad=%d)" % [mid, single_sided_shadow])
		_assert(missing_tex_cnt == 0, "MapRender: %s resolves real HD albedo textures for all non-water buckets (missing=%d)" % [mid, missing_tex_cnt])






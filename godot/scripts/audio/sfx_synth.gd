class_name SfxSynth
extends Node

## Authentic CS:GO Legacy WAV Audio Engine with multi-variant sound pools
## and procedural PCM fallback for HvH hitsounds and cues.

const SAMPLE_RATE: int = 22050
const CSGO_AUDIO_DIR: String = "res://assets/audio/csgo/"

const CSGO_WAV_POOLS: Dictionary = {
	"ak47": ["ak47_01.wav", "ak47-1.wav"],
	"awp": ["awp_01.wav", "awp_02.wav"],
	"ssg08": ["ssg08_01.wav", "ssg08-1.wav"],
	"scar20": ["scar20_01.wav", "scar20_02.wav", "scar20_03.wav"],
	"deagle": ["deagle_01.wav", "deagle_02.wav"],
	"r8": ["revolver-1_01.wav"],
	"r8_cock": ["revolver_prepare.wav"],
	"r8_hammer": ["revolver_hammer.wav"],
	"knife": ["knife_slash1.wav", "knife_slash2.wav"],
	"knife_stab": ["knife_stab.wav"],
	"knife_hit": ["knife_hit_01.wav", "knife_hit_02.wav"],
	"scope": ["zoom.wav"],
	"empty": ["clipempty_rifle.wav"],
	"empty_pistol": ["clipempty_pistol.wav"],
	"draw_ak47": ["ak47_draw.wav"],
	"draw_awp": ["awp_draw.wav"],
	"draw_ssg08": ["ssg08_draw.wav"],
	"draw_scar20": ["scar20_draw.wav"],
	"draw_deagle": ["de_draw.wav"],
	"draw_r8": ["revolver_draw.wav"],
	"draw_knife": ["knife_deploy1.wav"],
	"reload_ak47": ["ak47_clipout.wav"],
	"reload_in_ak47": ["ak47_clipin.wav"],
	"reload_awp": ["awp_clipout.wav"],
	"reload_in_awp": ["awp_clipin.wav"],
	"reload_ssg08": ["ssg08_clipout.wav"],
	"reload_in_ssg08": ["ssg08_clipin.wav"],
	"reload_scar20": ["scar20_clipout.wav"],
	"reload_in_scar20": ["scar20_clipin.wav"],
	"reload_deagle": ["de_clipout.wav"],
	"reload_in_deagle": ["de_clipin.wav"],
	"reload_r8": ["revolver_clipout.wav"],
	"reload_in_r8": ["revolver_clipin.wav"],
	"hit_head": ["bhit_helmet-1.wav", "headshot1.wav", "headshot2.wav"],
	"hit_body": ["kevlar1.wav", "kevlar2.wav", "kevlar3.wav", "kevlar4.wav", "kevlar5.wav"],
	"death": ["death1.wav", "death2.wav", "death3.wav", "death4.wav", "death5.wav", "death6.wav"],
	"step_sand": ["sand1.wav", "sand2.wav", "sand3.wav", "sand4.wav", "sand5.wav", "sand6.wav"],
	"step_concrete": ["concrete1.wav", "concrete2.wav", "concrete3.wav", "concrete4.wav"],
	"land_light": ["land.wav", "land2.wav"],
	"land_heavy": ["land3.wav", "land4.wav"],
	"damage_flinch": ["damage1.wav", "damage2.wav", "damage3.wav"],
	"buy_item": ["itempickup.wav"],
	"radio_ctwin": ["ctwin.wav"],
	"radio_terwin": ["terwin.wav"],
	"radio_draw": ["rounddraw.wav"],
	"ui_hover": ["panorama/mainmenu_rollover_01.wav", "csgo_ui_button_rollover_large.wav"],
	"ui_click": ["panorama/submenu_select_01.wav", "csgo_ui_store_select.wav"],
	"ui_go": ["panorama/game_ready_01.wav", "csgo_ui_contract_seal.wav"],
	"panorama_home": ["panorama/mainmenu_press_home_01.wav"],
	"panorama_play": ["panorama/mainmenu_press_play.wav", "panorama/mainmenu_press_play_02.wav"],
	"panorama_inventory": ["panorama/mainmenu_press_inventory_01.wav"],
	"panorama_settings": ["panorama/mainmenu_press_settings_01.wav"],
	"panorama_stats": ["panorama/mainmenu_press_watch_01.wav"],
	"panorama_quit": ["panorama/mainmenu_press_quit_02.wav"],
	"panorama_hover": ["panorama/mainmenu_rollover_01.wav"],
	"panorama_sidemenu_click": ["panorama/sidemenu_click_01.wav"],
	"panorama_sidemenu_hover": ["panorama/sidemenu_rollover_02.wav"],
	"panorama_slidein": ["panorama/sidemenu_slidein_01.wav"],
	"panorama_slideout": ["panorama/sidemenu_slideout_01.wav"],
	"panorama_dropdown_hover": ["panorama/submenu_dropdown_rollover_01.wav"],
	"panorama_dropdown_select": ["panorama/submenu_dropdown_select_01.wav"],
	"panorama_map_select": ["panorama/submenu_leveloptions_select_01.wav"],
	"panorama_map_hover": ["panorama/submenu_leveloptions_rollover_01.wav"],
	"panorama_item_select": ["panorama/inventory_item_select_01.wav"],
	"panorama_item_hover": ["panorama/itemtile_rollover_03.wav"],
	"panorama_rotate": ["panorama/rotate_weapon_01.wav", "panorama/rotate_weapon_02.wav"],
	"panorama_buy": ["panorama/radial_menu_buy_01.wav", "panorama/radial_menu_buy_02.wav"],
}

var _streams: Dictionary = {}
var _variants: Dictionary = {}
var _real_loaded_count: int = 0
var _loaded: bool = false
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _exiting: bool = false


func _ready() -> void:
	tree_exiting.connect(_stop_all_players)
	for i in range(20):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_ensure_loaded()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_all_players()


func _stop_all_players() -> void:
	_exiting = true
	for p in _players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null


func _exit_tree() -> void:
	_stop_all_players()
	_variants.clear()
	_streams.clear()


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_build_all_clips()
	_load_csgo_wavs()


func get_real_wav_count() -> int:
	_ensure_loaded()
	return _real_loaded_count


func play(sfx_name: String, volume_db: float = -4.0, pitch_jitter: float = 0.03) -> void:
	if _exiting or not is_inside_tree():
		return
	_ensure_loaded()
	if _players.is_empty():
		return
	var stream: AudioStream = null
	if _variants.has(sfx_name):
		var pool: Array = _variants[sfx_name]
		if not pool.is_empty():
			stream = pool[randi() % pool.size()] as AudioStream
	if stream == null and _streams.has(sfx_name):
		stream = _streams[sfx_name] as AudioStream
	if stream == null:
		return
	if AudioServer.get_driver_name() == "Dummy":
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	p.play()


func play_draw(weapon_id: String) -> void:
	_ensure_loaded()
	var key := "draw_" + weapon_id
	if _variants.has(key):
		play(key, -6.5, 0.02)
	else:
		play("reload", -10.0, 0.03)


func play_reload_start(weapon_id: String) -> void:
	_ensure_loaded()
	var key := "reload_" + weapon_id
	if _variants.has(key):
		play(key, -5.5, 0.02)
	else:
		play("reload", -6.0, 0.03)


func play_reload_finish(weapon_id: String) -> void:
	_ensure_loaded()
	var key := "reload_in_" + weapon_id
	if _variants.has(key):
		play(key, -5.5, 0.02)


func play_round_radio(winner_team: String, player_won: bool) -> void:
	_ensure_loaded()
	if winner_team == "CT" and _variants.has("radio_ctwin"):
		play("radio_ctwin", -2.5, 0.0)
	elif winner_team == "T" and _variants.has("radio_terwin"):
		play("radio_terwin", -2.5, 0.0)
	elif winner_team == "DRAW" and _variants.has("radio_draw"):
		play("radio_draw", -2.5, 0.0)
	else:
		play("round_win" if player_won else "round_lose", -4.0, 0.0)


func play_death() -> void:
	_ensure_loaded()
	if _variants.has("death"):
		play("death", -5.0, 0.04)


func play_hitsound(is_head: bool) -> void:
	_ensure_loaded()
	if CheatConfig.hitsound_style != "off":
		var key := "hit_" + CheatConfig.hitsound_style
		if _streams.has(key):
			play(key, -3.5, 0.02)
		else:
			play("hit_body", -4.0, 0.03)
	else:
		play("hit_body", -5.0, 0.03)
	if is_head:
		play("hit_head", -2.0, 0.02)


func _load_csgo_wavs() -> void:
	_real_loaded_count = 0
	for key in CSGO_WAV_POOLS:
		var files: Array = CSGO_WAV_POOLS[key]
		var loaded: Array[AudioStream] = []
		for fname in files:
			var full := CSGO_AUDIO_DIR + String(fname)
			var stream: AudioStream = null
			if ResourceLoader.exists(full):
				var res := ResourceLoader.load(full)
				if res is AudioStream:
					stream = res as AudioStream
			if stream == null and FileAccess.file_exists(full):
				stream = AudioStreamWAV.load_from_file(full)
			if stream != null:
				loaded.append(stream)
				_real_loaded_count += 1
		if not loaded.is_empty():
			_variants[String(key)] = loaded


func _build_all_clips() -> void:
	_streams["r8"] = _gen_gunshot(0.32, 160.0, 48.0, 0.85, 0.20)
	_streams["r8_cock"] = _gen_click(0.055, 1950.0, 0.45)
	_streams["ssg08"] = _gen_gunshot(0.36, 280.0, 62.0, 0.92, 0.14)
	_streams["awp"] = _gen_gunshot(0.58, 125.0, 34.0, 1.00, 0.30)
	_streams["deagle"] = _gen_gunshot(0.34, 185.0, 52.0, 0.90, 0.22)
	_streams["scar20"] = _gen_gunshot(0.28, 225.0, 58.0, 0.86, 0.18)
	_streams["ak47"] = _gen_gunshot(0.22, 195.0, 56.0, 0.88, 0.24)
	_streams["knife"] = _gen_noise_burst(0.11, 0.35)
	_streams["scope"] = _gen_click(0.04, 2400.0, 0.30)
	_streams["reload"] = _gen_click(0.09, 980.0, 0.40)
	_streams["empty"] = _gen_click(0.035, 1450.0, 0.28)
	_streams["dt_tick"] = _gen_tone(0.045, 3200.0, 2600.0, 0.42)
	_streams["hit_body"] = _gen_click(0.07, 420.0, 0.55)
	_streams["hit_head"] = _gen_dink(0.16)
	_streams["hit_bell"] = _gen_tone(0.14, 1880.0, 1840.0, 0.55)
	_streams["hit_skeet"] = _gen_tone(0.06, 2950.0, 2100.0, 0.52)
	_streams["hit_cod"] = _gen_click(0.05, 1150.0, 0.60)
	_streams["hit_laser"] = _gen_tone(0.09, 2400.0, 620.0, 0.50)
	_streams["round_win"] = _gen_chord([523.25, 659.25, 783.99], 0.36, 0.45)
	_streams["round_lose"] = _gen_chord([349.23, 311.13, 261.63], 0.40, 0.45)
	_streams["step_sand"] = _gen_footstep(0.09, 0.38)
	_streams["buy_item"] = _gen_buy_chime(0.16)
	_streams["kill_streak"] = _gen_chord([587.33, 880.0, 1174.66], 0.24, 0.44)
	_streams["kill_ace"] = _gen_chord([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.52, 0.56)


func _gen_gunshot(duration: float, body_freq: float, tail_freq: float, punch: float, bass_mix: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(body_freq * 100.0)
	var lp := 0.0

	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env_crack := exp(-t * 42.0)
		var env_tail := exp(-t * (6.5 / maxf(duration, 0.2)))
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.25)
		var thump := sin(TAU * lerpf(body_freq, tail_freq, minf(t * 7.0, 1.0)) * t) * exp(-t * 18.0)
		var sample := (noise * env_crack * 0.9 + lp * env_tail * 0.55 + thump * bass_mix * 1.4) * punch
		sample = clampf(tanh(sample * 1.6), -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))

	return _make_wav(data)


func _gen_click(duration: float, freq: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 55.0)
		var tone := sin(TAU * freq * t) * 0.65 + rng.randf_range(-0.35, 0.35)
		var sample := clampf(tone * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_tone(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / maxf(duration, 0.01)
		var freq := lerpf(f0, f1, u)
		var env := exp(-t * (4.5 / maxf(duration, 0.04)))
		var sample := clampf(sin(TAU * freq * t) * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_chord(freqs: Array, duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 4.2) * minf(t * 45.0, 1.0)
		var acc := 0.0
		for f in freqs:
			acc += sin(TAU * float(f) * t)
		var sample := clampf((acc / maxf(float(freqs.size()), 1.0)) * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_dink(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 24.0)
		var metallic := (sin(TAU * 2350.0 * t) * 0.55 + sin(TAU * 3710.0 * t) * 0.45)
		var crunch := sin(TAU * 720.0 * t) * exp(-t * 60.0) * 0.5
		var sample := clampf((metallic * env + crunch) * 0.72, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_noise_burst(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := sin(PI * (t / duration))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var sample := clampf(lp * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_footstep(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4207
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 36.0) * minf(t * 260.0, 1.0)
		var grit := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, grit, 0.30)
		var thump := sin(TAU * lerpf(155.0, 68.0, minf(t * 14.0, 1.0)) * t) * 0.55
		var sample := clampf((lp * 0.65 + grit * 0.25 + thump) * env * amp, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _gen_buy_chime(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var freq := 1318.5 if t < duration * 0.45 else 1760.0
		var env := exp(-fmod(t, duration * 0.45) * 26.0)
		var sample := clampf((sin(TAU * freq * t) * 0.65 + sin(TAU * freq * 1.5 * t) * 0.25) * env * 0.42, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _make_wav(data)


func _make_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

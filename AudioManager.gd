extends Node

const BGM_PATHS: Dictionary = {
	"menu": "res://assets/audio/bgm/bgm_menu.wav",
	"gameplay": "res://assets/audio/bgm/bgm_gameplay.wav",
	"boss": "res://assets/audio/bgm/bgm_boss.wav",
}

const SFX_PATHS: Dictionary = {
	"sword_slash": "res://assets/audio/sfx/sfx_sword_slash.wav",
	"hit_armor": "res://assets/audio/sfx/sfx_hit_armor.wav",
	"dash": "res://assets/audio/sfx/sfx_dash.wav",
	"energy_full": "res://assets/audio/sfx/sfx_energy_full.wav",
	"skill_q": "res://assets/audio/sfx/sfx_skill_q.wav",
	"pickup_gold": "res://assets/audio/sfx/sfx_pickup_gold.wav",
	"pickup_hp": "res://assets/audio/sfx/sfx_pickup_hp.wav",
	"player_hurt": "res://assets/audio/sfx/sfx_player_hurt.wav",
	"enemy_die": "res://assets/audio/sfx/sfx_enemy_die.wav",
	"boss_spawn": "res://assets/audio/sfx/sfx_boss_spawn.wav",
	"game_over": "res://assets/audio/sfx/sfx_game_over.wav",
}

const SFX_POOL_SIZE: int = 16
const BGM_BASE_VOLUME_DB: float = -6.0

var bgm_streams: Dictionary = {}
var sfx_streams: Dictionary = {}

var bgm_player_a: AudioStreamPlayer
var bgm_player_b: AudioStreamPlayer
var active_bgm_player: AudioStreamPlayer
var current_bgm_name: String = ""
var bgm_fade_tween: Tween = null

var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_pool_cursor: int = 0

func _ready() -> void:
	# Tetap aktif saat game di-pause agar BGM, transisi, dan UI SFX berjalan mulus
	process_mode = Node.PROCESS_MODE_ALWAYS

	_ensure_audio_buses()
	_setup_players()
	_preload_audio_streams()

func _unhandled_input(event: InputEvent) -> void:
	# Pintasan F11 atau Alt+Enter untuk berganti Fullscreen <-> Windowed kapan saja
	if event is InputEventKey and event.pressed and not event.echo:
		var is_f11: bool = (event.keycode == KEY_F11 or event.physical_keycode == KEY_F11)
		var is_alt_enter: bool = event.alt_pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER)
		if is_f11 or is_alt_enter:
			toggle_fullscreen()

func toggle_fullscreen() -> void:
	var current_mode := DisplayServer.window_get_mode()
	if current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)

func _setup_players() -> void:
	bgm_player_a = AudioStreamPlayer.new()
	bgm_player_a.name = "BGMPlayerA"
	bgm_player_a.bus = "Music"
	add_child(bgm_player_a)

	bgm_player_b = AudioStreamPlayer.new()
	bgm_player_b.name = "BGMPlayerB"
	bgm_player_b.bus = "Music"
	add_child(bgm_player_b)

	active_bgm_player = bgm_player_a

	# Pool 16 player SFX agar banyak suara bersamaan tidak saling memotong
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.bus = "SFX"
		add_child(player)
		sfx_pool.append(player)

func _preload_audio_streams() -> void:
	for key in BGM_PATHS.keys():
		var stream := _load_wav_safe(BGM_PATHS[key], true)
		if stream != null:
			bgm_streams[key] = stream

	for key in SFX_PATHS.keys():
		var stream := _load_wav_safe(SFX_PATHS[key], false)
		if stream != null:
			sfx_streams[key] = stream

func _load_wav_safe(res_path: String, enable_loop: bool) -> AudioStreamWAV:
	var loaded = null
	if ResourceLoader.exists(res_path):
		loaded = load(res_path)

	var wav: AudioStreamWAV = null
	if loaded is AudioStreamWAV:
		wav = loaded.duplicate()
	else:
		# Fallback: baca file WAV 16-bit PCM langsung dari disk jika belum ter-import
		wav = _load_wav_from_disk(res_path)

	if wav != null and enable_loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels: int = 2 if wav.stereo else 1
		var total_samples: int = int(wav.data.size() / max(1, bytes_per_sample * channels))
		if total_samples > 0:
			wav.loop_end = total_samples

	return wav

func _load_wav_from_disk(res_path: String) -> AudioStreamWAV:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(global_path):
		push_warning("AudioManager: file audio tidak ditemukan: %s" % res_path)
		return null

	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(global_path)
	if bytes.size() < 44:
		return null

	# Parse header RIFF/WAVE standar
	var channels: int = bytes.decode_u16(22)
	var sample_rate: int = bytes.decode_u32(24)
	var bits_per_sample: int = bytes.decode_u16(34)

	# Cari chunk "data"
	var offset: int = 12
	var data_offset: int = 44
	var data_size: int = bytes.size() - 44
	while offset + 8 <= bytes.size():
		var chunk_id: String = bytes.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size: int = bytes.decode_u32(offset + 4)
		if chunk_id == "data":
			data_offset = offset + 8
			data_size = min(chunk_size, bytes.size() - data_offset)
			break
		offset += 8 + chunk_size

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS if bits_per_sample == 16 else AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = sample_rate
	wav.stereo = (channels == 2)
	wav.data = bytes.slice(data_offset, data_offset + data_size)
	return wav

# ================= BGM CONTROLS =================
func play_bgm(track_name: String, fade_duration: float = 0.8) -> void:
	if track_name == current_bgm_name and active_bgm_player != null and active_bgm_player.playing:
		return

	if not bgm_streams.has(track_name):
		if BGM_PATHS.has(track_name):
			var stream := _load_wav_safe(BGM_PATHS[track_name], true)
			if stream != null:
				bgm_streams[track_name] = stream
		if not bgm_streams.has(track_name):
			push_warning("AudioManager: BGM '%s' tidak ditemukan!" % track_name)
			return

	var next_player: AudioStreamPlayer = bgm_player_b if active_bgm_player == bgm_player_a else bgm_player_a
	var prev_player: AudioStreamPlayer = active_bgm_player

	current_bgm_name = track_name
	active_bgm_player = next_player

	next_player.stream = bgm_streams[track_name]
	next_player.volume_db = -40.0 if fade_duration > 0.0 else BGM_BASE_VOLUME_DB
	next_player.play()

	if bgm_fade_tween != null and bgm_fade_tween.is_valid():
		bgm_fade_tween.kill()

	if fade_duration <= 0.0:
		if prev_player != null and prev_player.playing:
			prev_player.stop()
		return

	bgm_fade_tween = create_tween()
	bgm_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	bgm_fade_tween.set_parallel(true)
	bgm_fade_tween.tween_property(next_player, "volume_db", BGM_BASE_VOLUME_DB, fade_duration)
	if prev_player != null and prev_player.playing:
		bgm_fade_tween.tween_property(prev_player, "volume_db", -45.0, fade_duration)
		bgm_fade_tween.chain().tween_callback(prev_player.stop)

func stop_bgm(fade_duration: float = 0.5) -> void:
	current_bgm_name = ""
	if bgm_fade_tween != null and bgm_fade_tween.is_valid():
		bgm_fade_tween.kill()

	if fade_duration <= 0.0:
		bgm_player_a.stop()
		bgm_player_b.stop()
		return

	bgm_fade_tween = create_tween()
	bgm_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	bgm_fade_tween.set_parallel(true)
	if bgm_player_a.playing:
		bgm_fade_tween.tween_property(bgm_player_a, "volume_db", -45.0, fade_duration)
	if bgm_player_b.playing:
		bgm_fade_tween.tween_property(bgm_player_b, "volume_db", -45.0, fade_duration)
	bgm_fade_tween.chain().tween_callback(_stop_all_bgm_players)

func _stop_all_bgm_players() -> void:
	bgm_player_a.stop()
	bgm_player_b.stop()

# ================= SFX CONTROLS =================
func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch_variance: float = 0.04) -> void:
	if not sfx_streams.has(sfx_name):
		if SFX_PATHS.has(sfx_name):
			var stream := _load_wav_safe(SFX_PATHS[sfx_name], false)
			if stream != null:
				sfx_streams[sfx_name] = stream
		if not sfx_streams.has(sfx_name):
			push_warning("AudioManager: SFX '%s' tidak ditemukan!" % sfx_name)
			return

	var player: AudioStreamPlayer = _get_available_sfx_player()
	player.stream = sfx_streams[sfx_name]
	player.volume_db = volume_db
	if pitch_variance > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_variance, 1.0 + pitch_variance)
	else:
		player.pitch_scale = 1.0
	player.play()

func _get_available_sfx_player() -> AudioStreamPlayer:
	for player in sfx_pool:
		if not player.playing:
			return player
	# Jika semua 16 channel penuh bersamaan, pakai ulang secara round-robin
	var chosen: AudioStreamPlayer = sfx_pool[sfx_pool_cursor]
	sfx_pool_cursor = (sfx_pool_cursor + 1) % sfx_pool.size()
	return chosen

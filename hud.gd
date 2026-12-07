extends CanvasLayer

@onready var hp_bar: TextureProgressBar = get_node_or_null("TopLeftUI/HPContainer/HPBar")
@onready var hp_label: Label = get_node_or_null("TopLeftUI/HPContainer/HPLabel")

@onready var energy_bar: TextureProgressBar = get_node_or_null("TopLeftUI/EnergyContainer/EnergyBar")
@onready var energy_label: Label = get_node_or_null("TopLeftUI/EnergyContainer/EnergyLabel")
@onready var skill_badge: Label = get_node_or_null("TopLeftUI/SkillReadyBadge")

@onready var gold_label: Label = get_node_or_null("TopLeftUI/GoldLabel")
@onready var score_label: Label = get_node_or_null("TopLeftUI/ScoreLabel")

@onready var gold_radar_label: Label = get_node_or_null("TopCenterUI/RadarContainer/GoldRadarPanel/RadarLabel")
@onready var gold_radar_arrow: Node2D = get_node_or_null("TopCenterUI/RadarContainer/GoldRadarPanel/ArrowPivot")

@onready var heal_radar_label: Label = get_node_or_null("TopCenterUI/RadarContainer/HealRadarPanel/RadarLabel")
@onready var heal_radar_arrow: Node2D = get_node_or_null("TopCenterUI/RadarContainer/HealRadarPanel/ArrowPivot")

@onready var notif_label: Label = get_node_or_null("TopCenterUI/NotifLabel")
@onready var damage_vignette: ColorRect = get_node_or_null("DamageVignette")

# Panel Pause & In-Game Settings
@onready var pause_overlay: Control = get_node_or_null("PauseOverlay")
@onready var pause_panel: Control = get_node_or_null("PauseOverlay/PausePanel")
@onready var pause_close_btn: Button = get_node_or_null("PauseOverlay/PausePanel/CloseButton")
@onready var pause_resume_btn: TextureButton = get_node_or_null("PauseOverlay/PausePanel/ResumeBtn")
@onready var pause_settings_btn: TextureButton = get_node_or_null("PauseOverlay/PausePanel/SettingsBtn")
@onready var pause_quit_btn: TextureButton = get_node_or_null("PauseOverlay/PausePanel/QuitBtn")

@onready var ingame_settings_panel: Control = get_node_or_null("PauseOverlay/InGameSettingsPanel")
@onready var ingame_settings_close_btn: Button = get_node_or_null("PauseOverlay/InGameSettingsPanel/CloseButton")
@onready var ingame_master_slider: HSlider = get_node_or_null("PauseOverlay/InGameSettingsPanel/MasterSlider")
@onready var ingame_master_label: Label = get_node_or_null("PauseOverlay/InGameSettingsPanel/MasterValue")
@onready var ingame_music_slider: HSlider = get_node_or_null("PauseOverlay/InGameSettingsPanel/MusicSlider")
@onready var ingame_music_label: Label = get_node_or_null("PauseOverlay/InGameSettingsPanel/MusicValue")

# Panel Game Over (Defeat Screen)
@onready var game_over_panel: Control = get_node_or_null("GameOverPanel")
@onready var defeat_title_rect: TextureRect = get_node_or_null("GameOverPanel/BannerStrip/DefeatTitle")
@onready var final_stats_label: Label = get_node_or_null("GameOverPanel/BannerStrip/FinalStats")
@onready var game_over_restart_btn: TextureButton = get_node_or_null("GameOverPanel/RestartBtn")
@onready var game_over_menu_btn: TextureButton = get_node_or_null("GameOverPanel/MainMenuBtn")

# Boss UI
@onready var boss_container: Control = get_node_or_null("BossBarContainer")
@onready var boss_name_label: Label = get_node_or_null("BossBarContainer/VBox/BossNameLabel")
@onready var boss_hp_bar: ProgressBar = get_node_or_null("BossBarContainer/VBox/BossHPBar")
@onready var boss_hp_label: Label = get_node_or_null("BossBarContainer/VBox/BossHPBar/BossHPLabel")

const BTN_HOVER_SCALE: Vector2 = Vector2(1.07, 1.07)
const BTN_PRESS_SCALE: Vector2 = Vector2(0.95, 0.95)
const BTN_HOVER_COLOR: Color = Color(1.18, 1.24, 1.28, 1.0)
const BTN_PRESS_COLOR: Color = Color(0.85, 0.90, 0.95, 1.0)

var kills: int = 0
var gold_collected: int = 0
var is_game_over: bool = false
var is_paused: bool = false
var music_bus_index: int = 0
var button_tweens: Dictionary = {}
var pause_popup_tween: Tween = null
var vignette_tween: Tween = null

func _ready() -> void:
	# Tetapkan mode proses ALWAYS agar UI HUD tetap aktif saat game di-pause
	process_mode = Node.PROCESS_MODE_ALWAYS

	# Pastikan saat masuk game, status pause direset
	get_tree().paused = false

	add_to_group("game_manager")

	if pause_overlay != null:
		pause_overlay.visible = false
	if ingame_settings_panel != null:
		ingame_settings_panel.visible = false
	if game_over_panel != null:
		game_over_panel.visible = false
	if boss_container != null:
		boss_container.visible = false
	if notif_label != null:
		notif_label.modulate.a = 0.0
	if damage_vignette != null and damage_vignette.material is ShaderMaterial:
		(damage_vignette.material as ShaderMaterial).set_shader_parameter("intensity", 0.0)

	# Hubungkan tombol Pause Menu + efek hover membesar
	if pause_resume_btn != null:
		pause_resume_btn.pressed.connect(toggle_pause)
		_setup_button_hover(pause_resume_btn)
	if pause_close_btn != null:
		pause_close_btn.pressed.connect(toggle_pause)
		_setup_button_hover(pause_close_btn)
	if pause_settings_btn != null:
		pause_settings_btn.pressed.connect(_on_pause_settings_pressed)
		_setup_button_hover(pause_settings_btn)
	if pause_quit_btn != null:
		pause_quit_btn.pressed.connect(_on_main_menu_pressed)
		_setup_button_hover(pause_quit_btn)

	# Hubungkan panel In-Game Settings
	if ingame_settings_close_btn != null:
		ingame_settings_close_btn.pressed.connect(_on_ingame_settings_close)
		_setup_button_hover(ingame_settings_close_btn)
	if ingame_master_slider != null:
		ingame_master_slider.value_changed.connect(_on_master_volume_changed)
	if ingame_music_slider != null:
		ingame_music_slider.value_changed.connect(_on_music_volume_changed)

	# Hubungkan tombol Game Over Menu + efek hover membesar
	if game_over_restart_btn != null:
		game_over_restart_btn.pressed.connect(_on_restart_pressed)
		_setup_button_hover(game_over_restart_btn)
	if game_over_menu_btn != null:
		game_over_menu_btn.pressed.connect(_on_main_menu_pressed)
		_setup_button_hover(game_over_menu_btn)

	_setup_audio_buses()
	_ensure_bar_textures()
	_update_ui()
	AudioManager.play_bgm("gameplay", 0.8)

func _unhandled_input(event: InputEvent) -> void:
	# Deteksi tombol ESC untuk Pause / Resume (atau kembali dari In-Game Settings)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
			if not is_game_over:
				if is_paused and ingame_settings_panel != null and ingame_settings_panel.visible:
					_on_ingame_settings_close()
				else:
					toggle_pause()

	# Deteksi tombol R untuk Restart saat Game Over
	if is_game_over:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_R or event.keycode == KEY_R:
				_on_restart_pressed()

func _process(_delta: float) -> void:
	if not is_paused and not is_game_over:
		_update_gold_radar()
		_update_heal_radar()
		_update_skill_badge_pulse()

func toggle_pause() -> void:
	if is_game_over:
		return

	is_paused = not is_paused
	get_tree().paused = is_paused

	if pause_overlay != null:
		if is_paused:
			_reset_pause_button_visuals()
			if ingame_settings_panel != null:
				ingame_settings_panel.visible = false
			if pause_panel != null:
				pause_panel.visible = true
			pause_overlay.visible = true
			_play_popup_in(pause_panel, pause_overlay)
		else:
			pause_overlay.visible = false
			if ingame_settings_panel != null:
				ingame_settings_panel.visible = false

	print("Permainan dijeda: ", is_paused)

func _on_pause_settings_pressed() -> void:
	_reset_button_visual(pause_settings_btn)
	_sync_audio_sliders()
	if pause_panel != null:
		pause_panel.visible = false
	if ingame_settings_panel != null:
		ingame_settings_panel.visible = true
		_play_popup_in(ingame_settings_panel, null)

func _on_ingame_settings_close() -> void:
	_reset_button_visual(ingame_settings_close_btn)
	if ingame_settings_panel != null:
		ingame_settings_panel.visible = false
	if pause_panel != null:
		pause_panel.visible = true
		_play_popup_in(pause_panel, null)

func _play_popup_in(panel: Control, overlay: Control) -> void:
	if pause_popup_tween != null and pause_popup_tween.is_valid():
		pause_popup_tween.kill()
	pause_popup_tween = create_tween()
	pause_popup_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pause_popup_tween.set_parallel(true)
	if overlay != null:
		overlay.modulate.a = 0.0
		pause_popup_tween.tween_property(overlay, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	if panel != null:
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2(0.86, 0.86)
		pause_popup_tween.tween_property(panel, "scale", Vector2.ONE, 0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _setup_button_hover(btn: BaseButton) -> void:
	call_deferred("_center_pivot", btn)
	btn.resized.connect(_center_pivot.bind(btn))
	btn.mouse_entered.connect(_on_btn_hover_entered.bind(btn))
	btn.mouse_exited.connect(_on_btn_hover_exited.bind(btn))
	btn.button_down.connect(_on_btn_down.bind(btn))
	btn.button_up.connect(_on_btn_up.bind(btn))

func _center_pivot(ctrl: Control) -> void:
	if is_instance_valid(ctrl):
		ctrl.pivot_offset = ctrl.size * 0.5

func _animate_button(btn: BaseButton, target_scale: Vector2, target_color: Color, duration: float, trans_type: Tween.TransitionType) -> void:
	if not is_instance_valid(btn):
		return
	btn.pivot_offset = btn.size * 0.5
	var old_tw = button_tweens.get(btn)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()

	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(trans_type)
	tw.tween_property(btn, "scale", target_scale, duration)
	tw.tween_property(btn, "modulate", target_color, duration)
	button_tweens[btn] = tw

func _on_btn_hover_entered(btn: BaseButton) -> void:
	_animate_button(btn, BTN_HOVER_SCALE, BTN_HOVER_COLOR, 0.15, Tween.TRANS_BACK)

func _on_btn_hover_exited(btn: BaseButton) -> void:
	_animate_button(btn, Vector2.ONE, Color.WHITE, 0.14, Tween.TRANS_SINE)

func _on_btn_down(btn: BaseButton) -> void:
	_animate_button(btn, BTN_PRESS_SCALE, BTN_PRESS_COLOR, 0.06, Tween.TRANS_QUAD)

func _on_btn_up(btn: BaseButton) -> void:
	if btn.is_hovered():
		_animate_button(btn, BTN_HOVER_SCALE, BTN_HOVER_COLOR, 0.12, Tween.TRANS_BACK)
	else:
		_animate_button(btn, Vector2.ONE, Color.WHITE, 0.12, Tween.TRANS_SINE)

func _reset_button_visual(btn: BaseButton) -> void:
	if not is_instance_valid(btn):
		return
	var old_tw = button_tweens.get(btn)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	btn.scale = Vector2.ONE
	btn.modulate = Color.WHITE

func _reset_pause_button_visuals() -> void:
	_reset_button_visual(pause_resume_btn)
	_reset_button_visual(pause_settings_btn)
	_reset_button_visual(pause_quit_btn)
	_reset_button_visual(pause_close_btn)
	_reset_button_visual(ingame_settings_close_btn)

func _setup_audio_buses() -> void:
	music_bus_index = AudioServer.get_bus_index("Music")
	if music_bus_index == -1:
		AudioServer.add_bus()
		music_bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(music_bus_index, "Music")
	_sync_audio_sliders()

func _sync_audio_sliders() -> void:
	var master_linear = 0.0 if AudioServer.is_bus_mute(0) else db_to_linear(AudioServer.get_bus_volume_db(0))
	if ingame_master_slider != null:
		ingame_master_slider.set_value_no_signal(master_linear)
	if ingame_master_label != null:
		ingame_master_label.text = "%d%%" % int(master_linear * 100)

	var music_linear = 0.0 if AudioServer.is_bus_mute(music_bus_index) else db_to_linear(AudioServer.get_bus_volume_db(music_bus_index))
	if ingame_music_slider != null:
		ingame_music_slider.set_value_no_signal(music_linear)
	if ingame_music_label != null:
		ingame_music_label.text = "%d%%" % int(music_linear * 100)

func _on_master_volume_changed(value: float) -> void:
	if ingame_master_label != null:
		ingame_master_label.text = "%d%%" % int(value * 100)
	if value <= 0.001:
		AudioServer.set_bus_mute(0, true)
	else:
		AudioServer.set_bus_mute(0, false)
		AudioServer.set_bus_volume_db(0, linear_to_db(value))

func _on_music_volume_changed(value: float) -> void:
	if ingame_music_label != null:
		ingame_music_label.text = "%d%%" % int(value * 100)
	if music_bus_index != -1:
		if value <= 0.001:
			AudioServer.set_bus_mute(music_bus_index, true)
		else:
			AudioServer.set_bus_mute(music_bus_index, false)
			AudioServer.set_bus_volume_db(music_bus_index, linear_to_db(value))

func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_main_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main_menu.tscn")

func add_kill() -> void:
	kills += 1
	_update_ui()

func add_gold(amount: int) -> void:
	gold_collected += amount
	_update_ui()
	show_notification("💰 +%d Gold didapatkan!" % amount)

func update_player_hp(current: int, max_val: int) -> void:
	if hp_bar != null:
		hp_bar.max_value = max_val
		hp_bar.value = current
	if hp_label != null:
		hp_label.text = "health  %d / %d" % [current, max_val]

func update_player_energy(current: float, max_val: float) -> void:
	if energy_bar != null:
		energy_bar.max_value = max_val
		energy_bar.value = current
	if energy_label != null:
		energy_label.text = "energy  %d / %d" % [int(current), int(max_val)]

	if skill_badge != null:
		if current >= max_val:
			skill_badge.visible = true
			skill_badge.text = "⚡ SKILL BERPUTAR SIAP! [Q / KLIK KANAN]"
		else:
			skill_badge.visible = false

func _update_skill_badge_pulse() -> void:
	if skill_badge != null and skill_badge.visible:
		var alpha: float = 0.7 + sin(Time.get_ticks_msec() * 0.008) * 0.3
		skill_badge.modulate.a = alpha

func _update_ui() -> void:
	if score_label != null:
		score_label.text = "⚔️ Musuh Dikalahkan: %d" % kills
	if gold_label != null:
		gold_label.text = "🪙 Gold Tersimpan: %d" % gold_collected

func _update_gold_radar() -> void:
	if gold_radar_label == null:
		return

	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return

	var gold_nodes = get_tree().get_nodes_in_group("gold_objects")
	var closest_gold: Node2D = null
	var min_dist: float = INF

	for g in gold_nodes:
		if is_instance_valid(g) and not g.is_queued_for_deletion():
			var dist = player.global_position.distance_to(g.global_position)
			if dist < min_dist:
				min_dist = dist
				closest_gold = g

	if closest_gold != null and is_instance_valid(closest_gold):
		var to_gold: Vector2 = closest_gold.global_position - player.global_position
		var angle: float = to_gold.angle()
		if gold_radar_arrow != null:
			gold_radar_arrow.rotation = angle
			gold_radar_arrow.visible = true
		gold_radar_label.text = "🪙 Gold: %d px" % int(min_dist)
	else:
		if gold_radar_arrow != null:
			gold_radar_arrow.visible = false
		gold_radar_label.text = "🪙 Mencari Gold..."

func _update_heal_radar() -> void:
	if heal_radar_label == null:
		return

	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return

	var heal_nodes = get_tree().get_nodes_in_group("heal_spells")
	var closest_heal: Node2D = null
	var min_dist: float = INF

	for h in heal_nodes:
		if is_instance_valid(h) and not h.is_queued_for_deletion():
			var dist = player.global_position.distance_to(h.global_position)
			if dist < min_dist:
				min_dist = dist
				closest_heal = h

	if closest_heal != null and is_instance_valid(closest_heal):
		var to_heal: Vector2 = closest_heal.global_position - player.global_position
		var angle: float = to_heal.angle()
		if heal_radar_arrow != null:
			heal_radar_arrow.rotation = angle
			heal_radar_arrow.visible = true
		heal_radar_label.text = "💚 Heal Spell: %d px" % int(min_dist)
	else:
		if heal_radar_arrow != null:
			heal_radar_arrow.visible = false
		heal_radar_label.text = "💚 Menunggu Heal (tiap 10s)..."

func show_notification(text: String) -> void:
	if notif_label == null:
		return
	notif_label.text = text
	var tween: Tween = create_tween()
	tween.tween_property(notif_label, "modulate:a", 1.0, 0.2)
	tween.tween_interval(1.8)
	tween.tween_property(notif_label, "modulate:a", 0.0, 0.4)

func flash_damage_vignette(strength: float = 0.85) -> void:
	if damage_vignette == null or not (damage_vignette.material is ShaderMaterial):
		return
	var start_val: float = clampf(strength, 0.0, 1.0)
	if vignette_tween != null and vignette_tween.is_valid():
		vignette_tween.kill()

	_set_vignette_intensity(start_val)
	vignette_tween = create_tween()
	vignette_tween.tween_method(_set_vignette_intensity, start_val, 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func _set_vignette_intensity(val: float) -> void:
	if damage_vignette != null and damage_vignette.material is ShaderMaterial:
		(damage_vignette.material as ShaderMaterial).set_shader_parameter("intensity", val)

func show_game_over() -> void:
	is_game_over = true
	# Hentikan/bekukan seluruh game saat player mati
	get_tree().paused = true
	AudioManager.stop_bgm(0.6)
	AudioManager.play_sfx("game_over", 0.0, 0.0)

	if pause_overlay != null:
		pause_overlay.visible = false
	if final_stats_label != null:
		final_stats_label.text = "| KAMU GUGUR DI DUNGEON  •  GOLD: %d 🪙  •  MUSUH DITUMPAS: %d ⚔️" % [gold_collected, kills]

	if game_over_panel != null:
		_reset_button_visual(game_over_restart_btn)
		_reset_button_visual(game_over_menu_btn)
		game_over_panel.visible = true
		game_over_panel.modulate.a = 0.0

		var tw: Tween = create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(game_over_panel, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)

		if defeat_title_rect != null:
			defeat_title_rect.pivot_offset = defeat_title_rect.size * 0.5
			defeat_title_rect.scale = Vector2(1.26, 1.26)
			tw.tween_property(defeat_title_rect, "scale", Vector2.ONE, 0.38).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func show_boss_bar(boss_name: String, max_hp: int) -> void:
	if boss_container == null:
		return
	if boss_name_label != null:
		boss_name_label.text = boss_name
	if boss_hp_bar != null:
		boss_hp_bar.max_value = max_hp
		boss_hp_bar.value = max_hp
	if boss_hp_label != null:
		boss_hp_label.text = "HP: %d / %d" % [max_hp, max_hp]

	boss_container.visible = true
	boss_container.modulate.a = 0.0
	var tw = create_tween()
	tw.tween_property(boss_container, "modulate:a", 1.0, 0.4)

func update_boss_hp(current_hp: int, max_hp: int) -> void:
	if boss_hp_bar != null:
		boss_hp_bar.max_value = max_hp
		boss_hp_bar.value = max(0, current_hp)
	if boss_hp_label != null:
		boss_hp_label.text = "HP: %d / %d" % [max(0, current_hp), max_hp]

func hide_boss_bar() -> void:
	if boss_container == null or not boss_container.visible:
		return
	var tw = create_tween()
	tw.tween_property(boss_container, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		if boss_container != null:
			boss_container.visible = false
	)

func _ensure_bar_textures() -> void:
	var hp_under: TextureRect = get_node_or_null("TopLeftUI/HPContainer/BarUnder")
	var hp_over: TextureRect = get_node_or_null("TopLeftUI/HPContainer/BarOver")
	var en_under: TextureRect = get_node_or_null("TopLeftUI/EnergyContainer/BarUnder")
	var en_over: TextureRect = get_node_or_null("TopLeftUI/EnergyContainer/BarOver")

	if hp_under != null and hp_under.texture == null:
		hp_under.texture = _load_texture_safe("res://sprites/ui/hp_bar_under.png")
	if hp_bar != null and hp_bar.texture_progress == null:
		hp_bar.texture_progress = _load_texture_safe("res://sprites/ui/hp_bar_fill.png")
	if hp_over != null and hp_over.texture == null:
		hp_over.texture = _load_texture_safe("res://sprites/ui/hp_bar_over.png")

	if en_under != null and en_under.texture == null:
		en_under.texture = _load_texture_safe("res://sprites/ui/energy_bar_under.png")
	if energy_bar != null and energy_bar.texture_progress == null:
		energy_bar.texture_progress = _load_texture_safe("res://sprites/ui/energy_bar_fill.png")
	if en_over != null and en_over.texture == null:
		en_over.texture = _load_texture_safe("res://sprites/ui/energy_bar_over.png")

	# Fallback tekstur Pause & In-Game Settings
	var pause_art: TextureRect = get_node_or_null("PauseOverlay/PausePanel/PanelArt")
	var ingame_settings_art: TextureRect = get_node_or_null("PauseOverlay/InGameSettingsPanel/PanelArt")
	if pause_art != null and pause_art.texture == null:
		pause_art.texture = _load_texture_safe("res://sprites/ui/pause_panel_bg.png")
	if pause_resume_btn != null and pause_resume_btn.texture_normal == null:
		pause_resume_btn.texture_normal = _load_texture_safe("res://sprites/ui/pause_btn_resume.png")
	if pause_settings_btn != null and pause_settings_btn.texture_normal == null:
		pause_settings_btn.texture_normal = _load_texture_safe("res://sprites/ui/pause_btn_settings.png")
	if pause_quit_btn != null and pause_quit_btn.texture_normal == null:
		pause_quit_btn.texture_normal = _load_texture_safe("res://sprites/ui/pause_btn_quit.png")
	if ingame_settings_art != null and ingame_settings_art.texture == null:
		ingame_settings_art.texture = _load_texture_safe("res://sprites/ui/settings_panel.png")

	# Fallback tekstur Defeat Screen
	if defeat_title_rect != null and defeat_title_rect.texture == null:
		defeat_title_rect.texture = _load_texture_safe("res://sprites/ui/defeat_title.png")
	if game_over_menu_btn != null and game_over_menu_btn.texture_normal == null:
		game_over_menu_btn.texture_normal = _load_texture_safe("res://sprites/ui/defeat_btn_quit.png")
	if game_over_restart_btn != null and game_over_restart_btn.texture_normal == null:
		game_over_restart_btn.texture_normal = _load_texture_safe("res://sprites/ui/defeat_btn_restart.png")

func _load_texture_safe(res_path: String) -> Texture2D:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

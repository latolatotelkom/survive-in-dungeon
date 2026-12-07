extends Control

@onready var background_rect: TextureRect = get_node_or_null("Background")
@onready var logo_rect: TextureRect = get_node_or_null("LogoTexture")
@onready var main_buttons_container: VBoxContainer = get_node_or_null("CenterContainer/MainButtons")

@onready var start_button: TextureButton = get_node_or_null("CenterContainer/MainButtons/StartButton")
@onready var setting_button: TextureButton = get_node_or_null("CenterContainer/MainButtons/SettingButton")
@onready var quit_button: TextureButton = get_node_or_null("CenterContainer/MainButtons/QuitButton")

@onready var settings_overlay: Control = get_node_or_null("SettingsOverlay")
@onready var settings_panel: Control = get_node_or_null("SettingsOverlay/SettingsPanel")
@onready var settings_art: TextureRect = get_node_or_null("SettingsOverlay/SettingsPanel/PanelArt")
@onready var close_button: Button = get_node_or_null("SettingsOverlay/SettingsPanel/CloseButton")
@onready var master_slider: HSlider = get_node_or_null("SettingsOverlay/SettingsPanel/MasterSlider")
@onready var master_label: Label = get_node_or_null("SettingsOverlay/SettingsPanel/MasterValue")
@onready var music_slider: HSlider = get_node_or_null("SettingsOverlay/SettingsPanel/MusicSlider")
@onready var music_label: Label = get_node_or_null("SettingsOverlay/SettingsPanel/MusicValue")

const HOVER_SCALE: Vector2 = Vector2(1.10, 1.10)
const PRESS_SCALE: Vector2 = Vector2(0.95, 0.95)
const HOVER_MODULATE: Color = Color(1.18, 1.24, 1.28, 1.0)
const PRESS_MODULATE: Color = Color(0.85, 0.90, 0.95, 1.0)

var music_bus_index: int = 0
var button_tweens: Dictionary = {}
var settings_tween: Tween = null
var logo_anim_time: float = 0.0
var logo_base_y: float = 42.0

func _ready() -> void:
	# Pastikan seluruh tekstur UI dimuat meskipun belum ter-import otomatis oleh editor
	_ensure_texture_rect(background_rect, "res://sprites/ui/main_menu_bg.jpg")
	_ensure_texture_rect(logo_rect, "res://sprites/ui/game_logo.png")
	_ensure_texture_rect(settings_art, "res://sprites/ui/settings_panel.png")
	_ensure_texture_button(start_button, "res://sprites/ui/btn_play.png")
	_ensure_texture_button(setting_button, "res://sprites/ui/btn_settings.png")
	_ensure_texture_button(quit_button, "res://sprites/ui/btn_quit.png")

	if logo_rect != null:
		logo_base_y = logo_rect.position.y
		call_deferred("_center_pivot", logo_rect)

	# Hubungkan tombol menu utama + efek hover aktif
	if start_button != null:
		start_button.pressed.connect(_on_start_pressed)
		_setup_button_hover(start_button)
	if setting_button != null:
		setting_button.pressed.connect(_on_setting_pressed)
		_setup_button_hover(setting_button)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)
		_setup_button_hover(quit_button)

	# Hubungkan pengaturan slider & tombol close (X)
	if master_slider != null:
		master_slider.value_changed.connect(_on_master_volume_changed)
	if music_slider != null:
		music_slider.value_changed.connect(_on_music_volume_changed)
	if close_button != null:
		close_button.pressed.connect(_on_back_pressed)
		_setup_button_hover(close_button)

	# Inisialisasi Bus Audio & putar BGM Main Menu
	_setup_audio_buses()
	AudioManager.play_bgm("menu", 0.8)

	# Set tampilan awal
	if main_buttons_container != null:
		main_buttons_container.visible = true
	if settings_overlay != null:
		settings_overlay.visible = false

func _unhandled_input(event: InputEvent) -> void:
	# Tekan ESC untuk menutup panel Settings dengan cepat
	if settings_overlay != null and settings_overlay.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
				_on_back_pressed()

func _process(delta: float) -> void:
	# Animasi melayang & bernapas halus pada logo agar main menu terasa hidup
	if logo_rect != null:
		logo_anim_time += delta
		var wave: float = sin(logo_anim_time * 1.8)
		logo_rect.position.y = logo_base_y + wave * 5.0
		var breath: float = 1.0 + wave * 0.015
		logo_rect.scale = Vector2(breath, breath)

func _setup_button_hover(btn: BaseButton) -> void:
	call_deferred("_center_pivot", btn)
	btn.resized.connect(_center_pivot.bind(btn))
	btn.mouse_entered.connect(_on_button_hover_entered.bind(btn))
	btn.mouse_exited.connect(_on_button_hover_exited.bind(btn))
	btn.button_down.connect(_on_button_down.bind(btn))
	btn.button_up.connect(_on_button_up.bind(btn))

func _center_pivot(ctrl: Control) -> void:
	if is_instance_valid(ctrl):
		ctrl.pivot_offset = ctrl.size * 0.5

func _animate_button(btn: BaseButton, target_scale: Vector2, target_color: Color, duration: float, trans_type: Tween.TransitionType) -> void:
	if not is_instance_valid(btn):
		return
	btn.pivot_offset = btn.size * 0.5

	var old_tween = button_tweens.get(btn)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(trans_type)
	tw.tween_property(btn, "scale", target_scale, duration)
	tw.tween_property(btn, "modulate", target_color, duration)
	button_tweens[btn] = tw

func _on_button_hover_entered(btn: BaseButton) -> void:
	_animate_button(btn, HOVER_SCALE, HOVER_MODULATE, 0.15, Tween.TRANS_BACK)

func _on_button_hover_exited(btn: BaseButton) -> void:
	_animate_button(btn, Vector2.ONE, Color.WHITE, 0.14, Tween.TRANS_SINE)

func _on_button_down(btn: BaseButton) -> void:
	_animate_button(btn, PRESS_SCALE, PRESS_MODULATE, 0.06, Tween.TRANS_QUAD)

func _on_button_up(btn: BaseButton) -> void:
	if btn.is_hovered():
		_animate_button(btn, HOVER_SCALE, HOVER_MODULATE, 0.12, Tween.TRANS_BACK)
	else:
		_animate_button(btn, Vector2.ONE, Color.WHITE, 0.12, Tween.TRANS_SINE)

func _reset_button_visual(btn: BaseButton) -> void:
	if not is_instance_valid(btn):
		return
	var old_tween = button_tweens.get(btn)
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()
	btn.scale = Vector2.ONE
	btn.modulate = Color.WHITE

func _ensure_texture_rect(rect: TextureRect, res_path: String) -> void:
	if rect != null and rect.texture == null:
		var tex: Texture2D = _load_texture_safe(res_path)
		if tex != null:
			rect.texture = tex

func _ensure_texture_button(btn: TextureButton, res_path: String) -> void:
	if btn != null and btn.texture_normal == null:
		var tex: Texture2D = _load_texture_safe(res_path)
		if tex != null:
			btn.texture_normal = tex

func _load_texture_safe(res_path: String) -> Texture2D:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

func _setup_audio_buses() -> void:
	music_bus_index = AudioServer.get_bus_index("Music")
	if music_bus_index == -1:
		AudioServer.add_bus()
		music_bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(music_bus_index, "Music")

	# Inisialisasi nilai slider dari bus audio
	var master_vol_db = AudioServer.get_bus_volume_db(0)
	var master_linear = db_to_linear(master_vol_db)
	if master_slider != null:
		master_slider.value = master_linear
	if master_label != null:
		master_label.text = "%d%%" % int(master_linear * 100)

	var music_vol_db = AudioServer.get_bus_volume_db(music_bus_index)
	var music_linear = db_to_linear(music_vol_db)
	if music_slider != null:
		music_slider.value = music_linear
	if music_label != null:
		music_label.text = "%d%%" % int(music_linear * 100)

func _on_start_pressed() -> void:
	# Transisi masuk ke in-game
	get_tree().change_scene_to_file("res://node_2d.tscn")

func _on_setting_pressed() -> void:
	_reset_button_visual(setting_button)
	if settings_overlay == null:
		return

	if settings_tween != null and settings_tween.is_valid():
		settings_tween.kill()

	settings_overlay.visible = true
	settings_overlay.modulate.a = 0.0
	if settings_panel != null:
		settings_panel.pivot_offset = settings_panel.size * 0.5
		settings_panel.scale = Vector2(0.85, 0.85)

	settings_tween = create_tween()
	settings_tween.set_parallel(true)
	settings_tween.tween_property(settings_overlay, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)
	if settings_panel != null:
		settings_tween.tween_property(settings_panel, "scale", Vector2.ONE, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _on_back_pressed() -> void:
	_reset_button_visual(close_button)
	if settings_overlay == null or not settings_overlay.visible:
		return

	if settings_tween != null and settings_tween.is_valid():
		settings_tween.kill()

	settings_tween = create_tween()
	settings_tween.set_parallel(true)
	settings_tween.tween_property(settings_overlay, "modulate:a", 0.0, 0.15).set_ease(Tween.EASE_IN)
	if settings_panel != null:
		settings_tween.tween_property(settings_panel, "scale", Vector2(0.88, 0.88), 0.15).set_ease(Tween.EASE_IN)
	settings_tween.chain().tween_callback(_hide_settings_overlay)

func _hide_settings_overlay() -> void:
	if settings_overlay != null:
		settings_overlay.visible = false

func _on_quit_pressed() -> void:
	get_tree().quit()

func _on_master_volume_changed(value: float) -> void:
	if master_label != null:
		master_label.text = "%d%%" % int(value * 100)
	if value <= 0.001:
		AudioServer.set_bus_mute(0, true)
	else:
		AudioServer.set_bus_mute(0, false)
		AudioServer.set_bus_volume_db(0, linear_to_db(value))

func _on_music_volume_changed(value: float) -> void:
	if music_label != null:
		music_label.text = "%d%%" % int(value * 100)
	if music_bus_index != -1:
		if value <= 0.001:
			AudioServer.set_bus_mute(music_bus_index, true)
		else:
			AudioServer.set_bus_mute(music_bus_index, false)
			AudioServer.set_bus_volume_db(music_bus_index, linear_to_db(value))

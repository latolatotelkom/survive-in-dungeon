extends ColorRect

@export var initial_spotlight_radius: float = 0.085
@export var expanded_spotlight_radius: float = 2.2
@export var hold_duration: float = 0.45
@export var expand_duration: float = 0.9

func _ready() -> void:
	# Pastikan ColorRect menutupi seluruh layar
	anchors_preset = Control.PRESET_FULL_RECT
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if material is ShaderMaterial:
		var mat = material as ShaderMaterial
		mat.set_shader_parameter("spotlight_radius", initial_spotlight_radius)
		mat.set_shader_parameter("darkness_alpha", 1.0)
		_update_player_screen_pos()
		_start_transition(mat)

func _update_player_screen_pos() -> void:
	if material is ShaderMaterial:
		var player = get_tree().get_first_node_in_group("player")
		if is_instance_valid(player):
			var canvas_transform = get_canvas_transform()
			var screen_pos = canvas_transform * player.global_position
			var viewport_size = get_viewport_rect().size
			if viewport_size.x > 0 and viewport_size.y > 0:
				var uv_pos = screen_pos / viewport_size
				(material as ShaderMaterial).set_shader_parameter("player_screen_pos", uv_pos)
		else:
			(material as ShaderMaterial).set_shader_parameter("player_screen_pos", Vector2(0.5, 0.5))

func _start_transition(mat: ShaderMaterial) -> void:
	# Efek: Dari gelap -> terang fokus ke player -> meluas menerangi seluruh layar
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# Tahan sejenak fokus pada player
	tween.tween_interval(hold_duration)

	# Perlebar spotlight radius hingga menutupi seluruh layar dan pudarkan kegelapan
	tween.tween_method(func(val: float):
		_update_player_screen_pos()
		mat.set_shader_parameter("spotlight_radius", val)
	, initial_spotlight_radius, expanded_spotlight_radius, expand_duration)

	tween.parallel().tween_method(func(alpha: float):
		mat.set_shader_parameter("darkness_alpha", alpha)
	, 1.0, 0.0, expand_duration)

	tween.tween_callback(func():
		visible = false
	)

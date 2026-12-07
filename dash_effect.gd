extends Node2D

@export var frame_duration: float = 0.042
var frames: Array[Texture2D] = []

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")

func _ready() -> void:
	z_index = -1
	_load_frames()
	_play_effect()

func _load_frames() -> void:
	if frames.is_empty():
		for i in range(4):
			var tex: Texture2D = _load_texture_safe("res://sprites/effects/dash/dash_frame_%d.png" % i)
			if tex != null:
				frames.append(tex)

func setup(pos: Vector2, dash_dir: Vector2, scale_multiplier: float = 1.0) -> void:
	global_position = pos
	# Hadapkan kepulan asap ke arah belakang gerakan lari dash
	rotation = (-dash_dir).angle()
	scale = Vector2(scale_multiplier, scale_multiplier)

func _play_effect() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D")

	var tween: Tween = create_tween()
	var total_frames: int = frames.size()

	if total_frames > 0:
		for i in range(total_frames):
			var tex: Texture2D = frames[i]
			tween.tween_callback(func():
				if sprite != null and tex != null:
					sprite.texture = tex
			)
			tween.tween_interval(frame_duration)
	else:
		tween.tween_interval(0.18)

	# Fade out lembut di akhir kepulan asap
	tween.tween_property(self, "modulate:a", 0.0, 0.05)
	tween.tween_callback(queue_free)

func _load_texture_safe(res_path: String) -> Texture2D:
	var tex = load(res_path)
	if tex != null and tex is Texture2D:
		return tex
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(global_path):
		var img: Image = Image.load_from_file(global_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

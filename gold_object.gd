extends Area2D

@export var gold_amount: int = 10

@onready var prompt_label: Label = get_node_or_null("PromptLabel")
@onready var visual: Node2D = get_node_or_null("Visual")
@onready var gold_sprite: Sprite2D = get_node_or_null("Visual/GoldSprite")

var float_time: float = 0.0
var is_collected: bool = false

func _ready() -> void:
	add_to_group("gold_objects")
	add_to_group("clue_objects")
	if prompt_label != null:
		prompt_label.visible = false
	if gold_sprite != null and gold_sprite.texture == null:
		var global_path: String = ProjectSettings.globalize_path("res://sprites/ui/item_gold.png")
		if FileAccess.file_exists(global_path):
			var img: Image = Image.load_from_file(global_path)
			if img != null and not img.is_empty():
				gold_sprite.texture = ImageTexture.create_from_image(img)

func _process(delta: float) -> void:
	if is_collected:
		return
	float_time += delta * 4.0
	if visual != null:
		visual.position.y = sin(float_time) * 3.5

func show_prompt(active: bool) -> void:
	if prompt_label != null and not is_collected:
		prompt_label.visible = active

func collect() -> int:
	if is_collected:
		return 0
	is_collected = true
	AudioManager.play_sfx("pickup_gold", -1.0, 0.05)
	if prompt_label != null:
		prompt_label.visible = false

	# Animasi efek pengambilan gold (membesar dan memudar)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.6, 1.6), 0.16)
	tween.tween_property(self, "modulate:a", 0.0, 0.16)
	tween.chain().tween_callback(queue_free)

	return gold_amount

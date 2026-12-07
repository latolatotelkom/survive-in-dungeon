extends Area2D

@export var heal_amount: int = 30

@onready var prompt_label: Label = get_node_or_null("PromptLabel")
@onready var visual: Node2D = get_node_or_null("Visual")
@onready var health_sprite: Sprite2D = get_node_or_null("Visual/HealthSprite")

var float_time: float = 0.0
var is_collected: bool = false

func _ready() -> void:
	add_to_group("heal_spells")
	if prompt_label != null:
		prompt_label.visible = false
	if health_sprite != null and health_sprite.texture == null:
		var global_path: String = ProjectSettings.globalize_path("res://sprites/ui/item_health.png")
		if FileAccess.file_exists(global_path):
			var img: Image = Image.load_from_file(global_path)
			if img != null and not img.is_empty():
				health_sprite.texture = ImageTexture.create_from_image(img)

	# Izinkan pengambilan langsung saat player bersentuhan (walk-over)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if is_collected:
		return
	float_time += delta * 4.0
	if visual != null:
		visual.position.y = sin(float_time) * 3.5

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		use_heal(body)

func show_prompt(active: bool) -> void:
	if prompt_label != null and not is_collected:
		prompt_label.visible = active

func use_heal(player_node: Node2D) -> void:
	if is_collected:
		return
	is_collected = true
	AudioManager.play_sfx("pickup_hp", -1.0, 0.02)

	if prompt_label != null:
		prompt_label.visible = false

	# Pulihkan HP player
	if is_instance_valid(player_node) and player_node.has_method("heal"):
		player_node.heal(heal_amount)

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_notification", "💚 +%d HP dari Spell Heal!" % heal_amount)

	# Animasi efek pengambilan heal (membesar dan memudar hijau)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.7, 1.7), 0.18)
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(queue_free)

	print("Spell Heal berhasil diambil! Memulihkan %d HP." % heal_amount)

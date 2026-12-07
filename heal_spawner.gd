extends Node2D

@export var heal_scene: PackedScene = preload("res://heal_spell.tscn")
@export var spawn_interval: float = 10.0
@export var min_spawn_dist: float = 180.0
@export var max_spawn_dist: float = 380.0
@export var spawn_initial: bool = true

@onready var timer: Timer = get_node_or_null("SpawnTimer")

func _ready() -> void:
	add_to_group("heal_spawner")

	if timer == null:
		timer = Timer.new()
		timer.name = "SpawnTimer"
		add_child(timer)

	timer.wait_time = spawn_interval
	timer.autostart = true
	timer.one_shot = false
	if not timer.timeout.is_connected(spawn_heal):
		timer.timeout.connect(spawn_heal)
	timer.start()

	print("Heal Spawner aktif! Spell Heal spawn setiap %s detik." % str(spawn_interval))

	if spawn_initial:
		call_deferred("spawn_heal")

func spawn_heal() -> void:
	if heal_scene == null:
		return

	var player = get_tree().get_first_node_in_group("player")
	var center_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(player):
		center_pos = player.global_position

	# Tentukan sudut dan jarak acak di sekitar player
	var angle: float = randf() * TAU
	var dist: float = randf_range(min_spawn_dist, max_spawn_dist)
	var spawn_pos: Vector2 = center_pos + Vector2(cos(angle), sin(angle)) * dist

	var heal_inst = heal_scene.instantiate()
	heal_inst.global_position = spawn_pos

	var container = get_tree().current_scene.get_node_or_null("HealContainer")
	if container != null:
		container.add_child(heal_inst)
	else:
		get_parent().add_child(heal_inst)

	print("Spell Heal baru spawn di koordinat acak: ", spawn_pos)
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_notification", "💚 Spell Heal baru muncul!")

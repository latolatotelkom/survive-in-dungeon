extends Node2D

@export var gold_scene: PackedScene = preload("res://gold_object.tscn")
@export var min_spawn_dist: float = 180.0
@export var max_spawn_dist: float = 380.0
@export var initial_gold_count: int = 2

func _ready() -> void:
	add_to_group("gold_spawner")
	# Spawn gold awal
	call_deferred("_spawn_initial_golds")

func _spawn_initial_golds() -> void:
	for i in range(initial_gold_count):
		spawn_gold()

func on_gold_collected() -> void:
	# Saat satu gold diambil, spawn gold baru setelah jeda singkat
	get_tree().create_timer(1.2).timeout.connect(func():
		spawn_gold()
	)

func spawn_gold() -> void:
	if gold_scene == null:
		return

	var player = get_tree().get_first_node_in_group("player")
	var center_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(player):
		center_pos = player.global_position

	# Posisi acak melingkar di sekitar player
	var angle: float = randf() * TAU
	var dist: float = randf_range(min_spawn_dist, max_spawn_dist)
	var spawn_pos: Vector2 = center_pos + Vector2(cos(angle), sin(angle)) * dist

	var gold_inst = gold_scene.instantiate()
	gold_inst.global_position = spawn_pos

	var container = get_tree().current_scene.get_node_or_null("GoldContainer")
	if container != null:
		container.add_child(gold_inst)
	else:
		get_parent().add_child(gold_inst)

	print("Gold baru spawn di lokasi acak: ", spawn_pos)
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_notification", "✨ Gold baru muncul!")

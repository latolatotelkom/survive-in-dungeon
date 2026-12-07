extends Node2D

@export var enemy_scene: PackedScene = preload("res://enemy.tscn")
@export var spawn_interval: float = 3.0
@export var min_spawn_distance: float = 240.0
@export var max_spawn_distance: float = 380.0
@export var spawn_first_enemy_immediately: bool = true

@onready var timer: Timer = get_node_or_null("SpawnTimer")

func _ready() -> void:
	if timer == null:
		timer = Timer.new()
		timer.name = "SpawnTimer"
		add_child(timer)

	timer.wait_time = spawn_interval
	timer.autostart = true
	timer.one_shot = false
	if not timer.timeout.is_connected(spawn_enemy):
		timer.timeout.connect(spawn_enemy)
	timer.start()

	print("Enemy Spawner aktif! Musuh spawn setiap %s detik." % str(spawn_interval))

	if spawn_first_enemy_immediately:
		# Panggil spawn pertama saat game dimulai
		call_deferred("spawn_enemy")

func spawn_enemy() -> void:
	if enemy_scene == null:
		push_warning("EnemySpawner: enemy_scene belum diset!")
		return

	var player = get_tree().get_first_node_in_group("player")
	var center_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(player):
		center_pos = player.global_position

	# Tentukan sudut dan jarak acak mengelilingi player
	var random_angle: float = randf() * TAU
	var random_dist: float = randf_range(min_spawn_distance, max_spawn_distance)
	var spawn_pos: Vector2 = center_pos + Vector2(cos(random_angle), sin(random_angle)) * random_dist

	var enemy_instance = enemy_scene.instantiate()
	enemy_instance.global_position = spawn_pos

	# Berikan target player langsung ke musuh
	if is_instance_valid(player) and "rayyan_node" in enemy_instance:
		enemy_instance.rayyan_node = player

	# Masukkan ke dalam container Enemies jika ada, atau ke parent
	var enemies_container = get_tree().current_scene.get_node_or_null("Enemies")
	if enemies_container != null:
		enemies_container.add_child(enemy_instance)
	else:
		get_parent().add_child(enemy_instance)

	print("Musuh baru spawn di koordinat: ", spawn_pos)

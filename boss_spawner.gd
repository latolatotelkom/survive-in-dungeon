extends Node2D

@export var boss_scene: PackedScene = preload("res://boss.tscn")
@export var initial_spawn_delay: float = 60.0
@export var respawn_delay: float = 60.0
@export var spawn_distance_min: float = 240.0
@export var spawn_distance_max: float = 340.0

var active_boss: Node2D = null
var boss_timer: float = 60.0
var is_timer_active: bool = true
var has_warned_10s: bool = false

func _ready() -> void:
	boss_timer = initial_spawn_delay
	is_timer_active = true
	has_warned_10s = false
	print("BossSpawner siap: Boss pertama akan muncul dalam %.1f detik!" % boss_timer)

func _process(delta: float) -> void:
	if not is_timer_active:
		return

	boss_timer -= delta

	# Peringatan 10 detik sebelum kemunculan boss
	if not has_warned_10s and boss_timer <= 10.0 and boss_timer > 0.0:
		has_warned_10s = true
		if get_tree().has_group("game_manager"):
			get_tree().call_group("game_manager", "show_notification", "⚠️ HAWA MENGERIKAN MENDEKAT... (10 Detik) ⚠️")

	if boss_timer <= 0.0:
		is_timer_active = false
		spawn_boss()

func spawn_boss() -> void:
	if boss_scene == null:
		push_warning("BossSpawner: boss_scene belum diset!")
		return

	if is_instance_valid(active_boss):
		print("Boss masih hidup, tunda spawn boss baru.")
		return

	var player = get_tree().get_first_node_in_group("player")
	var center_pos: Vector2 = Vector2.ZERO
	if is_instance_valid(player):
		center_pos = player.global_position

	# Posisi spawn mengelilingi player pada jarak yang aman & dramatis
	var random_angle: float = randf() * TAU
	var random_dist: float = randf_range(spawn_distance_min, spawn_distance_max)
	var spawn_pos: Vector2 = center_pos + Vector2(cos(random_angle), sin(random_angle)) * random_dist

	var boss_instance = boss_scene.instantiate()
	boss_instance.global_position = spawn_pos
	active_boss = boss_instance

	# Berikan target pemain langsung
	if is_instance_valid(player) and "rayyan_node" in boss_instance:
		boss_instance.rayyan_node = player

	# Hubungkan sinyal HP dan kekalahan boss ke Spawner & HUD
	if boss_instance.has_signal("boss_hp_changed"):
		boss_instance.boss_hp_changed.connect(_on_boss_hp_changed)
	if boss_instance.has_signal("boss_defeated"):
		boss_instance.boss_defeated.connect(_on_boss_defeated)

	# Masukkan ke container Enemies jika ada, atau ke current scene
	var enemies_container = get_tree().current_scene.get_node_or_null("Enemies")
	if enemies_container != null:
		enemies_container.add_child(boss_instance)
	else:
		get_parent().add_child(boss_instance)

	# Tampilkan Bar Boss di HUD & putar SFX + BGM pertarungan Boss
	AudioManager.play_sfx("boss_spawn", 2.0, 0.0)
	AudioManager.play_bgm("boss", 1.0)
	var max_hp = boss_instance.max_health if "max_health" in boss_instance else 70
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_boss_bar", "👑 LORD REAPER (BOSS)", max_hp)
		get_tree().call_group("game_manager", "show_notification", "⚠️ PERINGATAN: LORD REAPER MUNCUL! ⚠️")

	print("👑 LORD REAPER berhasil spawn di koordinat: ", spawn_pos)

func _on_boss_hp_changed(cur_hp: int, max_hp: int) -> void:
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "update_boss_hp", cur_hp, max_hp)

func _on_boss_defeated() -> void:
	print("Boss dikalahkan! Spawner memulai hitung mundur 60 detik untuk boss berikutnya.")
	active_boss = null

	# Sembunyikan Bar Boss di HUD
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "hide_boss_bar")

	# Mulai timer 60 detik untuk kemunculan boss berikutnya
	boss_timer = respawn_delay
	is_timer_active = true
	has_warned_10s = false

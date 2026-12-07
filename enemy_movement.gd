extends CharacterBody2D

@export var movement_speed: float = 75.0
@export var health: int = 3
@export var max_health: int = 3
@export var attack_range: float = 26.0
@export var attack_damage: int = 15
@export var attack_cooldown: float = 1.1
@export var rayyan_node: CharacterBody2D

@export_group("Enemy Sprites (4 Arah)")
@export var texture_down: Texture2D = preload("res://sprites/enemy/enemy_down.png")
@export var texture_up: Texture2D = preload("res://sprites/enemy/enemy_up.png")
@export var texture_left: Texture2D = preload("res://sprites/enemy/enemy_left.png")
@export var texture_right: Texture2D = preload("res://sprites/enemy/enemy_right.png")

var knockback_velocity: Vector2 = Vector2.ZERO
var can_attack: bool = true
var is_attacking: bool = false
var is_dead: bool = false
var facing_direction: Vector2 = Vector2.DOWN
var base_sprite_scale: Vector2 = Vector2(0.11, 0.11)
# Skala khusus untuk attack frames (200x170px) agar ukuran dunia sama dengan idle (512x512 * 0.11 = ~56px)
var attack_sprite_scale: Vector2 = Vector2(0.306, 0.306)
var walk_bob_time: float = 0.0
var flash_tween: Tween = null

# Walk animation system (4 arah, 4 frame per arah)
var walk_frames_down: Array[Texture2D] = []
var walk_frames_up: Array[Texture2D] = []
var walk_frames_right: Array[Texture2D] = []
var walk_frames_left: Array[Texture2D] = []
var walk_anim_frame: int = 0
var walk_anim_timer: float = 0.0
const WALK_FPS: float = 7.5

# Attack animation system
var attack_frames_down: Array[Texture2D] = []
var attack_frames_up: Array[Texture2D] = []
var attack_frames_right: Array[Texture2D] = []
var attack_frames_left: Array[Texture2D] = []
var attack_anim_frame: int = 0
var attack_anim_timer: float = 0.0
const ATTACK_FPS: float = 11.0   # frame per detik animasi serangan
var current_attack_frames: Array[Texture2D] = []
var is_playing_attack_anim: bool = false

@onready var enemy_sprite: Sprite2D = get_node_or_null("EnemySprite")
@onready var health_fill: Polygon2D = get_node_or_null("HealthBar/HealthFill")

func _ready() -> void:
	add_to_group("enemies")
	modulate = Color.WHITE
	max_health = health

	# Load idle textures (fallback)
	if texture_down == null:
		texture_down = _load_texture_safe("res://sprites/enemy/enemy_down.png")
	if texture_up == null:
		texture_up = _load_texture_safe("res://sprites/enemy/enemy_up.png")
	if texture_left == null:
		texture_left = _load_texture_safe("res://sprites/enemy/enemy_left.png")
	if texture_right == null:
		texture_right = _load_texture_safe("res://sprites/enemy/enemy_right.png")

	# Load walk animation frames per direction
	walk_frames_down = _load_attack_frames("res://sprites/enemy/walk_down", "walk_down", 4)
	walk_frames_up = _load_attack_frames("res://sprites/enemy/walk_up", "walk_up", 4)
	walk_frames_right = _load_attack_frames("res://sprites/enemy/walk_right", "walk_right", 4)
	walk_frames_left = _load_attack_frames("res://sprites/enemy/walk_left", "walk_left", 4)

	# Load attack animation frames per direction
	attack_frames_down = _load_attack_frames("res://sprites/enemy/attack_down", "attack_down", 6)
	attack_frames_up = _load_attack_frames("res://sprites/enemy/attack_up", "attack_up", 6)
	attack_frames_right = _load_attack_frames("res://sprites/enemy/attack_right", "attack_right", 6)
	attack_frames_left = _load_attack_frames("res://sprites/enemy/attack_left", "attack_left", 6)

	if enemy_sprite != null and texture_down != null:
		enemy_sprite.texture = texture_down
		enemy_sprite.scale = base_sprite_scale

	_find_player()
	_update_health_bar()

func _load_attack_frames(dir_path: String, prefix: String, count: int) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for i in range(count):
		var path = "%s/%s_%d.png" % [dir_path, prefix, i]
		var tex = _load_texture_safe(path)
		if tex != null:
			frames.append(tex)
	if frames.size() > 0:
		print("Enemy attack frames loaded: %s (%d frames)" % [prefix, frames.size()])
	return frames

func _find_player() -> void:
	if not is_instance_valid(rayyan_node):
		var player = get_tree().get_first_node_in_group("player")
		if player is CharacterBody2D:
			rayyan_node = player

func _process(delta: float) -> void:
	# Advance attack animation frames
	if is_playing_attack_anim and not current_attack_frames.is_empty():
		attack_anim_timer += delta
		var frame_dur: float = 1.0 / ATTACK_FPS
		if attack_anim_timer >= frame_dur:
			attack_anim_timer -= frame_dur
			attack_anim_frame += 1
			if attack_anim_frame >= current_attack_frames.size():
				# Animation finished - idle will take over
				attack_anim_frame = current_attack_frames.size() - 1
				is_playing_attack_anim = false
			if enemy_sprite != null and attack_anim_frame < current_attack_frames.size():
				enemy_sprite.texture = current_attack_frames[attack_anim_frame]
				# Frame 3 = puncak tebasan: squash & stretch ringan dengan skala attack yang benar
				if attack_anim_frame == 3:
					enemy_sprite.scale = attack_sprite_scale * Vector2(1.08, 0.94)
				else:
					enemy_sprite.scale = attack_sprite_scale

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not is_instance_valid(rayyan_node):
		_find_player()
		if not is_instance_valid(rayyan_node):
			return

	var dist_to_player: float = global_position.distance_to(rayyan_node.global_position)
	var direction: Vector2 = (rayyan_node.global_position - global_position).normalized()

	# Redam knockback perlahan
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 550.0 * delta)

	# Gaya pemisahan antar sesama musuh agar tidak bertumpuk / mengunci pemain
	var separation_force: Vector2 = _get_separation_vector()

	if not is_attacking:
		facing_direction = direction

		# Cek apakah musuh berada dalam jarak serang & siap menyerang
		if dist_to_player <= attack_range and can_attack:
			_perform_attack(direction)
		elif dist_to_player < 22.0:
			# Jarak terlalu dekat: mundur perlahan agar tidak menyangkut
			_update_walk_animation(delta)
			velocity = (-direction * 50.0) + separation_force + knockback_velocity
			move_and_slide()
		elif not can_attack and dist_to_player <= attack_range + 8.0:
			# Sedang cooldown serangan: jaga jarak dan bergerak memutar (strafing)
			_update_walk_animation(delta)
			var strafe_dir: Vector2 = direction.orthogonal()
			velocity = (strafe_dir * 35.0) + separation_force + knockback_velocity
			move_and_slide()
		else:
			# Jarak normal: kejar pemain dengan animasi jalan 4 arah
			_update_walk_animation(delta)
			velocity = (direction * movement_speed) + separation_force + knockback_velocity
			move_and_slide()
	else:
		# Saat animasi menyerang, hanya terapkan knockback / lunge
		velocity = knockback_velocity
		move_and_slide()

func _get_separation_vector() -> Vector2:
	var force: Vector2 = Vector2.ZERO
	var enemies = get_tree().get_nodes_in_group("enemies")
	for other in enemies:
		if other != self and is_instance_valid(other) and other is CharacterBody2D:
			var diff: Vector2 = global_position - other.global_position
			var dist_sq: float = diff.length_squared()
			if dist_sq > 0.01 and dist_sq < 400.0:
				var d: float = sqrt(dist_sq)
				force += (diff / d) * ((20.0 - d) * 3.0)
	return force

func _get_walk_frames_for_direction() -> Array[Texture2D]:
	if abs(facing_direction.x) >= abs(facing_direction.y):
		return walk_frames_right if facing_direction.x > 0 else walk_frames_left
	else:
		return walk_frames_down if facing_direction.y > 0 else walk_frames_up

func _update_walk_animation(delta: float) -> void:
	if enemy_sprite == null or is_attacking:
		return
	var frames: Array[Texture2D] = _get_walk_frames_for_direction()
	if frames.is_empty():
		_update_facing_visuals()
		return
	walk_anim_timer += delta
	var frame_dur: float = 1.0 / WALK_FPS
	if walk_anim_timer >= frame_dur:
		walk_anim_timer -= frame_dur
		walk_anim_frame = (walk_anim_frame + 1) % frames.size()
	enemy_sprite.texture = frames[walk_anim_frame % frames.size()]
	enemy_sprite.scale = base_sprite_scale

func _get_attack_frames_for_direction() -> Array[Texture2D]:
	# Pilih set frame serangan sesuai arah hadap musuh
	if abs(facing_direction.x) >= abs(facing_direction.y):
		if facing_direction.x > 0:
			return attack_frames_right if attack_frames_right.size() > 0 else []
		else:
			return attack_frames_left if attack_frames_left.size() > 0 else []
	else:
		if facing_direction.y > 0:
			return attack_frames_down if attack_frames_down.size() > 0 else []
		else:
			return attack_frames_up if attack_frames_up.size() > 0 else []

func _update_facing_visuals() -> void:
	if enemy_sprite == null or is_attacking:
		return

	# Ganti sprite idle sesuai arah
	if abs(facing_direction.x) >= abs(facing_direction.y):
		if facing_direction.x > 0:
			if texture_right != null:
				enemy_sprite.texture = texture_right
		else:
			if texture_left != null:
				enemy_sprite.texture = texture_left
	else:
		if facing_direction.y > 0:
			if texture_down != null:
				enemy_sprite.texture = texture_down
		else:
			if texture_up != null:
				enemy_sprite.texture = texture_up

	enemy_sprite.scale = base_sprite_scale

func _perform_attack(attack_dir: Vector2) -> void:
	is_attacking = true
	can_attack = false
	facing_direction = attack_dir

	# Pilih frame animasi serang berdasarkan arah
	current_attack_frames = _get_attack_frames_for_direction()

	if current_attack_frames.size() > 0:
		# Mulai animasi attack frame
		attack_anim_frame = 0
		attack_anim_timer = 0.0
		is_playing_attack_anim = true
		if enemy_sprite != null:
			enemy_sprite.texture = current_attack_frames[0]
			enemy_sprite.scale = attack_sprite_scale  # Skala disesuaikan agar tidak mengecil
	else:
		# Fallback: tidak ada frames, tampilkan idle + squash
		_update_facing_visuals()
		if enemy_sprite != null:
			enemy_sprite.scale = base_sprite_scale

	# Flash oranye sebagai telegraph serangan
	_flash_effect(Color(3.0, 0.8, 0.2, 1.0), 0.18)

	# Lunge ke arah player saat memulai serangan
	knockback_velocity = attack_dir * 160.0

	# Hitung durasi total animasi serangan
	var total_anim_dur: float = current_attack_frames.size() / ATTACK_FPS if current_attack_frames.size() > 0 else 0.3

	# Frame ke-3 (puncak tebasan): cek hit ke player
	var hit_delay: float = 3.0 / ATTACK_FPS
	get_tree().create_timer(hit_delay).timeout.connect(_check_attack_hit.bind(attack_dir))

	# Setelah animasi selesai: kembalikan ke idle
	var finish_delay: float = total_anim_dur + 0.05
	get_tree().create_timer(finish_delay).timeout.connect(_finish_attack)

	# Cooldown sebelum musuh bisa menyerang lagi
	get_tree().create_timer(attack_cooldown).timeout.connect(_reset_attack_cooldown)

func _check_attack_hit(attack_dir: Vector2) -> void:
	if is_dead or not is_instance_valid(rayyan_node):
		return
	var dist: float = global_position.distance_to(rayyan_node.global_position)
	if dist <= attack_range + 14.0 and rayyan_node.has_method("take_damage"):
		rayyan_node.take_damage(attack_damage, attack_dir)
		print("Enemy menyerang player! Damage: %d" % attack_damage)
		# Recoil mundur sedikit setelah menghantam agar tidak melekat
		knockback_velocity = -attack_dir * 85.0

func _finish_attack() -> void:
	if is_dead:
		return
	is_attacking = false
	is_playing_attack_anim = false
	_update_facing_visuals()

func _reset_attack_cooldown() -> void:
	can_attack = true

func take_damage(damage: int, knockback_dir: Vector2 = Vector2.ZERO) -> void:
	if is_dead:
		return

	# Interupsi animasi serangan saat terkena
	if is_attacking:
		is_attacking = false
		is_playing_attack_anim = false

	health -= damage
	AudioManager.play_sfx("hit_armor", -1.5, 0.08)
	print("Enemy terkena %d damage! Sisa HP: %d" % [damage, health])

	if knockback_dir != Vector2.ZERO:
		knockback_velocity = knockback_dir * 240.0

	# Flash putih saat terkena serangan
	_flash_effect(Color(3.5, 3.5, 3.5, 1.0), 0.10)

	_update_health_bar()

	if health <= 0:
		_die()

func _flash_effect(flash_color: Color, duration: float) -> void:
	if is_dead:
		return
	if flash_tween != null and flash_tween.is_valid():
		flash_tween.kill()

	modulate = flash_color
	flash_tween = create_tween()
	flash_tween.tween_property(self, "modulate", Color.WHITE, duration)

func _die() -> void:
	is_dead = true
	is_attacking = false
	is_playing_attack_anim = false
	velocity = Vector2.ZERO
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	if flash_tween != null and flash_tween.is_valid():
		flash_tween.kill()

	AudioManager.play_sfx("enemy_die", -1.0, 0.07)
	print("Enemy Tengkorak dikalahkan!")

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "add_kill")

	# Animasi fade out halus saat musuh mati
	var tween: Tween = create_tween()
	if enemy_sprite != null:
		tween.tween_property(enemy_sprite, "scale", base_sprite_scale * 0.7, 0.2)
	tween.parallel().tween_property(self, "modulate", Color(1.0, 1.0, 1.0, 0.0), 0.2)
	tween.tween_callback(queue_free)

func _update_health_bar() -> void:
	if health_fill != null:
		var ratio: float = clampf(float(health) / float(max_health), 0.0, 1.0)
		health_fill.scale.x = ratio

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

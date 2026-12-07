extends CharacterBody2D

@export var movement_speed: float = 110.0
@export var max_health: int = 100
@export var current_health: int = 100
@export var max_energy: float = 100.0
@export var current_energy: float = 100.0
@export var energy_recharge_rate: float = 12.0
@export var dash_energy_cost: float = 25.0
@export var attack_damage: int = 1
@export var attack_cooldown: float = 0.28

@export_group("Player Sprites (4 Arah)")
@export var texture_down: Texture2D = preload("res://sprites/player/player_down.png")
@export var texture_up: Texture2D = preload("res://sprites/player/player_up.png")
@export var texture_left: Texture2D = preload("res://sprites/player/player_left.png")
@export var texture_right: Texture2D = preload("res://sprites/player/player_right.png")

@export_group("Attack Animation Sprites (6 Frame per Arah)")
@export var attack_frames_down: Array[Texture2D] = []
@export var attack_frames_up: Array[Texture2D] = []
@export var attack_frames_left: Array[Texture2D] = []
@export var attack_frames_right: Array[Texture2D] = []
@export var attack_frame_duration: float = 0.045

@export_group("Dash Effect")
@export var dash_effect_scene: PackedScene = preload("res://dash_effect.tscn")

var is_attacking: bool = false
var can_attack: bool = true
var is_invulnerable: bool = false
var is_dead: bool = false
var attack_tween: Tween = null
var flash_tween: Tween = null

# Mekanik Dash
var is_dashing: bool = false
var dash_timer: float = 0.0
var dash_duration: float = 0.18
var dash_cooldown: float = 0.25
var can_dash: bool = true
var dash_direction: Vector2 = Vector2.RIGHT

# Mekanik Skill Khusus (Berputar 3 Detik)
var is_spinning: bool = false
var spin_timer: float = 0.0
var spin_duration: float = 3.0
var spin_hit_interval: float = 0.25
var spin_hit_timer: float = 0.0
var spin_sprite_index: int = 0
var spin_sprite_timer: float = 0.0

var facing_direction: Vector2 = Vector2.DOWN
var knockback_velocity: Vector2 = Vector2.ZERO
var hit_targets: Array[Node] = []
var base_sprite_scale: Vector2 = Vector2(0.11, 0.11)
var walk_bob_time: float = 0.0
var walk_frames_right: Array[Texture2D] = []
var walk_frames_left: Array[Texture2D] = []
var walk_frames_down: Array[Texture2D] = []
var walk_frames_up: Array[Texture2D] = []
var walk_anim_frame: int = 0
var walk_anim_timer: float = 0.0
const WALK_FPS: float = 8.5

@onready var player_sprite: Sprite2D = get_node_or_null("PlayerSprite")
@onready var sword_pivot: Node2D = get_node_or_null("SwordPivot")
@onready var sword_area: Area2D = get_node_or_null("SwordPivot/SwordArea")
@onready var slash_effect: Polygon2D = get_node_or_null("SwordPivot/SwordArea/SwordSlash")
@onready var energy_aura: Polygon2D = get_node_or_null("EnergyFullAura")
@onready var whirlwind_effect: Node2D = get_node_or_null("SpinWhirlwind")

func _ready() -> void:
	add_to_group("player")
	modulate = Color.WHITE
	current_health = max_health
	current_energy = max_energy
	print("Rayyan Ksatria siap! HP: %d/%d | Energi: %d/%d" % [current_health, max_health, int(current_energy), int(max_energy)])

	# Fallback load jika diperlukan
	if texture_down == null:
		texture_down = _load_texture_safe("res://sprites/player/player_down.png")
	if texture_up == null:
		texture_up = _load_texture_safe("res://sprites/player/player_up.png")
	if texture_left == null:
		texture_left = _load_texture_safe("res://sprites/player/player_left.png")
	if texture_right == null:
		texture_right = _load_texture_safe("res://sprites/player/player_right.png")

	if player_sprite != null and texture_down != null:
		player_sprite.texture = texture_down
		player_sprite.scale = base_sprite_scale

	# Muat frame animasi serangan & jalan (walk 4 arah)
	_load_attack_sprites()
	_load_walk_sprites()

	call_deferred("_sync_initial_stats")
	_update_facing_visuals()

	if sword_area != null:
		sword_area.visible = false
		sword_area.monitoring = false
		if not sword_area.body_entered.is_connected(_on_sword_body_entered):
			sword_area.body_entered.connect(_on_sword_body_entered)
		if not sword_area.area_entered.is_connected(_on_sword_area_entered):
			sword_area.area_entered.connect(_on_sword_area_entered)

func _sync_initial_stats() -> void:
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "update_player_hp", current_health, max_health)
		get_tree().call_group("game_manager", "update_player_energy", current_energy, max_energy)

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	# 1. Otomatis Recharge Energi (hanya saat tidak sedang spin attack)
	if not is_spinning and current_energy < max_energy:
		var prev_energy: float = current_energy
		current_energy = minf(current_energy + energy_recharge_rate * delta, max_energy)
		if prev_energy < max_energy and current_energy >= max_energy:
			AudioManager.play_sfx("energy_full", -2.0, 0.0)

	# Update visual aura saat energi penuh
	_update_energy_aura()

	# Sync status energi ke HUD setiap frame
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "update_player_energy", current_energy, max_energy)

	# 2. Proses Skill Dash
	if is_dashing:
		dash_timer -= delta
		velocity = dash_direction * (movement_speed * 3.4)
		move_and_slide()
		if dash_timer <= 0.0:
			is_dashing = false
			is_invulnerable = false
			set_collision_mask_value(3, true)
		return

	# 3. Proses Skill Khusus Berputar (Spin Attack) selama 3 detik
	if is_spinning:
		spin_timer -= delta
		spin_hit_timer -= delta
		spin_sprite_timer -= delta

		# Putar pedang dan efek angin topan 360 derajat secara cepat
		if sword_pivot != null:
			sword_pivot.rotation += delta * 24.0
		if whirlwind_effect != null:
			whirlwind_effect.rotation -= delta * 16.0

		# Efek memutar sprite karakter 360 derajat secara cepat selama spin
		if spin_sprite_timer <= 0.0:
			spin_sprite_timer = 0.075
			spin_sprite_index = (spin_sprite_index + 1) % 4
			var spin_textures = [texture_right, texture_down, texture_left, texture_up]
			if player_sprite != null and spin_textures[spin_sprite_index] != null:
				player_sprite.texture = spin_textures[spin_sprite_index]

		# Tiap interval (0.25s), refresh target agar musuh terkena hit berulang kali
		if spin_hit_timer <= 0.0:
			spin_hit_timer = spin_hit_interval
			hit_targets.clear()
			_check_sword_overlaps()

		# Player tetap bisa bergerak saat berputar
		var spin_input: Vector2 = _get_move_input()
		velocity = spin_input * (movement_speed * 1.1)
		move_and_slide()

		if spin_timer <= 0.0:
			_stop_spin_attack()
		return

	# 4. Gerakan Normal & Kontrol Arah Hadap (Panah Kiri, Kanan, Atas, Bawah / WASD)
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 600.0 * delta)

	var input_vector: Vector2 = _get_move_input()

	# Saat menekan tombol panah / gerak:
	# Karakter memainkan animasi jalan 4 arah (Kiri, Kanan, Atas, Bawah) jika tidak sedang menyerang
	if input_vector != Vector2.ZERO:
		if not is_attacking and not is_spinning:
			facing_direction = input_vector.normalized()
			if sword_pivot != null:
				sword_pivot.rotation = facing_direction.angle()
			_update_walk_animation(delta)
	else:
		walk_bob_time = 0.0
		walk_anim_frame = 0
		walk_anim_timer = 0.0
		if player_sprite != null and not is_dashing and not is_spinning and not is_attacking:
			player_sprite.scale = base_sprite_scale
			_update_facing_visuals()

	var cur_speed: float = movement_speed
	if is_attacking:
		cur_speed *= 0.55 # Beri sedikit bobot ayunan saat menyerang

	velocity = (input_vector * cur_speed) + knockback_velocity
	move_and_slide()

func _get_move_input() -> Vector2:
	var vec: Vector2 = Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A):
		vec.x -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D):
		vec.x += 1.0
	if Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W):
		vec.y -= 1.0
	if Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S):
		vec.y += 1.0
	return vec.normalized() if vec != Vector2.ZERO else Vector2.ZERO

func _load_walk_sprites() -> void:
	for i in range(4):
		var tr = _load_texture_safe("res://sprites/player/walk_right/walk_right_%d.png" % i)
		if tr != null:
			walk_frames_right.append(tr)
		var tl = _load_texture_safe("res://sprites/player/walk_left/walk_left_%d.png" % i)
		if tl != null:
			walk_frames_left.append(tl)
		var td = _load_texture_safe("res://sprites/player/walk_down/walk_down_%d.png" % i)
		if td != null:
			walk_frames_down.append(td)
		var tu = _load_texture_safe("res://sprites/player/walk_up/walk_up_%d.png" % i)
		if tu != null:
			walk_frames_up.append(tu)

func _get_walk_frames() -> Array[Texture2D]:
	if abs(facing_direction.x) >= abs(facing_direction.y):
		return walk_frames_right if facing_direction.x > 0 else walk_frames_left
	else:
		return walk_frames_down if facing_direction.y > 0 else walk_frames_up

func _update_walk_animation(delta: float) -> void:
	if player_sprite == null:
		return
	var frames: Array[Texture2D] = _get_walk_frames()
	if frames.is_empty():
		_update_facing_visuals()
		return
	walk_anim_timer += delta
	var frame_dur: float = 1.0 / WALK_FPS
	if walk_anim_timer >= frame_dur:
		walk_anim_timer -= frame_dur
		walk_anim_frame = (walk_anim_frame + 1) % frames.size()
	player_sprite.texture = frames[walk_anim_frame % frames.size()]
	player_sprite.scale = base_sprite_scale

func _update_facing_visuals() -> void:
	# Update posisi istirahat pedang sesuai sudut arah hadap
	if not is_attacking and not is_spinning and sword_pivot != null:
		sword_pivot.rotation = facing_direction.angle()

	if player_sprite == null or is_attacking or is_spinning:
		return

	# Ganti sprite karakter sesuai arah 4 penjuru (Kanan, Kiri, Depan/Bawah, Belakang/Atas)
	if abs(facing_direction.x) >= abs(facing_direction.y):
		if facing_direction.x > 0:
			if texture_right != null:
				player_sprite.texture = texture_right # Hadap Kanan
		else:
			if texture_left != null:
				player_sprite.texture = texture_left   # Hadap Kiri
	else:
		if facing_direction.y > 0:
			if texture_down != null:
				player_sprite.texture = texture_down   # Hadap Depan
		else:
			if texture_up != null:
				player_sprite.texture = texture_up     # Hadap Belakang

func _update_energy_aura() -> void:
	if energy_aura == null:
		return
	if current_energy >= max_energy and not is_spinning:
		energy_aura.visible = true
		var pulse: float = 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.15
		energy_aura.scale = Vector2(pulse, pulse)
	else:
		energy_aura.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		if event is InputEventKey and event.pressed and (event.physical_keycode == KEY_R or event.keycode == KEY_R):
			get_tree().reload_current_scene()
		return

	# Trigger Skill Dash (Tombol SHIFT)
	if event.is_action_pressed("dash"):
		dash()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SHIFT or event.keycode == KEY_SHIFT:
			dash()

	# Trigger Skill Khusus Berputar (Tombol Q atau Klik Kanan Mouse)
	if event.is_action_pressed("special_skill"):
		activate_spin_skill()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_Q or event.keycode == KEY_Q:
			activate_spin_skill()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		activate_spin_skill()

	# Serangan Pedang Biasa
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		attack(true)
	elif event.is_action_pressed("attack"):
		attack(false)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE or event.physical_keycode == KEY_J or event.keycode == KEY_SPACE or event.keycode == KEY_J:
			attack(false)

# --- MEKANIK SKILL DASH (MENGGUNAKAN ENERGI SEDIKIT) ---
func dash() -> void:
	if is_dead or is_dashing or is_spinning or not can_dash:
		return

	if current_energy < dash_energy_cost:
		print("Energi tidak cukup untuk Dash! Butuh %d energi." % int(dash_energy_cost))
		return

	# Hentikan serangan jika sedang menyerang agar dash responsif
	if attack_tween != null and attack_tween.is_valid():
		attack_tween.kill()
	is_attacking = false
	if sword_area != null:
		sword_area.monitoring = false

	current_energy -= dash_energy_cost
	is_dashing = true
	can_dash = false
	is_invulnerable = true
	dash_timer = dash_duration
	AudioManager.play_sfx("dash", -1.0, 0.06)
	# Nonaktifkan tabrakan fisik dengan musuh selama dash agar dapat meluncur menembus musuh tanpa tersangkut
	set_collision_mask_value(3, false)

	var input_vec: Vector2 = _get_move_input()
	if input_vec != Vector2.ZERO:
		dash_direction = input_vec.normalized()
		facing_direction = dash_direction
		_update_facing_visuals()
	else:
		dash_direction = facing_direction

	# Munculkan efek asap debu dash di posisi kaki pemain
	_spawn_dash_effect(1.0)
	get_tree().create_timer(0.08).timeout.connect(func():
		if is_dashing and not is_dead:
			_spawn_dash_effect(0.75)
	)

	_flash_effect(Color(2.0, 2.5, 3.5, 0.8), dash_duration)

	get_tree().create_timer(dash_cooldown).timeout.connect(func():
		can_dash = true
	)
	print("Dash! Sisa energi: %d" % int(current_energy))

func _spawn_dash_effect(scale_mult: float = 1.0) -> void:
	if dash_effect_scene == null:
		dash_effect_scene = load("res://dash_effect.tscn")
	if dash_effect_scene == null:
		return

	var effect = dash_effect_scene.instantiate()
	var spawn_pos: Vector2 = global_position + Vector2(0, 10)
	if effect.has_method("setup"):
		effect.setup(spawn_pos, dash_direction, scale_mult)

	if get_parent() != null:
		get_parent().add_child(effect)
	else:
		get_tree().current_scene.add_child(effect)

# --- MEKANIK SKILL KHUSUS BERPUTAR 3 DETIK (ENERGI HARUS PENUH) ---
func activate_spin_skill() -> void:
	if is_dead or is_spinning or is_dashing:
		return

	if current_energy < max_energy:
		print("Skill khusus belum siap! Energi belum penuh (%d/%d)." % [int(current_energy), int(max_energy)])
		if get_tree().has_group("game_manager"):
			get_tree().call_group("game_manager", "show_notification", "⚠️ Energi belum penuh untuk Skill Khusus!")
		return

	if attack_tween != null and attack_tween.is_valid():
		attack_tween.kill()
	is_attacking = false

	current_energy = 0.0
	is_spinning = true
	spin_timer = spin_duration
	spin_hit_timer = 0.0
	spin_sprite_timer = 0.0
	spin_sprite_index = 0
	hit_targets.clear()
	AudioManager.play_sfx("skill_q", 1.0, 0.03)

	if sword_area != null:
		sword_area.visible = true
		sword_area.monitoring = true
	if slash_effect != null:
		slash_effect.visible = true
	if whirlwind_effect != null:
		whirlwind_effect.visible = true

	print("🌀 SKILL KHUSUS DIAKTIFKAN: Spin Attack 3 Detik!")
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_notification", "🌀 SKILL BERPUTAR DIAKTIFKAN!")

func _stop_spin_attack() -> void:
	is_spinning = false
	if sword_area != null:
		sword_area.visible = false
		sword_area.monitoring = false
	if slash_effect != null:
		slash_effect.visible = false
	if whirlwind_effect != null:
		whirlwind_effect.visible = false
	_update_facing_visuals()
	print("Skill khusus berputar selesai.")

# --- MEKANIK SERANGAN PEDANG (MENGHADAP & MENYERANG DENGAN ANIMASI 6 FRAME) ---
func attack(is_mouse_click: bool = false) -> void:
	if is_dead or is_spinning or not can_attack or is_attacking or sword_pivot == null or sword_area == null:
		return

	is_attacking = true
	can_attack = false
	hit_targets.clear()
	AudioManager.play_sfx("sword_slash", -2.0, 0.08)

	var input_vec: Vector2 = _get_move_input()

	if input_vec != Vector2.ZERO:
		facing_direction = input_vec.normalized()
	elif is_mouse_click:
		var to_mouse = get_global_mouse_position() - global_position
		if to_mouse.length_squared() > 16.0:
			facing_direction = to_mouse.normalized()

	# Pilih rangkaian 6 frame animasi serang sesuai arah hadap
	var current_frames: Array[Texture2D] = _get_attack_frames()

	# Pastikan skala sprite netral saat menebas agar frame tidak terdistorsi bobbing
	if player_sprite != null:
		player_sprite.scale = base_sprite_scale

	# Sudut sapuan hitbox pedang (dari -55 derajat sampai +55 derajat dari arah hadap)
	var aim_angle: float = facing_direction.angle()
	var start_angle: float = aim_angle - deg_to_rad(55.0)
	var end_angle: float = aim_angle + deg_to_rad(55.0)
	sword_pivot.rotation = start_angle

	# Poligon pedang prosedural disembunyikan karena sprite sudah memiliki gambar pedang & tebasan
	sword_area.visible = false
	if slash_effect != null:
		slash_effect.visible = false

	# Mainkan 6 frame animasi serang secara bertahap
	if attack_tween != null and attack_tween.is_valid():
		attack_tween.kill()

	attack_tween = create_tween()
	var total_frames: int = current_frames.size()

	if total_frames > 0:
		for i in range(total_frames):
			var frame_tex: Texture2D = current_frames[i]
			var frame_idx: int = i
			attack_tween.tween_callback(func():
				if player_sprite != null and frame_tex != null:
					player_sprite.texture = frame_tex

				# Putar pivot hitbox mengikuti gerak ayunan tebasan
				var sweep_ratio: float = float(frame_idx) / float(maxi(total_frames - 1, 1))
				if sword_pivot != null:
					sword_pivot.rotation = lerp_angle(start_angle, end_angle, sweep_ratio)

				# Frame 2, 3, 4: saat pedang berayun dan efek tebasan membentang, aktifkan deteksi tebasan
				if frame_idx >= 2 and frame_idx <= 4:
					if sword_area != null:
						sword_area.monitoring = true
					_check_sword_overlaps()
				elif frame_idx > 4:
					if sword_area != null:
						sword_area.monitoring = false
			)
			attack_tween.tween_interval(attack_frame_duration)
	else:
		attack_tween.tween_interval(0.24)

	# Selesai seluruh frame: kembalikan monitoring dan pulihkan sprite hadap/idle
	attack_tween.tween_callback(func():
		if sword_area != null:
			sword_area.monitoring = false
		if sword_pivot != null:
			sword_pivot.rotation = facing_direction.angle()
		is_attacking = false
		_update_facing_visuals()
	)

	# Cooldown serang
	get_tree().create_timer(attack_cooldown).timeout.connect(func():
		can_attack = true
	)

func _get_attack_frames() -> Array[Texture2D]:
	if abs(facing_direction.x) >= abs(facing_direction.y):
		if facing_direction.x > 0:
			return attack_frames_right
		else:
			return attack_frames_left
	else:
		if facing_direction.y > 0:
			return attack_frames_down
		else:
			return attack_frames_up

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

func _load_attack_sprites() -> void:
	if attack_frames_down.is_empty():
		for i in range(6):
			var tex: Texture2D = _load_texture_safe("res://sprites/player/attack_down/frame_%d.png" % i)
			if tex != null:
				attack_frames_down.append(tex)
	if attack_frames_up.is_empty():
		for i in range(6):
			var tex: Texture2D = _load_texture_safe("res://sprites/player/attack_up/frame_%d.png" % i)
			if tex != null:
				attack_frames_up.append(tex)
	if attack_frames_left.is_empty():
		for i in range(6):
			var tex: Texture2D = _load_texture_safe("res://sprites/player/attack_left/frame_%d.png" % i)
			if tex != null:
				attack_frames_left.append(tex)
	if attack_frames_right.is_empty():
		for i in range(6):
			var tex: Texture2D = _load_texture_safe("res://sprites/player/attack_right/frame_%d.png" % i)
			if tex != null:
				attack_frames_right.append(tex)

func _check_sword_overlaps() -> void:
	if not is_instance_valid(sword_area) or not sword_area.monitoring:
		return
	for body in sword_area.get_overlapping_bodies():
		_damage_target(body)
	for area in sword_area.get_overlapping_areas():
		_damage_target(area)

func _on_sword_body_entered(body: Node2D) -> void:
	if is_attacking or is_spinning:
		_damage_target(body)

func _on_sword_area_entered(area: Area2D) -> void:
	if is_attacking or is_spinning:
		_damage_target(area)

func _damage_target(target: Node) -> void:
	if not is_instance_valid(target) or target == self:
		return

	var enemy_node: Node = target
	if not enemy_node.is_in_group("enemies") and not enemy_node.has_method("take_damage"):
		var parent = target.get_parent()
		if parent != null and (parent.is_in_group("enemies") or parent.has_method("take_damage")):
			enemy_node = parent
		else:
			return

	if enemy_node in hit_targets:
		return

	hit_targets.append(enemy_node)

	var knockback_dir: Vector2 = (enemy_node.global_position - global_position).normalized()
	if knockback_dir == Vector2.ZERO:
		knockback_dir = facing_direction

	if enemy_node.has_method("take_damage"):
		var dmg: int = attack_damage
		if is_spinning:
			dmg = attack_damage * 2
		enemy_node.take_damage(dmg, knockback_dir)
		print("Tebasan pedang mengenai: %s (Dmg: %d)" % [enemy_node.name, dmg])

func take_damage(amount: int, hit_direction: Vector2 = Vector2.ZERO) -> void:
	if is_dead or is_invulnerable:
		return

	if is_spinning:
		amount = maxi(1, int(amount * 0.5))

	current_health -= amount
	current_health = maxi(current_health, 0)
	AudioManager.play_sfx("player_hurt", 0.0, 0.05)
	print("Player terkena serangan! Sisa HP: %d/%d" % [current_health, max_health])

	if hit_direction != Vector2.ZERO and not is_spinning:
		knockback_velocity = hit_direction * 220.0

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "update_player_hp", current_health, max_health)
		var vig_strength: float = 1.0 if float(current_health) / float(max_health) <= 0.35 else 0.82
		get_tree().call_group("game_manager", "flash_damage_vignette", vig_strength)

	is_invulnerable = true
	_flash_effect(Color(3.5, 0.4, 0.4, 1.0), 0.15)

	get_tree().create_timer(0.4).timeout.connect(func():
		if not is_dashing:
			is_invulnerable = false
	)

	if current_health <= 0:
		_die()

func heal(amount: int) -> void:
	if is_dead:
		return

	var old_hp: int = current_health
	current_health = mini(current_health + amount, max_health)
	var gained: int = current_health - old_hp
	print("Player pulih! +%d HP (Total HP: %d/%d)" % [gained, current_health, max_health])

	_flash_effect(Color(0.4, 3.5, 0.6, 1.0), 0.22)

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "update_player_hp", current_health, max_health)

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
	is_spinning = false
	if attack_tween != null and attack_tween.is_valid():
		attack_tween.kill()
	if flash_tween != null and flash_tween.is_valid():
		flash_tween.kill()
	is_attacking = false
	velocity = Vector2.ZERO
	set_collision_mask_value(3, true)
	print("Player gugur! Game Over.")

	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(0.4, 0.4, 0.4, 0.6), 0.3)

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_game_over")

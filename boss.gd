extends CharacterBody2D

signal boss_hp_changed(current_hp: int, max_hp: int)
signal boss_defeated()

@export var max_health: int = 70
@export var health: int = 70
@export var movement_speed: float = 52.0
@export var enraged_speed: float = 70.0
@export var attack_damage_cleave: int = 25
@export var attack_damage_claw: int = 14
@export var attack_damage_whirlwind: int = 30
@export var projectile_scene: PackedScene = preload("res://boss_projectile.tscn")
@export var gold_scene: PackedScene = preload("res://gold_object.tscn")
@export var heal_scene: PackedScene = preload("res://heal_spell.tscn")

var rayyan_node: CharacterBody2D = null
var is_dead: bool = false
var is_acting: bool = false
var is_enraged: bool = false
var facing_right: bool = true
var base_scale: Vector2 = Vector2(0.68, 0.68)
var knockback_velocity: Vector2 = Vector2.ZERO
var flash_tween: Tween = null
var current_action_dir: Vector2 = Vector2.RIGHT
var whirlwind_loops: int = 0

# Timers & Cooldowns
var can_cleave: bool = true
var can_claw: bool = true
var can_cast_ring: bool = true
var can_whirlwind: bool = true
var whirlwind_timer: float = 8.0 # First whirlwind after 8s

# Animation Data
var anim_walk: Array[Texture2D] = []
var anim_cleave: Array[Texture2D] = []
var anim_claw: Array[Texture2D] = []
var anim_whirlwind: Array[Texture2D] = []
var anim_cast_ring: Array[Texture2D] = []
var anim_roar: Array[Texture2D] = []
var anim_death: Array[Texture2D] = []

var current_anim_name: String = "walk"
var current_anim_frames: Array[Texture2D] = []
var anim_frame_idx: int = 0
var anim_frame_time: float = 0.0
var anim_fps: float = 9.0
var anim_loop: bool = true
var anim_on_frame_cb: Callable = Callable()
var anim_on_finish_cb: Callable = Callable()

@onready var boss_sprite: Sprite2D = get_node_or_null("BossSprite")
@onready var hp_fill: Polygon2D = get_node_or_null("HealthBar/HealthFill")
@onready var aoe_ring: Polygon2D = get_node_or_null("AOEIndicator")

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss")
	modulate = Color.WHITE
	health = max_health

	if aoe_ring != null:
		aoe_ring.visible = false

	_load_all_animations()
	_find_player()
	_update_local_hp_bar()

	# Start walk animation
	_play_animation("walk", anim_walk, 9.0, true)

	emit_signal("boss_hp_changed", health, max_health)
	print("💀 LORD REAPER MUNCUL! HP: %d" % max_health)

func _load_all_animations() -> void:
	anim_walk = _load_frames_from_dir("res://sprites/boss/walk", "walk", 7)
	anim_cleave = _load_frames_from_dir("res://sprites/boss/cleave", "cleave", 6)
	anim_claw = _load_frames_from_dir("res://sprites/boss/claw", "claw", 7)
	anim_whirlwind = _load_frames_from_dir("res://sprites/boss/whirlwind", "whirlwind", 4)
	anim_cast_ring = _load_frames_from_dir("res://sprites/boss/cast_ring", "cast_ring", 2)
	anim_roar = _load_frames_from_dir("res://sprites/boss/roar", "roar", 2)
	anim_death = _load_frames_from_dir("res://sprites/boss/death", "death", 6)

func _load_frames_from_dir(dir_path: String, prefix: String, count: int) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for i in range(count):
		var file_path = "%s/%s_%d.png" % [dir_path, prefix, i]
		var tex = _load_texture_safe(file_path)
		if tex != null:
			frames.append(tex)
	return frames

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

func _find_player() -> void:
	if not is_instance_valid(rayyan_node):
		var player = get_tree().get_first_node_in_group("player")
		if player is CharacterBody2D:
			rayyan_node = player

func _process(delta: float) -> void:
	# Advance animation frames
	_process_animation(delta)

	# Whirlwind cooldown timer
	if not is_dead and can_whirlwind:
		whirlwind_timer -= delta

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not is_instance_valid(rayyan_node):
		_find_player()
		if not is_instance_valid(rayyan_node):
			return

	var dist_to_player: float = global_position.distance_to(rayyan_node.global_position)
	var dir_to_player: Vector2 = (rayyan_node.global_position - global_position).normalized()

	# Dampen knockback (boss is heavy, resist knockback heavily)
	knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 700.0 * delta)

	# Facing direction update when not locked in animation
	if not is_acting:
		if dir_to_player.x > 0.05:
			facing_right = true
		elif dir_to_player.x < -0.05:
			facing_right = false
		_update_sprite_facing()

		# AI Decision Making
		if whirlwind_timer <= 0.0 and dist_to_player <= 140.0:
			_perform_whirlwind()
		elif dist_to_player <= 68.0:
			# Melee Range: Cleave or Claw
			if can_cleave and randf() < 0.6:
				_perform_cleave(dir_to_player)
			elif can_claw:
				_perform_claw(dir_to_player)
			elif can_cleave:
				_perform_cleave(dir_to_player)
			else:
				# Cooldown: Step around player slowly
				var strafe: Vector2 = dir_to_player.orthogonal()
				velocity = (strafe * 30.0) + knockback_velocity
				move_and_slide()
		elif dist_to_player >= 95.0 and can_cast_ring:
			# Long Range: Cast Ring Projectile
			_perform_cast_ring(dir_to_player)
		else:
			# Normal Chase
			var current_speed: float = enraged_speed if is_enraged else movement_speed
			velocity = (dir_to_player * current_speed) + knockback_velocity
			move_and_slide()
	else:
		# During attack action, only apply knockback or lunge
		velocity = knockback_velocity
		move_and_slide()

func _update_sprite_facing() -> void:
	if boss_sprite != null:
		var sign_x: float = 1.0 if facing_right else -1.0
		boss_sprite.scale = Vector2(sign_x * abs(base_scale.x), base_scale.y)

# ================= ANIMATION SYSTEM =================
func _play_animation(anim_name: String, frames: Array[Texture2D], fps: float, loop: bool, on_frame: Callable = Callable(), on_finish: Callable = Callable()) -> void:
	if frames.is_empty():
		return
	current_anim_name = anim_name
	current_anim_frames = frames
	anim_fps = fps
	anim_loop = loop
	anim_frame_idx = 0
	anim_frame_time = 0.0
	anim_on_frame_cb = on_frame
	anim_on_finish_cb = on_finish

	if boss_sprite != null and frames.size() > 0:
		boss_sprite.texture = frames[0]

	if anim_on_frame_cb.is_valid():
		anim_on_frame_cb.call(0)

func _process_animation(delta: float) -> void:
	if current_anim_frames.is_empty():
		return

	anim_frame_time += delta
	var frame_duration: float = 1.0 / maxf(anim_fps, 1.0)
	if anim_frame_time >= frame_duration:
		anim_frame_time -= frame_duration
		anim_frame_idx += 1

		if anim_frame_idx >= current_anim_frames.size():
			if anim_loop:
				anim_frame_idx = 0
			else:
				anim_frame_idx = current_anim_frames.size() - 1
				var cb = anim_on_finish_cb
				anim_on_finish_cb = Callable()
				if cb.is_valid():
					cb.call()
				return

		if boss_sprite != null and anim_frame_idx < current_anim_frames.size():
			boss_sprite.texture = current_anim_frames[anim_frame_idx]

		if anim_on_frame_cb.is_valid():
			anim_on_frame_cb.call(anim_frame_idx)

# ================= ATTACK 1: HEAVY CLEAVE =================
func _perform_cleave(dir: Vector2) -> void:
	is_acting = true
	can_cleave = false
	current_action_dir = dir
	facing_right = (dir.x >= 0.0)
	_update_sprite_facing()

	# Windup telegraph flash
	_flash_effect(Color(2.5, 0.8, 0.3, 1.0), 0.25)
	_play_animation("cleave", anim_cleave, 8.5, false, _on_cleave_frame, _on_action_finished)

	var cd: float = 1.3 if is_enraged else 2.0
	get_tree().create_timer(cd).timeout.connect(_reset_cleave_cooldown)

func _reset_cleave_cooldown() -> void:
	can_cleave = true

func _on_cleave_frame(frame: int) -> void:
	if frame == 3: # Frame of the giant crescent slash!
		# Lunge forward
		knockback_velocity = current_action_dir * 180.0
		# Melee slash hit check
		_check_cleave_hit(current_action_dir)
	elif frame == 4:
		knockback_velocity = -current_action_dir * 40.0

func _check_cleave_hit(dir: Vector2) -> void:
	if not is_instance_valid(rayyan_node):
		return
	var to_player: Vector2 = rayyan_node.global_position - global_position
	var dist: float = to_player.length()

	# Cone check: within 80px and in front of the boss
	if dist <= 82.0:
		var dot = dir.dot(to_player.normalized())
		if dot >= 0.2 and rayyan_node.has_method("take_damage"):
			rayyan_node.take_damage(attack_damage_cleave, dir)
			print("Lord Reaper menebas player dengan Cleave Scythe! Dmg: %d" % attack_damage_cleave)

# ================= ATTACK 2: CLAW FLURRY =================
func _perform_claw(dir: Vector2) -> void:
	is_acting = true
	can_claw = false
	current_action_dir = dir
	facing_right = (dir.x >= 0.0)
	_update_sprite_facing()

	# Small reddish telegraph
	_flash_effect(Color(2.2, 0.5, 0.5, 1.0), 0.18)
	_play_animation("claw", anim_claw, 11.0, false, _on_claw_frame, _on_action_finished)

	var cd: float = 1.2 if is_enraged else 1.8
	get_tree().create_timer(cd).timeout.connect(_reset_claw_cooldown)

func _reset_claw_cooldown() -> void:
	can_claw = true

func _on_claw_frame(frame: int) -> void:
	if frame == 2 or frame == 5:
		# Double claw strike
		knockback_velocity = current_action_dir * 120.0
		if is_instance_valid(rayyan_node):
			var dist: float = global_position.distance_to(rayyan_node.global_position)
			if dist <= 62.0 and rayyan_node.has_method("take_damage"):
				rayyan_node.take_damage(attack_damage_claw, current_action_dir)

# ================= ATTACK 3: CAST RING PROJECTILE =================
func _perform_cast_ring(dir: Vector2) -> void:
	is_acting = true
	can_cast_ring = false
	current_action_dir = dir
	facing_right = (dir.x >= 0.0)
	_update_sprite_facing()

	# Golden telegraph
	_flash_effect(Color(3.0, 2.5, 0.4, 1.0), 0.25)
	_play_animation("cast_ring", anim_cast_ring, 4.0, false, _on_cast_ring_frame, _on_action_finished)

	var cd: float = 2.8 if is_enraged else 4.5
	get_tree().create_timer(cd).timeout.connect(_reset_cast_ring_cooldown)

func _reset_cast_ring_cooldown() -> void:
	can_cast_ring = true

func _on_cast_ring_frame(frame: int) -> void:
	if frame == 1:
		_spawn_ring_projectile(current_action_dir)
		if is_enraged:
			get_tree().create_timer(0.22).timeout.connect(_spawn_second_enraged_ring)

func _spawn_second_enraged_ring() -> void:
	if not is_dead and is_instance_valid(rayyan_node):
		var new_dir = (rayyan_node.global_position - global_position).normalized()
		_spawn_ring_projectile(new_dir)

func _spawn_ring_projectile(dir: Vector2) -> void:
	if projectile_scene == null or is_dead:
		return

	var proj = projectile_scene.instantiate()
	var spawn_pos: Vector2 = global_position + Vector2(25.0 if facing_right else -25.0, -18.0)
	proj.global_position = spawn_pos
	proj.direction = dir
	get_parent().add_child(proj)
	print("Lord Reaper melemparkan Golden Chakram!")

# ================= ATTACK 4: WHIRLWIND VORTEX (AOE) =================
func _perform_whirlwind() -> void:
	is_acting = true
	can_whirlwind = false
	whirlwind_timer = 11.0
	whirlwind_loops = 0

	# Show AOE ring preview
	if aoe_ring != null:
		aoe_ring.visible = true
		aoe_ring.scale = Vector2(0.2, 0.2)
		var tw = create_tween()
		tw.tween_property(aoe_ring, "scale", Vector2.ONE, 0.4)

	_play_animation("whirlwind", anim_whirlwind, 12.0, true, _on_whirlwind_frame)
	get_tree().create_timer(11.0).timeout.connect(_reset_whirlwind_cooldown)

func _reset_whirlwind_cooldown() -> void:
	can_whirlwind = true

func _on_whirlwind_frame(frame: int) -> void:
	if frame == 0:
		whirlwind_loops += 1
		if whirlwind_loops >= 3:
			_trigger_whirlwind_damage()
			if aoe_ring != null:
				aoe_ring.visible = false
			_on_action_finished()

func _trigger_whirlwind_damage() -> void:
	if not is_instance_valid(rayyan_node):
		return
	var to_player = rayyan_node.global_position - global_position
	var dist = to_player.length()

	# Whirlwind AOE radius 105px
	if dist <= 105.0 and rayyan_node.has_method("take_damage"):
		var blast_dir = to_player.normalized() if dist > 0.1 else Vector2.UP
		rayyan_node.take_damage(attack_damage_whirlwind, blast_dir)
		print("Lord Reaper meledakkan Badai Puting Beliung! Dmg: %d" % attack_damage_whirlwind)

# ================= GENERAL ACTION FINISH =================
func _on_action_finished() -> void:
	if is_dead:
		return
	is_acting = false
	_play_animation("walk", anim_walk, 9.0, true)

# ================= ENRAGE PHASE (<50% HP) =================
func _trigger_enrage() -> void:
	is_enraged = true
	is_acting = true

	# Announce on HUD
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "show_notification", "🔥 LORD REAPER MEMASUKI MODE ENRAGE! 🔥")

	# Enrage roar animation & SFX
	AudioManager.play_sfx("boss_spawn", 0.0, 0.05)
	_flash_effect(Color(3.5, 0.4, 0.2, 1.0), 0.8)
	_play_animation("roar", anim_roar, 3.5, false, Callable(), _on_roar_finished)

func _on_roar_finished() -> void:
	if is_dead:
		return
	is_acting = false
	# Lingering orange/red tint for enrage
	var aura_tw = create_tween().set_loops()
	aura_tw.tween_property(self, "modulate", Color(1.3, 0.85, 0.7, 1.0), 0.5)
	aura_tw.tween_property(self, "modulate", Color.WHITE, 0.5)
	_play_animation("walk", anim_walk, 11.0, true)

# ================= DAMAGE & DEATH =================
func take_damage(damage: int, knockback_dir: Vector2 = Vector2.ZERO) -> void:
	if is_dead:
		return

	health -= damage
	AudioManager.play_sfx("hit_armor", 0.0, 0.06)
	print("Lord Reaper terkena %d damage! Sisa HP: %d / %d" % [damage, health, max_health])

	# Boss takes reduced knockback
	if knockback_dir != Vector2.ZERO:
		knockback_velocity = knockback_dir * 70.0

	# Flash effect
	_flash_effect(Color(3.0, 3.0, 3.0, 1.0), 0.10)

	_update_local_hp_bar()
	emit_signal("boss_hp_changed", health, max_health)

	# Check Enrage
	if not is_enraged and health <= (max_health / 2) and health > 0:
		_trigger_enrage()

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
	velocity = Vector2.ZERO
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	if aoe_ring != null:
		aoe_ring.visible = false
	if flash_tween != null and flash_tween.is_valid():
		flash_tween.kill()

	emit_signal("boss_hp_changed", 0, max_health)
	emit_signal("boss_defeated")

	AudioManager.play_sfx("enemy_die", 1.5, 0.04)
	AudioManager.play_bgm("gameplay", 1.0)
	print("🎉 LORD REAPER BERHASIL DIKALAHKAN!")

	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "add_kill")
		get_tree().call_group("game_manager", "show_notification", "🏆 LORD REAPER DIKALAHKAN! (+50 Gold) 🏆")
		get_tree().call_group("game_manager", "add_gold", 50)

	# Drop bonus rewards around boss
	_drop_rewards()

	# Play defeat collapse animation
	_play_animation("death", anim_death, 5.0, false, Callable(), _on_death_finished)

func _on_death_finished() -> void:
	var tw = create_tween()
	tw.tween_interval(0.4)
	tw.tween_property(self, "modulate:a", 0.0, 0.6)
	tw.tween_callback(queue_free)

func _drop_rewards() -> void:
	# Spawn 3-4 gold objects and 1 heal spell around death position
	var parent_scene = get_parent()
	if parent_scene == null:
		return

	if heal_scene != null:
		var heal = heal_scene.instantiate()
		heal.global_position = global_position + Vector2(0, 12)
		parent_scene.add_child(heal)

	if gold_scene != null:
		for i in range(3):
			var gold = gold_scene.instantiate()
			var angle = (float(i) / 3.0) * TAU
			gold.global_position = global_position + Vector2(cos(angle), sin(angle)) * 32.0
			parent_scene.add_child(gold)

func _update_local_hp_bar() -> void:
	if hp_fill != null:
		var ratio: float = clampf(float(health) / float(max_health), 0.0, 1.0)
		hp_fill.scale.x = ratio

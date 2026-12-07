extends Area2D

@export var speed: float = 190.0
@export var damage: int = 18
@export var lifetime: float = 3.5
@export var spin_speed: float = 16.0

var direction: Vector2 = Vector2.RIGHT
var is_active: bool = true
var time_alive: float = 0.0

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")
@onready var aura: Polygon2D = get_node_or_null("Aura")

func _ready() -> void:
	collision_layer = 0
	collision_mask = 3 # Player (layer 1/2) and environment (layer 1)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	# Sound or visual pop on spawn
	scale = Vector2(0.2, 0.2)
	var tw = create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _process(delta: float) -> void:
	if not is_active:
		return

	# Move forward
	global_position += direction * speed * delta

	# Fast spinning
	if sprite != null:
		sprite.rotation += spin_speed * delta

	if aura != null:
		aura.rotation -= spin_speed * 0.7 * delta
		var pulse = 1.0 + sin(Time.get_ticks_msec() * 0.015) * 0.15
		aura.scale = Vector2(pulse, pulse)

	time_alive += delta
	if time_alive >= lifetime:
		_dissipate()

func _on_body_entered(body: Node) -> void:
	if not is_active:
		return

	if body.is_in_group("boss") or body.is_in_group("enemies"):
		return # Jangan kenai kawan sendiri

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage, direction)
		print("Boss Chakram mengenai pemain! Damage: %d" % damage)
		_dissipate()
	elif not body.is_in_group("enemies"):
		# Terbentur dinding/objek solid
		_dissipate()

func _on_area_entered(area: Area2D) -> void:
	if not is_active:
		return
	if area.is_in_group("player_sword"):
		# Opsional: Jika ditebas pedang pemain, proyektil bisa hancur! (Memberi reward timing bagi pemain)
		AudioManager.play_sfx("hit_armor", -2.0, 0.12)
		print("Chakram boss berhasil ditebas pemain!")
		_dissipate()

func _dissipate() -> void:
	if not is_active:
		return
	is_active = false
	monitoring = false
	monitorable = false

	var tw = create_tween()
	tw.parallel().tween_property(self, "scale", Vector2(1.3, 1.3), 0.12)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)

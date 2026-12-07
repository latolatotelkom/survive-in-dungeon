extends Area2D

var nearby_objects: Array[Area2D] = []
var active_target: Area2D = null

func _ready() -> void:
	monitoring = true
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)
	print("InteractionArea siap! Mendeteksi gold & clue objects.")

func _process(_delta: float) -> void:
	_update_closest_target()

	if Input.is_action_just_pressed("interact"):
		_interact_with_target()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E or event.keycode == KEY_E:
			_interact_with_target()

func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("gold_objects") or area.is_in_group("clue_objects") or area.is_in_group("heal_spells"):
		if not nearby_objects.has(area):
			nearby_objects.append(area)

func _on_area_exited(area: Area2D) -> void:
	if area.has_method("show_prompt"):
		area.show_prompt(false)
	nearby_objects.erase(area)

func _update_closest_target() -> void:
	var closest: Area2D = null
	var closest_dist: float = INF

	# Bersihkan referensi yang sudah invalid
	var valid_objects: Array[Area2D] = []
	for obj in nearby_objects:
		if is_instance_valid(obj):
			valid_objects.append(obj)
			var dist: float = global_position.distance_to(obj.global_position)
			if dist < closest_dist:
				closest_dist = dist
				closest = obj
	nearby_objects = valid_objects

	# Update visual prompt
	if active_target != closest:
		if is_instance_valid(active_target) and active_target.has_method("show_prompt"):
			active_target.show_prompt(false)
		active_target = closest
		if is_instance_valid(active_target) and active_target.has_method("show_prompt"):
			active_target.show_prompt(true)

func _interact_with_target() -> void:
	if active_target == null or not is_instance_valid(active_target):
		return

	var target = active_target

	# Cek apakah target adalah Spell Heal
	if target.is_in_group("heal_spells") or target.has_method("use_heal"):
		if target.has_method("use_heal"):
			target.use_heal(get_parent())
		nearby_objects.erase(target)
		active_target = null
		return

	# Target adalah Gold
	var amount: int = 10
	if target.has_method("collect"):
		amount = target.collect()
	else:
		target.queue_free()

	# Simpan gold ke GameManager / HUD
	if get_tree().has_group("game_manager"):
		get_tree().call_group("game_manager", "add_gold", amount)

	# Beritahu GoldSpawner bahwa gold berhasil diambil
	if get_tree().has_group("gold_spawner"):
		get_tree().call_group("gold_spawner", "on_gold_collected")

	print("Berhasil mengambil Gold: +%d!" % amount)
	nearby_objects.erase(target)
	active_target = null

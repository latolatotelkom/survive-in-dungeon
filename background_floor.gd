extends Sprite2D

@export var follow_target: Node2D
@export var tile_world_size: float = 128.0

func _ready() -> void:
	z_index = -100
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	region_enabled = true
	region_rect = Rect2(-4000, -4000, 8000, 8000)
	scale = Vector2(0.5, 0.5)

	if texture == null:
		texture = _load_texture_safe("res://sprites/environment/floor_tile.png")

	_find_player()

func _find_player() -> void:
	if not is_instance_valid(follow_target):
		var player = get_tree().get_first_node_in_group("player")
		if player is Node2D:
			follow_target = player

func _process(_delta: float) -> void:
	if not is_instance_valid(follow_target):
		_find_player()
		if not is_instance_valid(follow_target):
			return

	# Kunci posisi background ke kelipatan ukuran tile (128 px di world = 256 px tekstur @ scale 0.5)
	# Memastikan tile tampak diam kokoh di lantai dunia,
	# dan lantai tidak akan pernah habis meskipun pemain menjelajah tanpa batas (endless).
	global_position = follow_target.global_position.snapped(Vector2(tile_world_size, tile_world_size))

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

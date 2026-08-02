extends Node

var MAP_HALF_SIZE: float = 60.0
var _map_size_synced: bool = false
const TEXTURE_SIZE: int = 512
const STAMP_PIXEL_SIZE: int = 12
const STAMP_STRENGTH: float = 0.35

var paint_texture: ImageTexture
var _canvas_image: Image
var _stamp_image: Image

func _ready() -> void:
	_generate_stamp_image()
	_canvas_image = Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	_canvas_image.fill(Color(0, 0, 0, 0))
	paint_texture = ImageTexture.create_from_image(_canvas_image)

func _generate_stamp_image() -> void:
	var s: int = STAMP_PIXEL_SIZE
	_stamp_image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var center: float = s / 2.0
	for y in range(s):
		for x in range(s):
			var d: float = Vector2(x - center, y - center).length() / center
			var a: float = clamp(1.0 - d, 0.0, 1.0)
			a = a * a
			_stamp_image.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * STAMP_STRENGTH))

func stamp(world_pos: Vector3, pixel_size: int = STAMP_PIXEL_SIZE, strength: float = STAMP_STRENGTH) -> void:
	if not _map_size_synced and AiController.game_manager and AiController.game_manager.has_method("get_map_half_size"):
		MAP_HALF_SIZE = AiController.game_manager.get_map_half_size()
		_map_size_synced = true
	var span: float = MAP_HALF_SIZE * 2.0
	var u: float = (world_pos.x / span) + 0.5
	var v: float = (world_pos.z / span) + 0.5
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return
	var center_px: Vector2i = Vector2i(int(u * TEXTURE_SIZE), int(v * TEXTURE_SIZE))
	var half: int = _stamp_image.get_width() / 2
	var dest: Vector2i = Vector2i(center_px.x - half, center_px.y - half)
	_canvas_image.blend_rect(_stamp_image, Rect2i(Vector2i.ZERO, _stamp_image.get_size()), dest)
	paint_texture.update(_canvas_image)

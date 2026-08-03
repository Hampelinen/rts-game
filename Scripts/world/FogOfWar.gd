extends Node

const TEXTURE_SIZE: int = 256
const UPDATE_INTERVAL: float = 0.2
const DEFAULT_VISION_RANGE: float = 8.0
const FOG_PLANE_MIN_HEIGHT: float = 20.0
const STAMP_PIXEL_SIZE: int = 64
const FOG_PLANE_HEIGHT: float = 4.0 # justera till strax över din högsta byggnad


var enabled: bool = true
var explored_texture: ImageTexture
var visible_texture: ImageTexture
var _map_half_size: float = 60.0
var _map_size_synced: bool = false
var _explored_image: Image
var _visible_image: Image
var _reveal_stamp: Image
var _update_timer: float = 0.0
var _fog_plane: MeshInstance3D = null
var _building_ghosts: Dictionary = {}  # instance_id (int) -> { "ghost": Node3D, "seen": bool }
var _fog_plane_sized: bool = false

func _ready() -> void:
	_explored_image = Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	_explored_image.fill(Color(0, 0, 0, 0))
	explored_texture = ImageTexture.create_from_image(_explored_image)

	_visible_image = Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	_visible_image.fill(Color(0, 0, 0, 0))
	visible_texture = ImageTexture.create_from_image(_visible_image)

	_generate_reveal_stamp()

func _generate_reveal_stamp() -> void:
	var s: int = STAMP_PIXEL_SIZE
	_reveal_stamp = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var center: float = s / 2.0
	for y in range(s):
		for x in range(s):
			var d: float = Vector2(x - center, y - center).length() / center
			var a: float = clamp(1.0 - d, 0.0, 1.0)
			_reveal_stamp.set_pixel(x, y, Color(1, 1, 1, a))

func _process(delta: float) -> void:
	if not _map_size_synced and AiController.game_manager and AiController.game_manager.has_method("get_map_half_size"):
		_map_half_size = AiController.game_manager.get_map_half_size()
		_map_size_synced = true

	if not enabled:
		return

	_update_timer -= delta
	if _update_timer > 0.0:
		return
	_update_timer = UPDATE_INTERVAL
	_update_visibility()

func _update_visibility() -> void:
	_visible_image.fill(Color(0, 0, 0, 0))

	var observers: Array = []
	for u in UnitManager.units.values():
		if not is_instance_valid(u) or not ("owner_id" in u) or u.owner_id != 0:
			continue
		var vision: float = u.vision_range if "vision_range" in u else DEFAULT_VISION_RANGE
		_reveal_at(u.global_position, vision)
		observers.append({"pos": u.global_position, "vision": vision})

	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or not ("owner_id" in b) or b.owner_id != 0:
			continue
		if not ("is_complete" in b) or not b.is_complete:
			continue
		var vision: float = b.vision_range if "vision_range" in b else DEFAULT_VISION_RANGE + 2.0
		_reveal_at(b.global_position, vision)
		observers.append({"pos": b.global_position, "vision": vision})
	
	for r in get_tree().get_nodes_in_group("resource"):
		if not is_instance_valid(r):
			continue
		r.visible = is_position_explored(r.global_position)
	
	visible_texture.update(_visible_image)
	explored_texture.update(_explored_image)

	_update_enemy_building_ghosts(observers)
	_update_enemy_unit_visibility(observers)

func _is_position_currently_visible(pos: Vector3, observers: Array) -> bool:
	for obs in observers:
		if pos.distance_to(obs["pos"]) <= obs["vision"]:
			return true
	return false

func _update_enemy_building_ghosts(observers: Array) -> void:
	var seen_ids: Array = []
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or not ("owner_id" in b) or b.owner_id == 0:
			continue
		var id: int = b.get_instance_id()
		seen_ids.append(id)
		var currently_visible: bool = _is_position_currently_visible(b.global_position, observers)
		if not _building_ghosts.has(id):
			_building_ghosts[id] = {"ghost": null, "seen": false}
		var record: Dictionary = _building_ghosts[id]
		if currently_visible:
			b.visible = true
			record["seen"] = true
			if record["ghost"]:
				record["ghost"].queue_free()
				record["ghost"] = null
			_building_ghosts[id] = record
		else:
			b.visible = false
			if record["ghost"] == null and record["seen"] and ("is_complete" in b) and b.is_complete:
				_create_ghost_snapshot(id, b)
				record = _building_ghosts[id]
			if record["ghost"]:
				record["ghost"].visible = true

	for id in _building_ghosts.keys():
		if id in seen_ids:
			continue
		var record: Dictionary = _building_ghosts[id]
		if record["ghost"] == null:
			continue
		if _is_position_currently_visible(record["ghost"].global_position, observers):
			record["ghost"].queue_free()
			_building_ghosts.erase(id)

func _update_enemy_unit_visibility(observers: Array) -> void:
	for u in UnitManager.units.values():
		if not is_instance_valid(u) or not ("owner_id" in u) or u.owner_id == 0:
			continue
		u.visible = _is_position_currently_visible(u.global_position, observers)

func _create_ghost_snapshot(id: int, building: Node) -> void:
	var stage: Node = building.get_node_or_null("Stage_100")
	if stage == null:
		return
	var ghost: Node3D = stage.duplicate(0)  # 0 = bara nodträdet, inga scripts/grupper/signaler
	get_tree().current_scene.add_child(ghost)
	ghost.global_transform = stage.global_transform
	_building_ghosts[id]["ghost"] = ghost

func _reveal_at(world_pos: Vector3, radius: float) -> void:
	var span: float = _map_half_size * 2.0
	var u: float = (world_pos.x / span) + 0.5
	var v: float = (world_pos.z / span) + 0.5
	var stamp_px: int = max(4, int((radius * 2.0 / span) * TEXTURE_SIZE))

	var resized: Image = _reveal_stamp.duplicate()
	resized.resize(stamp_px, stamp_px, Image.INTERPOLATE_BILINEAR)

	var center_px := Vector2i(int(u * TEXTURE_SIZE), int(v * TEXTURE_SIZE))
	var dest := Vector2i(center_px.x - stamp_px / 2, center_px.y - stamp_px / 2)

	_visible_image.blend_rect(resized, Rect2i(Vector2i.ZERO, resized.get_size()), dest)
	_explored_image.blend_rect(resized, Rect2i(Vector2i.ZERO, resized.get_size()), dest)

func is_position_explored(world_pos: Vector3) -> bool:
	var span: float = _map_half_size * 2.0
	var u: float = (world_pos.x / span) + 0.5
	var v: float = (world_pos.z / span) + 0.5
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return false
	var px: Vector2i = Vector2i(int(u * TEXTURE_SIZE), int(v * TEXTURE_SIZE))
	return _explored_image.get_pixelv(px).a > 0.05

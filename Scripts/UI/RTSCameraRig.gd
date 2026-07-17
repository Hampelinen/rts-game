extends Node3D
# RTSCameraRig
# └─ Elevation (Node3D)
#    └─ Camera3D

@export var move_speed: float = 20.0
@export var move_speed_fast: float = 40.0
@export var zoom_speed: float = 5.0
@export var zoom_min: float = 15.0
@export var zoom_max: float = 40.0
@export var world_bounds: Rect2 = Rect2(-100, -100, 200, 200)
@export var edge_scroll: bool = true
@export var edge_margin_px: int = 12
@export var edge_speed: float = 15.0
@export var pitch_min: float = -30.0  # brantaste vinkeln när vi zoomar in
@export var pitch_max: float = -75.0  # flackaste vinkeln när vi zoomar ut

@onready var elevation: Node3D = $Elevation
@onready var camera: Camera3D = $Elevation/Camera3D

var zoom_height: float

func _ready() -> void:
	# Starta på nuvarande höjd
	zoom_height = elevation.position.y
	zoom_height = clamp(zoom_height, zoom_min, zoom_max)
	_set_zoom_height(zoom_height)

func _unhandled_input(event: InputEvent) -> void:
	# Zoom med musens scrollhjul
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var dir: float = -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		zoom_height = clamp(zoom_height + dir * zoom_speed, zoom_min, zoom_max)

func _process(delta: float) -> void:
	# Flytta kamerariggen med WASD / piltangenter
	var speed: float = move_speed_fast if Input.is_key_pressed(KEY_SHIFT) else move_speed
	var input_vec: Vector2 = Vector2.ZERO

	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):    input_vec.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):  input_vec.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):  input_vec.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): input_vec.x += 1

	if input_vec != Vector2.ZERO:
		input_vec = input_vec.normalized()
		_pan(input_vec, speed * delta)

	# Edge scroll
	if edge_scroll:
		var vp := get_viewport()
		var m: Vector2 = vp.get_mouse_position()
		var size: Vector2 = vp.get_visible_rect().size
		var edge_vec: Vector2 = Vector2.ZERO
		if m.x <= edge_margin_px: edge_vec.x -= 1
		elif m.x >= size.x - edge_margin_px: edge_vec.x += 1
		if m.y <= edge_margin_px: edge_vec.y -= 1
		elif m.y >= size.y - edge_margin_px: edge_vec.y += 1
		if edge_vec != Vector2.ZERO:
			edge_vec = edge_vec.normalized()
			_pan(edge_vec, edge_speed * delta)

	# Uppdatera zoomhöjd
	var current_h: float = elevation.position.y
	if !is_equal_approx(current_h, zoom_height):
		var new_h: float = lerp(current_h, zoom_height, min(1.0, 10.0 * delta))
		_set_zoom_height(new_h)
		current_h = new_h  # använd nya interpolerade värdet

# Pitch baserad på aktuella höjden
	var t: float = (current_h - zoom_min) / (zoom_max - zoom_min)
	var target_pitch: float = lerp(pitch_min, pitch_max, t)
	elevation.rotation_degrees.x = target_pitch
	# Håll kameran inom världen
	_clamp_to_world()

func _pan(dir: Vector2, amount: float) -> void:
	# Framåt = -Z, höger = +X (ingen rotation i yaw)
	var forward: Vector3 = Vector3(0, 0, 1)
	var right: Vector3 = Vector3(1, 0, 0)
	var delta: Vector3 = (right * dir.x + forward * dir.y) * amount
	global_position += delta
	_clamp_to_world()

func _set_zoom_height(h: float) -> void:
	var pos := elevation.position
	pos.y = h
	elevation.position = pos

func _clamp_to_world() -> void:
	var min_x: float = world_bounds.position.x
	var min_z: float = world_bounds.position.y
	var max_x: float = min_x + world_bounds.size.x
	var max_z: float = min_z + world_bounds.size.y
	global_position.x = clamp(global_position.x, min_x, max_x)
	global_position.z = clamp(global_position.z, min_z, max_z)

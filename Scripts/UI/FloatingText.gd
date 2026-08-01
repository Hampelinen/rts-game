extends Node3D

@onready var label: Label3D = $Label3D

@export var rise_speed: float = 0.8
var _time_left: float = 1.5
const FADE_START: float = 0.5  # sista halvsekunden tonar den ut

func _ready() -> void:
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true

func setup(text: String, color: Color) -> void:
	label.text = text
	label.modulate = color

func _process(delta: float) -> void:
	global_position += Vector3(0, rise_speed * delta, 0)
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return
	if _time_left < FADE_START:
		var c: Color = label.modulate
		c.a = _time_left / FADE_START
		label.modulate = c

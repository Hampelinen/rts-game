# LanternSway.gd

extends Node3D

@export var sway_amplitude_degrees: float = 6.0
@export var sway_speed: float = 1.0

var _phase: float = 0.0
var _base_rotation: Vector3

func _ready() -> void:
	_base_rotation = rotation
	_phase = randf_range(0.0, TAU)  # slumpad startpunkt, annars svänger alla lyktor exakt i takt

func _process(delta: float) -> void:
	_phase += delta * sway_speed
	rotation.z = _base_rotation.z + deg_to_rad(sway_amplitude_degrees) * sin(_phase)

#SawBladeSpin.gd

extends Node3D

@export var spin_speed_degrees: float = 360.0
@export var spin_duration: float = 1.0

var _active: bool = false
var _timer: float = 0.0

func _process(delta: float) -> void:
	if not _active:
		return
	rotation.z += deg_to_rad(spin_speed_degrees) * delta
	_timer -= delta
	if _timer <= 0.0:
		_active = false

func trigger_spin() -> void:
	if _active:
		return  # redan igång — låt den nuvarande snurren bli klar, ingen förlängning
	_active = true
	_timer = spin_duration

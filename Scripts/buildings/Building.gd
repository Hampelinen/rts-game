# Building.gd
extends Node3D

@onready var stage_33:  Node3D = $Stage_33
@onready var stage_66:  Node3D = $Stage_66
@onready var stage_100: Node3D = $Stage_100

@export var building_type: String = ""  # sätt i editorn, t.ex. "House", "HQ", "Barracks"

var build_time: float = 0.0
var build_progress: float = 0.0  # 0.0 → 1.0
var is_complete: bool = false
var builders: Array = []

func _ready() -> void:
	var data: Dictionary = BuildingData.get_data(building_type)
	build_time = float(data.get("BuildTime", 10.0))

	# HQ börjar som färdigbyggd
	if building_type == "HQ":
		build_progress = 1.0
		is_complete = true

	add_to_group("buildings")
	_update_stage()

func _process(delta: float) -> void:
	if is_complete or builders.is_empty():
		return

	build_progress += delta / build_time
	build_progress = clamp(build_progress, 0.0, 1.0)
	_update_stage()

	if build_progress >= 1.0:
		_on_complete()

# ---- Builders ----

func add_builder(unit: Node) -> void:
	if not builders.has(unit):
		builders.append(unit)

func remove_builder(unit: Node) -> void:
	builders.erase(unit)

# ---- Intern logik ----

func _update_stage() -> void:
	if build_progress < 0.33:
		stage_33.visible  = true
		stage_66.visible  = false
		stage_100.visible = false
	elif build_progress < 0.66:
		stage_33.visible  = false
		stage_66.visible  = true
		stage_100.visible = false
	else:
		stage_33.visible  = false
		stage_66.visible  = false
		stage_100.visible = true

func _on_complete() -> void:
	is_complete = true
	for builder in builders:
		if is_instance_valid(builder) and builder.has_method("on_building_complete"):
			builder.on_building_complete()
	builders.clear()

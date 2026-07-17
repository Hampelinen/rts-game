# UnitManager.gd
extends Node

var next_unit_id: int = 1
var units = {}          # Dictionary: unit_id -> unit instance
var selected_units = []

var _training_queue: Array = []  # Array av { unit_type, position, timer }

func _process(delta: float) -> void:
	if _training_queue.is_empty():
		return
	var current: Dictionary = _training_queue[0]
	current["timer"] -= delta
	if current["timer"] <= 0.0:
		_training_queue.pop_front()
		_do_spawn(current["unit_type"], current["position"])

# ---- Publikt API ----

func spawn_unit(unit_type: String, position: Vector3, use_train_time: bool = true) -> void:
	print("can afford: ", can_afford(unit_type))
	if not can_afford(unit_type):
		return
	spend_resources(unit_type)
	if use_train_time:
		var train_time: float = float(UnitData.units[unit_type].get("TrainTime", 5.0))
		_training_queue.append({
			"unit_type": unit_type,
			"position": position,
			"timer": train_time
		})
	else:
		_do_spawn(unit_type, position)

func get_queue_size() -> int:
	return _training_queue.size()

func get_current_progress() -> float:
	# Returnerar 0.0–1.0 hur långt nuvarande unit kommit
	if _training_queue.is_empty():
		return 0.0
	var current: Dictionary = _training_queue[0]
	var train_time: float = float(UnitData.units[current["unit_type"]].get("TrainTime", 5.0))
	return 1.0 - (current["timer"] / train_time)

# ---- Intern spawn ----

func _do_spawn(unit_type: String, position: Vector3) -> void:
	print("_do_spawn called for: ", unit_type, " at ", position)
	var check_pos = position
	var max_attempts = 10
	var attempts = 0
	var step: float = 2.0

	while is_position_occupied(check_pos) and attempts < max_attempts:
		check_pos.x += step
		attempts += 1

	if attempts == max_attempts and is_position_occupied(check_pos):
		return

	var scene = load("res://Scenes/Units/%s.tscn" % unit_type)
	var unit = scene.instantiate()
	unit.unit_id = next_unit_id
	next_unit_id += 1
	unit.unit_type = unit_type
	unit.global_position = check_pos

	var stats = UnitData.units[unit_type]
	unit.health = stats["Health"]
	unit.exp = stats["EXP"]
	units[unit.unit_id] = unit
	print("Final spawn position: ", check_pos)
	get_tree().current_scene.add_child(unit)
	print("Unit added to scene: ", unit.name)

# ---- Övriga funktioner ----

func is_position_occupied(position: Vector3, radius: float = 1.0) -> bool:
	for unit_id in units.keys():
		var unit = units[unit_id]
		if unit != null:
			if unit.global_position.distance_to(position) < radius:
				return true
	return false

func get_new_unit_id() -> int:
	var id = next_unit_id
	next_unit_id += 1
	return id

func can_afford(unit_type: String) -> bool:
	var cost = UnitData.units[unit_type]["Cost"]
	for res in cost.keys():
		if ResourceManager.resources.get(res, 0) < cost[res]:
			return false
	return true

func command_unit_to_move(unit: Unit, target_pos: Vector3) -> void:
	unit.move_to(target_pos)

func spend_resources(unit_type: String) -> bool:
	if not can_afford(unit_type):
		return false
	var cost = UnitData.units[unit_type].get("Cost", {})
	for res in cost.keys():
		ResourceManager.spend(res, cost[res])
	return true

func select_unit(unit: Node) -> void:
	if not selected_units.has(unit):
		selected_units.append(unit)
		unit.set_selected(true)

func deselect_unit(unit: Node) -> void:
	if selected_units.has(unit):
		selected_units.erase(unit)
		unit.set_selected(false)

func deselect_all_units() -> void:
	for unit in selected_units:
		if unit.has_method("set_selected"):
			unit.set_selected(false)
	selected_units.clear()

func get_selected_units() -> Array:
	return selected_units.duplicate()

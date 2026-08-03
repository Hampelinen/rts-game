# UnitManager.gd
extends Node

const SPAWN_ROW_SIZE: int = 5
const SPAWN_SPACING: float = 2.0
var _spawn_counts: Dictionary = {}

var next_unit_id: int = 1
var units = {}
var selected_units = []

var _training_queues: Dictionary = {}

func _process(delta: float) -> void:
	for building in _training_queues.keys().duplicate():
		if not is_instance_valid(building):
			_training_queues.erase(building)
			continue
		var queue: Array = _training_queues[building]
		if queue.is_empty():
			continue
		var current: Dictionary = queue[0]
		current["timer"] -= delta
		if current["timer"] <= 0.0:
			queue.pop_front()
			_do_spawn(current["unit_type"], current["position"], current.get("owner_id", 0))

# ---- Publikt API ----

func spawn_unit(building: Node, unit_type: String, position: Vector3, owner_id: int = 0, use_train_time: bool = true, check_cost: bool = true) -> void:
	if check_cost:
		if not can_afford(owner_id, unit_type):
			return
		if not has_population_room(owner_id, unit_type):
			return
		spend_resources(owner_id, unit_type)

	if use_train_time and building != null:
		var train_time: float = float(UnitData.units[unit_type].get("TrainTime", 5.0))
		if not _training_queues.has(building):
			_training_queues[building] = []
		_training_queues[building].append({
			"unit_type": unit_type,
			"position": position,
			"owner_id": owner_id,
			"timer": train_time
		})
	else:
		_do_spawn(unit_type, position, owner_id)

func get_queue_size(building: Node) -> int:
	if building == null or not _training_queues.has(building):
		return 0
	return _training_queues[building].size()

func get_current_progress(building: Node) -> float:
	if building == null or not _training_queues.has(building) or _training_queues[building].is_empty():
		return 0.0
	var current: Dictionary = _training_queues[building][0]
	var train_time: float = float(UnitData.units[current["unit_type"]].get("TrainTime", 5.0))
	return 1.0 - (current["timer"] / train_time)

func get_queue_types(building: Node) -> Array:
	if building == null or not _training_queues.has(building):
		return []
	var types: Array = []
	for item in _training_queues[building]:
		types.append(item["unit_type"])
	return types

# ---- Intern spawn ----

func _do_spawn(unit_type: String, position: Vector3, owner_id: int = 0) -> void:
	#print("_do_spawn called for: ", unit_type, " at ", position)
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
	unit.owner_id = owner_id
	unit.global_position = check_pos
	units[unit.unit_id] = unit
	get_tree().current_scene.add_child(unit)

	var cam := get_viewport().get_camera_3d()
	if cam:
		var look_target: Vector3 = cam.global_position
		look_target.y = unit.global_position.y
		if look_target.distance_to(unit.global_position) > 0.01:
			unit.look_at(look_target, Vector3.UP)

	var stats = UnitData.units[unit_type]
	unit.health = stats["Health"]
	unit.max_health = stats["Health"]
	unit.exp = stats["EXP"]
	units[unit.unit_id] = unit
	#print("Final spawn position: ", check_pos)
	get_tree().current_scene.add_child(unit)
	#print("Unit added to scene: ", unit.name)

# ---- Övriga funktioner ----
func is_position_occupied(position: Vector3, radius: float = 1.0) -> bool:
	for unit_id in units.keys():
		var unit = units[unit_id]
		if is_instance_valid(unit):
			if unit.global_position.distance_to(position) < radius:
				return true
	return false

func get_new_unit_id() -> int:
	var id = next_unit_id
	next_unit_id += 1
	return id

func can_afford(player_id: int, unit_type: String) -> bool:
	var cost = UnitData.units[unit_type]["Cost"]
	for res in cost.keys():
		if ResourceManager.get_amount(player_id, res) < cost[res]:
			return false
	return true

func spend_resources(player_id: int, unit_type: String) -> bool:
	if not can_afford(player_id, unit_type):
		return false
	var cost = UnitData.units[unit_type].get("Cost", {})
	for res in cost.keys():
		ResourceManager.spend(player_id, res, cost[res])
	return true

func command_unit_to_move(unit: Unit, target_pos: Vector3) -> void:
	unit.move_to(target_pos)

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
		if is_instance_valid(unit) and unit.has_method("set_selected"):
			unit.set_selected(false)
	selected_units.clear()

func get_selected_units() -> Array:
	return selected_units.duplicate()

func get_used_population(player_id: int) -> int:
	var used: int = 0
	for unit_id in units.keys():
		var unit = units[unit_id]
		if is_instance_valid(unit) and "owner_id" in unit and unit.owner_id == player_id:
			used += 1
	for building in _training_queues.keys():
		for item in _training_queues[building]:
			if item.get("owner_id", 0) == player_id:
				var cost: int = int(UnitData.units[item["unit_type"]].get("PopulationCost", 1))
				used += cost
	return used

func get_max_population(player_id: int) -> int:
	return ResourceManager.get_amount(player_id, "population")

func has_population_room(player_id: int, unit_type: String) -> bool:
	var cost: int = int(UnitData.units[unit_type].get("PopulationCost", 1))
	return get_used_population(player_id) + cost <= get_max_population(player_id)

func unregister_unit(unit: Node) -> void:
	if units.has(unit.unit_id):
		units.erase(unit.unit_id)
	if selected_units.has(unit):
		selected_units.erase(unit)

func get_own_selected_units(player_id: int = 0) -> Array:
	var result: Array = []
	for u in selected_units:
		if is_instance_valid(u) and "owner_id" in u and u.owner_id == player_id:
			result.append(u)
	return result

func get_spawn_position(building: Node) -> Vector3:
	var base: Vector3 = building.global_position + Vector3(-1, 0, 3)

	if _is_valid_spawn_position(base):
		_spawn_counts[building] = 0
		return base

	var start_idx: int = _spawn_counts.get(building, 0)
	for attempt in range(SPAWN_ROW_SIZE * 5):
		var idx: int = (start_idx + attempt) % (SPAWN_ROW_SIZE * 5)
		var col: int = idx % SPAWN_ROW_SIZE
		var row: int = int(idx / SPAWN_ROW_SIZE)
		var candidate: Vector3 = base + Vector3(col * SPAWN_SPACING, 0, row * SPAWN_SPACING)
		if _is_valid_spawn_position(candidate):
			_spawn_counts[building] = (idx + 1) % (SPAWN_ROW_SIZE * 5)
			return candidate

	return base  # nödfallback om inget dög — bättre än en krasch, sällsynt i praktiken

func _is_valid_spawn_position(pos: Vector3) -> bool:
	if is_position_occupied(pos, 1.0):
		return false
	var gm = AiController.game_manager
	if gm:
		if gm.has_method("is_within_map_bounds") and not gm.is_within_map_bounds(pos):
			return false
		if gm.has_method("is_area_free") and not gm.is_area_free(pos, Vector2i(1, 1)):
			return false
		if gm.has_method("_is_blocked_by_resource") and gm._is_blocked_by_resource(pos, Vector2i(1, 1)):
			return false
	return true

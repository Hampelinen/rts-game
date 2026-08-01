# AIController.gd
extends Node

const DECISION_INTERVAL: float = 2.0
const ATTACK_ARMY_SIZE: int = 6
const MAX_WORKERS: int = 8
const MAX_HOUSES: int = 6
const MAX_LUMBERMILLS: int = 1
const MAX_QUARRIES: int = 1
const BUILD_SCATTER_RADIUS: float = 12.0
const AI_HQ_KEEP_CLEAR_RADIUS: float = 6.0
const AI_RESOURCE_KEEP_CLEAR_RADIUS: float = 4.0

var game_manager: Node = null
var _committed_target: Dictionary = {}

var _timer: float = 0.0

func _process(delta: float) -> void:
	if game_manager == null or game_manager._match_over:
		return
	_timer += delta
	if _timer < DECISION_INTERVAL:
		return
	_timer = 0.0
	for player_id in PlayerManager.players.keys():
		var player: PlayerManager.Player = PlayerManager.players[player_id]
		if player.is_ai:
			_tick_player(player_id)

func _tick_player(player_id: int) -> void:
	_assign_construction(player_id)
	_assign_idle_workers(player_id)
	_handle_production(player_id)
	_maybe_build_economy(player_id)
	_maybe_upgrade_economy(player_id)
	_maybe_attack(player_id)

# ---- Hjälpare för att hitta egna saker ----

func _get_own_buildings(player_id: int) -> Array:
	var result: Array = []
	for b in get_tree().get_nodes_in_group("buildings"):
		if "owner_id" in b and b.owner_id == player_id:
			result.append(b)
	return result

func _get_own_units(player_id: int) -> Array:
	var result: Array = []
	for u in UnitManager.units.values():
		if is_instance_valid(u) and "owner_id" in u and u.owner_id == player_id:
			result.append(u)
	return result

func _find_resource_of_type(from_position: Vector3, wanted_type: String) -> Node:
	var best: Node = null
	var best_d: float = INF
	for n in get_tree().get_nodes_in_group("resource"):
		if not is_instance_valid(n):
			continue
		if not ("resource_type" in n) or n.resource_type != wanted_type:
			continue
		if n.has_method("has_free_slot") and not n.has_free_slot():
			continue
		var d: float = from_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best

func _is_valid_ai_build_spot(player_id: int, pos: Vector3) -> bool:
	if game_manager and game_manager.has_method("is_within_map_bounds") and not game_manager.is_within_map_bounds(pos):
		return false
	for b in _get_own_buildings(player_id):
		if b.building_type == "HQ" and pos.distance_to(b.global_position) < AI_HQ_KEEP_CLEAR_RADIUS:
			return false
	for n in get_tree().get_nodes_in_group("resource"):
		if is_instance_valid(n) and pos.distance_to(n.global_position) < AI_RESOURCE_KEEP_CLEAR_RADIUS:
			return false
	return true

# ---- Ekonomi ----

func _assign_idle_workers(player_id: int) -> void:
	for u in _get_own_units(player_id):
		if u.unit_type != "Worker" or not u.is_idle():
			continue
		var res: Node = _find_resource_of_type(u.global_position, "gold")
		if res == null:
			res = _find_resource_of_type(u.global_position, "wood")
		if res == null:
			res = _find_resource_of_type(u.global_position, "stone")
		if res:
			u.gather_resource(res)

func _get_pending_population_capacity(player_id: int) -> int:
	var total: int = UnitManager.get_max_population(player_id)
	var house_pop: int = int(BuildingData.get_data("House").get("population", 0))
	for b in _get_own_buildings(player_id):
		if b.building_type == "House" and not b.is_complete:
			total += house_pop
	return total

func _count_buildings(player_id: int, building_type: String) -> Dictionary:
	var completed: int = 0
	var under_construction: int = 0
	for b in _get_own_buildings(player_id):
		if b.building_type != building_type:
			continue
		if b.is_complete:
			completed += 1
		else:
			under_construction += 1
	return {"completed": completed, "under_construction": under_construction}

func _maybe_build_economy(player_id: int) -> void:
	var lm: Dictionary = _count_buildings(player_id, "LumberMill")
	if lm["completed"] < MAX_LUMBERMILLS and lm["under_construction"] == 0 and BuildingData.can_afford(player_id, "LumberMill"):
		_try_build(player_id, "LumberMill")
		return

	var q: Dictionary = _count_buildings(player_id, "Quarry")
	if q["completed"] < MAX_QUARRIES and q["under_construction"] == 0 and BuildingData.can_afford(player_id, "Quarry"):
		_try_build(player_id, "Quarry")

func _maybe_upgrade_economy(player_id: int) -> void:
	for b in _get_own_buildings(player_id):
		if not b.is_complete or UpgradeManager.is_upgrading(b):
			continue
		var upgrades: Dictionary = BuildingData.get_upgrades(b.building_type)
		for upgrade_key in upgrades.keys():
			if UpgradeManager.is_maxed(player_id, b.building_type, upgrade_key):
				continue
			if UpgradeManager.can_afford_next(player_id, b.building_type, upgrade_key):
				UpgradeManager.start_upgrade(b, player_id, b.building_type, upgrade_key)
				break  # en uppgradering per byggnad per tick

func _count_units_of_type(player_id: int, unit_type: String) -> int:
	var count: int = 0
	for u in _get_own_units(player_id):
		if u.unit_type == unit_type:
			count += 1
	return count

func _pick_unit_to_train(player_id: int, produces: Array, worker_count: int) -> String:
	var best_type: String = ""
	var best_score: float = INF
	for unit_type in produces:
		if unit_type == "Worker" and worker_count >= MAX_WORKERS:
			continue
		var requirement: String = UnitData.get_requirement(unit_type)
		if requirement != "" and not _has_building(player_id, requirement):
			continue
		if not (UnitManager.can_afford(player_id, unit_type) and UnitManager.has_population_room(player_id, unit_type)):
			continue
		var weight: float = float(UnitData.units[unit_type].get("TrainWeight", 1.0))
		var current: int = _count_units_of_type(player_id, unit_type)
		var score: float = float(current) / weight
		if score < best_score:
			best_score = score
			best_type = unit_type
	return best_type

# ---- Produktion ----

func _handle_production(player_id: int) -> void:
	var hq: Node = null
	var barracks: Node = null
	var worker_count: int = 0
	var house_count: int = 0
	var house_under_construction: bool = false
	var barracks_under_construction: bool = false
	var completed_buildings: Array = []

	for b in _get_own_buildings(player_id):
		if b.building_type == "House":
			house_count += 1
			if not b.is_complete:
				house_under_construction = true
		if b.building_type == "Barracks" and not b.is_complete:
			barracks_under_construction = true
		if not ("is_complete" in b) or not b.is_complete:
			continue
		completed_buildings.append(b)
		if b.building_type == "HQ":
			hq = b
		elif b.building_type == "Barracks":
			barracks = b

	for u in _get_own_units(player_id):
		if u.unit_type == "Worker":
			worker_count += 1

	if barracks == null and not barracks_under_construction and BuildingData.can_afford(player_id, "Barracks"):
		_try_build(player_id, "Barracks")

	if house_count < MAX_HOUSES and not house_under_construction and UnitManager.get_used_population(player_id) >= _get_pending_population_capacity(player_id) - 2:
		if BuildingData.can_afford(player_id, "House"):
			_try_build(player_id, "House")

	for b in completed_buildings:
		var produces: Array = BuildingData.get_produces(b.building_type)
		var chosen: String = _pick_unit_to_train(player_id, produces, worker_count)
		if chosen != "":
			UnitManager.spawn_unit(b, chosen, UnitManager.get_spawn_position(b), player_id, true)
		for unit_type in produces:
			if unit_type == "Worker" and worker_count >= MAX_WORKERS:
				continue
			var requirement: String = UnitData.get_requirement(unit_type)
			if requirement != "" and not _has_building(player_id, requirement):
				continue
			if UnitManager.can_afford(player_id, unit_type) and UnitManager.has_population_room(player_id, unit_type):
				UnitManager.spawn_unit(b, unit_type, UnitManager.get_spawn_position(b), player_id, true)
				break

func _try_build(player_id: int, building_type: String) -> void:
	if game_manager == null:
		return
	var base_pos: Vector3 = game_manager.PLAYER_SPAWN_POINTS[player_id]
	for attempt in range(15):
		var offset: Vector3 = Vector3(randf_range(-BUILD_SCATTER_RADIUS, BUILD_SCATTER_RADIUS), 0, randf_range(-BUILD_SCATTER_RADIUS, BUILD_SCATTER_RADIUS))
		var candidate: Vector3 = base_pos + offset
		if not _is_valid_ai_build_spot(player_id, candidate):
			continue
		if game_manager.place_building(candidate, building_type, player_id, true):
			return

func _assign_construction(player_id: int) -> void:
	var unfinished: Array = []
	for b in _get_own_buildings(player_id):
		if "is_complete" in b and not b.is_complete:
			unfinished.append(b)
	if unfinished.is_empty():
		return
	for u in _get_own_units(player_id):
		if u.unit_type != "Worker" or not u.is_idle():
			continue
		if unfinished.is_empty():
			break
		u.build_at(unfinished.pop_front())

func _has_building(player_id: int, building_type: String) -> bool:
	for b in _get_own_buildings(player_id):
		if b.building_type == building_type and "is_complete" in b and b.is_complete:
			return true
	return false

# ---- Attack ----

func _find_nearest_enemy_building(player_id: int, from_position: Vector3) -> Node:
	var best: Node = null
	var best_d: float = INF
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b):
			continue
		if not ("owner_id" in b) or not PlayerManager.is_enemy(player_id, b.owner_id):
			continue
		if "health" in b and b.health <= 0:
			continue
		var d: float = from_position.distance_to(b.global_position)
		if d < best_d:
			best_d = d
			best = b
	return best

func _maybe_attack(player_id: int) -> void:
	var idle_army: Array = []
	var total_army_size: int = 0
	for u in _get_own_units(player_id):
		if u.unit_type != "Worker":
			total_army_size += 1
			if u.is_idle():
				idle_army.append(u)

	var already_at_war: bool = _committed_target.has(player_id) and is_instance_valid(_committed_target[player_id])

	if already_at_war and total_army_size < ATTACK_ARMY_SIZE:
		_committed_target.erase(player_id)  # armén är för uttunnad – regroup
		already_at_war = false
	if not already_at_war and idle_army.size() < ATTACK_ARMY_SIZE:
		return
	if idle_army.is_empty():
		return

	var target: Node = _find_nearest_enemy_building(player_id, idle_army[0].global_position)
	if target == null:
		_committed_target.erase(player_id)
		return

	_committed_target[player_id] = target
	for u in idle_army:
		u.attack_at(target)

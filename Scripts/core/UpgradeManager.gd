# UpgradeManager.gd

extends Node

# player_id -> { upgrade_key: level }
var _levels: Dictionary = {}
var _in_progress: Dictionary = {}  # building (Node) -> { upgrade_key, timer, duration, player_id }

func _process(delta: float) -> void:
	for building in _in_progress.keys().duplicate():
		if not is_instance_valid(building):
			_in_progress.erase(building)
			continue
		var entry: Dictionary = _in_progress[building]
		entry["timer"] -= delta
		if entry["timer"] <= 0.0:
			_complete_upgrade(building, entry)
			_in_progress.erase(building)

func is_upgrading(building: Node) -> bool:
	return _in_progress.has(building)

func get_upgrade_progress(building: Node) -> float:
	if not _in_progress.has(building):
		return 0.0
	var entry: Dictionary = _in_progress[building]
	return 1.0 - (entry["timer"] / entry["duration"])

func start_upgrade(building: Node, player_id: int, building_type: String, upgrade_key: String) -> bool:
	if _in_progress.has(building):
		return false
	if not can_afford_next(player_id, building_type, upgrade_key):
		return false
	var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
	var level: int = get_level(player_id, upgrade_key)
	var tier: Dictionary = tiers[level]
	for res in tier.get("cost", {}).keys():
		ResourceManager.spend(player_id, res, tier["cost"][res])
	var duration: float = float(tier.get("time", 15.0))
	_in_progress[building] = {"upgrade_key": upgrade_key, "timer": duration, "duration": duration, "player_id": player_id}
	return true

func _complete_upgrade(building: Node, entry: Dictionary) -> void:
	var player_id: int = entry["player_id"]
	var upgrade_key: String = entry["upgrade_key"]
	if not _levels.has(player_id):
		_levels[player_id] = {}
	_levels[player_id][upgrade_key] = get_level(player_id, upgrade_key) + 1

func get_level(player_id: int, upgrade_key: String) -> int:
	if not _levels.has(player_id):
		return 0
	return _levels[player_id].get(upgrade_key, 0)

func get_bonus(player_id: int, upgrade_key: String) -> int:
	var level: int = get_level(player_id, upgrade_key)
	for building_type in BuildingData.buildings.keys():
		var upgrades: Dictionary = BuildingData.get_upgrades(building_type)
		if upgrades.has(upgrade_key):
			var tiers: Array = upgrades[upgrade_key]
			var total: int = 0
			for i in range(min(level, tiers.size())):
				total += int(tiers[i].get("amount", 0))
			return total
	return 0

func is_maxed(player_id: int, building_type: String, upgrade_key: String) -> bool:
	var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
	return get_level(player_id, upgrade_key) >= tiers.size()

func can_afford_next(player_id: int, building_type: String, upgrade_key: String) -> bool:
	var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
	var level: int = get_level(player_id, upgrade_key)
	if level >= tiers.size():
		return false
	var cost: Dictionary = tiers[level].get("cost", {})
	for res in cost.keys():
		if ResourceManager.get_amount(player_id, res) < cost[res]:
			return false
	return true

#func purchase_next(player_id: int, building_type: String, upgrade_key: String) -> bool:
#	if not can_afford_next(player_id, building_type, upgrade_key):
#		return false
#	var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
#	var level: int = get_level(player_id, upgrade_key)
#	var cost: Dictionary = tiers[level].get("cost", {})
#	for res in cost.keys():
#		ResourceManager.spend(player_id, res, cost[res])
#	if not _levels.has(player_id):
#		_levels[player_id] = {}
#	_levels[player_id][upgrade_key] = level + 1
#	return true

#Script BuildingData.gd

extends Node

const GRID_CELL_SIZE: float = 2.5

var buildings = {
	"HQ": {
		"gold" : 500,
		"wood": 50,
		"stone": 50,
		"max_hp": 2000,
		"armor": 2,
		"population" : 0, 
		"BuildTime" : 20,
		"size" : Vector2i(2, 2),
		"DisplayName": "Town Hall",
		"produces" : ["Worker"],
	},
	"Barracks": {
		"gold" : 250,
		"wood": 200,
		"stone": 0,
		"max_hp": 1200,
		"armor": 2,
		"population" : 0,
		"BuildTime" : 15,
		"size" : Vector2i(2, 2),
		"produces" : ["Footman","Minuteman"],
		"DisplayName": "Barracks",
		"player_buildable": true,
	},
	"House": {
		"gold" : 50,
		"wood": 100,
		"stone": 0,
		"max_hp": 500,
		"armor": 1,
		"population" : 15,
		"BuildTime" : 10,
		"size" : Vector2i(1, 1),
		"produces" : [],
		"DisplayName": "House",
		"player_buildable": true,
	},
	"LumberMill": {
		"gold" : 150,
		"wood": 200,
		"stone": 0,
		"max_hp": 1000,
		"armor": 2,
		"population" : 0,
		"BuildTime" : 15,
		"size" : Vector2i(2, 2),
		"produces" : [],
		"DisplayName": "Lumber Mill",
		"player_buildable": true,
		"upgrades": {
			"wood_capacity": [
				{"cost": {"gold": 100, "wood": 50}, "amount": 5, "time": 15.0},
				{"cost": {"gold": 200, "wood": 100}, "amount": 5, "time": 20.0},
			],
		},
	},
	"Quarry": {
		"gold" : 150,
		"wood": 200,
		"stone": 0,
		"max_hp": 1000,
		"armor": 2,
		"population" : 0,
		"BuildTime" : 15,
		"size" : Vector2i(1, 1),
		"produces" : [],
		"DisplayName": "Quarry",
		"player_buildable": true,
		"upgrades": {
			"gold_capacity": [
				{"cost": {"gold": 100, "wood": 50}, "amount": 5, "time": 15.0},
				{"cost": {"gold": 200, "wood": 100}, "amount": 5, "time": 20.0},
			],
			"stone_capacity": [
				{"cost": {"gold": 100, "stone": 50}, "amount": 5, "time": 15.0},
				{"cost": {"gold": 200, "stone": 100}, "amount": 5, "time": 20.0},
			],
		},
	},
}

var selectedBuilding : String

func get_data(building_type: String) -> Dictionary:
	return buildings.get(building_type, {})

func get_produces(building_type: String) -> Array:
	return get_data(building_type).get("produces", [])

func can_afford(player_id: int, building_type: String) -> bool:
	var data = get_data(building_type)
	for res in ["gold","wood","stone"]:
		if ResourceManager.get_amount(player_id, res) < data.get(res,0):
			return false
	return true

func spend_resources(player_id: int, building_type: String) -> bool:
	if not can_afford(player_id, building_type):
		return false
	var data = get_data(building_type)
	for res in ["gold","wood","stone"]:
		ResourceManager.spend(player_id, res, data.get(res,0))
	return true

func get_buildable_types() -> Array:
	var result: Array = []
	for key in buildings.keys():
		if buildings[key].get("player_buildable", false):
			result.append(key)
	return result

func get_display_name(building_type: String) -> String:
	return get_data(building_type).get("DisplayName", building_type)

func get_upgrades(building_type: String) -> Dictionary:
	return get_data(building_type).get("upgrades", {})

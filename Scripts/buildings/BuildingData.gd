#Script BuildingData.gd

extends Node

var buildings = {
	"HQ": {
		"gold" : 500,
		"wood": 50,
		"stone": 50,
		"max_hp": 2000,
		"armor": 2,
		"population" : 0, 
		"BuildTime" : 20,
	},
	"Barracks": {
		"gold" : 300,
		"wood": 150,
		"stone": 50,
		"max_hp": 1200,
		"armor": 1,
		"population" : 0,
		"BuildTime" : 15,
	},
	"House": {
		"gold" : 200,
		"wood": 50,
		"stone": 0,
		"max_hp": 500,
		"armor": 1,
		"population" : 15,
		"BuildTime" : 10,
	}
}

var selectedBuilding : String

func get_data(building_type: String) -> Dictionary:
	return buildings.get(building_type, {})
	
func can_afford(building_type: String) -> bool:
	var data = get_data(building_type)
	for res in ["gold","wood","stone"]:
		if ResourceManager.get_amount(res) < data.get(res,0):
			return false
	return true

func spend_resources(building_type: String) -> bool:
	if not can_afford(building_type):
		return false
	var data = get_data(building_type)
	for res in ["gold","wood","stone"]:
		ResourceManager.spend(res,data.get(res,0))
	return true

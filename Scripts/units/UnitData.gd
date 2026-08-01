#Script UnitData.gd

extends Node

var units = {
	"Worker" = {
		"Health": 50,
		"Mana": 0,
		"Attack": 15,
		"AttackSpeed": 1,
		"AttackRange": 1.0,
		"Armor": 1,
		"MagicArmor": 1,
		"MovementSpeed": 5,
		"Capacity": 10,         # hur mycket de kan bära
		"GatherRate": 1,        # hur mycket per tick
		"GatherInterval": 0.6,  # sekunder mellan plock
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 50,
			"wood": 0,
			"stone": 0
		},
		"PopulationCost": 1,
		"TrainTime" : 10
	},
	"Footman" = {
		"Health": 150,
		"Mana": 0,
		"Attack": 50,
		"AttackSpeed": 1,
		"AttackRange": 3.0,
		"Armor": 5,
		"MagicArmor": 1,
		"MovementSpeed": 5,
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 180,
			"wood": 0,
			"stone": 0,
		},
		"PopulationCost": 1,
		"TrainTime" : 20,
		"TrainWeight": 2,
	},
	"Minuteman" = {
		"Health": 100,
		"Mana": 0,
		"Attack": 35,
		"AttackSpeed": 1.2,
		"AttackRange": 5.0,
		"Armor": 3,
		"MagicArmor": 1,
		"MovementSpeed": 5.5,
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 150,
			"wood": 50,
			"stone": 0,
		},
		"PopulationCost": 1,
		"TrainTime" : 18,
		"RequiresBuilding": "LumberMill",
		"TrainWeight": 1,
	}
}

func get_data(unit_type: String) -> Dictionary:
	return units.get(unit_type, {})

func get_requirement(unit_type: String) -> String:
	return units[unit_type].get("RequiresBuilding", "")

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
		"TrainTime" : 10,
		"DisplayName": "Serf",
	},
	"Footman" = {
		"Health": 150,
		"Mana": 0,
		"Attack": 25,
		"AttackSpeed": 1,
		"AttackRange": 3.0,
		"Armor": 5,
		"MagicArmor": 1,
		"MovementSpeed": 5,
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 175,
			"wood": 0,
			"stone": 0,
		},
		"PopulationCost": 1,
		"TrainTime" : 20,
		"TrainWeight": 2,
		"DisplayName": "Footman",
	},
	"Minuteman" = {
		"Health": 100,
		"Mana": 0,
		"Attack": 50,
		"AttackSpeed": 0.5,
		"AttackRange": 7.5,
		"Armor": 3,
		"MagicArmor": 1,
		"MovementSpeed": 5.5,
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 50,
			"wood": 150,
			"stone": 0,
		},
		"PopulationCost": 1,
		"TrainTime" : 18,
		"RequiresBuilding": "LumberMill",
		"TrainWeight": 1,
		"DisplayName": "Minuteman",
	}
}

func get_data(unit_type: String) -> Dictionary:
	return units.get(unit_type, {})

func get_requirement(unit_type: String) -> String:
	return units[unit_type].get("RequiresBuilding", "")

func get_display_name(unit_type: String) -> String:
	return units[unit_type].get("DisplayName", unit_type)

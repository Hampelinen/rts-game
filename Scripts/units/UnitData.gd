#Script UnitData.gd

extends Node

var units = {
	"Worker" = {
		"Health": 50,
		"Mana": 0,
		"Attack": 15,
		"AttackSpeed": 1,
		"Armor": 1,
		"MagicArmor": 1,
		"MovementSpeed": 10,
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
		"TrainTime" : 10
	},
	"Footman" = {
		"Health": 150,
		"Mana": 0,
		"Attack": 50,
		"AttackSpeed": 1,
		"Armor": 5,
		"MagicArmor": 1,
		"MovementSpeed": 10,
		"EXP" : 0,
		"Level": 1,
		"Cost": {
			"gold": 200,
			"wood": 50,
			"stone": 0
		},
		"TrainTime" : 20
	}
}

func get_data(unit_type: String) -> Dictionary:
	return units.get(unit_type, {})

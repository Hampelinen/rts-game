#ResourceNode.gd

extends Node3D

@export var resource_type: String = "gold"
@export var amount: int = 1000

func harvest(amount_requested: int) -> int:
	var taken: int = min(amount, amount_requested)
	amount -= taken
	if amount <= 0:
		queue_free() #resource depleted
	return taken

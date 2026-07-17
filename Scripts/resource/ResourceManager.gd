#ResourceManager.gd
extends Node

var resources = {
	"gold": 0,
	"wood": 0,
	"stone": 0,
	"population": 0,
}

func add(resource_name: String, amount: int):
	if resource_name in resources:
		resources[resource_name] += amount
		update_ui()

func spend(resource_name: String, amount: int) -> bool:
	if resource_name in resources and resources[resource_name] >= amount:
		resources[resource_name] -= amount
		update_ui()
		return true
	return false

func get_amount(resource_name: String) -> int:
	if resource_name in resources:
		return resources[resource_name]
	return 0

func update_ui():
	var ui = get_node("/root/Main/HUD")
	ui._on_resources_changed()

#ResourceManager.gd
extends Node

const RESOURCE_TYPES: Array[String] = ["gold", "wood", "stone", "population"]

func add(player_id: int, resource_name: String, amount: int) -> void:
	var player: PlayerManager.Player = PlayerManager.get_player(player_id)
	if player == null or not (resource_name in player.resources):
		return
	player.resources[resource_name] += amount
	update_ui(player_id)

func spend(player_id: int, resource_name: String, amount: int) -> bool:
	var player: PlayerManager.Player = PlayerManager.get_player(player_id)
	if player == null or not (resource_name in player.resources):
		return false
	if player.resources[resource_name] < amount:
		return false
	player.resources[resource_name] -= amount
	update_ui(player_id)
	return true

func get_amount(player_id: int, resource_name: String) -> int:
	var player: PlayerManager.Player = PlayerManager.get_player(player_id)
	if player == null:
		return 0
	return player.resources.get(resource_name, 0)

func update_ui(player_id: int) -> void:
	if player_id != 0:
		return  # bara du (spelare 0) driver HUD:en just nu, AI:n behöver ingen UI-uppdatering
	var ui = get_node("/root/Main/HUD")
	if ui:
		ui._on_resources_changed()

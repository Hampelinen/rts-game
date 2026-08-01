extends Node

class Player:
	var id: int
	var team_id: int
	var is_ai: bool
	var resources: Dictionary = {}

	func _init(p_id: int, p_team: int, p_is_ai: bool) -> void:
		id = p_id
		team_id = p_team
		is_ai = p_is_ai
		for res_type in ResourceManager.RESOURCE_TYPES:
			resources[res_type] = 0

var players: Dictionary = {}  # id -> Player

func setup_match(configs: Array) -> void:
	# configs = [{ "team_id": 1, "is_ai": false }, { "team_id": 2, "is_ai": true }, ...]
	players.clear()
	for i in range(configs.size()):
		var cfg: Dictionary = configs[i]
		players[i] = Player.new(i, cfg["team_id"], cfg["is_ai"])

func is_enemy(owner_a: int, owner_b: int) -> bool:
	if not players.has(owner_a) or not players.has(owner_b):
		return false
	return players[owner_a].team_id != players[owner_b].team_id

func get_player(owner_id: int) -> Player:
	return players.get(owner_id, null)

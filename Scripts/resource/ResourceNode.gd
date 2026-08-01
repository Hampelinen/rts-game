#ResourceNode.gd

extends Node3D

@export var resource_type: String = "gold"
@export var amount: int = 1000
@export var max_gatherers: int = 5
@export var gather_ring_radius: float = 1.0

var _slot_positions: Array[Vector3] = []
var _assigned_units: Dictionary = {}  # unit -> slot_index

func _ready() -> void:
	_build_slots()

func _build_slots() -> void:
	_slot_positions.clear()
	var center: Vector3 = global_position
	var base_angle: float = 0.0
	var spread: float = TAU  # full cirkel som standard
	var radius: float = gather_ring_radius

	if has_node("GatherPoint"):
		var gp: Node3D = get_node("GatherPoint")
		center = gp.global_position
		var outward: Vector3 = center - global_position
		outward.y = 0.0
		if outward.length() > 0.5:
			base_angle = atan2(outward.z, outward.x)
			spread = 2.4  # smalare kon om GatherPoint pekar åt ett håll
	
	var min_spacing: float = 0.9
	if max_gatherers > 1:
		var needed_radius: float = (min_spacing * (max_gatherers - 1)) / spread
		radius = max(radius, needed_radius)
	
	for i in range(max_gatherers):
		var t: float = float(i) / float(max(1, max_gatherers - 1)) if max_gatherers > 1 else 0.5
		var angle: float = base_angle + t * spread - spread * 0.5
		_slot_positions.append(center + Vector3(gather_ring_radius * cos(angle), 0.0, gather_ring_radius * sin(angle)))

func has_free_slot() -> bool:
	return _assigned_units.size() < _slot_positions.size()

func reserve_slot(unit: Node) -> Vector3:
	if _assigned_units.has(unit):
		return _slot_positions[_assigned_units[unit]]
	for i in range(_slot_positions.size()):
		if not _assigned_units.values().has(i):
			_assigned_units[unit] = i
			return _slot_positions[i]
	return global_position  # ska aldrig nås om has_free_slot() kollats innan

func release_slot(unit: Node) -> void:
	_assigned_units.erase(unit)

func harvest(amount_requested: int) -> int:
	var taken: int = min(amount, amount_requested)
	amount -= taken
	if amount <= 0:
		queue_free()  # resource depleted
	return taken

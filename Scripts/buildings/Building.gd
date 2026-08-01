# Building.gd
extends StaticBody3D

@onready var stage_33:  Node3D = $Stage_33
@onready var stage_66:  Node3D = $Stage_66
@onready var stage_100: Node3D = $Stage_100

@export var building_type: String = ""  # sätt i editorn, t.ex. "House", "HQ", "Barracks"

@export var team_color: Color = Color.from_string("#B33A3A", Color.RED)
const ROOF_PREFIX := "Roof"
var _roof_meshes: Array[MeshInstance3D] = []
var owner_id: int = 0
const TEAM_COLORS: Array[Color] = [
	Color("#DB4C4C"),  # lag 0 – röd
	Color("#4C7FDB"),  # lag 1 – blå
	Color("#4CDB88"),  # lag 2 – grön
	Color("#DBC44C"),  # lag 3 – gul
]

# --- Day/Night window tint ---
const WINDOW_PREFIX := "Window_"
const WINDOW_DAY_COLOR: Color = Color(0.05, 0.05, 0.08)
const WINDOW_NIGHT_COLOR: Color = Color("#FFB347")
const LANTERN_LIGHT_PREFIX := "LanternLight"

var _window_meshes: Array[MeshInstance3D] = []
var _lantern_lights: Array[Light3D] = []

# --- Saw Blade ---
const SAW_BLADE_NAME := "SawBlade"
var _saw_blade: Node3D = null

var build_time: float = 0.0
var build_progress: float = 0.0  # 0.0 → 1.0
var is_complete: bool = false
var builders: Array = []
var nav_obstacle: NavigationObstacle3D = null

# ---- Combat ----
var _attack_assignments: Dictionary = {}  # anfallare -> slot-index
const ATTACK_SLOT_COUNT: int = 8

# ---- Dropoff (flyttat hit från hq.gd) ----
@export var dropoff_radius: float = 2.4
@export var max_dropoff_slots: int = 6
@export var accepted_dropoff_types: Array[String] = []  # tomt = tar emot allt – fylls i per byggnad senare

var _dropoff_slots: Array[Vector3] = []
var _dropoff_assignments: Dictionary = {}  # unit -> slot_index

var max_health: int = 0
var health: int = 0
var _last_progress_health: int = 1

var grid_origin_cell: Vector2i = Vector2i.ZERO
var grid_footprint_size: Vector2i = Vector2i.ONE

func _ready() -> void:
	if building_type == "":
		push_warning("%s saknar building_type! Sätt det i Inspector." % name)
	var data: Dictionary = BuildingData.get_data(building_type)
	build_time = float(data.get("BuildTime", 10.0))
	max_health = int(data.get("max_hp", 100))

	add_to_group("buildings")

	var player: PlayerManager.Player = PlayerManager.get_player(owner_id)
	if player:
		team_color = TEAM_COLORS[player.team_id % TEAM_COLORS.size()]

	if building_type == "HQ":
		build_progress = 1.0
		is_complete = true
		health = max_health
		_last_progress_health = max_health
		_apply_population_bonus()
	else:
		health = 1
		_last_progress_health = 1
	
	_fix_shading(self)
	_collect_roof_meshes(self)
	_collect_window_meshes(self)
	_collect_lantern_lights(self)
	_collect_saw_blade(self)
	#_apply_window_color(DayNightCycle.is_night)
	if not DayNightCycle.day_night_changed.is_connected(_on_day_night_changed):
		DayNightCycle.day_night_changed.connect(_on_day_night_changed)
	_apply_team_color()
	_update_stage()
	if is_in_group("dropoff"):
		_build_dropoff_slots()

func _apply_team_color() -> void:
	for mesh_instance in _roof_meshes:
		_tint_mesh(mesh_instance)

func _tint_mesh(mesh_instance: MeshInstance3D) -> void:
	var mat := mesh_instance.get_active_material(0)
	if mat == null:
		return
	var tinted: Material = mat.duplicate()
	tinted.albedo_color = team_color
	mesh_instance.set_surface_override_material(0, tinted)

func _fix_shading(root: Node) -> void:
	for child in root.get_children():
		var mesh_instance: MeshInstance3D = child as MeshInstance3D
		if mesh_instance and mesh_instance.mesh:
			for i in range(mesh_instance.mesh.get_surface_count()):
				var mat: Material = mesh_instance.get_active_material(i)
				if mat == null or not (mat is BaseMaterial3D):
					continue
				var fixed: BaseMaterial3D = mat.duplicate()
				fixed.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
				mesh_instance.set_surface_override_material(i, fixed)
		_fix_shading(child)

func _collect_roof_meshes(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and child.name.begins_with(ROOF_PREFIX):
			_roof_meshes.append(child)
		_collect_roof_meshes(child)

func _collect_window_meshes(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and child.name.begins_with(WINDOW_PREFIX):
			_window_meshes.append(child)
		_collect_window_meshes(child)

func _collect_lantern_lights(root: Node) -> void:
	for child in root.get_children():
		if child is Light3D and child.name.begins_with(LANTERN_LIGHT_PREFIX):
			_lantern_lights.append(child)
		_collect_lantern_lights(child)

func _collect_saw_blade(root: Node) -> void:
	for child in root.get_children():
		if child.name == SAW_BLADE_NAME:
			_saw_blade = child
			return
		_collect_saw_blade(child)
		if _saw_blade:
			return

func _apply_window_color(is_night: bool) -> void:
	var color: Color = WINDOW_NIGHT_COLOR if is_night else WINDOW_DAY_COLOR
	for mesh_instance in _window_meshes:
		var mat := mesh_instance.get_active_material(0)
		if mat == null:
			continue
		var tinted: Material = mat.duplicate()
		tinted.albedo_color = color
		if is_night and tinted is BaseMaterial3D:
			tinted.emission_enabled = true
			tinted.emission = color
			tinted.emission_energy_multiplier = 1.5
		mesh_instance.set_surface_override_material(0, tinted)

func _apply_lantern_state(is_night: bool) -> void:
	for light in _lantern_lights:
		light.visible = is_night

func _on_day_night_changed(is_night: bool) -> void:
	_apply_window_color(is_night)
	_apply_lantern_state(is_night)

func _process(delta: float) -> void:
	if is_complete or builders.is_empty():
		return

	build_progress += delta / build_time
	build_progress = clamp(build_progress, 0.0, 1.0)
	_update_stage()
	_apply_progress_health()

	if build_progress >= 1.0:
		_on_complete()

# ---- Builders ----

func add_builder(unit: Node) -> void:
	if not builders.has(unit):
		builders.append(unit)

func remove_builder(unit: Node) -> void:
	builders.erase(unit)

func _apply_progress_health() -> void:
	var target_progress_health: int = max(1, int(round(max_health * build_progress)))
	var delta_health: int = target_progress_health - _last_progress_health
	if delta_health > 0:
		health = min(max_health, health + delta_health)
	_last_progress_health = target_progress_health

# ---- Intern logik ----

func _update_stage() -> void:
	if build_progress < 0.33:
		stage_33.visible  = true
		stage_66.visible  = false
		stage_100.visible = false
	elif build_progress < 0.66:
		stage_33.visible  = false
		stage_66.visible  = true
		stage_100.visible = false
	else:
		stage_33.visible  = false
		stage_66.visible  = false
		stage_100.visible = true

func _on_complete() -> void:
	is_complete = true
	_apply_population_bonus()
	for builder in builders:
		if is_instance_valid(builder) and builder.has_method("on_building_complete"):
			builder.on_building_complete()
	builders.clear()

func _apply_population_bonus() -> void:
	var data: Dictionary = BuildingData.get_data(building_type)
	var pop_bonus: int = int(data.get("population", 0))
	if pop_bonus > 0:
		ResourceManager.add(owner_id,"population", pop_bonus)

func _build_dropoff_slots() -> void:
	_dropoff_slots.clear()
	var center: Vector3 = global_position
	if has_node("DropoffPoint"):
		center = $DropoffPoint.global_position
	for i in range(max_dropoff_slots):
		var angle: float = (float(i) / float(max_dropoff_slots)) * TAU
		_dropoff_slots.append(center + Vector3(dropoff_radius * cos(angle), 0.0, dropoff_radius * sin(angle)))

func accepts_resource(resource_type: String) -> bool:
	return accepted_dropoff_types.is_empty() or resource_type in accepted_dropoff_types

func reserve_dropoff_slot(unit: Node) -> Vector3:
	if _dropoff_slots.is_empty():
		push_warning("%s har inga dropoff-platser byggda – saknar 'dropoff'-gruppen?" % name)
		return global_position

	if _dropoff_assignments.has(unit):
		return _dropoff_slots[_dropoff_assignments[unit]]

	var best_i: int = -1
	var best_d: float = INF
	for i in range(_dropoff_slots.size()):
		if _dropoff_assignments.values().has(i):
			continue
		var d: float = unit.global_position.distance_to(_dropoff_slots[i])
		if d < best_d:
			best_d = d
			best_i = i

	if best_i == -1:
		return _dropoff_slots[0]
	_dropoff_assignments[unit] = best_i
	return _dropoff_slots[best_i]

func release_dropoff_slot(unit: Node) -> void:
	_dropoff_assignments.erase(unit)

func set_selected(is_selected: bool) -> void:
	if has_node("Selected"):
		$Selected.visible = is_selected

# ---- Combat ----

func take_damage(amount: int, attacker: Node = null) -> void:
	#print(name, " take_damage() anropad | is_complete: ", is_complete, " | health innan: ", health, " | max_health: ", max_health)
	if health <= 0:
		return
	var armor: float = float(BuildingData.get_data(building_type).get("armor", 0))
	var reduction: float = armor / (armor + 10.0)
	var final_damage: int = max(1, int(round(amount * (1.0 - reduction))))
	health -= final_damage
	#print(name, " tog ", final_damage, " skada | HP kvar: ", health, "/", max_health)
	if health <= 0:
		_die()

func _die() -> void:
	if AiController.game_manager and AiController.game_manager.has_method("free_area"):
		AiController.game_manager.free_area(grid_origin_cell, grid_footprint_size)
	if nav_obstacle and is_instance_valid(nav_obstacle):
		nav_obstacle.get_parent().remove_child(nav_obstacle)
		nav_obstacle.free()
	for child in get_children():
		if child is CollisionShape3D:
			remove_child(child)
			child.free()
	queue_free()
	if AiController.game_manager and AiController.game_manager.has_method("rebake_navigation_delayed"):
		AiController.game_manager.rebake_navigation_delayed()

func reserve_attack_slot(attacker: Node, min_radius: float) -> Vector3:
	if _attack_assignments.has(attacker):
		return _attack_slot_position(_attack_assignments[attacker], min_radius)
	var best_i: int = -1
	var best_d: float = INF
	for i in range(ATTACK_SLOT_COUNT):
		if _attack_assignments.values().has(i):
			continue
		var pos: Vector3 = _attack_slot_position(i, min_radius)
		var d: float = attacker.global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best_i = i
	if best_i == -1:
		best_i = attacker.get_instance_id() % ATTACK_SLOT_COUNT  # alla upptagna – dela ändå på en vinkel
	_attack_assignments[attacker] = best_i
	return _attack_slot_position(best_i, min_radius)

func _attack_slot_position(index: int, min_radius: float) -> Vector3:
	var angle: float = (float(index) / float(ATTACK_SLOT_COUNT)) * TAU
	return global_position + Vector3(min_radius * cos(angle), 0.0, min_radius * sin(angle))

func release_attack_slot(attacker: Node) -> void:
	_attack_assignments.erase(attacker)

func on_resource_delivered(resource_type: String, amount: int) -> void:
	if resource_type == "wood" and _saw_blade and _saw_blade.has_method("trigger_spin"):
		_saw_blade.trigger_spin()

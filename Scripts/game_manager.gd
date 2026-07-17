# game_manager.gd
extends Node3D

@onready var camera: Camera3D = $RTSCameraRig/Elevation/Camera3D
@onready var BuildingScene = preload("res://Scenes/Buildings/HQ.tscn")
@onready var target_pointScene = preload("res://Scenes/UI/target-point.tscn")
@onready var blocker_scene = preload("res://Scenes/Navigation/BuildingBlocker.tscn")

var navigation_region: NavigationRegion3D

@export var formation_spacing: float = 1.5

var grid_size: int = 4
var placing_building: bool = false
var ghost_building_instance

var selected_building: Node = null
# (Ta inte en egen selected_units här – använd UnitManager.selected_units)

# -- Drag-select --
var drag_selecting: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_end: Vector2 = Vector2.ZERO
const DRAG_THRESHOLD: float = 8.0  # pixlar innan drag startar
var selection_box: ColorRect

func _ready() -> void:
	navigation_region = get_tree().current_scene.get_node("NavigationRegion3D")
	set_startup_resource_values()
	call_deferred("_spawn_start")

	
	var camera_rig = get_node("../RTSCameraRig")
	camera_rig.global_position = Vector3(-16, 0, 2)

	# Camera
	camera = get_node("../RTSCameraRig/Elevation/Camera3D") as Camera3D

	# Hämta navigation region (sibling till den här noden)
	navigation_region = get_tree().current_scene.get_node("NavigationRegion3D") as NavigationRegion3D
	if navigation_region == null:
		push_error("NavigationRegion3D saknas i root-scenen!")

	# Skapa SelectionBox dynamiskt och lägg i CanvasLayer
	selection_box = ColorRect.new()
	selection_box.name = "SelectionBox"
	selection_box.color = Color(0.2, 0.8, 0.2, 0.15)
	selection_box.visible = false
	# Ram runt markeringen
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.8, 0.2, 0.15)
	style.border_width_left   = 1
	style.border_width_right  = 1
	style.border_width_top    = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.2, 0.9, 0.2, 0.8)
	selection_box.add_theme_stylebox_override("panel", style)
	get_node("../HUD").add_child(selection_box)

func _spawn_start() -> void:
	var start_pos = Vector3(-16,0,-20)
	place_building(start_pos)
	for i in range(3):
		UnitManager.spawn_unit("Worker",start_pos + Vector3(i * 2,0,4),false) #false = no train time needed.
	var ui = get_node("../HUD")
	ui.update_resource_labels()

func _process(delta: float) -> void:
	if placing_building and ghost_building_instance:
		var result = Utils.raycast_from_mouse(camera, [$Ground])
		if result:
			var pos = result.position
			pos.x = round(pos.x / grid_size) * grid_size
			pos.z = round(pos.z / grid_size) * grid_size
			ghost_building_instance.global_position = Vector3(pos.x, 0, pos.z)

func _unhandled_input(event: InputEvent) -> void:

	# Placera byggnad – hantera separat och avbryt direkt
	if placing_building and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if ghost_building_instance:
			print("Placing building: ", BuildingData.selectedBuilding)
			place_building(ghost_building_instance.global_position, BuildingData.selectedBuilding)
			ghost_building_instance.queue_free()
			ghost_building_instance = null
			placing_building = false
			BuildingData.spend_resources(BuildingData.selectedBuilding)
		return

	# --- LMB ned: spara startpunkt ---
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			drag_start = event.position
			drag_end   = event.position
			drag_selecting = false
		else:
			# LMB släppt
			if drag_selecting:
				# Avsluta drag-select
				drag_selecting = false
				selection_box.visible = false
				var rect = _get_selection_rect()
				var found: Array = []
				for unit in UnitManager.units.values():
					if is_instance_valid(unit):
						var screen_pos = camera.unproject_position(unit.global_position)
						if rect.has_point(screen_pos):
							found.append(unit)
				if not found.is_empty():
					on_drag_select(found)
			else:
				#Ignore UI
				if get_viewport().is_input_handled():
					return
				# Vanligt enkelklick
				var result = Utils.raycast_from_mouse(camera, [$Ground])
				if result:
					var collider: Node = result.collider
					if collider.is_in_group("buildings"):
						select_building(collider)
						return
					elif collider.is_in_group("units"):
						selected_building = null
						if Input.is_key_pressed(KEY_SHIFT):
							UnitManager.select_unit(collider)
						else:
							UnitManager.deselect_all_units()
							UnitManager.select_unit(collider)
						var ui = get_node("../HUD")
						ui.on_unit_selected(collider)
					else:
						# Klick på marken utan träff → avmarkera allt
						UnitManager.deselect_all_units()
						var ui = get_node("../HUD")
						ui.on_selection_cleared()

	# --- Musrörelse med LMB: uppdatera drag ---
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		drag_end = event.position
		if not drag_selecting and drag_start.distance_to(drag_end) > DRAG_THRESHOLD:
			drag_selecting = true
		if drag_selecting:
			_update_selection_box()

	# Högerklick: resurs → gather, annars move
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var result = Utils.raycast_from_mouse(camera, get_tree().get_nodes_in_group("buildings") + [$Ground])
		if result:
			var node_hit: Node = result.collider
			print("Ray hit: ", node_hit)
			# klättra upp till resurs-roten om vi träffade ett barn
			var n: Node = node_hit
			while n and !n.is_in_group("resource") and n.get_parent():
				n = n.get_parent()
				print("Resource: ", n)

			if n and n.is_in_group("resource"):
				on_right_click_resource(n)
				return

			# annars: move-kommandon i formation
			var world_pos = result.position
			for i in range(UnitManager.selected_units.size()):
				var offset = Vector3((i % 3) * formation_spacing, 0, int(i / 3) * formation_spacing)
				UnitManager.command_unit_to_move(UnitManager.selected_units[i], world_pos + offset)

				var target_point = target_pointScene.instantiate()
				target_point.global_position = world_pos
				get_tree().current_scene.add_child(target_point)

# ---- Drag-select hjälpfunktioner ----
func _get_selection_rect() -> Rect2:
	var r = Rect2(drag_start, Vector2.ZERO)
	r = r.expand(drag_end)
	return r

func _update_selection_box() -> void:
	var r = _get_selection_rect()
	selection_box.position = r.position
	selection_box.size = r.size
	selection_box.visible = true

# ---- UI-knappar ----
func _on_PlaceBuildingButton_pressed():
	BuildingData.selectedBuilding = "HQ"
	if placing_building:
		return
	placing_building = true
	ghost_building_instance = BuildingScene.instantiate()
	add_child(ghost_building_instance)

	# Spök-mesh halvtransparent
	var mesh_instance = ghost_building_instance.get_node("MeshInstance3D")
	var material = mesh_instance.get_active_material(0)
	if material == null or not material is StandardMaterial3D:
		material = StandardMaterial3D.new()
		mesh_instance.set_surface_override_material(0, material)
	else:
		material = material.duplicate()
		mesh_instance.set_surface_override_material(0, material)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var color = material.albedo_color
	color.a = 0.5
	material.albedo_color = color

func _on_SpawnWorkerButton_pressed():
	if selected_building and selected_building.name == "HQ":
		UnitManager.spawn_unit("Worker", selected_building.global_position + Vector3(-1, 0, 3))

# ---- Byggnadsplacering + nav ----
func place_building(pos: Vector3, building_type: String = "HQ") -> void:
	var scene = load("res://Scenes/Buildings/%s.tscn" % building_type)
	var new_building = scene.instantiate()
	new_building.global_position = pos
	# Lägg byggnaden i navigation_region så den tas med vid bake
	navigation_region.add_child(new_building)

	# (Valfritt) Om HQ-scen har ett NavigationObstacle3D inuti, flytta ut det under navigation_region
	if new_building.has_node("NavigationObstacle3D"):
		var obstacle: NavigationObstacle3D = new_building.get_node("NavigationObstacle3D")
		var t: Transform3D = obstacle.global_transform
		new_building.remove_child(obstacle)
		navigation_region.add_child(obstacle)
		obstacle.global_transform = t
		obstacle.carve_navigation_mesh = true

		# Se till att obstacle har en shape (rätt skapad)
		var cs: CollisionShape3D = null
		if obstacle.has_node("CollisionShape3D"):
			cs = obstacle.get_node("CollisionShape3D")
		else:
			cs = CollisionShape3D.new()
			obstacle.add_child(cs)
		if cs.shape == null:
			var box := BoxShape3D.new()
			box.size = Vector3(40, 200, 40) # hög Y så vi säkert korsar navmeshen
			cs.shape = box

	# 1) Baka om navmesh
	navigation_region.bake_navigation_mesh()

	# 2) Tvinga ev. rörliga units att repatha efter nya hindret
	for u in UnitManager.get_selected_units():
		if u and u.has_method("repath_now"):
			u.repath_now()

func set_startup_resource_values():
	ResourceManager.resources["gold"] = 200
	ResourceManager.resources["wood"] = 0
	ResourceManager.resources["stone"] = 0
	ResourceManager.resources["population"] = 10

func select_building(building: Node):
	# Deselect previous
	if selected_building and selected_building.has_method("set_selected"):
		selected_building.set_selected(false)
	# Select new
	selected_building = building
	if building and building.has_method("set_selected"):
		building.set_selected(true)

	var ui = get_node("../HUD")
	ui.on_building_selected(building)

func on_drag_select(units_in_area: Array):
	UnitManager.deselect_all_units()
	for unit in units_in_area:
		UnitManager.select_unit(unit)

func on_right_click_resource(resource_node: Node):
	for unit in UnitManager.get_selected_units():
		if unit.unit_type == "Worker":
			unit.gather_resource(resource_node)

func start_placing_building(building_type: String) -> void:
	BuildingData.selectedBuilding = building_type
	if placing_building:
		return
	placing_building = true
	var scene = load("res://Scenes/Buildings/%s.tscn" % building_type)
	ghost_building_instance = scene.instantiate()
	add_child(ghost_building_instance)

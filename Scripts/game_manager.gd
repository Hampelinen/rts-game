# game_manager.gd
extends Node3D

const PLAYER_SPAWN_POINTS: Array[Vector3] = [
	Vector3(-16, 0, -20),  # Spelare 0 (du) – uppe till vänster
	Vector3(16, 0, 20),    # Spelare 1 – nere till höger
	Vector3(-16, 0, 20),   # Spelare 2 – nere till vänster
	Vector3(16, 0, -20),   # Spelare 3 – uppe till höger
]

@onready var camera: Camera3D = $RTSCameraRig/Elevation/Camera3D
@onready var BuildingScene = preload("res://Scenes/Buildings/HQ.tscn")
@onready var target_pointScene = preload("res://Scenes/UI/target-point.tscn")
@onready var blocker_scene = preload("res://Scenes/Navigation/BuildingBlocker.tscn")
@onready var music_player: AudioStreamPlayer = $MusicPlayer

var navigation_region: NavigationRegion3D
var occupied_cells: Dictionary = {}
var _navbake_in_progress: bool = false
var _navbake_queued: bool = false
var _navbake_counter: int = 0

var _map_bounds: AABB = AABB()

@export var formation_spacing: float = 1.5

var _match_over: bool = false
var _win_check_timer: float = 0.0
const WIN_CHECK_INTERVAL: float = 2.0

var grid_size: float = BuildingData.GRID_CELL_SIZE
var placing_building: bool = false
var ghost_building_instance
var _ghost_materials: Array[StandardMaterial3D] = []

var selected_building: Node = null
# (Ta inte en egen selected_units här – använd UnitManager.selected_units)

# -- Drag-select --
var drag_selecting: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_end: Vector2 = Vector2.ZERO
const DRAG_THRESHOLD: float = 8.0  # pixlar innan drag startar
var selection_box: ColorRect

# --- Combat ---
var pending_attack_move: bool = false

func _ready() -> void:
	_compute_map_bounds()
	
	FogOfWar.enabled = MatchSettings.fog_of_war_enabled
	
	navigation_region = get_tree().current_scene.get_node("NavigationRegion3D")
	call_deferred("_spawn_start")
	call_deferred("_apply_ground_shader")
	
	AiController.game_manager = self

	var camera_rig = get_node("../RTSCameraRig")
	camera_rig.global_position = Vector3(-16, 0, 2)
	camera = get_node("../RTSCameraRig/Elevation/Camera3D") as Camera3D
	navigation_region = get_tree().current_scene.get_node("NavigationRegion3D") as NavigationRegion3D
	if navigation_region == null:
		push_error("NavigationRegion3D saknas i root-scenen!")

	selection_box = ColorRect.new()
	selection_box.name = "SelectionBox"
	selection_box.color = Color(0.2, 0.8, 0.2, 0.15)
	selection_box.visible = false
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.8, 0.2, 0.15)
	style.border_width_left   = 1
	style.border_width_right  = 1
	style.border_width_top    = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.2, 0.9, 0.2, 0.8)
	selection_box.add_theme_stylebox_override("panel", style)
	get_node("../HUD").add_child(selection_box)
	#_compute_map_bounds()

func _spawn_start() -> void:
	var total_players: int = 1 + clamp(MatchSettings.opponent_count, 1, PLAYER_SPAWN_POINTS.size() - 1)

	var available_team_ids: Array = []
	for i in range(TeamColors.PALETTE.size()):
		available_team_ids.append(i)
	available_team_ids.erase(MatchSettings.player_color_index)
	available_team_ids.shuffle()

	var configs: Array = []
	configs.append({"team_id": MatchSettings.player_color_index, "is_ai": false})
	for i in range(total_players - 1):
		configs.append({"team_id": available_team_ids[i], "is_ai": true})

	PlayerManager.setup_match(configs)
	set_startup_resource_values()

	for player_id in range(total_players):
		var start_pos: Vector3 = PLAYER_SPAWN_POINTS[player_id]
		place_building(start_pos, "HQ", player_id, false)
		for i in range(3):
			UnitManager.spawn_unit(null, "Worker", start_pos + Vector3(i * 2, 0, 4), player_id, false, false)

	var ui = get_node("../HUD")
	ui.update_resource_labels()

func _process(delta: float) -> void:
	if placing_building and ghost_building_instance:
		var result = Utils.raycast_from_mouse(camera)
		if result:
			var size: Vector2i = BuildingData.get_data(BuildingData.selectedBuilding).get("size", Vector2i(1, 1))
			var snapped: Vector3 = snap_to_grid(result.position, size)
			ghost_building_instance.global_position = snapped
			_set_ghost_valid(is_area_free(snapped, size) and not _is_blocked_by_resource(snapped, size))
	
	if _match_over:
		return

	_win_check_timer -= delta
	if _win_check_timer <= 0.0:
		_win_check_timer = WIN_CHECK_INTERVAL
		_check_win_condition()

func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			_debug_spawn_footman()
		return
	# Placera byggnad – hantera separat och avbryt direkt
	if placing_building and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if ghost_building_instance:
			var new_building: Node = place_building(ghost_building_instance.global_position, BuildingData.selectedBuilding, 0)
			if new_building != null:
				ghost_building_instance.queue_free()
				ghost_building_instance = null
				placing_building = false
				for unit in UnitManager.get_own_selected_units(0):
					if unit.unit_type == "Worker" and unit.has_method("build_at"):
						unit.build_at(new_building)
		return
		
			# Avbryt byggnadsplacering med högerklick
	if placing_building and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if ghost_building_instance:
			ghost_building_instance.queue_free()
			ghost_building_instance = null
		placing_building = false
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
				var result = Utils.raycast_from_mouse(camera)
				
				if pending_attack_move:
					pending_attack_move = false
					if result:
						var target_point: Vector3 = result.position
						for u in UnitManager.get_own_selected_units(0):
							if is_instance_valid(u) and u.has_method("attack_move_to"):
								u.attack_move_to(target_point)
					return
				
				if result:
					var collider: Node = result.collider
					if collider.is_in_group("buildings"):
						#print("Building left-click: ", collider)
						select_building(collider)
						return
					elif collider.is_in_group("units"):
						_deselect_building()
						if Input.is_key_pressed(KEY_SHIFT):
							UnitManager.select_unit(collider)
						else:
							UnitManager.deselect_all_units()
							UnitManager.select_unit(collider)
						var ui = get_node("../HUD")
						ui.on_unit_selected(collider)
					else:
						# Klick på marken utan träff → avmarkera allt
						_deselect_building()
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
		var result = Utils.raycast_from_mouse(camera)
		if result:
			var node_hit: Node = result.collider
			#print("Ray hit: ", node_hit)
			# klättra upp till resurs-roten om vi träffade ett barn
			var n: Node = node_hit
			while n and !n.is_in_group("resource") and n.get_parent():
				n = n.get_parent()

			if n and n.is_in_group("resource"):
				on_right_click_resource(n)
				#print("Resource: ", n)
				return
			
			var b: Node = node_hit
			while b and !b.is_in_group("buildings") and b.get_parent():
				b = b.get_parent()
			if b and b.is_in_group("buildings"):
				print(b.name, " | owner_id: ", b.owner_id, " | is_enemy mot spelare 0: ", PlayerManager.is_enemy(0, b.owner_id), " | is_complete: ", b.is_complete)
				if "owner_id" in b and PlayerManager.is_enemy(0, b.owner_id):
					on_right_click_attack(b)
					return
				if "is_complete" in b and not b.is_complete:
					on_right_click_building(b)
					return

			var eu: Node = node_hit
			while eu and !eu.is_in_group("units") and eu.get_parent():
				eu = eu.get_parent()
			if eu and eu.is_in_group("units") and "owner_id" in eu and PlayerManager.is_enemy(0, eu.owner_id):
				on_right_click_attack(eu)
				return

			# annars: move-kommandon i formation
			var world_pos = result.position
			var own_units: Array = UnitManager.get_own_selected_units(0)
			for i in range(own_units.size()):
				var offset = Vector3((i % 3) * formation_spacing, 0, int(i / 3) * formation_spacing)
				if own_units[i]:
					UnitManager.command_unit_to_move(own_units[i], world_pos + offset)

				var target_point = target_pointScene.instantiate()
				target_point.global_position = world_pos
				get_tree().current_scene.add_child(target_point)

func on_right_click_building(building: Node) -> void:
	for unit in UnitManager.get_own_selected_units(0):
		if unit.unit_type == "Worker" and unit.has_method("build_at"):
			unit.build_at(building)

func on_right_click_resource(resource_node: Node):
	for unit in UnitManager.get_own_selected_units(0):
		if unit.unit_type == "Worker":
			unit.gather_resource(resource_node)

func on_right_click_attack(target: Node) -> void:
	#print("on_right_click_attack triggered mot: ", target)
	for unit in UnitManager.get_own_selected_units(0):
		if unit.has_method("attack_at"):
			unit.attack_at(target)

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

# ---- Byggnadsplacering + nav ----
func place_building(pos: Vector3, building_type: String = "HQ", owner_id: int = 0, check_cost: bool = true) -> Node:
	if check_cost and not BuildingData.can_afford(owner_id, building_type):
		print("Har inte råd att bygga %s." % building_type)
		return null

	var size: Vector2i = BuildingData.get_data(building_type).get("size", Vector2i(1, 1))
	var snapped_pos: Vector3 = snap_to_grid(pos, size)
	if not is_area_free(snapped_pos, size) or _is_blocked_by_resource(snapped_pos, size):
		return null

	if check_cost:
		BuildingData.spend_resources(owner_id, building_type)

	var scene = load("res://Scenes/Buildings/%s.tscn" % building_type)
	var new_building = scene.instantiate()
	new_building.global_position = snapped_pos
	new_building.owner_id = owner_id
	new_building.grid_footprint_size = size
	navigation_region.add_child(new_building)

	if new_building.has_node("NavigationObstacle3D"):
		var obstacle: NavigationObstacle3D = new_building.get_node("NavigationObstacle3D")
		var t: Transform3D = obstacle.global_transform
		new_building.remove_child(obstacle)
		navigation_region.add_child(obstacle)
		obstacle.global_transform = t
		obstacle.carve_navigation_mesh = true
		new_building.nav_obstacle = obstacle
		rebake_navigation()

	mark_area_occupied(snapped_pos, size)
	return new_building

func set_startup_resource_values() -> void:
	for player_id in PlayerManager.players.keys():
		ResourceManager.add(player_id, "gold", 500)
		ResourceManager.add(player_id, "wood", 300)
		ResourceManager.add(player_id, "stone", 300)
		ResourceManager.add(player_id, "population", 15)

func select_building(building: Node) -> void:
	UnitManager.deselect_all_units()
	if selected_building and selected_building.has_method("set_selected"):
		selected_building.set_selected(false)
	selected_building = building
	if building and building.has_method("set_selected"):
		building.set_selected(true)
	var ui = get_node("../HUD")
	ui.on_building_selected(building)

func _deselect_building() -> void:
	if selected_building and selected_building.has_method("set_selected"):
		selected_building.set_selected(false)
	selected_building = null

func on_drag_select(units_in_area: Array):
	_deselect_building()
	UnitManager.deselect_all_units()
	for unit in units_in_area:
		UnitManager.select_unit(unit)
	var ui = get_node("../HUD")
	if units_in_area.is_empty():
		ui.on_selection_cleared()
	else:
		ui.on_unit_selected(units_in_area[0])

func start_placing_building(building_type: String) -> void:
	BuildingData.selectedBuilding = building_type
	if placing_building:
		return
	placing_building = true
	var scene = load("res://Scenes/Buildings/%s.tscn" % building_type)
	ghost_building_instance = scene.instantiate()
	add_child(ghost_building_instance)
	_ghost_materials.clear()
	_prepare_ghost(ghost_building_instance)

func _prepare_ghost(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			var material = child.get_active_material(0)
			if material == null or not material is StandardMaterial3D:
				material = StandardMaterial3D.new()
			else:
				material = material.duplicate()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var color = material.albedo_color
			color.a = 0.5
			material.albedo_color = color
			child.set_surface_override_material(0, material)
			_ghost_materials.append(material)
		elif child is CollisionShape3D:
			child.disabled = true
		elif child is NavigationObstacle3D:
			child.carve_navigation_mesh = false
		_prepare_ghost(child)

func _set_ghost_valid(is_valid: bool) -> void:
	var tint: Color = Color(0.2, 1.0, 0.2, 0.5) if is_valid else Color(1.0, 0.2, 0.2, 0.5)
	for mat in _ghost_materials:
		mat.albedo_color = tint

func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(round(pos.x / grid_size), round(pos.z / grid_size))

func _is_blocked_by_resource(pos: Vector3, size: Vector2i) -> bool:
	var half_extent: float = max(size.x, size.y) * grid_size * 0.5
	for n in get_tree().get_nodes_in_group("resource"):
		if not is_instance_valid(n):
			continue
		if pos.distance_to(n.global_position) < half_extent + 1.5:
			return true
	return false

func is_area_free(center: Vector3, size: Vector2i) -> bool:
	for cell in get_footprint_cells(center, size):
		if occupied_cells.has(cell):
			return false
	return true

func mark_area_occupied(center: Vector3, size: Vector2i) -> void:
	for cell in get_footprint_cells(center, size):
		occupied_cells[cell] = true

func free_area(center: Vector3, size: Vector2i) -> void:
	for cell in get_footprint_cells(center, size):
		occupied_cells.erase(cell)

func snap_to_grid(pos: Vector3, size: Vector2i) -> Vector3:
	var snapped := pos
	if size.x % 2 == 0:
		snapped.x = (floor(pos.x / grid_size) + 0.5) * grid_size
	else:
		snapped.x = round(pos.x / grid_size) * grid_size
	if size.y % 2 == 0:
		snapped.z = (floor(pos.z / grid_size) + 0.5) * grid_size
	else:
		snapped.z = round(pos.z / grid_size) * grid_size
	snapped.y = 0.0
	return snapped

func get_footprint_cells(center: Vector3, size: Vector2i) -> Array:
	var cells: Array = []
	var min_x: float = center.x - (size.x * grid_size) / 2.0
	var min_z: float = center.z - (size.y * grid_size) / 2.0
	for ix in range(size.x):
		for iz in range(size.y):
			var cell_x: int = int(round((min_x + ix * grid_size + grid_size / 2.0) / grid_size))
			var cell_z: int = int(round((min_z + iz * grid_size + grid_size / 2.0) / grid_size))
			cells.append(Vector2i(cell_x, cell_z))
	return cells

# -- Game ---
func _check_win_condition() -> void:
	var teams_with_buildings: Dictionary = {}  # team_id -> true
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or not ("owner_id" in b):
			continue
		var player: PlayerManager.Player = PlayerManager.get_player(b.owner_id)
		if player:
			teams_with_buildings[player.team_id] = true

	if teams_with_buildings.size() <= 1:
		_match_over = true
		var winning_team: int = -1
		if teams_with_buildings.size() == 1:
			winning_team = teams_with_buildings.keys()[0]
		_end_match(winning_team)

func _end_match(winning_team: int) -> void:
	var ui = get_node("../HUD")
	if ui and ui.has_method("show_match_result"):
		var i_won: bool = false
		var me: PlayerManager.Player = PlayerManager.get_player(0)
		if me:
			i_won = winning_team == me.team_id
		ui.show_match_result(i_won)

func rebake_navigation() -> void:
	if navigation_region == null:
		return
	if _navbake_in_progress:
		_navbake_queued = true
		return
	_navbake_in_progress = true
	#if navigation_region.navigation_mesh:
	#	pass
		#print(">>> FÖRE bake: ", navigation_region.navigation_mesh.get_polygon_count(), " polygoner")
	if not navigation_region.bake_finished.is_connected(_on_navbake_finished):
		navigation_region.bake_finished.connect(_on_navbake_finished, CONNECT_ONE_SHOT)
	navigation_region.bake_navigation_mesh()

func _on_navbake_finished() -> void:
	#if navigation_region.navigation_mesh:
		#print(">>> EFTER bake: ", navigation_region.navigation_mesh.get_polygon_count(), " polygoner")
	#	pass
	_navbake_in_progress = false
	for u in UnitManager.units.values():
		if is_instance_valid(u) and u.has_method("repath_now"):
			u.repath_now()
	if _navbake_queued:
		_navbake_queued = false
		rebake_navigation()

func rebake_navigation_delayed() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	rebake_navigation()

func _debug_spawn_footman() -> void:
	var hq: Node = null
	for b in get_tree().get_nodes_in_group("buildings"):
		if "owner_id" in b and b.owner_id == 0 and "building_type" in b and b.building_type == "HQ":
			hq = b
			break
	if hq == null:
		return
	var spawn_pos: Vector3 = hq.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	UnitManager.spawn_unit(null, "Footman", spawn_pos, 0, false, false)

func _apply_ground_shader() -> void:
	var ground_mesh: MeshInstance3D = get_tree().current_scene.get_node_or_null("NavigationRegion3D/Ground/MeshInstance3D")
	if ground_mesh == null:
		push_warning("Kunde inte hitta Ground/MeshInstance3D för path-painter-shadern.")
		return
	var ground_mat: ShaderMaterial = ground_mesh.get_active_material(0) as ShaderMaterial
	if ground_mat == null:
		push_warning("Ground-meshens material är inte en ShaderMaterial – kontrollera att du satte Material Override rätt.")
		return
	ground_mat.set_shader_parameter("path_mask", PathPainter.paint_texture)
	ground_mat.set_shader_parameter("explored_mask", FogOfWar.explored_texture)
	ground_mat.set_shader_parameter("visible_mask", FogOfWar.visible_texture)
	ground_mat.set_shader_parameter("map_half_size", get_map_half_size())

func _compute_map_bounds() -> void:
	var ground_mesh: MeshInstance3D = get_tree().current_scene.get_node_or_null("NavigationRegion3D/Ground/MeshInstance3D")
	if ground_mesh and ground_mesh.mesh:
		var local_aabb: AABB = ground_mesh.mesh.get_aabb()
		_map_bounds = ground_mesh.global_transform * local_aabb
		print("Karta – uppmätt storlek: ", _map_bounds.size, " | half_size blir: ", max(_map_bounds.size.x, _map_bounds.size.z) * 0.5)
	else:
		push_warning("Kunde inte hitta Ground-mesh för att räkna ut kartgränser.")

func get_map_half_size() -> float:
	if _map_bounds.size == Vector3.ZERO:
		return 60.0
	return max(_map_bounds.size.x, _map_bounds.size.z) * 0.5

func is_within_map_bounds(pos: Vector3, margin: float = 3.0) -> bool:
	if _map_bounds.size == Vector3.ZERO:
		return true  # okänt läge – hellre tillåta än blockera all byggnation
	return pos.x > _map_bounds.position.x + margin and pos.x < _map_bounds.position.x + _map_bounds.size.x - margin \
		and pos.z > _map_bounds.position.z + margin and pos.z < _map_bounds.position.z + _map_bounds.size.z - margin

# --- Combat ---

func start_attack_move_mode() -> void:
	pending_attack_move = true

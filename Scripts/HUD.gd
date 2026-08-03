# HUD.gd
extends CanvasLayer

enum ActionPanel { NONE, PRODUCTION, WORKER, BUILD_MENU, COMBAT }
var current_panel: ActionPanel = ActionPanel.NONE
const RESERVED_HOTKEYS: Array[String] = ["W", "A", "S", "D"]
const QUEUE_ICON_SIZE: float = 32.0
const HP_COLOR_HIGH: Color = Color(0.3, 0.85, 0.3)   # grön, 66–100%
const HP_COLOR_MID:  Color = Color(0.9, 0.85, 0.2)   # gul, 33–66%
const HP_COLOR_LOW:  Color = Color(0.85, 0.2, 0.2)   # röd, under 33%

# --- Nod-referenser ---
@onready var gold_label:       Label       = $ResourceBar/GoldLabel
@onready var wood_label:       Label       = $ResourceBar/WoodLabel
@onready var stone_label:      Label       = $ResourceBar/StoneLabel
@onready var population_label: Label       = $ResourceBar/PopulationLabel
@onready var action_panel:     Control     = $BottomHUD/ActionPanel

# --- Info Panel

@export_range(0.0, 0.4) var side_margin_percent: float = 0.2
@export var bottom_bar_height: float = 220.0
@export var minimap_size: float = 180.0
@export var action_panel_width: float = 320.0

@export var info_panel_margin: int = 16
@export var stats_row_spacing: int = 6

@export var portrait_size: float = 128.0
@export var portrait_stats_spacing: int = 16

@onready var bottom_hud: Control = $BottomHUD
@onready var minimap_panel: Control = $BottomHUD/MinimapPanel
@onready var info_panel: Control = $BottomHUD/InfoPanel
@onready var info_margin: MarginContainer = $BottomHUD/InfoPanel/InfoMargin

@onready var info_layout:       HBoxContainer = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout
@onready var portrait_column:   VBoxContainer = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/PortraitColumn
@onready var info_portrait:     TextureRect   = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/PortraitColumn/Portrait
@onready var info_hp_label:     Label         = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/PortraitColumn/HPLabel
@onready var stats_column:      VBoxContainer = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn
@onready var info_name_label:   Label         = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/NameLabel
@onready var info_armor_label:  Label         = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/ArmorLabel
@onready var info_attack_label: Label         = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/AttackLabel
@onready var build_progress:    ProgressBar   = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/BuildProgress
@onready var train_progress:    ProgressBar   = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/TrainProgress
@onready var queue_container:   Control       = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/QueueContainer
@onready var queue_row:         HBoxContainer = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/InfoLayout/StatsColumn/QueueContainer/QueueRow

# --- Action Panel ---
@onready var production_panel:   VBoxContainer = $BottomHUD/ActionPanel/ProductionPanel
@onready var production_buttons: GridContainer = $BottomHUD/ActionPanel/ProductionPanel/ButtonsContainer

@onready var worker_panel:     VBoxContainer = $BottomHUD/ActionPanel/WorkerPanel
@onready var build_menu_panel: VBoxContainer = $BottomHUD/ActionPanel/BuildMenuPanel
@onready var build_buttons:    GridContainer = $BottomHUD/ActionPanel/BuildMenuPanel/ButtonsContainer

@onready var icon_row_container: Control       = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/IconRowContainer
@onready var icon_row:           HBoxContainer = $BottomHUD/InfoPanel/InfoMargin/InfoRoot/IconRowContainer/IconRow

@onready var minimap_background: ColorRect = $BottomHUD/MinimapPanel/MinimapBackground
@onready var minimap_fog:        TextureRect = $BottomHUD/MinimapPanel/MinimapFog

@export var action_icon_size: float = 64.0
@export var icon_row_size: float = 32.0

# --- Combat Panel ---
@onready var combat_panel:   VBoxContainer = $BottomHUD/ActionPanel/CombatPanel
@onready var combat_buttons: GridContainer = $BottomHUD/ActionPanel/CombatPanel/ButtonsContainer
var pending_attack_move: bool = false

# --- Minimap ---
const MINIMAP_DOT_SIZE: float = 5.0
const MINIMAP_UPDATE_INTERVAL: float = 0.2

@onready var minimap_dots: Control = $BottomHUD/MinimapPanel/MinimapDots
var _minimap_map_half_size: float = 30.0
var _minimap_size_synced: bool = false
var _minimap_update_timer: float = 0.0

var _known_building_dots: Dictionary = {}

var selected_production_building: Node = null
var selected_display_entity: Node = null

func _ready() -> void:
	info_portrait.custom_minimum_size = Vector2(portrait_size, portrait_size)
	info_portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	info_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	info_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	info_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	
	info_layout.add_theme_constant_override("separation", portrait_stats_spacing)
	info_layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	info_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	info_margin.add_theme_constant_override("margin_left", info_panel_margin)
	info_margin.add_theme_constant_override("margin_right", info_panel_margin)
	info_margin.add_theme_constant_override("margin_top", info_panel_margin)
	info_margin.add_theme_constant_override("margin_bottom", info_panel_margin)
	
	stats_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_column.add_theme_constant_override("separation", stats_row_spacing)
	
	build_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	train_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_progress.custom_minimum_size.x = 0
	train_progress.custom_minimum_size.x = 0
	
	queue_container.clip_contents = true
	queue_container.custom_minimum_size = Vector2(0, QUEUE_ICON_SIZE)
	queue_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	icon_row_container.clip_contents = true
	icon_row_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	var minimap_fog_mat: ShaderMaterial = minimap_fog.material as ShaderMaterial
	if minimap_fog_mat:
		minimap_fog_mat.set_shader_parameter("explored_mask", FogOfWar.explored_texture)
		minimap_fog_mat.set_shader_parameter("visible_mask", FogOfWar.visible_texture)
		minimap_fog.stretch_mode = TextureRect.STRETCH_SCALE
		minimap_fog.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	minimap_fog.texture = FogOfWar.explored_texture
	minimap_dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	minimap_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	_layout_bottom_hud()
	print("MinimapPanel size: ", minimap_panel.size, " | MinimapFog size: ", minimap_fog.size, " | MinimapFog position: ", minimap_fog.position)
	update_resource_labels()
	show_panel(ActionPanel.NONE)
	var build_btn: HotkeyButton = $BottomHUD/ActionPanel/WorkerPanel/Build  # justera sökvägen om din nod heter/ligger annorlunda
	if build_btn:
		build_btn.setup_tooltip("Build", "B")

func _process(_delta: float) -> void:
	_update_info_panel()
	_update_icon_row()
	
	_minimap_update_timer -= _delta
	if _minimap_update_timer <= 0.0:
		_minimap_update_timer = MINIMAP_UPDATE_INTERVAL
		_update_minimap_dots()
	
	if not is_instance_valid(selected_production_building):
		selected_production_building = null
		if current_panel == ActionPanel.PRODUCTION:
			show_panel(ActionPanel.NONE)
		return
	if current_panel == ActionPanel.PRODUCTION and selected_production_building:
		if UpgradeManager.is_upgrading(selected_production_building):
			train_progress.value = UpgradeManager.get_upgrade_progress(selected_production_building) * 100.0
			train_progress.visible = true
		else:
			train_progress.value = UnitManager.get_current_progress(selected_production_building) * 100.0
			var q: int = UnitManager.get_queue_size(selected_production_building)
			train_progress.visible = q > 0
		_refresh_button_states()

# ---- Panel-hantering ----

func show_panel(panel: ActionPanel) -> void:
	if not production_panel or not worker_panel or not build_menu_panel or not combat_panel:
		return
	current_panel = panel
	production_panel.visible = panel == ActionPanel.PRODUCTION
	worker_panel.visible     = panel == ActionPanel.WORKER
	build_menu_panel.visible = panel == ActionPanel.BUILD_MENU
	combat_panel.visible     = panel == ActionPanel.COMBAT
	if panel != ActionPanel.PRODUCTION:
		selected_production_building = null
		train_progress.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_layout_bottom_hud()

func _layout_bottom_hud() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var usable_width: float = viewport_size.x * (1.0 - side_margin_percent * 2.0)
	var start_x: float = viewport_size.x * side_margin_percent
	var bottom_y: float = viewport_size.y - bottom_bar_height

	minimap_panel.position = Vector2(start_x, bottom_y)
	minimap_panel.size = Vector2(minimap_size, minimap_size)

	action_panel.position = Vector2(start_x + usable_width - action_panel_width, bottom_y)
	action_panel.size = Vector2(action_panel_width, bottom_bar_height)

	var info_x: float = start_x + minimap_size + 20.0
	var info_width: float = (start_x + usable_width - action_panel_width - 20.0) - info_x
	info_panel.position = Vector2(info_x, bottom_y)
	info_panel.size = Vector2(info_width, bottom_bar_height)

func on_building_selected(building: Node) -> void:
	selected_display_entity = building
	if building == null or not ("owner_id" in building) or building.owner_id != 0:
		show_panel(ActionPanel.NONE)
		return
	if not ("is_complete" in building) or not building.is_complete:
		show_panel(ActionPanel.NONE)
		return
	var produces: Array = BuildingData.get_produces(building.building_type)
	var upgrades: Dictionary = BuildingData.get_upgrades(building.building_type)
	if produces.is_empty() and upgrades.is_empty():
		show_panel(ActionPanel.NONE)
		return
	selected_production_building = building
	_build_production_buttons(produces, upgrades)
	show_panel(ActionPanel.PRODUCTION)

func _build_production_buttons(unit_types: Array, upgrades: Dictionary) -> void:
	for child in production_buttons.get_children():
		child.queue_free()
	var taken_hotkeys: Array = []

	for unit_type in unit_types:
		var display_name: String = UnitData.get_display_name(unit_type)
		var hotkey: String = _pick_hotkey(display_name, taken_hotkeys)
		if hotkey != "":
			taken_hotkeys.append(hotkey)
		var btn := HotkeyButton.new()
		btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
		btn.icon = _get_icon(unit_type)
		btn.expand_icon = true
		btn.text = "" if btn.icon else display_name
		btn.set_meta("action", "train")
		btn.set_meta("unit_type", unit_type)
		btn.set_meta("hotkey", hotkey)
		btn.pressed.connect(_on_train_unit_pressed.bind(unit_type))
		production_buttons.add_child(btn)

	for upgrade_key in upgrades.keys():
		var resource_label: String = upgrade_key.replace("_capacity", "").capitalize()
		var hotkey: String = _pick_hotkey(resource_label, taken_hotkeys)
		if hotkey != "":
			taken_hotkeys.append(hotkey)
		var btn := HotkeyButton.new()
		btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
		btn.icon = _get_icon("upgrade_%s" % resource_label.to_lower())
		btn.expand_icon = true
		btn.set_meta("action", "upgrade")
		btn.set_meta("upgrade_key", upgrade_key)
		btn.set_meta("hotkey", hotkey)
		btn.pressed.connect(_on_upgrade_pressed.bind(upgrade_key))
		production_buttons.add_child(btn)

	_refresh_button_states()

func _on_upgrade_pressed(upgrade_key: String) -> void:
	if selected_production_building:
		UpgradeManager.start_upgrade(selected_production_building, 0, selected_production_building.building_type, upgrade_key)
	_refresh_button_states()

func _on_train_unit_pressed(unit_type: String) -> void:
	if selected_production_building:
		var spawn_pos: Vector3 = UnitManager.get_spawn_position(selected_production_building)
		UnitManager.spawn_unit(selected_production_building, unit_type, spawn_pos, selected_production_building.owner_id)
	_refresh_button_states()

func on_unit_selected(unit: Node) -> void:
	selected_display_entity = unit
	if not ("owner_id" in unit) or unit.owner_id != 0:
		show_panel(ActionPanel.NONE)
		return
	if unit.unit_type == "Worker":
		show_panel(ActionPanel.WORKER)
	else:
		_build_combat_buttons()
		show_panel(ActionPanel.COMBAT)

func on_selection_cleared() -> void:
	selected_display_entity = null
	show_panel(ActionPanel.NONE)

func _update_info_panel() -> void:
	if not is_instance_valid(selected_display_entity):
		selected_display_entity = null
		info_portrait.texture = null
		info_name_label.text = ""
		info_hp_label.text = ""
		info_armor_label.text = ""
		info_attack_label.text = ""
		info_attack_label.visible = false
		build_progress.visible = false
		return

	var entity: Node = selected_display_entity
	var is_unit: bool = "unit_type" in entity

	if is_unit:
		info_portrait.texture = _get_icon(entity.unit_type)
		info_name_label.text = UnitData.get_display_name(entity.unit_type)
		info_attack_label.visible = "attack_damage" in entity
		if info_attack_label.visible:
			info_attack_label.text = "Attack: %d" % entity.attack_damage
	else:
		info_portrait.texture = _get_icon(entity.building_type)
		info_name_label.text = BuildingData.get_display_name(entity.building_type)
		info_attack_label.visible = false

	if "health" in entity and "max_health" in entity:
		info_hp_label.text = "HP: %d / %d" % [entity.health, entity.max_health]
		var hp_ratio: float = float(entity.health) / float(max(1, entity.max_health))
		if hp_ratio > 0.66:
			info_hp_label.add_theme_color_override("font_color", HP_COLOR_HIGH)
		elif hp_ratio > 0.33:
			info_hp_label.add_theme_color_override("font_color", HP_COLOR_MID)
		else:
			info_hp_label.add_theme_color_override("font_color", HP_COLOR_LOW)
	if "armor" in entity:
		info_armor_label.text = "Armor: %d" % entity.armor

	if not is_unit and ("is_complete" in entity) and not entity.is_complete and ("build_progress" in entity):
		build_progress.visible = true
		build_progress.value = entity.build_progress * 100.0
	else:
		build_progress.visible = false

func _update_queue_icons(building: Node) -> void:
	for child in queue_row.get_children():
		child.queue_free()
	if building == null or not is_instance_valid(building):
		return
	var queued_types: Array = UnitManager.get_queue_types(building)
	for unit_type in queued_types:
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(QUEUE_ICON_SIZE, QUEUE_ICON_SIZE)
		icon.texture = _get_icon(unit_type)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		queue_row.add_child(icon)

func _update_selection_row() -> void:
	for child in icon_row.get_children():
		child.queue_free()
	var units: Array = UnitManager.get_own_selected_units(0)
	if units.size() <= 1:
		icon_row_container.visible = false
		return
	icon_row_container.visible = true
	icon_row_container.custom_minimum_size = Vector2(0, action_icon_size)
	for u in units:
		if not is_instance_valid(u):
			continue
		var btn := TextureButton.new()
		btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
		btn.texture_normal = _get_icon(u.unit_type)
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.pressed.connect(_on_selection_icon_pressed.bind(u))
		icon_row.add_child(btn)

func _on_selection_icon_pressed(unit: Node) -> void:
	selected_display_entity = unit

func _update_icon_row() -> void:
	for child in icon_row.get_children():
		child.queue_free()

	var units: Array = UnitManager.get_own_selected_units(0)
	if units.size() > 1:
		icon_row_container.visible = true
		icon_row_container.custom_minimum_size = Vector2(0, icon_row_size)
		for u in units:
			if not is_instance_valid(u):
				continue
			var btn := TextureButton.new()
			btn.custom_minimum_size = Vector2(icon_row_size, icon_row_size)
			btn.texture_normal = _get_icon(u.unit_type)
			btn.ignore_texture_size = true
			btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			btn.pressed.connect(_on_selection_icon_pressed.bind(u))
			icon_row.add_child(btn)
		return

	if is_instance_valid(selected_production_building) and current_panel == ActionPanel.PRODUCTION:
		var queued_types: Array = UnitManager.get_queue_types(selected_production_building)
		if not queued_types.is_empty():
			icon_row_container.visible = true
			icon_row_container.custom_minimum_size = Vector2(0, icon_row_size)
			for unit_type in queued_types:
				var icon := TextureRect.new()
				icon.custom_minimum_size = Vector2(icon_row_size, icon_row_size)
				icon.texture = _get_icon(unit_type)
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon_row.add_child(icon)
			return

	icon_row_container.visible = false

func _on_icon_row_unit_pressed(unit: Node) -> void:
	selected_display_entity = unit

# --- Minimap ---
func _update_minimap_dots() -> void:
	if not _minimap_size_synced and AiController.game_manager and AiController.game_manager.has_method("get_map_half_size"):
		_minimap_map_half_size = AiController.game_manager.get_map_half_size()
		_minimap_size_synced = true

	for child in minimap_dots.get_children():
		child.queue_free()

	for u in UnitManager.units.values():
		if not is_instance_valid(u) or not u.visible:
			continue
		_add_minimap_dot(u.global_position, u.owner_id, u)

	var seen_ids: Array = []
	for b in get_tree().get_nodes_in_group("buildings"):
		if not is_instance_valid(b) or not ("owner_id" in b):
			continue
		var id: int = b.get_instance_id()
		seen_ids.append(id)

		if b.owner_id == 0:
			_add_minimap_dot(b.global_position, b.owner_id, b)
			continue

		if not FogOfWar.is_position_explored(b.global_position):
			continue  # aldrig sett – döljs helt, inget minne skapas alls

		var color: Color = b.team_color if "team_color" in b else Color.GRAY
		if b.visible:
			_known_building_dots[id] = {"pos": b.global_position, "color": color}
			_add_dot_raw(b.global_position, color)
		elif _known_building_dots.has(id):
			var info: Dictionary = _known_building_dots[id]
			_add_dot_raw(info["pos"], info["color"])

	for id in _known_building_dots.keys():
		if id in seen_ids:
			continue
		if FogOfWar.has_method("has_ghost_for") and not FogOfWar.has_ghost_for(id):
			_known_building_dots.erase(id)
			continue
		var info: Dictionary = _known_building_dots[id]
		_add_dot_raw(info["pos"], info["color"])

func _add_minimap_dot(world_pos: Vector3, owner_id: int, entity: Node) -> void:
	var color: Color = Color.WHITE if owner_id == 0 else (entity.team_color if "team_color" in entity else Color.GRAY)
	_add_dot_raw(world_pos, color)

func _add_dot_raw(world_pos: Vector3, color: Color) -> void:
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(MINIMAP_DOT_SIZE, MINIMAP_DOT_SIZE)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.color = color
	var pos: Vector2 = _world_to_minimap_pos(world_pos)
	dot.position = pos - dot.custom_minimum_size * 0.5
	minimap_dots.add_child(dot)

func _world_to_minimap_pos(world_pos: Vector3) -> Vector2:
	var span: float = _minimap_map_half_size * 2.0
	var u: float = (world_pos.x / span) + 0.5
	var v: float = (world_pos.z / span) + 0.5
	return Vector2(u * minimap_panel.size.x, v * minimap_panel.size.y)

# ---- Resurs-labels ----

func update_resource_labels() -> void:
	if not gold_label or not wood_label or not stone_label:
		return
	gold_label.text  = "Gold: %d"  % ResourceManager.get_amount(0, "gold")
	wood_label.text  = "Wood: %d"  % ResourceManager.get_amount(0, "wood")
	stone_label.text = "Stone: %d" % ResourceManager.get_amount(0, "stone")
	_update_population_label()

func _update_population_label() -> void:
	var max_pop: int = UnitManager.get_max_population(0)
	population_label.text = "Pop: %d / %d" % [UnitManager.get_used_population(0), max_pop]

func _on_resources_changed() -> void:
	update_resource_labels()
	_refresh_button_states()

func _refresh_button_states() -> void:
	for btn in production_buttons.get_children():
		if not (btn is Button):
			continue
		var action: String = btn.get_meta("action", "")
		if action == "train":
			var unit_type: String = btn.get_meta("unit_type")
			var display_name: String = UnitData.get_display_name(unit_type)
			var hotkey: String = btn.get_meta("hotkey", "")
			var requirement: String = UnitData.get_requirement(unit_type)
			var cost_text: String = _format_cost(UnitData.units[unit_type].get("Cost", {}))
			if requirement != "" and not _player_has_building(requirement):
				btn.disabled = true
				btn.setup_tooltip(display_name, hotkey, ["Requires: %s" % BuildingData.get_display_name(requirement), cost_text])
			else:
				btn.disabled = not UnitManager.can_afford(0, unit_type) or not UnitManager.has_population_room(0, unit_type)
				btn.setup_tooltip(display_name, hotkey, [cost_text])
		elif action == "upgrade":
			if not is_instance_valid(selected_production_building):
				continue
			var upgrade_key: String = btn.get_meta("upgrade_key")
			var hotkey: String = btn.get_meta("hotkey", "")
			var building_type: String = selected_production_building.building_type
			var resource_label: String = upgrade_key.replace("_capacity", "").capitalize()
			if UpgradeManager.is_upgrading(selected_production_building):
				btn.disabled = true
				btn.setup_tooltip("Upgrade %s" % resource_label, hotkey, ["Upgrading..."])
			elif UpgradeManager.is_maxed(0, building_type, upgrade_key):
				btn.disabled = true
				btn.setup_tooltip("Upgrade %s" % resource_label, hotkey, ["Max level"])
			else:
				var level: int = UpgradeManager.get_level(0, upgrade_key)
				var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
				var amount: int = int(tiers[level].get("amount", 0))
				btn.disabled = not UpgradeManager.can_afford_next(0, building_type, upgrade_key)
				btn.setup_tooltip("Upgrade %s" % resource_label, hotkey, ["+%d capacity" % amount, _format_cost(tiers[level].get("cost", {}))])

	if build_buttons:
		for btn in build_buttons.get_children():
			if btn is HotkeyButton and btn.has_meta("building_type"):
				var building_type: String = btn.get_meta("building_type")
				var hotkey: String = btn.get_meta("hotkey", "")
				var data: Dictionary = BuildingData.get_data(building_type)
				var b_cost: Dictionary = {"gold": data.get("gold", 0), "wood": data.get("wood", 0), "stone": data.get("stone", 0)}
				btn.disabled = not BuildingData.can_afford(0, building_type)
				btn.setup_tooltip(BuildingData.get_display_name(building_type), hotkey, [_format_cost(b_cost)])

func _on_build_btn_pressed() -> void:
	_build_build_menu_buttons()
	show_panel(ActionPanel.BUILD_MENU)

func _build_build_menu_buttons() -> void:
	for child in build_buttons.get_children():
		if child.name != "BackButton":
			child.queue_free()
	var taken_hotkeys: Array = []
	for building_type in BuildingData.get_buildable_types():
		var display_name: String = BuildingData.get_display_name(building_type)
		var hotkey: String = _pick_hotkey(display_name, taken_hotkeys)
		if hotkey != "":
			taken_hotkeys.append(hotkey)
		var btn := HotkeyButton.new()
		btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
		btn.icon = _get_icon(building_type)
		btn.expand_icon = true
		btn.text = "" if btn.icon else display_name
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.set_meta("building_type", building_type)
		btn.set_meta("hotkey", hotkey)
		btn.pressed.connect(_on_build_type_pressed.bind(building_type))
		build_buttons.add_child(btn)

	var back_btn: Node = build_buttons.get_node_or_null("BackButton")
	if back_btn:
		build_buttons.move_child(back_btn, build_buttons.get_child_count() - 1)
	_refresh_button_states()

func _on_build_type_pressed(building_type: String) -> void:
	var gm = get_node("../GameManager")
	gm.start_placing_building(building_type)
	show_panel(ActionPanel.NONE)

func _on_back_btn_pressed() -> void:
	show_panel(ActionPanel.WORKER)

func _get_icon(icon_name: String) -> Texture2D:
	var path: String = "res://Assets/Icons/%s.png" % icon_name
	if ResourceLoader.exists(path):
		return load(path)
	return null

func _pick_hotkey(text: String, taken: Array) -> String:
	for i in range(text.length()):
		var c: String = text[i].to_upper()
		if c == " " or c in RESERVED_HOTKEYS or c in taken:
			continue
		return c
	return ""  # inget ledigt – knappen fungerar fortfarande, bara utan tangentbords-genväg

func show_match_result(i_won: bool) -> void:
	var label := Label.new()
	label.text = "VICTORY!" if i_won else "YOU LOOSE"
	label.add_theme_font_size_override("font_size", 64)
	label.set_anchors_preset(Control.PRESET_CENTER)
	add_child(label)

func _player_has_building(building_type: String) -> bool:
	for b in get_tree().get_nodes_in_group("buildings"):
		if "owner_id" in b and b.owner_id == 0 and "building_type" in b and b.building_type == building_type and "is_complete" in b and b.is_complete:
			return true
	return false

func _format_cost(cost: Dictionary) -> String:
	var parts: Array = []
	for res in cost.keys():
		if int(cost[res]) > 0:
			parts.append("%s: %d" % [res.capitalize(), int(cost[res])])
	return ", ".join(parts)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	if current_panel == ActionPanel.WORKER and event.keycode == KEY_B:
		_on_build_btn_pressed()
		get_viewport().set_input_as_handled()
		return
	
	if current_panel == ActionPanel.PRODUCTION:
		var key_char: String = char(event.unicode).to_upper()
		for btn in production_buttons.get_children():
			if not (btn is HotkeyButton) or btn.get_meta("hotkey", "") != key_char or btn.disabled:
				continue
			var action: String = btn.get_meta("action", "")
			if action == "train":
				_on_train_unit_pressed(btn.get_meta("unit_type"))
			elif action == "upgrade":
				_on_upgrade_pressed(btn.get_meta("upgrade_key"))
			get_viewport().set_input_as_handled()
			return

	if current_panel == ActionPanel.BUILD_MENU:
		if event.keycode == KEY_ESCAPE:
			_on_back_btn_pressed()
			get_viewport().set_input_as_handled()
			return
		var key_char: String = char(event.unicode).to_upper()
		for btn in build_buttons.get_children():
			if btn is HotkeyButton and btn.get_meta("hotkey", "") == key_char:
				_on_build_type_pressed(btn.get_meta("building_type"))
				get_viewport().set_input_as_handled()
				return
	
	if current_panel == ActionPanel.COMBAT:
		var key_char: String = char(event.unicode).to_upper()
		for btn in combat_buttons.get_children():
			if btn is HotkeyButton and btn.get_meta("hotkey", "") == key_char:
				var action: String = btn.get_meta("combat_action", "")
				if action == "attack":
					_on_attack_button_pressed()
				elif action == "halt":
					_on_halt_button_pressed()
				get_viewport().set_input_as_handled()
				return

# --- Combat ---
func _build_combat_buttons() -> void:
	for child in combat_buttons.get_children():
		child.queue_free()

	var taken_hotkeys: Array = []

	var attack_hotkey: String = _pick_hotkey("Attack", taken_hotkeys)
	if attack_hotkey != "":
		taken_hotkeys.append(attack_hotkey)
	var attack_btn := HotkeyButton.new()
	attack_btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
	attack_btn.icon = _get_icon("Attack")
	attack_btn.expand_icon = true
	attack_btn.set_meta("hotkey", attack_hotkey)
	attack_btn.set_meta("combat_action", "attack")
	attack_btn.setup_tooltip("Attack", attack_hotkey)
	attack_btn.pressed.connect(_on_attack_button_pressed)
	combat_buttons.add_child(attack_btn)

	var halt_hotkey: String = _pick_hotkey("Halt", taken_hotkeys)
	if halt_hotkey != "":
		taken_hotkeys.append(halt_hotkey)
	var halt_btn := HotkeyButton.new()
	halt_btn.custom_minimum_size = Vector2(action_icon_size, action_icon_size)
	halt_btn.icon = _get_icon("Halt")
	halt_btn.expand_icon = true
	halt_btn.set_meta("hotkey", halt_hotkey)
	halt_btn.set_meta("combat_action", "halt")
	halt_btn.setup_tooltip("Halt", halt_hotkey)
	halt_btn.pressed.connect(_on_halt_button_pressed)
	combat_buttons.add_child(halt_btn)

func _on_attack_button_pressed() -> void:
	var gm = get_node("../GameManager")
	if gm.has_method("start_attack_move_mode"):
		gm.start_attack_move_mode()

func _on_halt_button_pressed() -> void:
	for u in UnitManager.get_own_selected_units(0):
		if is_instance_valid(u) and u.has_method("halt"):
			u.halt()

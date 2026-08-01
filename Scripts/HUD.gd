# HUD.gd
extends CanvasLayer

enum ActionPanel { NONE, PRODUCTION, WORKER, BUILD_MENU }
var current_panel: ActionPanel = ActionPanel.NONE

# --- Nod-referenser ---
@onready var gold_label:       Label       = $ResourceBar/GoldLabel
@onready var wood_label:       Label       = $ResourceBar/WoodLabel
@onready var stone_label:      Label       = $ResourceBar/StoneLabel
@onready var population_label: Label       = $ResourceBar/PopulationLabel

@onready var production_panel:   VBoxContainer = $ActionPanel/ProductionPanel
@onready var production_buttons: VBoxContainer = $ActionPanel/ProductionPanel/ButtonsContainer
@onready var train_progress:     ProgressBar   = $ActionPanel/ProductionPanel/TrainProgress
@onready var queue_label:        Label         = $ActionPanel/ProductionPanel/QueueLabel

@onready var worker_panel:     VBoxContainer = $ActionPanel/WorkerPanel
@onready var build_menu_panel: VBoxContainer = $ActionPanel/BuildMenuPanel
@onready var build_buttons: VBoxContainer = $ActionPanel/BuildMenuPanel/ButtonsContainer

var selected_production_building: Node = null

func _ready() -> void:
	update_resource_labels()
	show_panel(ActionPanel.NONE)

func _process(_delta: float) -> void:
	if current_panel == ActionPanel.PRODUCTION and selected_production_building:
		if UpgradeManager.is_upgrading(selected_production_building):
			train_progress.value = UpgradeManager.get_upgrade_progress(selected_production_building) * 100.0
			train_progress.visible = true
			queue_label.text = "Upgrading..."
			queue_label.visible = true
		else:
			train_progress.value = UnitManager.get_current_progress(selected_production_building) * 100.0
			var q: int = UnitManager.get_queue_size(selected_production_building)
			queue_label.text = "Queue: %d" % q
			queue_label.visible = q > 0
			train_progress.visible = q > 0
		_refresh_button_states()

# ---- Panel-hantering ----

func show_panel(panel: ActionPanel) -> void:
	if not production_panel or not worker_panel or not build_menu_panel:
		return
	current_panel = panel
	production_panel.visible = panel == ActionPanel.PRODUCTION
	worker_panel.visible     = panel == ActionPanel.WORKER
	build_menu_panel.visible = panel == ActionPanel.BUILD_MENU

func on_building_selected(building: Node) -> void:
	if building == null or not ("owner_id" in building) or building.owner_id != 0:
		show_panel(ActionPanel.NONE)
		return
	if not ("is_complete" in building) or not building.is_complete:
		show_panel(ActionPanel.NONE)
		return
	var produces: Array = BuildingData.get_produces(building.building_type)
	var upgrades: Dictionary = BuildingData.get_upgrades(building.building_type)
	print(building.name, " | building_type: ", building.building_type, " | produces: ", produces, " | upgrades: ", upgrades)
	if produces.is_empty() and upgrades.is_empty():
		show_panel(ActionPanel.NONE)
		return
	selected_production_building = building
	_build_production_buttons(produces, upgrades)
	show_panel(ActionPanel.PRODUCTION)

func _build_production_buttons(unit_types: Array, upgrades: Dictionary) -> void:
	for child in production_buttons.get_children():
		child.queue_free()
	for unit_type in unit_types:
		var btn := Button.new()
		btn.text = "Train %s" % unit_type
		btn.set_meta("action", "train")
		btn.set_meta("unit_type", unit_type)
		btn.pressed.connect(_on_train_unit_pressed.bind(unit_type))
		production_buttons.add_child(btn)
	for upgrade_key in upgrades.keys():
		var btn := Button.new()
		btn.set_meta("action", "upgrade")
		btn.set_meta("upgrade_key", upgrade_key)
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

# Anropas från game_manager när en unit markeras
func on_unit_selected(unit: Node) -> void:
	if not ("owner_id" in unit) or unit.owner_id != 0:
		show_panel(ActionPanel.NONE)
		return
	if unit.unit_type == "Worker":
		show_panel(ActionPanel.WORKER)
	else:
		show_panel(ActionPanel.NONE)

# Anropas från game_manager när markeringen töms
func on_selection_cleared() -> void:
	show_panel(ActionPanel.NONE)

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
			var requirement: String = UnitData.get_requirement(unit_type)
			var cost_text: String = _format_cost(UnitData.units[unit_type].get("Cost", {}))
			if requirement != "" and not _player_has_building(requirement):
				btn.disabled = true
				btn.tooltip_text = "Requires: %s\n%s" % [BuildingData.get_display_name(requirement), cost_text]
			else:
				btn.disabled = not UnitManager.can_afford(0, unit_type) or not UnitManager.has_population_room(0, unit_type)
				btn.tooltip_text = cost_text
		elif action == "upgrade":
			var upgrade_key: String = btn.get_meta("upgrade_key")
			var building_type: String = selected_production_building.building_type if selected_production_building else ""
			if UpgradeManager.is_upgrading(selected_production_building):
				btn.text = "Upgrading..."
				btn.disabled = true
			elif UpgradeManager.is_maxed(0, building_type, upgrade_key):
				btn.text = "%s: Max level" % upgrade_key.replace("_capacity", "").capitalize()
				btn.disabled = true
			else:
				var level: int = UpgradeManager.get_level(0, upgrade_key)
				var tiers: Array = BuildingData.get_upgrades(building_type).get(upgrade_key, [])
				var amount: int = int(tiers[level].get("amount", 0))
				btn.text = "Upgrade %s (+%d)" % [upgrade_key.replace("_capacity", "").capitalize(), amount]
				btn.disabled = not UpgradeManager.can_afford_next(0, building_type, upgrade_key)
				btn.tooltip_text = _format_cost(tiers[level].get("cost", {}))

	if build_buttons:
		for btn in build_buttons.get_children():
			if btn is Button and btn.has_meta("building_type"):
				var building_type: String = btn.get_meta("building_type")
				var data: Dictionary = BuildingData.get_data(building_type)
				var b_cost: Dictionary = {"gold": data.get("gold", 0), "wood": data.get("wood", 0), "stone": data.get("stone", 0)}
				btn.disabled = not BuildingData.can_afford(0, building_type)
				btn.tooltip_text = _format_cost(b_cost)

func _on_build_btn_pressed() -> void:
	_build_build_menu_buttons()
	show_panel(ActionPanel.BUILD_MENU)

func _build_build_menu_buttons() -> void:
	for child in build_buttons.get_children():
		child.queue_free()
	for building_type in BuildingData.get_buildable_types():
		var btn := Button.new()
		btn.text = "Build %s" % BuildingData.get_display_name(building_type)
		btn.set_meta("building_type", building_type)
		btn.pressed.connect(_on_build_type_pressed.bind(building_type))
		build_buttons.add_child(btn)
	_refresh_button_states()

func _on_build_type_pressed(building_type: String) -> void:
	var gm = get_node("../GameManager")
	gm.start_placing_building(building_type)
	show_panel(ActionPanel.NONE)

func _on_back_btn_pressed() -> void:
	show_panel(ActionPanel.WORKER)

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

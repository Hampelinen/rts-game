# HUD.gd
extends CanvasLayer

enum ActionPanel { NONE, HQ, WORKER, BUILD_MENU }
var current_panel: ActionPanel = ActionPanel.NONE

# --- Nod-referenser ---
@onready var gold_label:       Label       = $ResourceBar/GoldLabel
@onready var wood_label:       Label       = $ResourceBar/WoodLabel
@onready var stone_label:      Label       = $ResourceBar/StoneLabel
@onready var population_label: Label       = $ResourceBar/PopulationLabel

@onready var hq_panel:         VBoxContainer = $ActionPanel/HQPanel
@onready var worker_panel:     VBoxContainer = $ActionPanel/WorkerPanel
@onready var build_menu_panel: VBoxContainer = $ActionPanel/BuildMenuPanel

@onready var train_worker_btn: Button      = $ActionPanel/HQPanel/TrainWorkerBtn
@onready var train_progress:   ProgressBar = $ActionPanel/HQPanel/TrainProgress
@onready var queue_label:      Label       = $ActionPanel/HQPanel/QueueLabel

func _ready() -> void:
	ResourceManager.connect("resources_changed", _on_resources_changed)
	update_resource_labels()
	show_panel(ActionPanel.NONE)

func _process(_delta: float) -> void:
	# Uppdatera tränings-progressbar kontinuerligt när HQ är valt
	if current_panel == ActionPanel.HQ:
		train_progress.value = UnitManager.get_current_progress() * 100.0
		var q: int = UnitManager.get_queue_size()
		queue_label.text = "Kö: %d" % q
		queue_label.visible = q > 0
		train_progress.visible = q > 0

# ---- Panel-hantering ----

func show_panel(panel: ActionPanel) -> void:
	if not hq_panel or not worker_panel or not build_menu_panel:
		return
	current_panel = panel
	hq_panel.visible         = panel == ActionPanel.HQ
	worker_panel.visible     = panel == ActionPanel.WORKER
	build_menu_panel.visible = panel == ActionPanel.BUILD_MENU

# Anropas från game_manager när en byggnad markeras
func on_building_selected(building: Node) -> void:
	if building == null:
		show_panel(ActionPanel.NONE)
	elif building.name == "HQ":
		show_panel(ActionPanel.HQ)
	else:
		show_panel(ActionPanel.NONE)

# Anropas från game_manager när en unit markeras
func on_unit_selected(unit: Node) -> void:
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
	gold_label.text       = "Gold: %d"  % ResourceManager.resources.get("gold", 0)
	wood_label.text       = "Wood: %d"  % ResourceManager.resources.get("wood", 0)
	stone_label.text      = "Stone: %d" % ResourceManager.resources.get("stone", 0)
	_update_population_label()

func _update_population_label() -> void:
	# Räkna ihop max population från alla House-byggnader
	var max_pop: int = 0
	for b in get_tree().get_nodes_in_group("buildings"):
		var data: Dictionary = BuildingData.get_data(b.name)
		max_pop += int(data.get("population", 0))
	var current_pop: int = UnitManager.units.size()
	population_label.text = "Pop: %d / %d" % [current_pop, max_pop]

func _on_resources_changed() -> void:
	update_resource_labels()
	_refresh_button_states()

func _refresh_button_states() -> void:
	if not train_worker_btn:
		return
	train_worker_btn.disabled = not UnitManager.can_afford("Worker")

# ---- Knapp-callbacks (koppla i editorn via Signal-fliken) ----

func _on_train_worker_btn_pressed() -> void:
	var gm = get_node("../GameManager")
	if gm.selected_building and gm.selected_building.name == "HQ":
		UnitManager.spawn_unit("Worker", gm.selected_building.global_position + Vector3(-1, 0, 3))
	_refresh_button_states()

func _on_build_btn_pressed() -> void:
	show_panel(ActionPanel.BUILD_MENU)

func _on_build_house_pressed() -> void:
	var gm = get_node("../GameManager")
	gm.start_placing_building("House")
	show_panel(ActionPanel.NONE)

func _on_build_barracks_pressed() -> void:
	var gm = get_node("../GameManager")
	gm.start_placing_building("Barracks")
	show_panel(ActionPanel.NONE)

func _on_back_btn_pressed() -> void:
	show_panel(ActionPanel.WORKER)

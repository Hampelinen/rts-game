# main_menu.gd

extends Control

@onready var canvas_layer: CanvasLayer = $CanvasLayer
@onready var main_buttons: Control = $CanvasLayer/VBoxContainer/MainButtons  # justera sökvägen om din container heter/ligger annorlunda

var _opponent_count: int = 3
var _player_color_index: int = 0
var _selection_panel: Control = null

func _ready() -> void:
	pass

func _on_start_pressed() -> void:
	main_buttons.visible = false
	_show_opponent_selection()

func _show_opponent_selection() -> void:
	if _selection_panel:
		_selection_panel.queue_free()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas_layer.add_child(center)
	_selection_panel = center

	var panel := PanelContainer.new()
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Number of opponents"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var opponent_dropdown := OptionButton.new()
	opponent_dropdown.custom_minimum_size = Vector2(0, 32)
	for count in [1, 2, 3]:
		opponent_dropdown.add_item(str(count))
	opponent_dropdown.select(_opponent_count - 1)
	opponent_dropdown.item_selected.connect(_on_opponent_count_selected)
	vbox.add_child(opponent_dropdown)

	var color_title := Label.new()
	color_title.text = "Your color"
	color_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(color_title)

	var color_hbox := HBoxContainer.new()
	color_hbox.add_theme_constant_override("separation", 12)
	color_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(color_hbox)

	for i in range(TeamColors.PALETTE.size()):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(36, 36)
		btn.toggle_mode = true
		btn.button_pressed = (i == _player_color_index)
		btn.set_meta("color_index", i)

		var swatch := ColorRect.new()
		swatch.color = TeamColors.PALETTE[i]
		swatch.set_anchors_preset(Control.PRESET_FULL_RECT)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(swatch)

		btn.pressed.connect(_on_color_selected.bind(i, color_hbox))
		color_hbox.add_child(btn)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 12)
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(button_row)

	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(80, 32)
	back_btn.pressed.connect(_on_selection_back_pressed)
	button_row.add_child(back_btn)

	var start_btn := Button.new()
	start_btn.text = "Start Match"
	start_btn.custom_minimum_size = Vector2(100, 32)
	start_btn.pressed.connect(_on_confirm_start_pressed)
	button_row.add_child(start_btn)

func _on_opponent_count_selected(index: int) -> void:
	_opponent_count = index + 1

func _on_selection_back_pressed() -> void:
	if _selection_panel:
		_selection_panel.queue_free()
		_selection_panel = null
	main_buttons.visible = true

func _on_color_selected(index: int, hbox: HBoxContainer) -> void:
	_player_color_index = index
	for btn in hbox.get_children():
		if btn is Button:
			btn.button_pressed = (btn.get_meta("color_index") == index)

func _on_confirm_start_pressed() -> void:
	MatchSettings.opponent_count = _opponent_count
	MatchSettings.player_color_index = _player_color_index
	get_tree().change_scene_to_file("res://Scenes/main.tscn")

func _on_options_pressed() -> void:
	if _selection_panel:
		_selection_panel.queue_free()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas_layer.add_child(center)
	_selection_panel = center
	main_buttons.visible = false

	var panel := PanelContainer.new()
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var fog_check := CheckButton.new()
	fog_check.text = "Fog of War"
	fog_check.button_pressed = MatchSettings.fog_of_war_enabled
	fog_check.toggled.connect(func(pressed: bool): MatchSettings.fog_of_war_enabled = pressed)
	vbox.add_child(fog_check)

	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.pressed.connect(_on_selection_back_pressed)
	vbox.add_child(back_btn)

func _on_exit_pressed() -> void:
	get_tree().quit()

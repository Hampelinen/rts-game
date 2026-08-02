# HotkeyButton.gd

extends Button
class_name HotkeyButton

const HOTKEY_COLOR := "#FFD700"

var _tooltip_name: String = ""
var _tooltip_hotkey: String = ""
#var _tooltip_details: Array[String] = []
var _tooltip_details: Array = []

func setup_tooltip(display_name: String, hotkey: String, details: Array = []) -> void:
	_tooltip_name = display_name
	_tooltip_hotkey = hotkey
	_tooltip_details = details
	tooltip_text = " "

func _make_custom_tooltip(for_text: String) -> Object:
	var panel := PanelContainer.new()
	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	var name_label := RichTextLabel.new()
	name_label.bbcode_enabled = true
	name_label.fit_content = true
	name_label.scroll_active = false
	name_label.custom_minimum_size = Vector2(150, 0)

	var bbcode: String = _tooltip_name
	var idx: int = _tooltip_name.to_lower().find(_tooltip_hotkey.to_lower())
	if idx != -1:
		bbcode = _tooltip_name.substr(0, idx) + "[color=%s]%s[/color]" % [HOTKEY_COLOR, _tooltip_name[idx]] + _tooltip_name.substr(idx + 1)
	name_label.text = bbcode
	vbox.add_child(name_label)

	for line in _tooltip_details:
		var detail_label := Label.new()
		detail_label.text = line
		vbox.add_child(detail_label)

	return panel

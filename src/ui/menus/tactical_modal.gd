extends Control

signal confirmed
signal canceled
signal secondary_pressed

const ThemeFactory = preload("res://src/ui/menus/menu_theme.gd")
var confirm_button: Button
var cancel_button: Button
var additional_cancel_action: StringName
var _message: RichTextLabel
var _buttons: Array[Button] = []

func build(title: String, message: String, confirm_text: String, cancel_text: String, secondary_text := "", message_height := 64.0) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	theme = ThemeFactory.create()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.035, 0.05, 0.84)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520.0 if secondary_text.is_empty() else 760.0
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	var heading := Label.new()
	heading.theme_type_variation = &"TacticalTitle"
	heading.add_theme_color_override("font_color", Color("ffd275"))
	heading.add_theme_font_size_override("font_size", 14)
	heading.text = title
	content.add_child(heading)

	_message = RichTextLabel.new()
	_message.custom_minimum_size.y = message_height
	_message.text = message
	content.add_child(_message)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	cancel_button = _add_button(actions, cancel_text, canceled.emit)
	if not secondary_text.is_empty():
		_add_button(actions, secondary_text, secondary_pressed.emit)
	if not confirm_text.is_empty():
		confirm_button = _add_button(actions, confirm_text, confirmed.emit)
	for index in _buttons.size():
		var button := _buttons[index]
		var previous := button.get_path_to(_buttons[posmod(index - 1, _buttons.size())])
		var following := button.get_path_to(_buttons[(index + 1) % _buttons.size()])
		button.focus_neighbor_left = previous
		button.focus_neighbor_right = following
		button.focus_previous = previous
		button.focus_next = following
		button.focus_neighbor_top = button.get_path_to(button)
		button.focus_neighbor_bottom = button.get_path_to(button)
	hide()

func _add_button(parent: HBoxContainer, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(100, 40)
	parent.add_child(button)
	_buttons.append(button)
	button.mouse_entered.connect(_play_sfx.bind("ui_hover"))
	button.focus_entered.connect(_play_sfx.bind("ui_hover"))
	button.pressed.connect(_play_sfx.bind("ui_click"))
	button.pressed.connect(action)
	return button

func _play_sfx(cue: String) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio:
		audio.play_sfx(cue)

func set_message(message: String) -> void:
	_message.text = message

func open() -> void:
	show()
	cancel_button.grab_focus()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var extra_cancel := not additional_cancel_action.is_empty() and event.is_action_pressed(additional_cancel_action)
	if extra_cancel or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		get_node("/root/UIFlow").block_held_input()
		canceled.emit()

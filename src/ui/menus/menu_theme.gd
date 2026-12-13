extends RefCounted
## Unified "Tactical Air Command" UI Theme for Menus, Dialogs, Sliders, Scrollbars, and Panels.
const FontSource = preload("res://src/effects/floating_text.gd")

static func _box(bg: Color, border: Color, border_w: int = 2, radius: int = 4, margin_h: int = 14, margin_v: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	return s

static func create() -> Theme:
	var result := Theme.new()
	result.default_font_size = 16

	var ink := Color("e8f1ee")
	var ink_muted := Color("738c94")
	var amber := Color("ffd275")
	var cyan := Color("38e2d4")
	var display_font := FontSource.get_pixel_font()
	result.set_font("title_font", "Window", display_font)
	result.set_font_size("title_font_size", "Window", 11)
	result.set_font("font", "TacticalTitle", display_font)
	result.set_type_variation("TacticalTitle", "Label")

	# 1. Buttons, OptionButtons, CheckBoxes
	for type in ["Button", "OptionButton", "CheckBox"]:
		var normal := _box(Color("11232c"), Color("2f5663"), 2, 4, 14, 8)
		normal.shadow_color = Color(0.02, 0.04, 0.06, 0.55)
		normal.shadow_size = 3
		normal.shadow_offset = Vector2(0, 2)
		var hover := _box(Color("1b3844"), cyan, 2, 4, 14, 8)
		hover.shadow_color = Color(0.05, 0.20, 0.24, 0.45)
		hover.shadow_size = 4
		hover.shadow_offset = Vector2(0, 2)
		var pressed := _box(Color("0c1920"), amber, 2, 4, 14, 8)
		var disabled := _box(Color("10191e"), Color("1f2f36"), 1, 4, 14, 8)
		var focus := _box(Color.TRANSPARENT, amber, 2, 4, 14, 8)

		result.set_stylebox("normal", type, normal)
		result.set_stylebox("hover", type, hover)
		result.set_stylebox("hover_pressed", type, hover)
		result.set_stylebox("pressed", type, pressed)
		result.set_stylebox("disabled", type, disabled)
		result.set_stylebox("focus", type, focus)

		result.set_color("font_color", type, ink)
		result.set_color("font_hover_color", type, Color.WHITE)
		result.set_color("font_pressed_color", type, amber)
		result.set_color("font_disabled_color", type, ink_muted)
		result.set_color("font_focus_color", type, Color("fff3cf"))
		result.set_color("font_outline_color", type, Color("071015"))
		result.set_constant("outline_size", type, 1)

	# 2. Labels & Separators
	result.set_color("font_color", "Label", ink)
	var sep := StyleBoxLine.new()
	sep.color = Color("26444f")
	sep.thickness = 1
	result.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = Color("26444f")
	vsep.thickness = 1
	vsep.vertical = true
	result.set_stylebox("separator", "VSeparator", vsep)

	# 3. Panels, Popups & Embedded Tactical Dialog Windows
	var panel_box := _box(Color(0.05, 0.09, 0.12, 0.96), Color("2c4f5c"), 2, 5, 16, 12)
	panel_box.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	panel_box.shadow_size = 8
	result.set_stylebox("panel", "Panel", panel_box)
	result.set_stylebox("panel", "PanelContainer", panel_box)

	var popup_box := _box(Color("0d1b22"), cyan, 2, 4, 10, 8)
	result.set_stylebox("panel", "PopupMenu", popup_box)
	result.set_stylebox("hover", "PopupMenu", _box(Color("1c3a46"), cyan, 1, 3, 8, 4))
	result.set_color("font_color", "PopupMenu", ink)
	result.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	for win_type in ["Window", "AcceptDialog", "ConfirmationDialog"]:
		var win_border := _box(Color(0.05, 0.09, 0.13, 0.98), amber, 2, 6, 18, 16)
		win_border.expand_margin_top = 32.0
		win_border.shadow_color = Color(0.0, 0.0, 0.0, 0.75)
		win_border.shadow_size = 12
		result.set_stylebox("embedded_border", win_type, win_border)
		result.set_stylebox("embedded_unfocused_border", win_type, _box(Color(0.05, 0.09, 0.13, 0.96), Color("3a5e6b"), 2, 6, 18, 16))
		result.set_stylebox("panel", win_type, _box(Color(0.05, 0.09, 0.13, 0.98), Color("2c4f5c"), 1, 4, 16, 14))
		result.set_color("title_color", win_type, amber)
		result.set_color("title_outline_modulate", win_type, Color("060d12"))
		result.set_constant("title_outline_size", win_type, 2)

	# 4. Sliders & ProgressBars
	var slider_track := _box(Color("0b161d"), Color("25434f"), 1, 3, 4, 5)
	var slider_fill := _box(Color("1f6e78"), cyan, 1, 3, 4, 5)
	var slider_fill_hi := _box(Color("2b99a3"), amber, 1, 3, 4, 5)
	result.set_stylebox("slider", "HSlider", slider_track)
	result.set_stylebox("grabber_area", "HSlider", slider_fill)
	result.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hi)
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		var knob := Image.create(14, 18, false, Image.FORMAT_RGBA8)
		knob.fill(Color("253d46"))
		var knob_color := cyan
		if state == "grabber_highlight":
			knob_color = amber
		elif state == "grabber_disabled":
			knob_color = ink_muted
		knob.fill_rect(Rect2i(2, 2, 10, 14), knob_color)
		result.set_icon(state, "HSlider", ImageTexture.create_from_image(knob))

	result.set_stylebox("background", "ProgressBar", _box(Color("0a141b"), Color("203c47"), 1, 3, 2, 2))
	result.set_stylebox("fill", "ProgressBar", _box(cyan, Color("8ef5ec"), 1, 3, 2, 2))

	# 5. Scrollbars
	var scroll_bg := _box(Color(0.04, 0.08, 0.10, 0.65), Color.TRANSPARENT, 0, 3, 4, 4)
	var scroll_grab := _box(Color("284a57"), Color("3d6d7d"), 1, 3, 4, 4)
	var scroll_grab_hi := _box(Color("3a6c7e"), cyan, 1, 3, 4, 4)
	for type in ["VScrollBar", "HScrollBar"]:
		result.set_stylebox("scroll", type, scroll_bg)
		result.set_stylebox("grabber", type, scroll_grab)
		result.set_stylebox("grabber_highlight", type, scroll_grab_hi)
		result.set_stylebox("grabber_pressed", type, _box(amber, amber, 1, 3, 4, 4))
	result.set_stylebox("panel", "ScrollContainer", _box(Color("0b161d"), Color("203c47"), 1, 3, 3, 3))
	result.set_stylebox("panel", "TabContainer", panel_box)
	for type in ["TabBar", "TabContainer"]:
		result.set_stylebox("tab_unselected", type, _box(Color("11232c"), Color("2c4f5c")))
		result.set_stylebox("tab_hovered", type, _box(Color("1b3844"), cyan))
		result.set_stylebox("tab_selected", type, _box(Color("0e1821"), amber))
		result.set_stylebox("tab_disabled", type, _box(Color("10191e"), Color("1f2f36")))
		result.set_color("font_selected_color", type, amber)
		result.set_color("font_unselected_color", type, ink)

	return result

class_name DebriefScreen
extends Control
## Minimal end-of-run overlay. The paused battlefield remains visible underneath.
const GOLD := Color("ffd275")

@onready var outcome_label: Label = get_node_or_null("VBox/OutcomeLabel")
@onready var breakdown_label: Label = get_node_or_null("VBox/BreakdownLabel")
@onready var retry_button: Button = get_node_or_null("VBox/HBox/RetryButton")
var quit_button: Button
var hangar_button: Button
var payout_details: Label
var backdrop: ColorRect
var result_layout: Control
var save_status_label: Label
var run_score_label: Label
var high_score_label: Label
var run_stats_label: Label
var cause_payout_label: Label
var record_badge_label: Label
var last_summary: Dictionary = {}
var reveal_tween: Tween
var payout_tween: Tween
var _leaving: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 50
	visible = false
	_build_ui()

func _build_ui() -> void:
	if is_instance_valid(result_layout):
		return
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	var pixel_theme := Theme.new()
	pixel_theme.default_font = preload("res://src/effects/floating_text.gd").get_pixel_font()
	pixel_theme.default_font_size = 20
	pixel_theme.set_color("font_color", "Button", Color("fff0d0"))
	pixel_theme.set_color("font_hover_color", "Button", Color.WHITE)
	pixel_theme.set_color("font_focus_color", "Button", Color.WHITE)
	pixel_theme.set_color("font_outline_color", "Button", Color("38161c"))
	pixel_theme.set_constant("outline_size", "Button", 3)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color("812c2b")
		if state == "hover":
			fill = Color("aa3e30")
		elif state == "pressed":
			fill = Color("5d2327")
		elif state == "disabled":
			fill = Color("34242a")
		pixel_theme.set_stylebox(state, "Button", _button_style(fill, Color("b58a55")))
	var focus := _button_style(Color.TRANSPARENT, Color("fff0bd"))
	focus.shadow_size = 0
	pixel_theme.set_stylebox("focus", "Button", focus)
	theme = pixel_theme

	backdrop = ColorRect.new()
	backdrop.name = "GameplayDimmer"
	backdrop.color = Color(0.015, 0.01, 0.025, 0.66)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	move_child(backdrop, 0)
	result_layout = Control.new()
	result_layout.name = "GameOverLayout"
	result_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(result_layout)
	result_layout.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if not outcome_label:
		outcome_label = Label.new()
		result_layout.add_child(outcome_label)
	else:
		outcome_label.reparent(result_layout)
	outcome_label.name = "GameOverTitle"
	outcome_label.position = Vector2(90, 132)
	outcome_label.size = Vector2(1100, 108)
	outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outcome_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcome_label.add_theme_font_size_override("font_size", 72)
	outcome_label.add_theme_color_override("font_color", GOLD)
	outcome_label.add_theme_color_override("font_outline_color", Color("37151a"))
	outcome_label.add_theme_constant_override("outline_size", 8)
	outcome_label.add_theme_color_override("font_shadow_color", Color("09080b"))
	outcome_label.add_theme_constant_override("shadow_offset_x", 4)
	outcome_label.add_theme_constant_override("shadow_offset_y", 6)
	_result_label("RunScoreCaption", "SORTIE SCORE", Vector2(180, 306), Vector2(440, 24), 14, Color("b4c7ce"))
	_result_label("HighScoreCaption", "HIGH SCORE", Vector2(660, 306), Vector2(440, 24), 14, Color("b4c7ce"))
	run_score_label = _result_label("RunScore", "0", Vector2(180, 342), Vector2(440, 54), 40, Color("fff0d0"))
	high_score_label = _result_label("HighScore", "0", Vector2(660, 342), Vector2(440, 54), 40, GOLD)
	record_badge_label = _result_label("NewHighScore", "", Vector2(190, 405), Vector2(900, 22), 14, GOLD)
	run_stats_label = _result_label("RunStats", "", Vector2(90, 434), Vector2(1100, 22), 12, Color("bdcbd0"))
	cause_payout_label = _result_label("CausePayout", "", Vector2(90, 462), Vector2(1100, 22), 11, Color("38e2d4"))

	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 24)
	result_layout.add_child(actions)
	actions.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	actions.offset_top = -166
	actions.offset_bottom = -102
	actions.grow_horizontal = Control.GROW_DIRECTION_BOTH
	actions.grow_vertical = Control.GROW_DIRECTION_END
	if not retry_button:
		retry_button = Button.new()
		actions.add_child(retry_button)
	else:
		retry_button.reparent(actions)
	retry_button.name = "PlayAgainButton"
	retry_button.text = "DEPLOY AGAIN"
	retry_button.custom_minimum_size = Vector2(264, 64)
	retry_button.pressed.connect(_on_retry_pressed)
	hangar_button = Button.new()
	hangar_button.name = "HangarButton"
	hangar_button.text = "HANGAR"
	hangar_button.custom_minimum_size = retry_button.custom_minimum_size
	hangar_button.pressed.connect(_leave_results.bind("hangar"))
	actions.add_child(hangar_button)
	quit_button = Button.new()
	quit_button.name = "QuitButton"
	quit_button.text = "MAIN MENU"
	quit_button.custom_minimum_size = retry_button.custom_minimum_size
	quit_button.custom_minimum_size = Vector2(264, 64)
	quit_button.add_theme_stylebox_override("normal", _button_style(Color("22303a"), Color("6d919e")))
	quit_button.add_theme_stylebox_override("hover", _button_style(Color("2e4452"), Color("9bd0de")))
	quit_button.add_theme_stylebox_override("pressed", _button_style(Color("172229"), GOLD))
	quit_button.add_theme_stylebox_override("disabled", _button_style(Color("1c2328"), Color("3c4a52")))
	quit_button.pressed.connect(_on_quit_pressed)
	actions.add_child(quit_button)
	var buttons := [retry_button, hangar_button, quit_button]
	for index in buttons.size():
		var b: Button = buttons[index]
		b.add_theme_font_size_override("font_size", 16)
		b.focus_neighbor_left = b.get_path_to(buttons[posmod(index - 1, buttons.size())])
		b.focus_neighbor_right = b.get_path_to(buttons[(index + 1) % buttons.size()])
		b.mouse_entered.connect(func():
			if not b.disabled and has_node("/root/AudioManager"):
				get_node("/root/AudioManager").play_sfx("ui_hover")
		)
		b.focus_entered.connect(func():
			if not b.disabled and has_node("/root/AudioManager"):
				get_node("/root/AudioManager").play_sfx("ui_hover")
		)
	payout_details = _result_label("PayoutDetails", "", Vector2(90, 490), Vector2(1100, 44), 10, Color("bdcbd0"))
	save_status_label = Label.new()
	save_status_label.position = Vector2(190, 630)
	save_status_label.size = Vector2(900, 40)
	save_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	save_status_label.add_theme_font_size_override("font_size", 11)
	save_status_label.add_theme_color_override("font_color", Color("ffac87"))
	save_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_status_label.hide()
	result_layout.add_child(save_status_label)
	if not breakdown_label:
		breakdown_label = Label.new()
		add_child(breakdown_label)
	else:
		breakdown_label.reparent(self)
	breakdown_label.hide()
	var legacy := get_node_or_null("VBox")
	if legacy:
		legacy.hide()
		legacy.queue_free()

func _result_label(node_name: String, text_value: String, at: Vector2, dimensions: Vector2, font_size: int, ink: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text_value
	label.position = at
	label.size = dimensions
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color("09080b"))
	label.add_theme_constant_override("shadow_offset_y", 2)
	result_layout.add_child(label)
	return label

func _button_style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(3)
	style.set_corner_radius_all(3)
	style.shadow_color = Color("100d12")
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 5)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style

func show_debrief(summary: Dictionary) -> void:
	_build_ui()
	last_summary = summary.duplicate(true)
	_leaving = false
	retry_button.disabled = false
	hangar_button.disabled = false
	quit_button.disabled = false
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var is_success: bool = summary.get("successful", false)
	var risk_line := "RISK RECOVERED +%d CR" % int(summary.get("at_risk_recovered", 0)) if is_success else "RISK LOST %d CR" % int(summary.get("at_risk_lost", 0))
	var salvage_line := "SALVAGE CONVERTED +%d CR" % int(summary.get("salvage_credits", 0)) if is_success else "SALVAGE LOST %d" % int(summary.get("salvage_lost", 0))
	payout_details.text = "BANKED +%d CR    COMBAT +%d CR\n%s    %s" % [int(summary.get("banked_credits", 0)), int(summary.get("combat_pay", 0)), risk_line, salvage_line]
	outcome_label.text = "VICTORY" if is_success else "GAME OVER"
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").play_sfx("victory_fanfare" if is_success else "defeat_sound")
	# Telemetry & Leaderboard String Formatting
	var dist_m = summary.get("distance_flown_m", 0.0)
	var dist_str = "%.1f km" % [dist_m / 1000.0] if dist_m >= 1000.0 else "%.0f m" % [dist_m]
	var minutes: int = int(float(summary.get("survival_time", 0.0)) / 60.0)
	var seconds: int = int(summary.get("survival_time", 0.0)) % 60

	var pm = get_node_or_null("/root/ProfileManager")
	var gm = get_node_or_null("/root/GameManager")
	var run_score: int = maxi(0, int(summary.get("score", gm.score if gm else 0)))
	var career_high: int = maxi(run_score, int(summary.get("high_score", 0)))
	career_high = maxi(career_high, pm.high_score if pm else 0)
	career_high = maxi(career_high, int(summary.get("previous_high_score", 0)))
	var is_new_high: bool = summary.get("is_new_high_score", run_score > int(summary.get("previous_high_score", career_high)))
	run_score_label.text = str(run_score)
	high_score_label.text = str(career_high)
	record_badge_label.text = "NEW HIGH SCORE" if is_new_high and run_score > 0 else ""
	record_badge_label.visible = not record_badge_label.text.is_empty()
	run_stats_label.text = "TIME %02d:%02d    KILLS %d    COINS %d    WAVE %d" % [minutes, seconds, summary.get("kills", 0), summary.get("coins_collected", 0), summary.get("wave_reached", 1)]
	if cause_payout_label:
		var raw_cause := str(summary.get("cause_of_death", "EXTRACTED SAFELY" if is_success else "KIA"))
		if raw_cause.begins_with("@") or raw_cause.is_empty():
			raw_cause = "HOSTILE FIRE"
		var status_prefix := ("STATUS: " + raw_cause.to_upper()) if is_success else ("DOWNED BY: " + raw_cause.to_upper())
		var net_cr := maxi(0, int(summary.get("total_payout", 0)))
		var salv_kept := maxi(0, int(summary.get("salvage", 0)))
		var salv_tag := ("  (+%d SALVAGE)" % salv_kept) if (is_success and salv_kept > 0) else ""
		cause_payout_label.add_theme_color_override("font_color", Color("5ce6c6") if is_success else Color("ffb4a2"))
		if payout_tween and payout_tween.is_valid():
			payout_tween.kill()
		if DisplayServer.get_name() == "headless" or net_cr <= 0:
			cause_payout_label.text = "%s    |    WALLET PAYOUT +%d CR%s" % [status_prefix, net_cr, salv_tag]
		else:
			cause_payout_label.text = "%s    |    WALLET PAYOUT +0 CR%s" % [status_prefix, salv_tag]
			payout_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			payout_tween.tween_method(func(val: int):
				if is_instance_valid(cause_payout_label):
					cause_payout_label.text = "%s    |    WALLET PAYOUT +%d CR%s" % [status_prefix, val, salv_tag]
			, 0, net_cr, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# Keep the settled run report available for export without showing a results panel.
	var text = "========================================================\n"
	if pm and not pm.last_error.is_empty():
		text += "REWARDS NOT SAVED: " + pm.last_error + "\n"
	text += "          TACTICAL OPERATIONS DEBRIEF REPORT\n"
	text += "========================================================\n\n"
	text += "• COMBAT OPERATIONAL METRICS:\n"
	text += "  Sortie Duration: %02d:%02d  |  Wave Reached: %d\n" % [minutes, seconds, summary.get("wave_reached", 1)]
	text += "  Coins Collected: %d\n" % summary.get("coins_collected", 0)
	text += "  Waves Cleared: %d\n" % summary.get("waves_cleared", maxi(0, int(summary.get("wave_reached", 1)) - 1))
	text += "  Hostiles Neutralized: %d Total (%d Ground Wrecks, %d Air Wing)\n" % [
		summary.get("kills", 0), summary.get("ground_kills", 0), summary.get("air_kills", 0)
	]
	text += "  Flight Odometer: %s  |  Combat Rating Score: %d PTS\n" % [
		dist_str, run_score
	]
	if is_new_high:
		text += "  >>> ★ NEW ALL-TIME CAREER HIGH SCORE! ★ <<<\n\n"
	else:
		text += "  Career Best High Score: %d PTS\n\n" % [career_high]

	if pm and pm.high_scores.size() > 0:
		text += "• TOP PILOT LEADERBOARD (HALL OF FAME):\n"
		var top_list = pm.get_top_high_scores(5)
		for entry in top_list:
			var r_num = entry.get("rank", 1)
			var r_score = entry.get("score", 0)
			var r_air = entry.get("aircraft", "APACHE")
			var r_wave = entry.get("wave", 1)
			var r_kills = entry.get("kills", 0)
			var is_current = (r_score == run_score and is_new_high)
			var marker = " [THIS SORTIE]" if is_current else ""
			text += "  #%d. %d PTS - %s (Wave %d, %d Kills)%s\n" % [r_num, r_score, r_air, r_wave, r_kills, marker]
		text += "\n"

	text += "• FINANCIAL SETTLEMENT BREAKDOWN:\n"
	text += "  Banked Mission Pay:        +%d CR\n" % [summary.get("banked_credits", 0)]
	if is_success:
		text += "  At-Risk Cargo/Bounties:    +%d CR [RECOVERED]\n" % [summary.get("at_risk_recovered", 0)]
		text += "  Strategic Salvage Carried: +%d CR (Converted)\n" % [summary.get("salvage_credits", 0)]
	else:
		text += "  At-Risk Cargo/Bounties:    -%d CR [LOST IN ACTION]\n" % [summary.get("at_risk_lost", 0)]
		text += "  Strategic Salvage Carried: -%d Units [FORFEITED]\n" % [summary.get("salvage_lost", 0)]
	text += "  Guaranteed Combat Pay:     +%d CR\n" % [summary.get("combat_pay", 0)]
	text += "--------------------------------------------------------\n"
	text += "  NET TRANSFERRED TO WALLET: +%d CR\n" % [summary.get("total_payout", 0)]
	text += "========================================================"

	if breakdown_label:
		breakdown_label.text = text


	var save_failed: bool = pm != null and not pm.last_error.is_empty()
	save_status_label.text = "REWARDS COULD NOT BE SAVED" if save_failed else ""
	save_status_label.visible = save_failed
	if reveal_tween and reveal_tween.is_valid():
		reveal_tween.kill()
	modulate.a = 0.0
	reveal_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	reveal_tween.tween_property(self, "modulate:a", 1.0, 0.2)
	retry_button.grab_focus()

func _leave_results(destination: String) -> void:
	if _leaving or get_node("/root/UIFlow").busy:
		return
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").play_sfx("ui_click")
	_leaving = true
	retry_button.disabled = true
	hangar_button.disabled = true
	quit_button.disabled = true
	var flow = get_node("/root/UIFlow")
	if destination == "deploy":
		flow.begin_run()
	else:
		flow.return_to_menu(destination)

func _on_retry_pressed() -> void:
	_leave_results("deploy")

func _on_quit_pressed() -> void:
	_leave_results("")

func _on_copy_pressed() -> void:
	# Export helper retained for the run-report tools; no extra button on this overlay.
	if breakdown_label:
		DisplayServer.clipboard_set(breakdown_label.text)

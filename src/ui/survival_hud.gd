extends Control
## Reference-style live telemetry. All text uses the same font as the main menu.
const FontSource = preload("res://src/effects/floating_text.gd")
const StatIcon = preload("res://src/ui/pixel_hud_icon.gd")
var elapsed_label: Label
var coins_label: Label
var kills_label: Label
var score_label: Label
var high_score_label: Label
var high_score_toast: Label
var level_label: Label
var stage_timer: Label
var wave_subtitle: Label
var hp_label: Label
var fuel_caption: Label
var hull_bar: ProgressBar
var fuel_bar: ProgressBar
var super_bar: ProgressBar
var xp_bar: ProgressBar
var ammo_label: Label
var flare_label: Label
var mission_label: Label
var cargo_label: Label
var task_panel: Panel
var fps_label: Label
var weapon_slot_row: HBoxContainer
var weapon_slot_labels: Array[Label] = []
var weapon_reload_bar: ProgressBar
var at_risk_label: Label
var combo_badge_label: Label
var combo_decay_bar: ProgressBar

var last_known_xp: int = 0
var xp_gain_float: Label = null
var sidebar: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "SurvivalHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pixel_theme := Theme.new()
	pixel_theme.default_font = FontSource.get_pixel_font()
	pixel_theme.default_font_size = 10
	pixel_theme.set_color("font_color", "Label", Color("f0f0e4"))
	pixel_theme.set_color("font_outline_color", "Label", Color("152228"))
	pixel_theme.set_constant("outline_size", "Label", 3)
	theme = pixel_theme
	xp_bar = bar(Vector2.ZERO, Vector2(0, 7), Color("65bfc9"))
	xp_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	xp_bar.offset_bottom = 7
	var stats := GridContainer.new()
	stats.position = Vector2(18, 16)
	stats.columns = 3
	stats.add_theme_constant_override("h_separation", 14)
	stats.add_theme_constant_override("v_separation", 2)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stats)
	elapsed_label = stat(stats, "clock", "0:00", 52, Color("f0f0e4"))
	coins_label = stat(stats, "coin", "0", 48, Color("ffe276"))
	kills_label = stat(stats, "skull", "0", 44, Color("f0f0e4"))
	score_label = stat(stats, "star", "0", 68, Color("5ce6c6"))
	high_score_label = stat(stats, "trophy", "0", 68, Color("ffd24d"))
	xp_gain_float = label("", Vector2(18, 8), 10, Color("4deeea"))
	xp_gain_float.visible = false
	hull_bar = bar(Vector2(18, 66), Vector2(244, 18), Color("d92c38"))
	hp_label = label("140/140", Vector2(18, 66), 12)
	hp_label.size = Vector2(244, 18)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fuel_bar = bar(Vector2(18, 88), Vector2(244, 6), Color("3ec6a6"))
	fuel_caption = label("FUEL 100%", Vector2(18, 98), 10, Color("8fe0c3"))
	ammo_label = label("Machine Gun: 300/300", Vector2(18, 114), 11)
	weapon_slot_row = HBoxContainer.new()
	weapon_slot_row.name = "WeaponSlotRow"
	weapon_slot_row.position = Vector2(18, 130)
	weapon_slot_row.add_theme_constant_override("separation", 8)
	weapon_slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(weapon_slot_row)
	var slot_short_names: Array[String] = ["[1]MG", "[2]MSL", "[3]RKT", "[4]FLK"]
	weapon_slot_labels.clear()
	for s_idx in range(slot_short_names.size()):
		var s_lbl := Label.new()
		s_lbl.text = slot_short_names[s_idx]
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_lbl.add_theme_font_size_override("font_size", 8)
		s_lbl.add_theme_color_override("font_color", Color("ffd275") if s_idx == 0 else Color("6f8d97"))
		weapon_slot_row.add_child(s_lbl)
		weapon_slot_labels.append(s_lbl)
	weapon_reload_bar = bar(Vector2(18, 143), Vector2(244, 3), Color("ff9f1c"))
	weapon_reload_bar.visible = false
	flare_label = label("FLARES: 3/3", Vector2(18, 150), 11)
	super_bar = bar(Vector2(18, 168), Vector2(244, 5), Color("a188ea"))
	label("SUPER", Vector2(18, 176), 9, Color("b2a1d8"))
	stage_timer = label("0:45", Vector2.ZERO, 22)
	stage_timer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	stage_timer.offset_left = -140
	stage_timer.offset_right = 140
	stage_timer.offset_top = 16
	stage_timer.offset_bottom = 44
	stage_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_subtitle = label("WAVE 1", Vector2.ZERO, 8, Color("b6c6bc"))
	wave_subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	wave_subtitle.offset_left = -180
	wave_subtitle.offset_right = 180
	wave_subtitle.offset_top = 46
	wave_subtitle.offset_bottom = 64
	wave_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	high_score_toast = label("", Vector2.ZERO, 12, Color("ffd700"))
	high_score_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	high_score_toast.offset_left = -260
	high_score_toast.offset_right = 260
	high_score_toast.offset_top = 66
	high_score_toast.offset_bottom = 88
	high_score_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	high_score_toast.visible = false
	if has_node("/root/EventBus"):
		var eb = get_node("/root/EventBus")
		if "high_score_beaten" in eb:
			eb.high_score_beaten.connect(_on_high_score_beaten)
	level_label = label("LVL 1", Vector2.ZERO, 20)
	level_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	level_label.offset_left = -190
	level_label.offset_right = -20
	level_label.offset_top = 16
	level_label.offset_bottom = 44
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label = label("60 FPS", Vector2.ZERO, 9, Color("76e5c9"))
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_label.offset_left = -190
	fps_label.offset_right = -20
	fps_label.offset_top = 48
	fps_label.offset_bottom = 64
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	at_risk_label = label("", Vector2.ZERO, 9, Color("ffd275"))
	at_risk_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	at_risk_label.offset_left = -220
	at_risk_label.offset_right = -20
	at_risk_label.offset_top = 256
	at_risk_label.offset_bottom = 272
	at_risk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	at_risk_label.visible = false
	combo_badge_label = label("", Vector2.ZERO, 10, Color("ff9f1c"))
	combo_badge_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	combo_badge_label.offset_left = -220
	combo_badge_label.offset_right = -20
	combo_badge_label.offset_top = 274
	combo_badge_label.offset_bottom = 290
	combo_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_badge_label.visible = false
	combo_decay_bar = bar(Vector2.ZERO, Vector2(174, 4), Color("ff9f1c"))
	combo_decay_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	combo_decay_bar.offset_left = -194
	combo_decay_bar.offset_right = -20
	combo_decay_bar.offset_top = 292
	combo_decay_bar.offset_bottom = 296
	combo_decay_bar.visible = false
	task_panel = Panel.new()
	task_panel.position = Vector2(18, 192)
	task_panel.size = Vector2(468, 52)
	task_panel.add_theme_stylebox_override("panel", style(Color(0.025, 0.05, 0.06, 0.78)))
	task_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(task_panel)
	mission_label = label("[ ] AIR DEFENSE PATROL", Vector2(26, 199), 10)
	cargo_label = label("CARGO", Vector2(26, 221), 9, Color("edce7d"))
	for item in [mission_label, cargo_label]:
		item.size.x = 300
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	task_panel.size.x = 320
	# Scale only the information cluster, never world-projected targeting controls.
	sidebar = Control.new()
	sidebar.name = "SurvivalSidebar"
	sidebar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var items := get_children()
	add_child(sidebar)
	for item in items:
		if item is Control and item.anchor_left == 0 and item.anchor_right == 0:
			item.reparent(sidebar, false)

func stat(parent: Container, icon: String, initial: String, width: float, color: Color) -> Label:
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", 8)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(group)
	var picture := StatIcon.new()
	picture.icon_name = icon
	group.add_child(picture)
	var value := Label.new()
	value.text = initial
	value.custom_minimum_size = Vector2(width, 22)
	value.add_theme_font_size_override("font_size", 14)
	value.add_theme_color_override("font_color", color)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_child(value)
	return value

func label(text_value: String, position_value: Vector2, font_size: int, color: Color = Color("f0f0e4")) -> Label:
	var item := Label.new()
	item.text = text_value
	item.position = position_value
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	add_child(item)
	return item

func style(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	return box

func bar(position_value: Vector2, dimensions: Vector2, color: Color) -> ProgressBar:
	var item := ProgressBar.new()
	item.position = position_value
	item.size = dimensions
	item.show_percentage = false
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("background", style(Color("152329")))
	item.add_theme_stylebox_override("fill", style(color))
	add_child(item)
	item.size = dimensions
	return item

static func clock_text(seconds: float, countdown: bool = false) -> String:
	var whole := maxi(0, ceili(seconds) if countdown else floori(seconds))
	return "%d:%02d" % [int(whole / 60.0), whole % 60]

func refresh(manager: Node, player: Node3D) -> void:
	var store := get_node_or_null("/root/SettingsStore")
	if sidebar:
		sidebar.scale = Vector2.ONE * (float(store.values.get("hud_scale", 1.0)) if store else 1.0)
	if manager:
		elapsed_label.text = clock_text(manager.run_time)
		coins_label.text = str(manager.coins_collected)
		kills_label.text = str(manager.kills_count)
		if score_label:
			score_label.text = str(manager.score)
		if high_score_label:
			var pm = get_node_or_null("/root/ProfileManager")
			var best: int = maxi(pm.high_score if pm else 0, manager.score)
			high_score_label.text = str(best)
			if manager.score > (pm.high_score if pm else 0) and (pm.high_score if pm else 0) > 0:
				high_score_label.add_theme_color_override("font_color", Color("ffd700"))
		if at_risk_label:
			var risk: int = int(manager.at_risk_credits) if "at_risk_credits" in manager else 0
			var banked: int = int(manager.banked_credits) if "banked_credits" in manager else 0
			at_risk_label.visible = risk > 0 or banked > 0
			if at_risk_label.visible:
				at_risk_label.text = "BANKED %d / AT-RISK %d CR" % [banked, risk]
		if combo_badge_label and combo_decay_bar:
			var c_count: int = int(manager.combo_count) if "combo_count" in manager else 0
			var c_timer: float = float(manager.combo_timer) if "combo_timer" in manager else 0.0
			var c_mult: float = float(manager.combo_multiplier) if "combo_multiplier" in manager else 1.0
			var show_combo: bool = c_count > 0 and c_timer > 0.0
			combo_badge_label.visible = show_combo
			combo_decay_bar.visible = show_combo
			if show_combo:
				combo_badge_label.text = "COMBO x%.1f (%d)" % [c_mult, c_count]
				var c_col := Color("ffd275") if c_mult >= 3.0 else Color("ff9f1c")
				combo_badge_label.add_theme_color_override("font_color", c_col)
				combo_decay_bar.value = clampf((c_timer / manager.COMBO_TIMEOUT) * 100.0, 0.0, 100.0)
	var director := get_node_or_null("/root/CombatDirector")
	if director:
		if director.transition_timer > 0.0:
			stage_timer.text = clock_text(director.transition_timer, true)
			wave_subtitle.text = "WAVE %d / CLEARED! NEXT INCOMING" % director.current_wave
		else:
			stage_timer.text = clock_text(director.wave_timer, true)
			if director.current_wave == 10:
				wave_subtitle.text = "WAVE 10 / BOSS BATTLE"
			elif "wave_kill_quota" in director and director.wave_kill_quota > 0:
				wave_subtitle.text = "WAVE %d / %s [%d/%d HOSTILES]" % [
					director.current_wave,
					str(director.active_theme).to_upper(),
					director.wave_kills,
					director.wave_kill_quota
				]
			else:
				wave_subtitle.text = "WAVE %d / %s" % [director.current_wave, str(director.active_theme).to_upper()]
	if is_instance_valid(player):
		hp_label.text = "%d/%d" % [maxi(0, int(player.current_hull)), int(player.max_hull)]
		var fuel_pct: int = maxi(0, int(100.0 * player.current_fuel / maxf(player.max_fuel, 1.0)))
		if player.current_fuel <= 0.0:
			fuel_caption.text = "0% FUEL - HULL FAILING!"
			var pulse_red := fmod(float(Time.get_ticks_msec()) * 0.006, 1.0) < 0.55
			fuel_caption.add_theme_color_override("font_color", Color(1.0, 0.22, 0.2) if pulse_red else Color(1.0, 0.78, 0.25))
		else:
			fuel_caption.text = "FUEL %d%%" % fuel_pct
			if fuel_pct <= 15:
				fuel_caption.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
			elif fuel_pct <= 30:
				fuel_caption.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
			else:
				fuel_caption.add_theme_color_override("font_color", Color("8fe0c3"))
		if player.has_node("Weapons"):
			var wp = player.get_node("Weapons")
			var active_idx: int = int(wp.current_weapon_idx)
			var slot_names: Array[String] = ["[1]MG", "[2]MSL", "[3]RKT", "[4]FLK"]
			for s_i in range(mini(weapon_slot_labels.size(), 4)):
				var s_lbl: Label = weapon_slot_labels[s_i]
				var w_st: Dictionary = wp.weapon_states.get(s_i, {})
				var is_rel: bool = bool(w_st.get("is_reloading", false))
				var s_ammo: int = int(w_st.get("ammo", 0))
				if s_i == active_idx:
					s_lbl.text = ">%s" % slot_names[s_i]
					s_lbl.add_theme_color_override("font_color", Color("ff9f1c") if is_rel else Color("ffd275"))
				else:
					s_lbl.text = slot_names[s_i]
					s_lbl.add_theme_color_override("font_color", Color("e76f51") if s_ammo <= 0 else Color("6f8d97"))
			if weapon_reload_bar:
				var cur_st: Dictionary = wp.weapon_states.get(active_idx, {})
				var cur_rel: bool = bool(cur_st.get("is_reloading", false))
				weapon_reload_bar.visible = cur_rel
				if cur_rel:
					var base_rel: float = float(GameConstants.WEAPONS.get(active_idx, {}).get("reload_time", 1.5))
					var rel_mult: float = maxf(float(wp.reload_multipliers.get(active_idx, 1.0)), 0.1)
					var total_rel: float = maxf(base_rel / rel_mult, 0.05)
					var rem_rel: float = float(cur_st.get("reload_timer", 0.0))
					weapon_reload_bar.value = clampf((1.0 - (rem_rel / total_rel)) * 100.0, 0.0, 100.0)
		var progression := get_node_or_null("/root/XpManager")
		if progression:
			var level: int = progression.current_level
			if progression.queued_level_ups > 0:
				level_label.text = "LVL %d [+%d]" % [level, progression.queued_level_ups]
				level_label.add_theme_color_override("font_color", Color("ffd700"))
			else:
				level_label.text = "LVL %d" % level
				level_label.remove_theme_color_override("font_color")

			# Coalesced XP feedback
			if progression.total_xp_collected > last_known_xp:
				var gain = progression.total_xp_collected - last_known_xp
				last_known_xp = progression.total_xp_collected
				if xp_gain_float and gain > 0:
					xp_gain_float.text = "+%d XP" % gain
					xp_gain_float.visible = true
					xp_gain_float.modulate.a = 1.0
					var tw = create_tween()
					tw.tween_interval(0.6)
					tw.tween_property(xp_gain_float, "modulate:a", 0.0, 0.4)
					tw.tween_callback(func(): if xp_gain_float: xp_gain_float.visible = false)
			elif progression.total_xp_collected < last_known_xp:
				last_known_xp = progression.total_xp_collected
			xp_bar.value = 100.0 * progression.get_progress_ratio()
	var scene := get_tree().current_scene
	var cargo := scene.get_node_or_null("CargoManager") if scene else null
	cargo_label.visible = cargo != null and cargo.current_state != 0
	task_panel.size.y = 52 if cargo_label.visible else 30
	task_panel.visible = cargo_label.visible or (mission_label.visible and not mission_label.text.is_empty())

	if fps_label:
		if has_node("/root/GameManager") and not get_node("/root/GameManager").show_fps_telemetry:
			fps_label.visible = false
		else:
			fps_label.visible = true
			var current_fps := Engine.get_frames_per_second()
			var frame_ms := (1000.0 / maxf(float(current_fps), 1.0))
			fps_label.text = "%d FPS [%.1fms]" % [current_fps, frame_ms]
			if current_fps >= 58:
				fps_label.add_theme_color_override("font_color", Color("76e5c9"))
			elif current_fps >= 45:
				fps_label.add_theme_color_override("font_color", Color("ffd700"))
			else:
				fps_label.add_theme_color_override("font_color", Color("e76f51"))

func _on_high_score_beaten(new_s: int, _old_s: int) -> void:
	if high_score_toast:
		high_score_toast.text = "* NEW HIGH SCORE RECORD: %d PTS! *" % new_s
		high_score_toast.visible = true
		high_score_toast.modulate.a = 1.0
		var tw = create_tween()
		tw.tween_interval(3.5)
		tw.tween_property(high_score_toast, "modulate:a", 0.0, 0.8)
		tw.tween_callback(func(): high_score_toast.visible = false)

extends CanvasLayer

const MinimapScript = preload("res://scripts/minimap.gd")

var cash_label: Label
var stars_label: Label
var weapon_label: Label
var time_label: Label
var district_label: Label
var speed_label: Label
var vehicle_label: Label
var interact_prompt: Label
var dialogue_panel: PanelContainer
var dialogue_label: Label
var _dialogue_timer: float = 0.0
var mission_panel: PanelContainer
var mission_title_label: Label
var mission_progress_label: Label
var toast_panel: PanelContainer
var toast_title_label: Label
var toast_sub_label: Label

var health_bar: ProgressBar
var armor_bar: ProgressBar
var stamina_bar: ProgressBar

var crosshair: Control
var hitmarker_label: Label
var wasted_overlay: ColorRect
var wasted_label: Label

var _toast_timer: float = 0.0
var _hitmarker_timer: float = 0.0
var _wanted_stars: int = 0
var _wanted_flashing: bool = false
var _flash_time: float = 0.0

func _ready() -> void:
	_build_hud()
	_connect_signals()
	_update_cash(GameManager.cash)
	_update_wanted(GameManager.wanted_stars, false)

func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP RIGHT: Cash, Wanted Stars, Weapon, Clock ---
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -360
	tr.offset_top = 18
	tr.offset_right = -22
	tr.offset_bottom = 190
	tr.add_theme_constant_override("separation", 4)
	root.add_child(tr)

	cash_label = _make_label("$5,000", 30, Color(0.32, 0.82, 0.36), HORIZONTAL_ALIGNMENT_RIGHT)
	tr.add_child(cash_label)

	stars_label = _make_label("", 26, Color(1.0, 1.0, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	tr.add_child(stars_label)

	weapon_label = _make_label("", 17, Color(0.95, 0.95, 0.98), HORIZONTAL_ALIGNMENT_RIGHT)
	weapon_label.visible = false
	tr.add_child(weapon_label)

	time_label = _make_label("10:30", 15, Color(0.82, 0.86, 0.92), HORIZONTAL_ALIGNMENT_RIGHT)
	tr.add_child(time_label)

	# --- BOTTOM LEFT: GTA V Minimap + Health / Armor / Stamina Bars ---
	var bl := VBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 22
	bl.offset_top = -182
	bl.offset_right = 246
	bl.offset_bottom = -18
	bl.add_theme_constant_override("separation", 5)
	root.add_child(bl)

	var minimap := Control.new()
	minimap.custom_minimum_size = Vector2(224, 144)
	minimap.set_script(MinimapScript)
	bl.add_child(minimap)

	var bars_row := HBoxContainer.new()
	bars_row.custom_minimum_size = Vector2(224, 11)
	bars_row.add_theme_constant_override("separation", 4)
	bl.add_child(bars_row)

	health_bar = _make_bar(Color(0.30, 0.78, 0.35), 2.0)
	armor_bar = _make_bar(Color(0.22, 0.68, 0.98), 1.0)
	stamina_bar = _make_bar(Color(0.96, 0.78, 0.22), 1.0)
	bars_row.add_child(health_bar)
	bars_row.add_child(armor_bar)
	bars_row.add_child(stamina_bar)

	# --- NOTIFICATION TOAST (Just above minimap, GTA V style) ---
	toast_panel = PanelContainer.new()
	toast_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toast_panel.offset_left = 22
	toast_panel.offset_top = -255
	toast_panel.offset_right = 365
	toast_panel.offset_bottom = -192
	var tstyle := StyleBoxFlat.new()
	tstyle.bg_color = Color(0.06, 0.07, 0.09, 0.84)
	tstyle.border_width_left = 4
	tstyle.border_color = Color(0.95, 0.82, 0.22)
	tstyle.content_margin_left = 10
	tstyle.content_margin_right = 10
	tstyle.content_margin_top = 6
	tstyle.content_margin_bottom = 6
	toast_panel.add_theme_stylebox_override("panel", tstyle)
	toast_panel.visible = false
	root.add_child(toast_panel)

	var tvb := VBoxContainer.new()
	toast_panel.add_child(tvb)
	toast_title_label = _make_label("", 16, Color(1.0, 0.9, 0.35), HORIZONTAL_ALIGNMENT_LEFT)
	toast_sub_label = _make_label("", 13, Color(0.9, 0.92, 0.95), HORIZONTAL_ALIGNMENT_LEFT)
	tvb.add_child(toast_title_label)
	tvb.add_child(toast_sub_label)

	# --- BOTTOM RIGHT: Speedometer, Vehicle Name, District, Controls ---
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.offset_left = -380
	br.offset_top = -150
	br.offset_right = -22
	br.offset_bottom = -18
	br.alignment = BoxContainer.ALIGNMENT_END
	br.add_theme_constant_override("separation", 3)
	root.add_child(br)

	speed_label = _make_label("", 32, Color(1.0, 1.0, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	br.add_child(speed_label)
	vehicle_label = _make_label("", 16, Color(0.95, 0.85, 0.35), HORIZONTAL_ALIGNMENT_RIGHT)
	br.add_child(vehicle_label)
	district_label = _make_label("DOWNTOWN LOS SANTOS", 18, Color(0.95, 0.95, 0.96), HORIZONTAL_ALIGNMENT_RIGHT)
	br.add_child(district_label)
	var controls_hint := _make_label("WASD Move | F Car | E Talk | M Race | ESC Mouse", 12, Color(0.76, 0.80, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	br.add_child(controls_hint)

	# --- TOP CENTER: Active Mission Panel ---
	mission_panel = PanelContainer.new()
	mission_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mission_panel.offset_left = -210
	mission_panel.offset_top = 18
	mission_panel.offset_right = 210
	mission_panel.offset_bottom = 74
	var mstyle := StyleBoxFlat.new()
	mstyle.bg_color = Color(0.06, 0.07, 0.09, 0.82)
	mstyle.border_width_bottom = 3
	mstyle.border_color = Color(1.0, 0.85, 0.15)
	mstyle.content_margin_left = 14
	mstyle.content_margin_right = 14
	mstyle.content_margin_top = 6
	mstyle.content_margin_bottom = 6
	mission_panel.add_theme_stylebox_override("panel", mstyle)
	mission_panel.visible = false
	root.add_child(mission_panel)

	var mvb := VBoxContainer.new()
	mission_panel.add_child(mvb)
	mission_title_label = _make_label("", 16, Color(1.0, 0.88, 0.25), HORIZONTAL_ALIGNMENT_CENTER)
	mission_progress_label = _make_label("", 14, Color(0.95, 0.95, 0.98), HORIZONTAL_ALIGNMENT_CENTER)
	mvb.add_child(mission_title_label)
	mvb.add_child(mission_progress_label)

	# --- CENTER: Crosshair (hidden since weapons are removed) & Interact Prompt ---
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.visible = false
	root.add_child(crosshair)

	hitmarker_label = _make_label("X", 22, Color(1.0, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	hitmarker_label.set_anchors_preset(Control.PRESET_CENTER)
	hitmarker_label.offset_left = -16
	hitmarker_label.offset_top = -16
	hitmarker_label.offset_right = 16
	hitmarker_label.offset_bottom = 16
	hitmarker_label.visible = false
	root.add_child(hitmarker_label)

	interact_prompt = _make_label("[F] ENTER VEHICLE", 16, Color(1.0, 0.92, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	interact_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_prompt.offset_left = -180
	interact_prompt.offset_top = -95
	interact_prompt.offset_right = 180
	interact_prompt.offset_bottom = -65
	interact_prompt.visible = false
	root.add_child(interact_prompt)

	# --- GTA V SUBTITLE DIALOGUE BOX (Bottom Center) ---
	dialogue_panel = PanelContainer.new()
	dialogue_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue_panel.offset_left = -360
	dialogue_panel.offset_top = -152
	dialogue_panel.offset_right = 360
	dialogue_panel.offset_bottom = -96
	var dstyle := StyleBoxFlat.new()
	dstyle.bg_color = Color(0.04, 0.05, 0.07, 0.82)
	dstyle.border_width_bottom = 3
	dstyle.border_color = Color(0.32, 0.85, 0.42)
	dstyle.content_margin_left = 18
	dstyle.content_margin_right = 18
	dstyle.content_margin_top = 8
	dstyle.content_margin_bottom = 8
	dialogue_panel.add_theme_stylebox_override("panel", dstyle)
	dialogue_panel.visible = false
	root.add_child(dialogue_panel)

	dialogue_label = _make_label("", 17, Color(0.98, 0.98, 0.98), HORIZONTAL_ALIGNMENT_CENTER)
	dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_panel.add_child(dialogue_label)

	# --- WASTED OVERLAY ---
	wasted_overlay = ColorRect.new()
	wasted_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	wasted_overlay.color = Color(0.08, 0.02, 0.02, 0.65)
	wasted_overlay.visible = false
	root.add_child(wasted_overlay)

	wasted_label = _make_label("WASTED", 84, Color(0.92, 0.16, 0.16), HORIZONTAL_ALIGNMENT_CENTER)
	wasted_label.set_anchors_preset(Control.PRESET_CENTER)
	wasted_label.offset_left = -280
	wasted_label.offset_top = -60
	wasted_label.offset_right = 280
	wasted_label.offset_bottom = 60
	wasted_overlay.add_child(wasted_label)

func _make_label(text: String, font_size: int, color: Color, align: HorizontalAlignment) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05, 0.95))
	lbl.add_theme_constant_override("outline_size", 4)
	return lbl

func _make_bar(fill_col: Color, stretch: float) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = 100.0
	pb.show_percentage = false
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_stretch_ratio = stretch
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.11, 0.13, 0.88)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb

func _connect_signals() -> void:
	GameManager.cash_changed.connect(_update_cash)
	GameManager.wanted_changed.connect(_update_wanted)
	GameManager.health_changed.connect(_update_vitals)
	GameManager.weapon_changed.connect(_update_weapon)
	GameManager.notification_pushed.connect(_show_toast)
	GameManager.district_changed.connect(func(d: String): district_label.text = d)
	GameManager.mission_updated.connect(_update_mission)
	GameManager.hitmarker_triggered.connect(_show_hitmarker)
	GameManager.dialogue_shown.connect(func(speaker: String, text: String, dur: float):
		dialogue_label.text = "%s: \"%s\"" % [speaker, text]
		dialogue_panel.visible = true
		_dialogue_timer = dur
	)
	GameManager.player_wasted.connect(func(): wasted_overlay.visible = true)
	GameManager.player_respawned.connect(func(): wasted_overlay.visible = false)
	GameManager.vehicle_entered.connect(func(v: Node3D):
		crosshair.visible = false
		vehicle_label.text = "%s — %s" % [v.display_name, v.vehicle_class]
		_show_toast(v.display_name, "Class: %s  |  SPACE Drift  |  SHIFT Boost  |  H Horn/Siren" % v.vehicle_class, Color(0.35, 0.82, 1.0))
	)
	GameManager.vehicle_exited.connect(func():
		crosshair.visible = false
		speed_label.text = ""
		vehicle_label.text = ""
	)

func _process(delta: float) -> void:
	time_label.text = GameManager.get_formatted_time()

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_panel.visible = false

	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0:
			hitmarker_label.visible = false

	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0:
			dialogue_panel.visible = false

	# Wanted star flashing animation
	if _wanted_stars > 0:
		_flash_time += delta * 7.5
		var s := ""
		for i in range(5):
			s += "★ " if i < _wanted_stars else "☆ "
		stars_label.text = s.strip_edges()
		if _wanted_flashing:
			stars_label.modulate = Color(1, 1, 1, 0.35 if sin(_flash_time) > 0.0 else 1.0)
		else:
			stars_label.modulate = Color(1.0, 0.25, 0.25) if sin(_flash_time) > 0.0 else Color(0.32, 0.62, 1.0)
	else:
		stars_label.text = ""

	# Speedometer & Nearby Car / Citizen Prompt
	if is_instance_valid(GameManager.current_vehicle):
		speed_label.text = "%d KM/H" % GameManager.current_vehicle.get_speed_kmh()
		interact_prompt.visible = false
	elif is_instance_valid(GameManager.player):
		var prompt_text := ""
		for v in get_tree().get_nodes_in_group("vehicles"):
			if is_instance_valid(v) and not v.is_destroyed:
				if v.global_position.distance_to(GameManager.player.global_position) < 4.8:
					prompt_text = "[F] ENTER %s" % v.display_name
					break
		if prompt_text == "":
			for spot in GameManager.interactable_spots:
				var spos: Vector3 = spot["pos"]
				if spos.distance_to(GameManager.player.global_position) < 3.6:
					prompt_text = "[E] %s" % spot["label"]
					break
		if prompt_text == "":
			for ped in get_tree().get_nodes_in_group("pedestrians"):
				if is_instance_valid(ped) and not ped.is_dead:
					if ped.global_position.distance_to(GameManager.player.global_position) < 4.8:
						prompt_text = "[E] TALK TO %s" % ped.citizen_name.to_upper()
						break
		interact_prompt.text = prompt_text
		interact_prompt.visible = (prompt_text != "")

func _update_cash(amount: int) -> void:
	cash_label.text = "$%s" % _format_number(amount)

func _format_number(n: int) -> String:
	var s := str(n)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out

func _update_wanted(stars: int, flashing: bool) -> void:
	_wanted_stars = stars
	_wanted_flashing = flashing

func _update_vitals(hp: float, arm: float, stam: float) -> void:
	health_bar.value = hp
	armor_bar.value = arm
	stamina_bar.value = stam

func _update_weapon(w: Dictionary, mag: int, reserve: int) -> void:
	if w["id"] == "unarmed":
		weapon_label.text = "UNARMED"
	else:
		weapon_label.text = "%s   %d / %d" % [w["name"], mag, reserve]

func _show_toast(title: String, subtitle: String, color: Color) -> void:
	toast_title_label.text = title
	toast_title_label.add_theme_color_override("font_color", color)
	toast_sub_label.text = subtitle
	toast_panel.visible = true
	_toast_timer = 4.5

func _update_mission(active: bool, title: String, _obj: String, progress: String) -> void:
	mission_panel.visible = active
	if active:
		mission_title_label.text = title
		mission_progress_label.text = progress

func _show_hitmarker(is_kill: bool) -> void:
	hitmarker_label.visible = true
	hitmarker_label.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2) if is_kill else Color.WHITE)
	_hitmarker_timer = 0.14

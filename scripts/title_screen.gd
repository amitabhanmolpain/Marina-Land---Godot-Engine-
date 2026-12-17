extends Control

var bg_rect: TextureRect
var showcase_panel: PanelContainer
var _pan_time: float = 0.0
var _selected_car: String = "super"

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()

func _build_ui() -> void:
	# Fullscreen Nano Banana GTA V Key Art Background
	bg_rect = TextureRect.new()
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var bg_tex := GameManager.load_texture_runtime("res://assets/textures/loading_screen.jpg")
	if bg_tex:
		bg_rect.texture = bg_tex
	add_child(bg_rect)

	# Dark cinematic vignette gradient overlay
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.06, 0.42)
	add_child(shade)

	# Left Menu Column (GTA V style)
	var left_panel := PanelContainer.new()
	left_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left_panel.offset_left = 48
	left_panel.offset_top = 48
	left_panel.offset_right = 460
	left_panel.offset_bottom = -48
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.05, 0.06, 0.08, 0.78)
	pstyle.border_width_left = 5
	pstyle.border_color = Color(0.32, 0.82, 0.36)
	pstyle.content_margin_left = 28
	pstyle.content_margin_right = 28
	pstyle.content_margin_top = 28
	pstyle.content_margin_bottom = 28
	left_panel.add_theme_stylebox_override("panel", pstyle)
	add_child(left_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	left_panel.add_child(vb)

	var title := _make_label("GRAND THEFT\nGODOT V", 44, Color(0.98, 0.98, 0.98))
	vb.add_child(title)

	var sub := _make_label("LOS SANTOS EDITION  •  POWERED BY NANO BANANA", 13, Color(0.35, 0.88, 0.42))
	vb.add_child(sub)

	var sep := HSeparator.new()
	vb.add_child(sep)

	vb.add_child(_make_menu_button("PLAY FREEROAM", Color(0.24, 0.72, 0.30), func():
		GameManager.selected_starter_car = _selected_car
		GameManager.start_in_race_mode = false
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	))

	vb.add_child(_make_menu_button("STREET RACE MODE", Color(0.92, 0.72, 0.14), func():
		GameManager.selected_starter_car = _selected_car
		GameManager.start_in_race_mode = true
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	))

	vb.add_child(_make_menu_button("CHARACTER & GARAGE", Color(0.18, 0.52, 0.86), func():
		showcase_panel.visible = not showcase_panel.visible
	))

	vb.add_child(_make_menu_button("QUIT TO DESKTOP", Color(0.68, 0.18, 0.18), func():
		get_tree().quit()
	))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var controls := _make_label(
		"CONTROLS:\nWASD Move/Drive  •  F Enter Car\nE Talk to Citizens  •  Mouse 360° Camera\nM Street Race  •  ESC Toggle Cursor",
		13, Color(0.82, 0.85, 0.90)
	)
	vb.add_child(controls)

	# Right Showcase Panel: Nano Banana Protagonist & Supercar
	showcase_panel = PanelContainer.new()
	showcase_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	showcase_panel.offset_left = -740
	showcase_panel.offset_top = 48
	showcase_panel.offset_right = -48
	showcase_panel.offset_bottom = -48
	var sstyle := StyleBoxFlat.new()
	sstyle.bg_color = Color(0.06, 0.07, 0.10, 0.84)
	sstyle.border_width_top = 4
	sstyle.border_color = Color(0.95, 0.82, 0.22)
	sstyle.content_margin_left = 22
	sstyle.content_margin_right = 22
	sstyle.content_margin_top = 20
	sstyle.content_margin_bottom = 20
	showcase_panel.add_theme_stylebox_override("panel", sstyle)
	add_child(showcase_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 14)
	showcase_panel.add_child(svb)

	svb.add_child(_make_label("PROTAGONIST & GARAGE SHOWCASE", 22, Color(1.0, 0.88, 0.28)))

	var cards := HBoxContainer.new()
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 16)
	svb.add_child(cards)

	cards.add_child(_make_asset_card(
		"res://assets/textures/hero_character.jpg",
		"FRANKLIN / STREET PROTAGONIST",
		"Loaded with Combat Pistol, Carbine Rifle & Pump Shotgun"
	))
	cards.add_child(_make_asset_card(
		"res://assets/textures/supercar_concept.jpg",
		"PEGASSI INFERNUS (SUPER)",
		"Top Speed: 108 MPH  •  Parked outside Downtown Plaza"
	))

	# Starter car selector
	var car_row := HBoxContainer.new()
	car_row.add_theme_constant_override("separation", 10)
	svb.add_child(car_row)
	car_row.add_child(_make_label("STARTER RIDE:", 15, Color(0.9, 0.92, 0.95)))
	for opt in [["SUPER RED", "super"], ["EXOTIC GOLD", "race"], ["BLUE GT", "muscle"]]:
		var b := Button.new()
		b.text = opt[0]
		b.pressed.connect(func():
			_selected_car = opt[1]
		)
		car_row.add_child(b)

func _make_asset_card(tex_path: String, title_text: String, desc_text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)

	var tr := TextureRect.new()
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var tex := GameManager.load_texture_runtime(tex_path)
	if tex:
		tr.texture = tex
	box.add_child(tr)

	box.add_child(_make_label(title_text, 15, Color(1.0, 0.95, 0.85)))
	var d := _make_label(desc_text, 12, Color(0.75, 0.80, 0.86))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(d)
	return box

func _make_menu_button(text: String, accent: Color, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 50)
	btn.add_theme_font_size_override("font_size", 19)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.14, 0.18, 0.92)
	normal.border_width_left = 6
	normal.border_color = accent
	normal.content_margin_left = 16
	var hover := normal.duplicate()
	hover.bg_color = accent.darkened(0.35)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.pressed.connect(callback)
	return btn

func _make_label(text: String, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.95))
	l.add_theme_constant_override("outline_size", 3)
	return l

func _process(delta: float) -> void:
	_pan_time += delta * 0.25
	if bg_rect:
		bg_rect.pivot_offset = bg_rect.size * 0.5
		var s := 1.04 + sin(_pan_time) * 0.03
		bg_rect.scale = Vector2(s, s)

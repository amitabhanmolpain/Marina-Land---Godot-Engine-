extends CharacterBody3D

const GRAVITY := 22.0

var vehicle_type: String = "super"
var display_name: String = "PEGASSI INFERNUS"
var vehicle_class: String = "SUPER"
var primary_color: Color = Color(0.92, 0.16, 0.14)

var max_speed: float = 44.0
var accel_rate: float = 24.0
var brake_rate: float = 34.0
var turn_speed: float = 2.4

var current_speed: float = 0.0
var steer_angle: float = 0.0
var health: float = 180.0
var is_destroyed: bool = false

var is_player_driven: bool = false
var is_ai_traffic: bool = false
var was_ai_driven: bool = false
var is_police: bool = false
var is_police_chasing: bool = false
var siren_on: bool = false

var _driver_player: CharacterBody3D = null
var _siren_timer: float = 0.0
var _ai_turn_cooldown: float = 0.0
var _cam_orbit_yaw: float = 0.0
var _cam_orbit_pitch: float = -0.20
var _cam_idle_timer: float = 0.0

var chassis_root: Node3D
var wheels: Array[Node3D] = []
var front_wheels: Array[Node3D] = []
var brake_light_mat: StandardMaterial3D
var red_siren_mat: StandardMaterial3D
var blue_siren_mat: StandardMaterial3D
var body_mat: StandardMaterial3D

var cam_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var engine_audio: AudioStreamPlayer
var engine_audio_hi: AudioStreamPlayer
var startup_audio: AudioStreamPlayer
var road_audio: AudioStreamPlayer
var _smoothed_steer: float = 0.0
var _rev_rpm: float = 0.0
var _startup_blip_timer: float = 0.0
var _cur_gear: int = 1
var _shift_dip_timer: float = 0.0
var _pitch_vel: float = 0.0
var _roll_vel: float = 0.0
var _susp_pitch: float = 0.0
var _susp_roll: float = 0.0
var _car_weight_mult: float = 1.0
var glb_wheels: Array[Node3D] = []
var glb_front_wheels: Array[Node3D] = []
var npc_driver_node: Node3D = null
var npc_cruise_speed: float = 11.5
var npc_waypoints: Array[Vector3] = []
var npc_wp_idx: int = 0
var _road_bounce_t: float = 0.0
var _impact_sfx_cd: float = 0.0
var _wheel_rig: Array[Dictionary] = []
var _wheel_spin: float = 0.0
var _vis_steer: float = 0.0
var _prev_speed: float = 0.0
var _avoid_dir: float = 0.0
var _avoid_timer: float = 0.0
var _honk_cd: float = 0.0
var _scold_cd: float = 0.0
var _stuck_timer: float = 0.0
var _cam_view_mode: int = 0 # 0 = far, 1 = close chase (toggle with V)
var _v_pressed_last: bool = false
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _damage_level: float = 0.0
var _dent_tilt_x: float = 0.0
var _dent_tilt_z: float = 0.0
var _smoke_timer: float = 0.0
var _boost_flames: Array[MeshInstance3D] = []
var _boost_light: OmniLight3D = null
var _passby_audio: AudioStreamPlayer3D = null
var _passby_cd: float = 0.0
var _headlight_spots: Array[SpotLight3D] = []
var _headlight_mat: StandardMaterial3D = null
var _rear_light: OmniLight3D = null

func _ready() -> void:
	add_to_group("vehicles")
	_build_collision()
	_build_visuals()
	_setup_wheel_rig()
	_build_vehicle_lights()
	_build_camera_rig()
	var eng_pair := GameManager.get_car_engine_pair(vehicle_type)
	engine_audio = AudioStreamPlayer.new()
	engine_audio.stream = eng_pair["low"]
	engine_audio.volume_db = -14.0
	add_child(engine_audio)
	engine_audio_hi = AudioStreamPlayer.new()
	engine_audio_hi.stream = eng_pair["high"]
	engine_audio_hi.volume_db = -42.0
	add_child(engine_audio_hi)
	startup_audio = AudioStreamPlayer.new()
	startup_audio.stream = GameManager.get_car_startup_stream(vehicle_type)
	startup_audio.volume_db = -6.5
	add_child(startup_audio)
	road_audio = AudioStreamPlayer.new()
	road_audio.stream = GameManager.get_road_roll_stream()
	road_audio.volume_db = -42.0
	add_child(road_audio)
	_car_weight_mult = 0.94 if vehicle_type == "super" else (1.24 if vehicle_type == "race" else 1.04)
	_passby_audio = AudioStreamPlayer3D.new()
	_passby_audio.stream = GameManager.get_passby_stream()
	_passby_audio.unit_size = 9.0
	_passby_audio.max_distance = 45.0
	_passby_audio.volume_db = -6.0
	add_child(_passby_audio)
	if is_ai_traffic:
		_spawn_visible_npc_driver()

func _spawn_visible_npc_driver() -> void:
	if is_instance_valid(npc_driver_node):
		npc_driver_node.queue_free()
		npc_driver_node = null
	# Seat driver deeply inside each low-slung supercar bucket seat so NO head EVER pokes through the roof!
	var drv := GameManager.load_glb_runtime("res://assets/models/characters/citizen.glb", 0.62, "y", false)
	if drv != null:
		if vehicle_type == "super":
			# Open-top Ferrari 458 Spider: head & shoulders sit cleanly behind the windshield
			drv.position = Vector3(-0.33, -0.10, 0.22)
		elif vehicle_type == "race":
			# Lamborghini Aventador ultra-low wedge cockpit — deeply seated, zero roof poke!
			drv.position = Vector3(-0.32, -0.22, 0.14)
		else:
			# Porsche 911 GT3 RS coupe
			drv.position = Vector3(-0.32, -0.16, 0.16)
		drv.rotation.y = PI
		chassis_root.add_child(drv)
		_pose_seated_driver(drv)
		npc_driver_node = drv

func _pose_seated_driver(drv: Node3D) -> void:
	var skel := GameManager.find_skeleton(drv)
	if skel == null:
		return
	var poses := {
		"Hips": Vector3(-0.18, 0.0, 0.0),
		"Spine": Vector3(-0.22, 0.0, 0.0),
		"LeftUpLeg": Vector3(-1.42, 0.0, 0.08),
		"RightUpLeg": Vector3(-1.42, 0.0, -0.08),
		"LeftLeg": Vector3(1.42, 0.0, 0.0),
		"RightLeg": Vector3(1.42, 0.0, 0.0),
		"LeftArm": Vector3(-0.95, 0.0, -1.05),
		"RightArm": Vector3(-0.95, 0.0, 1.05),
		"LeftForeArm": Vector3(-0.45, 0.0, 0.0),
		"RightForeArm": Vector3(-0.45, 0.0, 0.0),
	}
	for bname in poses:
		var idx := skel.find_bone(bname)
		if idx != -1:
			var rest_rot := skel.get_bone_rest(idx).basis.get_rotation_quaternion()
			skel.set_bone_pose_rotation(idx, rest_rot * Quaternion.from_euler(poses[bname]))

func configure(vtype: String, col: Color = Color.TRANSPARENT, ai_mode: bool = false) -> void:
	# Strictly use ONLY our 3 ultra-clean photorealistic supercars (Ferrari 458, Lamborghini Aventador, Porsche 911 GT3 RS)!
	match vtype:
		"sedan", "suv", "police", "mustang", "muscle":
			vtype = "porsche"
		"taxi", "van", "ambulance":
			vtype = "super"
	vehicle_type = vtype
	is_ai_traffic = ai_mode
	was_ai_driven = ai_mode
	is_police = (vtype == "police")
	match vtype:
		"super":
			display_name = "FERRARI 458 ITALIA"
			vehicle_class = "SUPER"
			max_speed = 48.0
			accel_rate = 28.0
			turn_speed = 2.6
			primary_color = col if col.a > 0.1 else Color(0.86, 0.08, 0.08)
		"race":
			display_name = "LAMBORGHINI AVENTADOR"
			vehicle_class = "HYPERCAR"
			max_speed = 52.0
			accel_rate = 32.0
			turn_speed = 2.7
			primary_color = col if col.a > 0.1 else Color(0.95, 0.68, 0.12)
		"porsche":
			display_name = "PORSCHE 911 GT3 RS"
			vehicle_class = "SPORTS"
			max_speed = 46.0
			accel_rate = 27.0
			turn_speed = 2.8
			primary_color = col if col.a > 0.1 else Color(0.92, 0.94, 0.96)
		"muscle", "mustang":
			vehicle_type = "mustang"
			display_name = "FORD MUSTANG GT"
			vehicle_class = "MUSCLE"
			max_speed = 45.0
			accel_rate = 26.0
			turn_speed = 2.5
			primary_color = col if col.a > 0.1 else Color(0.10, 0.34, 0.78)
		"sedan":
			display_name = "DECLASSE PREMIER"
			vehicle_class = "SEDAN"
			max_speed = 36.0
			accel_rate = 20.0
			turn_speed = 2.3
			primary_color = col if col.a > 0.1 else Color(0.76, 0.78, 0.82)
		"taxi":
			display_name = "VAPID YELLOW CAB"
			vehicle_class = "TAXI"
			max_speed = 35.0
			accel_rate = 19.5
			turn_speed = 2.3
			primary_color = Color(0.95, 0.76, 0.12)
		"suv":
			display_name = "GALLIVANTER BALLER"
			vehicle_class = "SUV"
			max_speed = 37.0
			accel_rate = 21.0
			turn_speed = 2.1
			primary_color = col if col.a > 0.1 else Color(0.16, 0.18, 0.22)
		"van":
			display_name = "BRAVADO RUMPO"
			vehicle_class = "VAN"
			max_speed = 32.0
			accel_rate = 17.5
			turn_speed = 2.0
			primary_color = col if col.a > 0.1 else Color(0.92, 0.94, 0.96)
		"ambulance":
			display_name = "LSFD AMBULANCE"
			vehicle_class = "EMERGENCY"
			max_speed = 38.0
			accel_rate = 21.0
			turn_speed = 2.1
			primary_color = Color(0.96, 0.97, 0.98)
			siren_on = true
		_:
			display_name = "PORSCHE 911 GT3 RS"
			vehicle_class = "SPORTS"
			max_speed = 44.0
			accel_rate = 25.0
			turn_speed = 2.6
			primary_color = col if col.a > 0.1 else Color(0.75, 0.78, 0.82)

	if is_inside_tree() and body_mat:
		body_mat.albedo_color = primary_color

func _build_collision() -> void:
	floor_snap_length = 0.65
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.0, 1.25, 4.5)
	col.shape = sh
	col.position = Vector3(0.0, 0.625, 0.0)
	add_child(col)

func _build_visuals() -> void:
	chassis_root = Node3D.new()
	chassis_root.name = "Chassis"
	add_child(chassis_root)

	# 4 Distinct Photorealistic PBR Car Models: Ferrari 458, Lamborghini Aventador, Porsche 911 GT3 RS, Ford Mustang GT!
	var glb_car: Node3D = null
	match vehicle_type:
		"super":
			glb_car = GameManager.load_glb_runtime("res://assets/models/cars/ferrari_godot.glb", 1.0, "max_xz", false)
			if glb_car != null:
				chassis_root.add_child(glb_car)
				_apply_car_paint(glb_car, primary_color)
				_collect_glb_wheels(glb_car)
				return
		"race":
			glb_car = GameManager.load_glb_runtime("res://assets/models/cars/lamborghini.glb", 4.75, "max_xz", true)
			if glb_car != null:
				# lamborghini.glb headlights sit at -X; -PI*0.5 turns the nose to Godot's -Z forward.
				glb_car.rotation.y = -PI * 0.5
				chassis_root.add_child(glb_car)
				_upgrade_lamborghini_materials(glb_car, primary_color)
				_collect_glb_wheels(glb_car)
				return
		"porsche", "mustang":
			glb_car = GameManager.load_glb_runtime("res://assets/models/cars/porsche_godot.glb", 4.55, "max_xz", true)
			if glb_car != null:
				glb_car.rotation.y = PI
				chassis_root.add_child(glb_car)
				_upgrade_everyday_car_materials(glb_car, primary_color)
				_collect_glb_wheels(glb_car)
				return
		_:
			glb_car = GameManager.load_glb_runtime("res://assets/models/cars/porsche_godot.glb", 4.55, "max_xz", true)
			if glb_car != null:
				glb_car.rotation.y = PI
				chassis_root.add_child(glb_car)
				_upgrade_everyday_car_materials(glb_car, primary_color)
				_collect_glb_wheels(glb_car)
				return

	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = primary_color
	body_mat.metallic = 0.78
	body_mat.roughness = 0.16
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 1.0
	body_mat.clearcoat_roughness = 0.08

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.09, 0.14)
	glass_mat.metallic = 0.92
	glass_mat.roughness = 0.06
	glass_mat.clearcoat_enabled = true

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.08, 0.09, 0.10)
	trim_mat.metallic = 0.35
	trim_mat.roughness = 0.45

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.88, 0.90, 0.94)
	chrome_mat.metallic = 0.95
	chrome_mat.roughness = 0.12

	var headlight_mat := StandardMaterial3D.new()
	headlight_mat.albedo_color = Color(1.0, 0.98, 0.90)
	headlight_mat.emission_enabled = true
	headlight_mat.emission = Color(1.0, 0.96, 0.84)
	headlight_mat.emission_energy_multiplier = 3.2

	brake_light_mat = StandardMaterial3D.new()
	brake_light_mat.albedo_color = Color(0.90, 0.06, 0.06)
	brake_light_mat.emission_enabled = true
	brake_light_mat.emission = Color(1.0, 0.06, 0.06)
	brake_light_mat.emission_energy_multiplier = 1.4

	# Sculpted sleek lower body + tapered aerodynamic nose & rear diffuser
	var lower_h := 0.48 if vehicle_type == "super" else 0.56
	_add_box(chassis_root, Vector3(2.02, lower_h, 3.65), Vector3(0, 0.54, 0.05), body_mat)
	# Sloped aerodynamic hood / front nose
	var hood := _add_box(chassis_root, Vector3(1.94, 0.36, 1.35), Vector3(0, 0.54, -1.58), body_mat)
	hood.rotation_degrees.x = 12.0 if vehicle_type == "super" else 6.0
	# Carbon front splitter & side skirts & rear diffuser
	_add_box(chassis_root, Vector3(2.06, 0.10, 4.48), Vector3(0, 0.28, 0.0), trim_mat)
	# Rear deck / engine cover
	var deck := _add_box(chassis_root, Vector3(1.96, 0.42, 1.05), Vector3(0, 0.62, 1.78), body_mat)
	deck.rotation_degrees.x = -6.0
	# Twin chrome exhaust pipes
	for ex in [-0.52, 0.52]:
		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.075
		pm.bottom_radius = 0.075
		pm.height = 0.28
		pipe.mesh = pm
		pipe.rotation_degrees.x = 90.0
		pipe.position = Vector3(ex, 0.34, 2.24)
		pipe.material_override = chrome_mat
		chassis_root.add_child(pipe)

	# Sculpted Wheel Arches / Fenders
	for fx in [-0.98, 0.98]:
		for fz in [-1.42, 1.42]:
			var fender := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.42
			fm.height = 0.84
			fender.mesh = fm
			fender.scale = Vector3(0.45, 0.72, 1.38)
			fender.position = Vector3(fx, 0.58, fz)
			fender.material_override = body_mat
			chassis_root.add_child(fender)

	# Cabin / Sloped Greenhouse
	var cabin_mat := body_mat
	if is_police:
		var white_mat := StandardMaterial3D.new()
		white_mat.albedo_color = Color(0.96, 0.96, 0.98)
		white_mat.metallic = 0.2
		white_mat.roughness = 0.18
		white_mat.clearcoat_enabled = true
		cabin_mat = white_mat
		_add_box(chassis_root, Vector3(2.05, 0.48, 1.85), Vector3(0, 0.56, 0.05), white_mat)

	var cabin_h := 0.38 if vehicle_type == "super" else 0.48
	var roof_y := 0.54 + lower_h * 0.5 + cabin_h * 0.45
	# Rounded aerodynamic roof canopy
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(1.56, 0.12, 1.45)
	roof.mesh = rm
	roof.position = Vector3(0, roof_y + cabin_h * 0.42, 0.18)
	roof.material_override = cabin_mat
	chassis_root.add_child(roof)

	# Sloped front windshield
	var f_glass := _add_box(chassis_root, Vector3(1.62, 0.06, 1.05), Vector3(0, roof_y + 0.02, -0.78), glass_mat)
	f_glass.rotation_degrees.x = 32.0
	# Sloped rear window
	var r_glass := _add_box(chassis_root, Vector3(1.58, 0.06, 0.92), Vector3(0, roof_y + 0.02, 1.15), glass_mat)
	r_glass.rotation_degrees.x = -28.0
	# Side windows & pillars
	_add_box(chassis_root, Vector3(1.64, cabin_h * 0.82, 1.52), Vector3(0, roof_y, 0.18), glass_mat)
	# Side mirrors
	_add_box(chassis_root, Vector3(0.24, 0.10, 0.14), Vector3(-1.05, 0.86, -0.58), body_mat)
	_add_box(chassis_root, Vector3(0.24, 0.10, 0.14), Vector3(1.05, 0.86, -0.58), body_mat)

	# Spoiler for Super / Muscle
	if vehicle_type == "super" or vehicle_type == "muscle":
		_add_box(chassis_root, Vector3(1.94, 0.06, 0.30), Vector3(0, 1.06, 2.02), trim_mat)
		_add_box(chassis_root, Vector3(0.08, 0.24, 0.16), Vector3(-0.72, 0.92, 2.02), trim_mat)
		_add_box(chassis_root, Vector3(0.08, 0.24, 0.16), Vector3(0.72, 0.92, 2.02), trim_mat)

	# Police Roof Lightbar
	if is_police:
		red_siren_mat = StandardMaterial3D.new()
		red_siren_mat.albedo_color = Color(1.0, 0.1, 0.1)
		red_siren_mat.emission_enabled = true
		red_siren_mat.emission = Color(1.0, 0.08, 0.08)
		red_siren_mat.emission_energy_multiplier = 0.2

		blue_siren_mat = StandardMaterial3D.new()
		blue_siren_mat.albedo_color = Color(0.1, 0.35, 1.0)
		blue_siren_mat.emission_enabled = true
		blue_siren_mat.emission = Color(0.1, 0.4, 1.0)
		blue_siren_mat.emission_energy_multiplier = 0.2

		_add_box(chassis_root, Vector3(0.55, 0.14, 0.26), Vector3(-0.32, roof_y + cabin_h * 0.56, 0.12), red_siren_mat)
		_add_box(chassis_root, Vector3(0.55, 0.14, 0.26), Vector3(0.32, roof_y + cabin_h * 0.56, 0.12), blue_siren_mat)

	# Sleek LED Headlight & Taillight strips + Front Grille
	_add_box(chassis_root, Vector3(1.10, 0.18, 0.08), Vector3(0.0, 0.42, -2.23), trim_mat)
	_add_box(chassis_root, Vector3(0.46, 0.12, 0.08), Vector3(-0.68, 0.56, -2.23), headlight_mat)
	_add_box(chassis_root, Vector3(0.46, 0.12, 0.08), Vector3(0.68, 0.56, -2.23), headlight_mat)
	_add_box(chassis_root, Vector3(0.58, 0.11, 0.08), Vector3(-0.62, 0.64, 2.28), brake_light_mat)
	_add_box(chassis_root, Vector3(0.58, 0.11, 0.08), Vector3(0.62, 0.64, 2.28), brake_light_mat)

	# 4 Wheels
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	tire_mat.roughness = 0.9
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.75, 0.78, 0.82)
	rim_mat.metallic = 0.8
	rim_mat.roughness = 0.25

	var wheel_offsets := [
		Vector3(-1.02, 0.36, -1.42),
		Vector3(1.02, 0.36, -1.42),
		Vector3(-1.02, 0.36, 1.42),
		Vector3(1.02, 0.36, 1.42),
	]
	for idx in range(wheel_offsets.size()):
		var w_pivot := Node3D.new()
		w_pivot.position = wheel_offsets[idx]
		add_child(w_pivot)
		var tire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.36
		cyl.bottom_radius = 0.36
		cyl.height = 0.26
		tire.mesh = cyl
		tire.rotation_degrees.z = 90.0
		tire.material_override = tire_mat
		w_pivot.add_child(tire)

		var rim := MeshInstance3D.new()
		var rcyl := CylinderMesh.new()
		rcyl.top_radius = 0.21
		rcyl.bottom_radius = 0.21
		rcyl.height = 0.28
		rim.mesh = rcyl
		rim.rotation_degrees.z = 90.0
		rim.material_override = rim_mat
		w_pivot.add_child(rim)

		wheels.append(w_pivot)
		if idx < 2:
			front_wheels.append(w_pivot)

func _build_vehicle_lights() -> void:
	# NO floating rectangular BoxMesh lights outside the body!
	# Instead, light up each GLB car's EXISTING native headlight/taillight materials directly,
	# and tuck invisible SpotLight3D beams & rear OmniLight3D glow right inside the real bumpers.
	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.albedo_color = Color(1.0, 0.98, 0.92)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.96, 0.84)
	_headlight_mat.emission_energy_multiplier = 3.2

	brake_light_mat = StandardMaterial3D.new()
	brake_light_mat.albedo_color = Color(0.95, 0.08, 0.08)
	brake_light_mat.emission_enabled = true
	brake_light_mat.emission = Color(1.0, 0.08, 0.06)
	brake_light_mat.emission_energy_multiplier = 2.4

	_enable_native_car_lights(chassis_root)

	# Tucked forward headlight beams aligned to the real front lamps
	var front_z := -2.02
	var front_x := 0.60
	var front_y := 0.56
	if vehicle_type == "race":
		front_z = -2.08
		front_x = 0.62
		front_y = 0.48
	elif vehicle_type == "porsche":
		front_z = -1.96
		front_x = 0.58
		front_y = 0.58

	for side_x in [-front_x, front_x]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(side_x, front_y, front_z)
		spot.light_color = Color(1.0, 0.95, 0.82)
		spot.light_energy = 4.2
		spot.spot_range = 24.0
		spot.spot_angle = 36.0
		spot.spot_attenuation = 1.2
		spot.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
		chassis_root.add_child(spot)
		_headlight_spots.append(spot)

	# Subtle red rear glow aligned to the real taillights
	_rear_light = OmniLight3D.new()
	_rear_light.position = Vector3(0.0, 0.64, 2.12)
	_rear_light.light_color = Color(1.0, 0.14, 0.10)
	_rear_light.light_energy = 0.95
	_rear_light.omni_range = 4.4
	chassis_root.add_child(_rear_light)

	# Twin Nitro Booster exhaust flame cones (shown when holding Shift while driving!)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.25, 0.78, 1.0, 0.88)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(0.20, 0.72, 1.0)
	flame_mat.emission_energy_multiplier = 6.5
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for ex in [-0.34, 0.34]:
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.11
		cone.height = 0.85
		flame.mesh = cone
		flame.rotation_degrees.x = 90.0
		flame.position = Vector3(ex, 0.34, 2.48)
		flame.material_override = flame_mat
		flame.visible = false
		chassis_root.add_child(flame)
		_boost_flames.append(flame)

	_boost_light = OmniLight3D.new()
	_boost_light.position = Vector3(0.0, 0.38, 2.65)
	_boost_light.light_color = Color(0.25, 0.75, 1.0)
	_boost_light.light_energy = 0.0
	_boost_light.omni_range = 7.5
	chassis_root.add_child(_boost_light)

func _enable_native_car_lights(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		var nlow := mi.name.to_lower()
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			var mname := mat.resource_name.to_lower() if mat is BaseMaterial3D else ""
			if mname.contains("headlight") or mname.contains("projector_glass") or nlow == "obj_headlight" or nlow == "lights":
				mi.set_surface_override_material(s, _headlight_mat)
			elif mname.contains("taillight_emissive") or mname.contains("taillight_brake") or mname.contains("taillight_glass") or nlow == "obj_tail_light" or nlow == "obj_tail_led_plate" or nlow == "lights_red":
				mi.set_surface_override_material(s, brake_light_mat)
			elif mname == "glass_gray":
				var gmat := StandardMaterial3D.new()
				gmat.albedo_color = Color(0.06, 0.10, 0.14, 0.72)
				gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gmat.metallic = 0.85
				gmat.roughness = 0.08
				gmat.clearcoat_enabled = true
				mi.set_surface_override_material(s, gmat)
	for c in node.get_children():
		_enable_native_car_lights(c)

func _build_camera_rig() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0, 1.9, 0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 7.4
	spring_arm.margin = 0.35
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 76.0
	camera.far = 900.0
	spring_arm.add_child(camera)

func _build_realistic_ambulance() -> void:
	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.95, 0.96, 0.98)
	white_mat.metallic = 0.25
	white_mat.roughness = 0.18
	white_mat.clearcoat_enabled = true
	white_mat.clearcoat = 1.0

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.86, 0.08, 0.10)
	red_mat.metallic = 0.35
	red_mat.roughness = 0.22
	red_mat.clearcoat_enabled = true

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.09, 0.14)
	glass_mat.metallic = 0.90
	glass_mat.roughness = 0.06
	glass_mat.clearcoat_enabled = true

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.10, 0.11, 0.13)
	trim_mat.roughness = 0.55

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.86, 0.88, 0.92)
	chrome_mat.metallic = 0.95
	chrome_mat.roughness = 0.12

	var hl_mat := StandardMaterial3D.new()
	hl_mat.albedo_color = Color(1.0, 0.98, 0.90)
	hl_mat.emission_enabled = true
	hl_mat.emission = Color(1.0, 0.95, 0.82)
	hl_mat.emission_energy_multiplier = 3.0

	brake_light_mat = StandardMaterial3D.new()
	brake_light_mat.albedo_color = Color(0.90, 0.06, 0.06)
	brake_light_mat.emission_enabled = true
	brake_light_mat.emission = Color(1.0, 0.06, 0.06)
	brake_light_mat.emission_energy_multiplier = 1.6

	red_siren_mat = StandardMaterial3D.new()
	red_siren_mat.albedo_color = Color(1.0, 0.08, 0.08)
	red_siren_mat.emission_enabled = true
	red_siren_mat.emission = Color(1.0, 0.06, 0.06)
	red_siren_mat.emission_energy_multiplier = 5.0

	blue_siren_mat = StandardMaterial3D.new()
	blue_siren_mat.albedo_color = Color(0.96, 0.98, 1.0)
	blue_siren_mat.emission_enabled = true
	blue_siren_mat.emission = Color(1.0, 0.98, 0.96)
	blue_siren_mat.emission_energy_multiplier = 5.0

	# Rear medical box compartment
	_add_box(chassis_root, Vector3(2.22, 1.88, 3.35), Vector3(0.0, 1.42, 0.85), white_mat)
	# Crimson horizontal medical stripe wrapping both sides & rear
	_add_box(chassis_root, Vector3(2.26, 0.28, 3.38), Vector3(0.0, 1.18, 0.85), red_mat)
	# Red Cross emblems on both sides of the ambulance box
	for sx in [-1.13, 1.13]:
		_add_box(chassis_root, Vector3(0.04, 0.62, 0.18), Vector3(sx, 1.78, 0.85), red_mat)
		_add_box(chassis_root, Vector3(0.04, 0.18, 0.62), Vector3(sx, 1.78, 0.85), red_mat)
	# Rear double doors + rear tinted windows + chrome step bumper
	_add_box(chassis_root, Vector3(0.75, 0.56, 0.06), Vector3(-0.48, 1.76, 2.53), glass_mat)
	_add_box(chassis_root, Vector3(0.75, 0.56, 0.06), Vector3(0.48, 1.76, 2.53), glass_mat)
	_add_box(chassis_root, Vector3(2.26, 0.22, 0.28), Vector3(0.0, 0.44, 2.60), chrome_mat)

	# Forward truck cab + sloped hood + windshield + chrome grille
	_add_box(chassis_root, Vector3(2.06, 1.38, 1.42), Vector3(0.0, 1.18, -1.48), white_mat)
	_add_box(chassis_root, Vector3(2.04, 0.72, 1.05), Vector3(0.0, 0.86, -2.35), white_mat)
	var ws := _add_box(chassis_root, Vector3(1.88, 0.68, 0.08), Vector3(0.0, 1.50, -2.08), glass_mat)
	ws.rotation_degrees.x = 22.0
	_add_box(chassis_root, Vector3(2.10, 0.54, 0.92), Vector3(0.0, 1.50, -1.45), glass_mat)
	_add_box(chassis_root, Vector3(1.38, 0.44, 0.08), Vector3(0.0, 0.84, -2.88), chrome_mat)
	_add_box(chassis_root, Vector3(2.14, 0.24, 0.22), Vector3(0.0, 0.44, -2.86), chrome_mat)
	# Headlights & Taillights
	_add_box(chassis_root, Vector3(0.32, 0.20, 0.08), Vector3(-0.78, 0.86, -2.88), hl_mat)
	_add_box(chassis_root, Vector3(0.32, 0.20, 0.08), Vector3(0.78, 0.86, -2.88), hl_mat)
	_add_box(chassis_root, Vector3(0.24, 0.34, 0.08), Vector3(-0.92, 0.88, 2.54), brake_light_mat)
	_add_box(chassis_root, Vector3(0.24, 0.34, 0.08), Vector3(0.92, 0.88, 2.54), brake_light_mat)
	# Flashing LED emergency lightbar on roof front & rear
	_add_box(chassis_root, Vector3(0.62, 0.16, 0.24), Vector3(-0.52, 2.44, -0.72), red_siren_mat)
	_add_box(chassis_root, Vector3(0.62, 0.16, 0.24), Vector3(0.52, 2.44, -0.72), blue_siren_mat)
	_add_box(chassis_root, Vector3(0.45, 0.14, 0.12), Vector3(-0.75, 2.24, 2.52), red_siren_mat)
	_add_box(chassis_root, Vector3(0.45, 0.14, 0.12), Vector3(0.75, 2.24, 2.52), blue_siren_mat)

	# 4 Real spinning alloy wheels flush on y = 0
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.08, 0.08, 0.09)
	tire_mat.roughness = 0.88
	var wheel_offsets := [
		Vector3(-1.08, 0.42, -1.92),
		Vector3(1.08, 0.42, -1.92),
		Vector3(-1.08, 0.42, 1.48),
		Vector3(1.08, 0.42, 1.48),
	]
	for idx in range(wheel_offsets.size()):
		var w_pivot := Node3D.new()
		w_pivot.position = wheel_offsets[idx]
		add_child(w_pivot)
		var tire := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42
		cyl.bottom_radius = 0.42
		cyl.height = 0.30
		tire.mesh = cyl
		tire.rotation_degrees.z = 90.0
		tire.material_override = tire_mat
		w_pivot.add_child(tire)
		var rim := MeshInstance3D.new()
		var rcyl := CylinderMesh.new()
		rcyl.top_radius = 0.25
		rcyl.bottom_radius = 0.25
		rcyl.height = 0.32
		rim.mesh = rcyl
		rim.rotation_degrees.z = 90.0
		rim.material_override = chrome_mat
		w_pivot.add_child(rim)
		glb_wheels.append(w_pivot)
		if idx < 2:
			glb_front_wheels.append(w_pivot)

func _straighten_showroom_wheels(node: Node) -> void:
	if node is Node3D:
		var nlow := node.name.to_lower()
		if nlow == "wheelfrontl" or nlow == "wheelfrontr" or nlow == "wheelrearl" or nlow == "wheelrearr":
			(node as Node3D).rotation = Vector3.ZERO
	for c in node.get_children():
		_straighten_showroom_wheels(c)

func _collect_glb_wheels(node: Node) -> void:
	if node is Node3D:
		var nlow := node.name.to_lower()
		var is_wheel := (
			nlow == "wheel_fl" or nlow == "wheel_fr" or nlow == "wheel_rl" or nlow == "wheel_rr"
			or nlow == "wheel_node_fl" or nlow == "wheel_node_fr" or nlow == "wheel_node_rl" or nlow == "wheel_node_rr"
			or nlow == "wheelfrontl" or nlow == "wheelfrontr" or nlow == "wheelrearl" or nlow == "wheelrearr"
			or nlow == "wheel0" or nlow == "wheel1" or nlow == "wheel2" or nlow == "wheel3"
			or nlow == "wheel_r"
			or nlow.begins_with("obj_wheelhub_")
		)
		if is_wheel:
			glb_wheels.append(node)
			return
	for c in node.get_children():
		_collect_glb_wheels(c)

# Builds a per-wheel rig: spin axis (car's side axis) and steer axis (car's up axis)
# expressed in each wheel's parent space, so every model rolls and steers correctly.
func _setup_wheel_rig() -> void:
	_wheel_rig.clear()
	if chassis_root == null or not chassis_root.is_inside_tree():
		return
	var chassis_inv := chassis_root.global_transform.affine_inverse()
	for w in glb_wheels:
		if not is_instance_valid(w) or w.get_parent() == null:
			continue
		var parent_3d := w.get_parent() as Node3D
		if parent_3d == null:
			continue
		var rel_basis: Basis = (chassis_inv * parent_3d.global_transform).basis
		var inv_rel: Basis = rel_basis.inverse()
		var axle: Vector3 = (inv_rel * Vector3.RIGHT).normalized()
		var up_axis: Vector3 = (inv_rel * Vector3.UP).normalized()
		var local_pos: Vector3 = chassis_inv * w.global_position
		_wheel_rig.append({
			"node": w,
			"base": w.transform.basis,
			"axle": axle,
			"up": up_axis,
			"front": local_pos.z < -0.2,
		})

func _update_wheel_rig(delta: float, steer_input: float) -> void:
	if _wheel_rig.is_empty():
		return
	# Wheels roll exactly with ground speed (radius ~0.34 m) and only while moving.
	if absf(current_speed) > 0.35:
		_wheel_spin = fposmod(_wheel_spin - (current_speed / 0.34) * delta, TAU)
	_vis_steer = lerpf(_vis_steer, steer_input * 0.42, 10.0 * delta)
	for rig in _wheel_rig:
		var w: Node3D = rig["node"]
		if not is_instance_valid(w):
			continue
		var base: Basis = rig["base"]
		var spin_b := Basis(rig["axle"], _wheel_spin)
		if rig["front"]:
			w.transform.basis = Basis(rig["up"], _vis_steer) * spin_b * base
		else:
			w.transform.basis = spin_b * base

func _upgrade_everyday_car_materials(node: Node, paint_col: Color) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat == null:
				var hi3d_mat := StandardMaterial3D.new()
				hi3d_mat.albedo_color = paint_col
				hi3d_mat.metallic = 0.76
				hi3d_mat.roughness = 0.16
				hi3d_mat.clearcoat_enabled = true
				hi3d_mat.clearcoat = 1.0
				mi.set_surface_override_material(s, hi3d_mat)
			elif mat is BaseMaterial3D:
				var bm: BaseMaterial3D = mat
				var mname := bm.resource_name.to_lower()
				if mname.contains("paint") or (mname == "" and bm.albedo_texture == null):
					var pmat := StandardMaterial3D.new()
					pmat.albedo_color = paint_col
					pmat.metallic = 0.72
					pmat.roughness = 0.16
					pmat.clearcoat_enabled = true
					pmat.clearcoat = 1.0
					mi.set_surface_override_material(s, pmat)
				elif mname.contains("window"):
					var gmat := StandardMaterial3D.new()
					gmat.albedo_color = Color(0.06, 0.10, 0.14)
					gmat.metallic = 0.90
					gmat.roughness = 0.06
					gmat.clearcoat_enabled = true
					mi.set_surface_override_material(s, gmat)
	for c in node.get_children():
		_upgrade_everyday_car_materials(c, paint_col)

func _upgrade_lamborghini_materials(node: Node, paint_col: Color) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				var mname := mat.resource_name.to_lower()
				if mname.contains("body"):
					var pmat := StandardMaterial3D.new()
					pmat.albedo_color = paint_col
					pmat.metallic = 0.86
					pmat.roughness = 0.12
					pmat.clearcoat_enabled = true
					pmat.clearcoat = 1.0
					pmat.clearcoat_roughness = 0.04
					mi.set_surface_override_material(s, pmat)
				elif mname.contains("atlas"):
					var fixed: BaseMaterial3D = mat.duplicate()
					fixed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					fixed.alpha_scissor_threshold = 0.5
					mi.set_surface_override_material(s, fixed)
	for c in node.get_children():
		_upgrade_lamborghini_materials(c, paint_col)

func _apply_car_paint(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		var nlow := mi.name.to_lower()
		if nlow.contains("body") or nlow.contains("paint") or nlow.contains("main"):
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = col
			pmat.metallic = 0.85
			pmat.roughness = 0.12
			pmat.clearcoat_enabled = true
			pmat.clearcoat = 1.0
			pmat.clearcoat_roughness = 0.05
			mi.material_override = pmat
	for c in node.get_children():
		_apply_car_paint(c, col)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func set_driver_player(p: CharacterBody3D) -> void:
	_driver_player = p
	is_player_driven = true
	is_ai_traffic = false
	is_police_chasing = false
	# Keep/spawn a visible seated player driver inside the car so orbiting to the front view clearly shows YOU driving!
	_spawn_visible_npc_driver()
	_cam_orbit_yaw = 0.0
	_cam_orbit_pitch = -0.22
	_cam_view_mode = 0
	camera.make_current()
	_startup_blip_timer = 0.55
	if engine_audio and not engine_audio.playing:
		engine_audio.play()
	if engine_audio_hi and not engine_audio_hi.playing:
		engine_audio_hi.play()
	if road_audio and road_audio.stream != null and not road_audio.playing:
		road_audio.play()

func remove_driver_player() -> void:
	_driver_player = null
	is_player_driven = false
	if is_instance_valid(npc_driver_node):
		npc_driver_node.queue_free()
		npc_driver_node = null
	if engine_audio and engine_audio.playing:
		engine_audio.stop()
	if engine_audio_hi and engine_audio_hi.playing:
		engine_audio_hi.stop()
	if road_audio and road_audio.playing:
		road_audio.stop()

func toggle_camera_view() -> void:
	_cam_view_mode = (_cam_view_mode + 1) % 2

func orbit_camera(rel: Vector2) -> void:
	_cam_orbit_yaw = fposmod(_cam_orbit_yaw - rel.x * 0.0032, TAU)
	_cam_orbit_pitch = clampf(_cam_orbit_pitch - rel.y * 0.0025, -1.05, 0.45)
	_cam_idle_timer = 0.0

func get_speed_mph() -> int:
	return int(absf(current_speed) * 2.237)

func get_speed_kmh() -> int:
	return int(absf(current_speed) * 3.6)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if is_destroyed:
		current_speed = lerpf(current_speed, 0.0, 4.0 * delta)
		velocity.x = lerpf(velocity.x, 0.0, 4.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 4.0 * delta)
		move_and_slide()
		return

	if not is_player_driven and not is_ai_traffic:
		# Keep parked cars 100% still and planted firmly on the road (no floating!)
		current_speed = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		if vehicle_type == "ambulance" and red_siren_mat and blue_siren_mat and siren_on:
			_siren_timer += delta * 9.0
			var flash_red := sin(_siren_timer) > 0.0
			red_siren_mat.emission_energy_multiplier = 6.5 if flash_red else 0.1
			blue_siren_mat.emission_energy_multiplier = 0.1 if flash_red else 6.5
		return

	var throttle := 0.0
	var steer := 0.0
	var handbrake := false
	var boost := false
	var rev_hold := false

	if is_player_driven:
		var fwd_in := Input.is_action_pressed("move_forward")
		var back_in := Input.is_action_pressed("move_back")
		rev_hold = fwd_in and back_in
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		if rev_hold:
			throttle = 0.0
		steer = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
		handbrake = Input.is_action_pressed("jump")
		boost = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("horn"):
			if is_police:
				siren_on = not siren_on
			else:
				GameManager.play_sfx("horn", 1.0, -7.0)
	elif is_police_chasing:
		siren_on = true
		var ai_ctrl := _compute_police_chase_ai(delta)
		throttle = ai_ctrl.x
		steer = ai_ctrl.y
	elif is_ai_traffic:
		var ai_ctrl := _compute_traffic_ai(delta)
		throttle = ai_ctrl.x
		steer = ai_ctrl.y

	# Acceleration / Braking (Shift triggers Nitro Booster; W+S together revs engine in neutral/brake-stand!)
	var boosting := is_player_driven and boost and throttle > 0.05 and not handbrake and not rev_hold
	var eff_max := max_speed * (1.45 if boosting else 1.0)
	var eff_accel := accel_rate * (1.75 if boosting else 1.0)
	for fl in _boost_flames:
		fl.visible = boosting or (rev_hold and _rev_rpm > 0.85)
		if fl.visible:
			var flicker := randf_range(0.75, 1.35)
			fl.scale = Vector3(1.0, flicker, 1.0)
	if _boost_light:
		_boost_light.light_energy = randf_range(3.2, 5.2) if (boosting or (rev_hold and _rev_rpm > 0.88)) else 0.0
	if rev_hold:
		# Brake-stand rev: hold vehicle firmly while RPM screams toward redline!
		current_speed = lerpf(current_speed, 0.0, 5.5 * delta)
		if absf(current_speed) < 0.25:
			current_speed = 0.0
		_rev_rpm = lerpf(_rev_rpm, 1.0, 4.2 * delta)
	elif handbrake:
		current_speed = lerpf(current_speed, 0.0, 3.8 * delta)
		_rev_rpm = lerpf(_rev_rpm, 0.0, 3.5 * delta)
	elif throttle > 0.05:
		_rev_rpm = lerpf(_rev_rpm, 0.0, 5.0 * delta)
		if current_speed < 0.0:
			current_speed = minf(0.0, current_speed + brake_rate * delta)
		else:
			current_speed = minf(eff_max, current_speed + throttle * eff_accel * delta)
	elif throttle < -0.05:
		_rev_rpm = lerpf(_rev_rpm, 0.0, 5.0 * delta)
		if current_speed > 0.5:
			current_speed = maxf(0.0, current_speed + throttle * brake_rate * delta)
		else:
			current_speed = maxf(-max_speed * 0.35, current_speed + throttle * eff_accel * 0.7 * delta)
	else:
		_rev_rpm = lerpf(_rev_rpm, 0.0, 3.2 * delta)
		current_speed = lerpf(current_speed, 0.0, 2.2 * delta)
		if absf(current_speed) < 0.25:
			current_speed = 0.0

	# Crisp, tight, responsive steering & lateral grip (no sluggish boaty weights!)
	var speed_factor := clampf(absf(current_speed) / 6.5, 0.0, 1.0)
	var dir_sign := 1.0 if current_speed >= -0.1 else -1.0
	var drift_mult := 1.45 if handbrake else 1.0
	rotation.y += steer * turn_speed * drift_mult * speed_factor * dir_sign * delta

	var forward := -global_transform.basis.z
	var target_vel := forward * current_speed
	var grip := 3.2 if handbrake else 12.0
	velocity.x = lerpf(velocity.x, target_vel.x, grip * delta)
	velocity.z = lerpf(velocity.z, target_vel.z, grip * delta)

	move_and_slide()
	if global_position.y < -1.5:
		global_position.y = 0.1
		velocity.y = 0.0

	# Smooth GTA-style wall collision response + Edge TTS angry driver scolding when player hits an NPC car!
	_impact_sfx_cd = maxf(0.0, _impact_sfx_cd - delta)
	_scold_cd = maxf(0.0, _scold_cd - delta)
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var normal := col.get_normal()
		if absf(normal.y) < 0.5:
			var impact: float = absf(current_speed)
			var head_on := absf(forward.dot(normal))
			var collider = col.get_collider()
			if is_player_driven and impact > 4.2 and head_on > 0.35 and _impact_sfx_cd <= 0.0:
				var imp_key := "impact_heavy" if impact > 14.0 else "impact"
				GameManager.play_sfx(imp_key, randf_range(0.90, 1.12), -6.5 if impact > 14.0 else -11.0)
				_impact_sfx_cd = 0.35
			# Heavy grounded crash physics: spark burst, visual damage dent/scuff, recoil impulse & camera shake (no flying flip!)
			if impact > 4.0 and head_on > 0.28:
				var hit_pt := col.get_position()
				_spawn_crash_sparks(hit_pt, normal)
				_apply_crash_damage(clampf(impact * 1.4, 4.0, 32.0), head_on)
				_pitch_vel -= clampf(impact * 0.045, 0.15, 0.95)
				_roll_vel += randf_range(-0.45, 0.45) * clampf(impact / 22.0, 0.2, 1.0)
				if is_player_driven:
					_shake_timer = clampf(impact * 0.018, 0.12, 0.36)
					_shake_strength = clampf(impact * 0.011, 0.04, 0.22)
			if collider and collider.is_in_group("vehicles") and impact > 1.8:
				var other_v: Node3D = collider
				if impact > 3.5:
					var push_dir := (other_v.global_position - global_position)
					push_dir.y = 0.0
					if push_dir.length() > 0.05:
						push_dir = push_dir.normalized()
						other_v.velocity += push_dir * clampf(impact * 0.85, 3.0, 18.0)
						other_v.current_speed = clampf(other_v.current_speed + impact * 0.35, -18.0, 26.0)
					velocity -= push_dir * clampf(impact * 0.32, 1.0, 7.0)
				if is_player_driven and other_v.was_ai_driven and other_v.has_method("scold_player"):
					other_v.scold_player()
				elif was_ai_driven and other_v.get("is_player_driven"):
					scold_player()
			current_speed *= clampf(1.0 - head_on * 0.72, -0.25, 0.78)
			if impact < 1.5 and head_on > 0.5:
				current_speed = 0.0
			if collider and collider.is_in_group("pedestrians") and impact > 2.0:
				if collider.has_method("apply_push"):
					collider.apply_push(forward * clampf(impact * 0.65, 2.8, 7.2), is_player_driven)

	# Punchy, crisp chassis tilt (subtle & planted — zero sluggish boaty wobble!)
	var accel_delta := clampf((current_speed - _prev_speed) / maxf(delta, 0.001), -25.0, 25.0)
	_prev_speed = current_speed
	var target_pitch := clampf(accel_delta * 0.0018, -0.036, 0.036) + _dent_tilt_x
	var target_roll := -steer * speed_factor * 0.048 + _dent_tilt_z
	chassis_root.rotation.x = lerpf(chassis_root.rotation.x, target_pitch, 10.0 * delta)
	chassis_root.rotation.z = lerpf(chassis_root.rotation.z, target_roll, 10.0 * delta)
	if absf(current_speed) > 0.5:
		_road_bounce_t += delta * clampf(absf(current_speed) * 1.3, 4.0, 20.0)
		chassis_root.position.y = lerpf(chassis_root.position.y, sin(_road_bounce_t) * 0.008 * speed_factor, 12.0 * delta)
	else:
		chassis_root.position.y = lerpf(chassis_root.position.y, 0.0, 12.0 * delta)

	for w in front_wheels:
		w.rotation.y = lerpf(w.rotation.y, steer * 0.48, 12.0 * delta)
	for w in wheels:
		if absf(current_speed) > 0.35:
			w.get_child(0).rotate_x(-current_speed * delta * 2.4)

	# Real 3D GLB wheels: roll with ground speed, front wheels steer (all stay upright).
	_update_wheel_rig(delta, steer)

	# Clean dual-layer 6-speed dynamic driving audio (distinct pitch, octave harmonic & intensity curve per supercar!)
	_shift_dip_timer = maxf(0.0, _shift_dip_timer - delta)
	_startup_blip_timer = maxf(0.0, _startup_blip_timer - delta)
	if is_player_driven and engine_audio and engine_audio_hi:
		var spd_norm := clampf(absf(current_speed) / maxf(max_speed * 1.35, 1.0), 0.0, 1.0)
		var new_gear := clampi(int(floor(spd_norm * 5.99)) + 1, 1, 6)
		if not rev_hold and new_gear > _cur_gear and current_speed > 5.0:
			_shift_dip_timer = 0.13
		_cur_gear = new_gear
		var gear_lo := float(_cur_gear - 1) / 6.0
		var gear_hi := float(_cur_gear) / 6.0
		var gear_rpm := clampf((spd_norm - gear_lo) / maxf(gear_hi - gear_lo, 0.01), 0.0, 1.0)
		var effective_rpm := 0.18 + gear_rpm * 0.82
		if _cur_gear == 1:
			effective_rpm = gear_rpm
		# Blend in overall speed intensity so EVERY speed range sounds progressively stronger & more thrilling!
		var intensity := clampf(effective_rpm * 0.62 + spd_norm * 0.48, 0.0, 1.0)
		if rev_hold:
			var limiter := 0.90 + 0.10 * sin(Time.get_ticks_msec() * 0.042)
			intensity = clampf(_rev_rpm * limiter, 0.0, 1.0)
		elif _startup_blip_timer > 0.0:
			intensity = maxf(intensity, sin((_startup_blip_timer / 0.55) * PI) * 0.72)
		if _shift_dip_timer > 0.0:
			intensity *= 0.74
		# 3 genuinely distinct car characters from the clean recorded engine.wav:
		# Ferrari 458 (bright high-revving Italian), Lambo Aventador (deep heavy V12), Porsche GT3 RS (tight sporty flat-6)
		var lo_base := 0.92 if vehicle_type == "super" else (0.64 if vehicle_type == "race" else 0.78)
		var lo_span := 1.18 if vehicle_type == "super" else (0.98 if vehicle_type == "race" else 1.08)
		var hi_mult := 1.50 if vehicle_type == "super" else (1.33 if vehicle_type == "race" else 1.41)
		var throttle_lift := 0.14 if (throttle > 0.08 or rev_hold) else 0.0
		var target_p := lo_base + intensity * lo_span + throttle_lift
		engine_audio.pitch_scale = lerpf(engine_audio.pitch_scale, target_p, 10.0 * delta)
		engine_audio_hi.pitch_scale = lerpf(engine_audio_hi.pitch_scale, target_p * hi_mult, 10.0 * delta)
		# Clean, punchy, fatigue-free volume curve that scales smoothly from idle (-19 dB) to screaming redline (-5.5 dB)!
		var hi_mix := smoothstep(0.28, 0.88, intensity)
		var master_db := lerpf(-19.0, -5.5, intensity) + (2.0 if (boosting or rev_hold) else (1.2 if throttle > 0.08 else 0.0))
		engine_audio.volume_db = lerpf(engine_audio.volume_db, master_db + lerpf(0.0, -4.5, hi_mix), 9.0 * delta)
		engine_audio_hi.volume_db = lerpf(engine_audio_hi.volume_db, master_db + lerpf(-28.0, -3.5, hi_mix), 9.0 * delta)
		# Subtle speed-reactive asphalt/wind rush layer
		if road_audio and road_audio.stream != null:
			var road_norm := clampf(absf(current_speed) / 38.0, 0.0, 1.0)
			road_audio.pitch_scale = lerpf(0.80, 1.45, road_norm)
			road_audio.volume_db = lerpf(road_audio.volume_db, lerpf(-44.0, -14.0, road_norm * road_norm), 6.0 * delta)
	elif is_ai_traffic and _passby_audio != null and _passby_audio.stream != null:
		_passby_cd = maxf(0.0, _passby_cd - delta)
		if _passby_cd <= 0.0 and absf(current_speed) > 4.0:
			var dist_to_p := global_position.distance_to(GameManager.get_active_position())
			if dist_to_p < 14.0:
				_passby_audio.pitch_scale = randf_range(0.92, 1.15) * (1.08 if vehicle_type == "super" else 0.96)
				_passby_audio.play()
				_passby_cd = 3.2

	if brake_light_mat:
		var braking := (throttle < -0.05 or handbrake)
		brake_light_mat.emission_energy_multiplier = 5.5 if braking else 2.0
		if _rear_light:
			_rear_light.light_energy = 3.2 if braking else 1.1
			_rear_light.omni_range = 6.5 if braking else 4.8

	if (is_police or vehicle_type == "ambulance") and red_siren_mat and blue_siren_mat:
		if siren_on:
			_siren_timer += delta * 9.0
			var flash_red := sin(_siren_timer) > 0.0
			red_siren_mat.emission_energy_multiplier = 6.5 if flash_red else 0.1
			blue_siren_mat.emission_energy_multiplier = 0.1 if flash_red else 6.5
		else:
			red_siren_mat.emission_energy_multiplier = 0.1
			blue_siren_mat.emission_energy_multiplier = 0.1

	# Full 360-degree GTA Vehicle Camera + V key toggle (0 = far look, 1 = closer chase view!)
	if is_player_driven:
		if Input.is_physical_key_pressed(KEY_V) and not _v_pressed_last:
			toggle_camera_view()
		_v_pressed_last = Input.is_physical_key_pressed(KEY_V)
		_cam_idle_timer += delta
		if _cam_idle_timer > 3.5 and absf(current_speed) > 4.0:
			_cam_orbit_yaw = lerp_angle(_cam_orbit_yaw, 0.0, 1.8 * delta)
		cam_pivot.rotation.y = _cam_orbit_yaw
		cam_pivot.rotation.x = _cam_orbit_pitch
		var target_dist := 4.15 if _cam_view_mode == 1 else 7.6
		var boost_fov := 14.0 if boosting else 0.0
		var target_fov := (66.0 if _cam_view_mode == 1 else (74.0 + clampf(absf(current_speed) * 0.30, 0.0, 14.0))) + boost_fov
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_dist, 8.5 * delta)
		camera.fov = lerpf(camera.fov, target_fov, 6.0 * delta)
		if _shake_timer > 0.0:
			_shake_timer -= delta
			camera.h_offset = randf_range(-_shake_strength, _shake_strength)
			camera.v_offset = randf_range(-_shake_strength, _shake_strength) * 0.7
		elif boosting:
			camera.h_offset = randf_range(-0.025, 0.025)
			camera.v_offset = randf_range(-0.018, 0.018)
		else:
			camera.h_offset = lerpf(camera.h_offset, 0.0, 14.0 * delta)
			camera.v_offset = lerpf(camera.v_offset, 0.0, 14.0 * delta)

func _apply_crash_damage(amount: float, head_on: float) -> void:
	health = maxf(25.0, health - amount)
	_damage_level = clampf(1.0 - (health / 180.0), 0.0, 1.0)
	_dent_tilt_x = clampf(_dent_tilt_x + head_on * 0.010, 0.0, 0.042)
	_dent_tilt_z = clampf(_dent_tilt_z + randf_range(-0.012, 0.012), -0.036, 0.036)
	# Slightly scuff/dim glossy paint with cumulative crash damage
	_scuff_body_paint(chassis_root, clampf(_damage_level * 0.35, 0.0, 0.35))

func _scuff_body_paint(node: Node, scuff: float) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat
				if sm != _headlight_mat and sm != brake_light_mat and sm.metallic > 0.5:
					sm.roughness = lerpf(0.14, 0.52, scuff)
					sm.clearcoat = lerpf(1.0, 0.35, scuff)
	for c in node.get_children():
		_scuff_body_paint(c, scuff)

func _spawn_hood_smoke() -> void:
	if not is_instance_valid(GameManager.main_scene):
		return
	var puff := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = randf_range(0.14, 0.24)
	puff.mesh = sm
	var pmat := StandardMaterial3D.new()
	var shade := lerpf(0.76, 0.26, _damage_level)
	pmat.albedo_color = Color(shade, shade, shade, 0.42 + _damage_level * 0.25)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material_override = pmat
	GameManager.main_scene.add_child(puff)
	var hood_pos := global_position + (-global_transform.basis.z * 1.45) + Vector3(randf_range(-0.22, 0.22), 0.92, randf_range(-0.22, 0.22))
	puff.global_position = hood_pos
	var tw := create_tween()
	tw.tween_property(puff, "global_position", hood_pos + Vector3(randf_range(-0.4, 0.4), randf_range(1.2, 2.1), randf_range(-0.4, 0.4)), 0.85)
	tw.parallel().tween_property(puff, "scale", Vector3(2.4, 2.4, 2.4), 0.85)
	tw.parallel().tween_property(pmat, "albedo_color:a", 0.0, 0.85)
	tw.tween_callback(puff.queue_free)

func _spawn_crash_sparks(pos: Vector3, normal: Vector3) -> void:
	if not is_instance_valid(GameManager.main_scene):
		return
	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.82, 0.25)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.65, 0.14)
	spark_mat.emission_energy_multiplier = 7.0
	for _k in range(8):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 0.22)
		sp.mesh = bm
		sp.material_override = spark_mat
		GameManager.main_scene.add_child(sp)
		sp.global_position = pos + normal * 0.18
		var scatter := (normal + Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.1), randf_range(-1.0, 1.0))).normalized()
		var tw := create_tween()
		tw.tween_property(sp, "global_position", pos + scatter * randf_range(1.2, 3.2), 0.26)
		tw.parallel().tween_property(sp, "scale", Vector3.ZERO, 0.26)
		tw.tween_callback(sp.queue_free)

func scold_player() -> void:
	if _scold_cd > 0.0:
		return
	_scold_cd = 4.2
	var lines := [
		["Angry Driver", "Hey! Watch where you are going, man! You just scratched my paint!", "res://assets/audio/dialogues/scold_0.mp3"],
		["Angry Driver", "Are you blind?! Learn how to drive before you wreck somebody else's car!", "res://assets/audio/dialogues/scold_1.mp3"],
		["Angry Driver", "Whoa, seriously?! Get off the road if you can't stay in your own lane!", "res://assets/audio/dialogues/scold_2.mp3"],
		["Angry Driver", "Hey buddy, that bumper costs more than your apartment! Back off!", "res://assets/audio/dialogues/scold_3.mp3"],
		["Angry Driver", "Oh my god, watch it! You nearly ran me straight off Ocean Drive!", "res://assets/audio/dialogues/scold_4.mp3"],
	]
	var pick: Array = lines[randi() % lines.size()]
	GameManager.play_sfx("horn_alt", randf_range(0.95, 1.06), -6.0)
	GameManager.play_dialogue(pick[0], pick[1], pick[2])

func _compute_traffic_ai(delta: float) -> Vector2:
	# Multi-ray steering AI: cruise smoothly along the avenue loop, honk if the player blocks them,
	# and steer cleanly AROUND blocking vehicles instead of reversing back and forth!
	var space := get_world_3d().direct_space_state
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var origin := global_position + Vector3(0.0, 0.75, 0.0) + fwd * 2.55

	var q_c := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 12.5)
	q_c.exclude = [get_rid()]
	var hit_c := space.intersect_ray(q_c)

	var dir_l := (fwd - right * 0.55).normalized()
	var dir_r := (fwd + right * 0.55).normalized()
	var q_l := PhysicsRayQueryParameters3D.create(origin, origin + dir_l * 10.5)
	q_l.exclude = [get_rid()]
	var hit_l := space.intersect_ray(q_l)
	var q_r := PhysicsRayQueryParameters3D.create(origin, origin + dir_r * 10.5)
	q_r.exclude = [get_rid()]
	var hit_r := space.intersect_ray(q_r)

	_avoid_timer = maxf(0.0, _avoid_timer - delta)
	_honk_cd = maxf(0.0, _honk_cd - delta)

	# Stuck recovery: if boxed in / jammed near an intersection corner for >1.4s,
	# advance waypoint and steer firmly into the open lane so traffic NEVER deadlocks!
	if absf(current_speed) < 0.85:
		_stuck_timer += delta
		if _stuck_timer > 1.4:
			if not npc_waypoints.is_empty():
				npc_wp_idx = (npc_wp_idx + 1) % npc_waypoints.size()
			_avoid_dir = 1.0 if hit_l.is_empty() else (-1.0 if hit_r.is_empty() else (1.0 if randf() < 0.5 else -1.0))
			_avoid_timer = 1.8
			_stuck_timer = 0.0
			return Vector2(0.55, _avoid_dir * 0.95)
	else:
		_stuck_timer = 0.0

	if not hit_c.is_empty():
		var hit_pos: Vector3 = hit_c["position"]
		var hit_obj = hit_c["collider"]
		var clear_dist := origin.distance_to(hit_pos)
		# Occasional reckless NPC driver fails to brake for a pedestrian & bumps them into a ragdoll tumble (no NPC crash sound!)
		if hit_obj != null and hit_obj.is_in_group("pedestrians"):
			if (int(get_instance_id()) + int(Time.get_ticks_msec() / 4000)) % 3 == 0:
				return Vector2(0.58, 0.0)
		# Honk real horn when blocked by the player or player's car!
		var blocked_by_player := false
		if hit_obj != null:
			if hit_obj.is_in_group("player"):
				blocked_by_player = true
			elif hit_obj.is_in_group("vehicles") and hit_obj.get("is_player_driven"):
				blocked_by_player = true
		if blocked_by_player and _honk_cd <= 0.0:
			var horn_key := "horn" if randf() < 0.5 else "horn_alt"
			GameManager.play_sfx(horn_key, randf_range(0.92, 1.08), -7.5)
			_honk_cd = 2.4
		if _avoid_timer <= 0.0 or _avoid_dir == 0.0:
			var dist_l := 12.0 if hit_l.is_empty() else origin.distance_to(hit_l["position"])
			var dist_r := 12.0 if hit_r.is_empty() else origin.distance_to(hit_r["position"])
			# Steer toward whichever side has more open space (+1 = left, -1 = right)
			_avoid_dir = 1.0 if dist_l >= dist_r else -1.0
			_avoid_timer = 1.35
		var avoid_throttle := 0.42 if clear_dist > 3.4 else 0.0
		return Vector2(avoid_throttle, _avoid_dir * 0.92)

	if _avoid_timer > 0.0:
		# Hold brief lane-change arc so the car clears the overtaken vehicle cleanly
		return Vector2(0.55, _avoid_dir * 0.35)
	_avoid_dir = 0.0

	# Smooth closed road-circuit waypoint driving around Marina Land avenues!
	if not npc_waypoints.is_empty():
		var wp := npc_waypoints[npc_wp_idx]
		var to_wp := wp - global_position
		to_wp.y = 0.0
		if to_wp.length() < 7.5:
			npc_wp_idx = (npc_wp_idx + 1) % npc_waypoints.size()
			wp = npc_waypoints[npc_wp_idx]
			to_wp = wp - global_position
			to_wp.y = 0.0
		var desired := to_wp.normalized()
		var cross_y := fwd.cross(desired).y
		var steer_cmd := clampf(cross_y * 2.5, -1.0, 1.0)
		var corner_speed := npc_cruise_speed * (0.58 if absf(steer_cmd) > 0.45 else 1.0)
		var throttle_cmd := 0.62 if current_speed < corner_speed else -0.05
		return Vector2(throttle_cmd, steer_cmd)

	var throttle := 0.56 if current_speed < npc_cruise_speed else -0.05
	return Vector2(throttle, 0.0)

func _compute_police_chase_ai(_delta: float) -> Vector2:
	if GameManager.wanted_stars <= 0 or GameManager.is_wasted:
		is_police_chasing = false
		siren_on = false
		is_ai_traffic = true
		return Vector2(0.3, 0.0)

	var target_pos := GameManager.get_active_position()
	var to_target := target_pos - global_position
	var dist := to_target.length()
	if dist < 55.0:
		GameManager.report_police_sighting()

	var desired_dir := to_target.normalized()
	var fwd := -global_transform.basis.z
	var cross_y := fwd.cross(desired_dir).y
	var dot_f := fwd.dot(desired_dir)

	var steer := clampf(cross_y * 2.4, -1.0, 1.0)
	var throttle := 0.95 if dist > 11.0 else -0.4
	if dot_f < -0.25:
		steer = 1.0 if cross_y >= 0.0 else -1.0
	return Vector2(throttle, steer)

func take_damage(amount: float, _dir: Vector3 = Vector3.ZERO) -> bool:
	if is_destroyed:
		return false
	health -= amount
	if health <= 0.0:
		explode()
		return true
	return false

func explode() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	if is_player_driven and is_instance_valid(_driver_player):
		var drv := _driver_player
		drv.exit_vehicle()
		drv.take_damage(65.0)
	GameManager.play_sfx("explosion", 1.0, -3.0)
	GameManager.add_crime(110.0, 2)
	if body_mat:
		body_mat.albedo_color = Color(0.10, 0.09, 0.09)
		body_mat.metallic = 0.0
		body_mat.roughness = 1.0

	# Fireball flash effect
	var boom := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.8
	boom.mesh = sm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.45, 0.08, 0.85)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.35, 0.05)
	bmat.emission_energy_multiplier = 6.0
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	boom.material_override = bmat
	boom.position = Vector3(0, 1.5, 0)
	add_child(boom)
	get_tree().create_timer(0.45).timeout.connect(boom.queue_free)

extends CharacterBody3D

const WALK_SPEED := 5.6
const SPRINT_SPEED := 10.2
const CROUCH_SPEED := 3.0
const JUMP_VELOCITY := 8.8
const GRAVITY := 22.0
const MOUSE_SENS := 0.0026

var health: float = 100.0
var max_health: float = 100.0
var armor: float = 100.0
var max_armor: float = 100.0
var stamina: float = 100.0

var cam_yaw: float = 0.0
var cam_pitch: float = -0.22
var is_aiming: bool = false
var is_in_vehicle: bool = false
var current_vehicle: CharacterBody3D = null

var _anim_time: float = 0.0
var _fire_cooldown: float = 0.0
var _reloading: bool = false
var _muzzle_flash_timer: float = 0.0

# Visual rig references
var body_root: Node3D
var head_node: Node3D
var torso_node: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var weapon_mesh_node: MeshInstance3D
var muzzle_flash: MeshInstance3D
var anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _walk_shader_mats: Array[ShaderMaterial] = []
var _walk_phase: float = 0.0
var _walk_amp: float = 0.0
var _step_timer: float = 0.0
var _action_anim: String = ""
var _action_anim_timer: float = 0.0
var _cam_view_mode: int = 0 # 0 = far, 1 = close (toggle with V)
var _v_pressed_last: bool = false
var _is_carjacking: bool = false
var _skeleton: Skeleton3D = null
var _bone_ids: Dictionary = {}
var _was_on_floor_anim: bool = true
var _land_squash: float = 0.0

var cam_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var col_shape: CollisionShape3D

# Weapons table (GTA 5 style)
var weapons: Array[Dictionary] = [
	{"id": "unarmed", "name": "UNARMED", "damage": 28.0, "fire_rate": 0.45, "range": 2.6, "mag": 0, "reserve": 0, "pellets": 1, "spread": 0.0, "auto": false, "sfx": "punch"},
	{"id": "pistol", "name": "COMBAT PISTOL", "damage": 34.0, "fire_rate": 0.24, "range": 95.0, "mag": 12, "max_mag": 12, "reserve": 120, "pellets": 1, "spread": 0.012, "auto": false, "sfx": "pistol"},
	{"id": "smg", "name": "CARBINE RIFLE", "damage": 24.0, "fire_rate": 0.095, "range": 120.0, "mag": 30, "max_mag": 30, "reserve": 240, "pellets": 1, "spread": 0.025, "auto": true, "sfx": "smg"},
	{"id": "shotgun", "name": "PUMP SHOTGUN", "damage": 20.0, "fire_rate": 0.72, "range": 48.0, "mag": 8, "max_mag": 8, "reserve": 48, "pellets": 7, "spread": 0.075, "auto": false, "sfx": "shotgun"},
]
var current_weapon_idx: int = 1

func _ready() -> void:
	add_to_group("player")
	GameManager.player = self
	_build_collision()
	_build_character_visuals()
	_build_camera_rig()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_emit_hud_state()

func _build_collision() -> void:
	floor_snap_length = 0.35
	floor_stop_on_slope = true
	floor_max_angle = 0.85
	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.75
	col_shape.shape = cap
	col_shape.position.y = 0.875
	add_child(col_shape)

func _build_character_visuals() -> void:
	body_root = Node3D.new()
	body_root.name = "BodyVisuals"
	add_child(body_root)

	# Use real rigged 3D human protagonist (citizen.glb) with motion-captured Gangster Swagger Walk, Run, and Idle!
	var glb_hero := GameManager.load_glb_runtime("res://assets/models/characters/citizen.glb", 1.0, "y", false)
	if glb_hero != null:
		glb_hero.rotation.y = PI
		body_root.add_child(glb_hero)
		_skeleton = GameManager.find_skeleton(glb_hero)
		if _skeleton != null:
			for bname in ["Hips", "Spine", "Spine1", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm"]:
				var idx := _skeleton.find_bone(bname)
				if idx != -1:
					_bone_ids[bname] = idx
		anim_player = GameManager.attach_external_animations(glb_hero, {
			"Idle": "res://assets/models/animations/m_idle.glb",
			"Walk": "res://assets/models/animations/m_walk_swagger.glb",
			"Run": "res://assets/models/animations/m_run.glb",
			"Talk": "res://assets/models/animations/m_talk.glb",
			"Work": "res://assets/models/animations/m_work.glb",
			"Dance": "res://assets/models/animations/m_dance.glb",
		})
		if anim_player and anim_player.has_animation("Idle"):
			anim_player.play("Idle")
			_current_anim = "Idle"
		torso_node = glb_hero
		head_node = Node3D.new()
		left_arm = Node3D.new()
		right_arm = Node3D.new()
		right_arm.position = Vector3(0.30, 1.30, 0.0)
		body_root.add_child(right_arm)
		left_leg = Node3D.new()
		right_leg = Node3D.new()
		weapon_mesh_node = MeshInstance3D.new()
		weapon_mesh_node.visible = false
		right_arm.add_child(weapon_mesh_node)
		muzzle_flash = MeshInstance3D.new()
		muzzle_flash.visible = false
		right_arm.add_child(muzzle_flash)
		return

	var skin_mat := _mat(Color(0.84, 0.66, 0.52), 0.58)
	var jacket_mat := _mat(Color(0.11, 0.13, 0.18), 0.42, 0.15)
	var shirt_mat := _mat(Color(0.94, 0.94, 0.96), 0.75)
	var jeans_mat := _mat(Color(0.15, 0.21, 0.34), 0.82)
	var shoe_mat := _mat(Color(0.92, 0.92, 0.94), 0.45)
	var sole_mat := _mat(Color(0.10, 0.10, 0.12), 0.8)
	var hair_mat := _mat(Color(0.09, 0.08, 0.08), 0.65)
	var shades_mat := _mat(Color(0.03, 0.03, 0.05), 0.10, 0.85)

	# Sculpted Torso (smooth tapered upper chest + waist + collar + jacket lapels)
	torso_node = Node3D.new()
	torso_node.position = Vector3(0, 1.08, 0)
	body_root.add_child(torso_node)
	_add_capsule(torso_node, 0.20, 0.58, Vector3(0, 0.02, 0), Vector3(1.18, 1.0, 0.68), jacket_mat)
	_add_capsule(torso_node, 0.11, 0.48, Vector3(0, 0.02, -0.055), Vector3(1.0, 1.0, 0.65), shirt_mat)
	# Belt / Hips
	_add_cylinder(torso_node, 0.19, 0.18, 0.12, Vector3(0, -0.25, 0), Vector3(1.12, 1.0, 0.72), sole_mat)
	# Neck
	_add_cylinder(torso_node, 0.065, 0.075, 0.14, Vector3(0, 0.34, 0), Vector3.ONE, skin_mat)

	# Sculpted Head + Hair + Aviator Shades
	head_node = Node3D.new()
	head_node.position = Vector3(0, 1.56, 0)
	body_root.add_child(head_node)
	_add_sphere(head_node, 0.145, Vector3(0, 0.0, 0), Vector3(0.92, 1.08, 0.98), skin_mat)
	_add_sphere(head_node, 0.148, Vector3(0, 0.045, 0.018), Vector3(0.96, 0.88, 1.0), hair_mat)
	_add_box(head_node, Vector3(0.21, 0.055, 0.04), Vector3(0, 0.015, -0.13), shades_mat)

	# Sculpted Arms (rounded shoulders + forearms + hands)
	left_arm = Node3D.new()
	left_arm.position = Vector3(-0.27, 1.32, 0)
	body_root.add_child(left_arm)
	_add_sphere(left_arm, 0.085, Vector3(0, 0.0, 0), Vector3.ONE, jacket_mat)
	_add_capsule(left_arm, 0.068, 0.54, Vector3(-0.01, -0.26, 0), Vector3.ONE, jacket_mat)
	_add_sphere(left_arm, 0.058, Vector3(-0.01, -0.54, 0), Vector3(0.9, 1.1, 0.85), skin_mat)

	right_arm = Node3D.new()
	right_arm.position = Vector3(0.27, 1.32, 0)
	body_root.add_child(right_arm)
	_add_sphere(right_arm, 0.085, Vector3(0, 0.0, 0), Vector3.ONE, jacket_mat)
	_add_capsule(right_arm, 0.068, 0.54, Vector3(0.01, -0.26, 0), Vector3.ONE, jacket_mat)
	_add_sphere(right_arm, 0.058, Vector3(0.01, -0.54, 0), Vector3(0.9, 1.1, 0.85), skin_mat)

	# Weapon mesh attached to right hand
	weapon_mesh_node = MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(0.065, 0.11, 0.44)
	weapon_mesh_node.mesh = wm
	weapon_mesh_node.material_override = _mat(Color(0.10, 0.11, 0.13), 0.3, 0.75)
	weapon_mesh_node.position = Vector3(0.0, -0.52, -0.22)
	right_arm.add_child(weapon_mesh_node)

	muzzle_flash = MeshInstance3D.new()
	var mf := SphereMesh.new()
	mf.radius = 0.12
	muzzle_flash.mesh = mf
	var mf_mat := StandardMaterial3D.new()
	mf_mat.albedo_color = Color(1.0, 0.85, 0.25)
	mf_mat.emission_enabled = true
	mf_mat.emission = Color(1.0, 0.72, 0.15)
	mf_mat.emission_energy_multiplier = 6.0
	muzzle_flash.material_override = mf_mat
	muzzle_flash.position = Vector3(0.0, -0.50, -0.48)
	muzzle_flash.visible = false
	right_arm.add_child(muzzle_flash)

	# Sculpted Legs + Sneakers
	left_leg = Node3D.new()
	left_leg.position = Vector3(-0.115, 0.78, 0)
	body_root.add_child(left_leg)
	_add_capsule(left_leg, 0.085, 0.72, Vector3(0, -0.34, 0), Vector3.ONE, jeans_mat)
	_add_capsule(left_leg, 0.068, 0.24, Vector3(0, -0.71, -0.05), Vector3(1.0, 0.75, 1.2), shoe_mat)

	right_leg = Node3D.new()
	right_leg.position = Vector3(0.115, 0.78, 0)
	body_root.add_child(right_leg)
	_add_capsule(right_leg, 0.085, 0.72, Vector3(0, -0.34, 0), Vector3.ONE, jeans_mat)
	_add_capsule(right_leg, 0.068, 0.24, Vector3(0, -0.71, -0.05), Vector3(1.0, 0.75, 1.2), shoe_mat)

func _build_camera_rig() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "CameraPivot"
	cam_pivot.position = Vector3(0.0, 1.65, 0.0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 4.6
	spring_arm.margin = 0.30
	spring_arm.add_excluded_object(get_rid())
	spring_arm.position = Vector3(0.45, 0.15, 0.0)
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.far = 900.0
	spring_arm.add_child(camera)
	camera.make_current()

func _apply_walk_stride_shader(node: Node) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color;
uniform bool has_albedo_tex = false;
uniform vec4 albedo_col : source_color = vec4(1.0);
uniform float rough_val = 0.65;
uniform float metal_val = 0.05;
uniform float walk_phase = 0.0;
uniform float walk_amp = 0.0;

void vertex() {
	vec3 v = VERTEX;
	float s = sin(walk_phase) * walk_amp;
	// Legs (below hip y = -0.02): left (x < 0) and right (x > 0) swing in opposite phase!
	float leg_mask = smoothstep(0.02, -0.08, v.y);
	float side = sign(v.x);
	float leg_angle = s * 0.58 * side * leg_mask;
	vec2 leg_rel = vec2(v.y - (-0.02), v.z);
	float cl = cos(leg_angle);
	float sl = sin(leg_angle);
	v.y = -0.02 + leg_rel.x * cl - leg_rel.y * sl;
	v.z = leg_rel.x * sl + leg_rel.y * cl;

	// Arms (outer x > 0.125, between y = -0.08 and y = 0.30): counter-swing to legs!
	float arm_x = smoothstep(0.11, 0.16, abs(v.x));
	float arm_y = smoothstep(-0.12, -0.02, v.y) * smoothstep(0.34, 0.24, v.y);
	float arm_mask = arm_x * arm_y;
	float arm_angle = -s * 0.42 * side * arm_mask;
	vec2 arm_rel = vec2(v.y - 0.24, v.z);
	float ca = cos(arm_angle);
	float sa = sin(arm_angle);
	v.y = mix(v.y, 0.24 + arm_rel.x * ca - arm_rel.y * sa, arm_mask);
	v.z = mix(v.z, arm_rel.x * sa + arm_rel.y * ca, arm_mask);

	// Subtle vertical step bounce
	v.y += abs(sin(walk_phase)) * 0.022 * walk_amp;
	VERTEX = v;
}

void fragment() {
	vec4 tex = has_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	ALBEDO = (tex * albedo_col).rgb;
	ROUGHNESS = rough_val;
	METALLIC = metal_val;
}
"""
	_attach_walk_shader_recursive(node, sh)

func _attach_walk_shader_recursive(node: Node, sh: Shader) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		for surf_idx in range(mi.mesh.get_surface_count()):
			var orig_mat := mi.get_active_material(surf_idx)
			var smat := ShaderMaterial.new()
			smat.shader = sh
			if orig_mat is BaseMaterial3D:
				var bm: BaseMaterial3D = orig_mat
				smat.set_shader_parameter("albedo_col", bm.albedo_color)
				smat.set_shader_parameter("rough_val", bm.roughness)
				smat.set_shader_parameter("metal_val", bm.metallic)
				if bm.albedo_texture != null:
					smat.set_shader_parameter("has_albedo_tex", true)
					smat.set_shader_parameter("albedo_tex", bm.albedo_texture)
			mi.set_surface_override_material(surf_idx, smat)
			_walk_shader_mats.append(smat)
	for c in node.get_children():
		_attach_walk_shader_recursive(c, sh)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_capsule(parent: Node3D, radius: float, height: float, pos: Vector3, scl: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_sphere(parent: Node3D, radius: float, pos: Vector3, scl: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_cylinder(parent: Node3D, r_top: float, r_bot: float, height: float, pos: Vector3, scl: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _mat(col: Color, rough: float = 0.72, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if GameManager.is_wasted:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if is_in_vehicle and is_instance_valid(current_vehicle):
			current_vehicle.orbit_camera(event.relative)
		else:
			# Unrestricted 360-degree GTA orbit camera around your character!
			cam_yaw = fposmod(cam_yaw - event.relative.x * MOUSE_SENS, TAU)
			cam_pitch = clampf(cam_pitch - event.relative.y * MOUSE_SENS, -1.25, 0.78)

	# Weapon hotkeys & scroll
	if not is_in_vehicle:
		if event is InputEventKey and event.pressed:
			match event.keycode:
				KEY_1: _select_weapon(0)
				KEY_2: _select_weapon(1)
				KEY_3: _select_weapon(2)
				KEY_4: _select_weapon(3)
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_select_weapon((current_weapon_idx + 1) % weapons.size())
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_select_weapon((current_weapon_idx - 1 + weapons.size()) % weapons.size())

func _select_weapon(idx: int) -> void:
	current_weapon_idx = clampi(idx, 0, weapons.size() - 1)
	_reloading = false
	var w := weapons[current_weapon_idx]
	weapon_mesh_node.visible = w["id"] != "unarmed"
	if w["id"] == "pistol":
		weapon_mesh_node.scale = Vector3(0.85, 0.9, 0.7)
	elif w["id"] == "smg":
		weapon_mesh_node.scale = Vector3(1.0, 1.1, 1.35)
	elif w["id"] == "shotgun":
		weapon_mesh_node.scale = Vector3(1.1, 1.0, 1.55)
	_emit_hud_state()

func _physics_process(delta: float) -> void:
	if GameManager.is_wasted:
		return

	# Check mission start shortcut or walking into mission ring
	if Input.is_action_just_pressed("mission_toggle") and not GameManager.mission_active:
		GameManager.start_checkpoint_race()
	if not GameManager.mission_active and is_instance_valid(GameManager.city_world):
		var mpos: Vector3 = GameManager.city_world.mission_trigger_pos
		if Vector2(global_position.x - mpos.x, global_position.z - mpos.z).length() < 3.2:
			GameManager.start_checkpoint_race()

	# Interact with nearby building station OR talk to nearby citizen with E
	if not is_in_vehicle and Input.is_action_just_pressed("talk"):
		if not _try_interact_building_spot():
			_try_talk_to_nearest_citizen()

	# Interact (Enter / Exit vehicle with F)
	if Input.is_action_just_pressed("interact"):
		if is_in_vehicle:
			exit_vehicle()
		else:
			_try_enter_nearest_vehicle()
		return

	if is_in_vehicle:
		if is_instance_valid(current_vehicle):
			global_position = current_vehicle.global_position + Vector3(0, 0.5, 0)
		return

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# Jump
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		GameManager.play_sfx("jump", randf_range(0.95, 1.08), -14.0)

	# Weapons removed — pure peaceful Los Santos exploration & driving
	is_aiming = false

	# Movement relative to camera yaw
	var input_vec := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	var move_dir := Vector3.ZERO
	if input_vec.length() > 0.05:
		input_vec = input_vec.normalized()
		var cam_basis := Basis(Vector3.UP, cam_yaw)
		move_dir = (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var is_sprinting := Input.is_action_pressed("sprint") and move_dir.length() > 0.1 and stamina > 4.0 and not is_aiming
	var is_crouching := Input.is_action_pressed("crouch")
	var speed := WALK_SPEED
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_sprinting:
		speed = SPRINT_SPEED
		stamina = maxf(0.0, stamina - 22.0 * delta)
	else:
		stamina = minf(100.0, stamina + 16.0 * delta)

	if move_dir.length() > 0.05:
		velocity.x = lerpf(velocity.x, move_dir.x * speed, 14.0 * delta)
		velocity.z = lerpf(velocity.z, move_dir.z * speed, 14.0 * delta)
		if not is_aiming:
			var target_rot := atan2(-move_dir.x, -move_dir.z)
			body_root.rotation.y = lerp_angle(body_root.rotation.y, target_rot, 12.0 * delta)
	else:
		velocity.x = lerpf(velocity.x, 0.0, 18.0 * delta)
		velocity.z = lerpf(velocity.z, 0.0, 18.0 * delta)
		if Vector2(velocity.x, velocity.z).length() < 0.1:
			velocity.x = 0.0
			velocity.z = 0.0

	if is_aiming:
		body_root.rotation.y = lerp_angle(body_root.rotation.y, cam_yaw, 18.0 * delta)

	move_and_slide()
	if global_position.y < -2.0:
		global_position.y = 0.5
		velocity.y = 0.0

	# Tactile physical bump when running into citizens (no crazy launching!)
	var p_speed := Vector2(velocity.x, velocity.z).length()
	if p_speed > 2.5:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider = col.get_collider()
			if collider and collider.is_in_group("pedestrians") and collider.has_method("apply_push"):
				var push_dir: Vector3 = collider.global_position - global_position
				push_dir.y = 0.0
				if push_dir.length() > 0.05:
					collider.apply_push(push_dir.normalized() * clampf(p_speed * 0.45, 1.5, 4.0))

	# Camera update (V toggles closer vs far view!)
	var v_now := Input.is_physical_key_pressed(KEY_V)
	if v_now and not _v_pressed_last:
		_cam_view_mode = (_cam_view_mode + 1) % 2
	_v_pressed_last = v_now
	cam_pivot.rotation.y = cam_yaw
	cam_pivot.rotation.x = cam_pitch
	var target_len := 2.85 if _cam_view_mode == 1 else (2.25 if is_aiming else 5.0)
	var target_fov := 62.0 if _cam_view_mode == 1 else (54.0 if is_aiming else 72.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, 9.0 * delta)
	camera.fov = lerpf(camera.fov, target_fov, 10.0 * delta)
	spring_arm.position.x = lerpf(spring_arm.position.x, 0.65 if is_aiming else 0.42, 10.0 * delta)

	# Procedural character animation (Idle, Walk Swagger, Run, Talk, Work/Inspect, Dance emote on G!)
	if Input.is_physical_key_pressed(KEY_G):
		_action_anim = "Dance"
		_action_anim_timer = 4.2
	elif Input.is_action_just_pressed("talk"):
		_action_anim = "Talk"
		_action_anim_timer = 2.6
	if _action_anim_timer > 0.0:
		_action_anim_timer -= delta
		if _action_anim_timer <= 0.0:
			_action_anim = ""
	var h_spd := Vector2(velocity.x, velocity.z).length()
	if h_spd > 0.65:
		_action_anim = ""
		_action_anim_timer = 0.0
	_animate_character(delta, h_spd, is_crouching)
	if is_on_floor() and h_spd > 1.2:
		_step_timer -= delta
		if _step_timer <= 0.0:
			var on_sand := global_position.z > 142.0
			var step_sfx := "step_sand" if on_sand else "step_concrete"
			GameManager.play_sfx(step_sfx, randf_range(0.90, 1.14), -16.0 if not on_sand else -18.0)
			_step_timer = 0.31 if h_spd > 6.5 else 0.48
	else:
		_step_timer = 0.08

	# Combat & Reload
	_process_combat(delta)
	GameManager.health_changed.emit(health, armor, stamina)

func _animate_character(delta: float, horiz_speed: float, is_crouching: bool) -> void:
	if anim_player != null:
		body_root.position.y = lerpf(body_root.position.y, -0.25 if is_crouching else 0.0, 12.0 * delta)
		var wanted := "Idle"
		if horiz_speed > 6.5 and anim_player.has_animation("Run"):
			wanted = "Run"
			anim_player.speed_scale = clampf(horiz_speed / 7.2, 0.9, 1.45)
			torso_node.rotation.z = lerpf(torso_node.rotation.z, 0.0, 10.0 * delta)
		elif horiz_speed > 0.30 and anim_player.has_animation("Walk"):
			wanted = "Walk"
			# Confident GTA gangster swagger pace & subtle shoulder roll
			anim_player.speed_scale = clampf(horiz_speed / 3.8, 0.85, 1.35)
			_walk_phase += delta * 5.8
			torso_node.rotation.z = lerpf(torso_node.rotation.z, sin(_walk_phase) * 0.055, 8.0 * delta)
		elif is_crouching and anim_player.has_animation("Work"):
			wanted = "Work"
			anim_player.speed_scale = 1.0
			torso_node.rotation.z = lerpf(torso_node.rotation.z, 0.0, 8.0 * delta)
		elif _action_anim != "" and anim_player.has_animation(_action_anim):
			wanted = _action_anim
			anim_player.speed_scale = 1.0
			torso_node.rotation.z = lerpf(torso_node.rotation.z, 0.0, 8.0 * delta)
		else:
			anim_player.speed_scale = 1.0
			torso_node.rotation.z = lerpf(torso_node.rotation.z, 0.0, 8.0 * delta)
		if wanted != _current_anim and anim_player.has_animation(wanted):
			anim_player.play(wanted, 0.18)
			_current_anim = wanted
		return

	# Realistic walking & sprinting leg/arm stride shader animation for custom Drive character!
	var base_y := -0.22 if is_crouching else 0.0
	if horiz_speed > 0.30 and is_on_floor():
		var freq := 10.5 if horiz_speed > 6.5 else 7.2
		_walk_phase += delta * freq
		var target_amp := 1.15 if horiz_speed > 6.5 else clampf(horiz_speed / 4.5, 0.35, 0.90)
		_walk_amp = lerpf(_walk_amp, target_amp, 10.0 * delta)
		body_root.position.y = lerpf(body_root.position.y, base_y, 12.0 * delta)
		torso_node.rotation.z = lerpf(torso_node.rotation.z, sin(_walk_phase) * 0.032 * _walk_amp, 12.0 * delta)
		torso_node.rotation.x = lerpf(torso_node.rotation.x, -clampf(horiz_speed * 0.012, 0.0, 0.14), 10.0 * delta)
	else:
		_walk_amp = lerpf(_walk_amp, 0.0, 10.0 * delta)
		body_root.position.y = lerpf(body_root.position.y, base_y, 12.0 * delta)
		torso_node.rotation.z = lerpf(torso_node.rotation.z, 0.0, 10.0 * delta)
		torso_node.rotation.x = lerpf(torso_node.rotation.x, 0.0, 10.0 * delta)

	for sm in _walk_shader_mats:
		sm.set_shader_parameter("walk_phase", _walk_phase)
		sm.set_shader_parameter("walk_amp", _walk_amp)

func _process_combat(_delta: float) -> void:
	# Weapons removed per user request
	return

func _start_reload() -> void:
	var w := weapons[current_weapon_idx]
	if w["id"] == "unarmed" or w["mag"] >= w["max_mag"] or w["reserve"] <= 0:
		return
	_reloading = true
	GameManager.push_notification("RELOADING", w["name"], Color(0.9, 0.9, 0.9))
	await get_tree().create_timer(1.1).timeout
	if not is_instance_valid(self):
		return
	var needed: int = w["max_mag"] - w["mag"]
	var take: int = mini(needed, w["reserve"])
	w["mag"] += take
	w["reserve"] -= take
	_reloading = false
	_emit_hud_state()

func _fire_weapon() -> void:
	var w := weapons[current_weapon_idx]
	if w["id"] != "unarmed":
		if w["mag"] <= 0:
			_start_reload()
			return
		w["mag"] -= 1
		muzzle_flash.visible = true
		_muzzle_flash_timer = 0.055
		# Snap character toward camera aim
		body_root.rotation.y = cam_yaw
		right_arm.rotation.x = 1.5 + cam_pitch * 0.8
		# Alert nearby pedestrians & raise slight wanted heat if firing in public
		_alert_pedestrians_of_gunshot()

	_fire_cooldown = w["fire_rate"]
	GameManager.play_sfx(w["sfx"], randf_range(0.94, 1.08), -7.0)

	# Raycast pellets from center of screen
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var base_dir := -camera.global_transform.basis.z
	var start_visual := weapon_mesh_node.global_position if w["id"] != "unarmed" else global_position + Vector3(0, 1.3, 0)

	for p in range(int(w["pellets"])):
		var spread: float = float(w["spread"])
		var w_range: float = float(w["range"])
		var dir: Vector3 = (base_dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var end: Vector3 = origin + dir * w_range
		var query := PhysicsRayQueryParameters3D.create(origin, end)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		var hit_pos: Vector3 = end
		if not hit.is_empty():
			hit_pos = hit["position"]
			var collider = hit["collider"]
			if collider and collider.has_method("take_damage"):
				var killed: bool = collider.take_damage(float(w["damage"]), dir)
				GameManager.hitmarker_triggered.emit(killed)
		if w["id"] != "unarmed":
			_spawn_tracer(start_visual, hit_pos)

	_emit_hud_state()

func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	if not is_instance_valid(GameManager.main_scene):
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.3:
		return
	var tracer := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, minf(dist, 80.0))
	tracer.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.25)
	mat.emission_energy_multiplier = 4.0
	tracer.material_override = mat
	GameManager.main_scene.add_child(tracer)
	var mid := from_pos.lerp(to_pos, 0.5)
	tracer.global_position = mid
	if from_pos.distance_squared_to(to_pos) > 0.01:
		tracer.look_at(to_pos, Vector3.UP)
	get_tree().create_timer(0.05).timeout.connect(tracer.queue_free)

func _alert_pedestrians_of_gunshot() -> void:
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if is_instance_valid(ped) and ped.global_position.distance_to(global_position) < 42.0:
			if ped.has_method("flee_from"):
				ped.flee_from(global_position)

func _try_interact_building_spot() -> bool:
	for spot in GameManager.interactable_spots:
		var spos: Vector3 = spot["pos"]
		if global_position.distance_to(spos) < 3.6:
			var action: String = spot["action"]
			if action == "hotel":
				health = max_health
				armor = max_armor
				stamina = 100.0
				GameManager.push_notification("OCEAN VIEW HOTEL", "Refreshed & rested! Health and Armor 100%", Color(0.32, 0.92, 0.86))
			elif action == "cafe":
				if GameManager.cash >= 25:
					GameManager.add_cash(-25)
					stamina = 100.0
					health = minf(max_health, health + 35.0)
					GameManager.push_notification("VICE COAST CAFE", "Fresh Espresso! -$25 | Full Stamina", Color(1.0, 0.78, 0.35))
				else:
					GameManager.push_notification("VICE COAST CAFE", "Not enough cash ($25 needed)", Color(1.0, 0.45, 0.45))
			elif action == "garage":
				GameManager.add_cash(500)
				GameManager.push_notification("OCEAN DRIVE GARAGE", "Collected Exotic Showroom Bonus: +$500!", Color(0.35, 0.92, 0.42))
			return true
	return false

func _try_talk_to_nearest_citizen() -> void:
	var best_ped: Node3D = null
	var best_dist := 4.8
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if not is_instance_valid(ped) or ped.is_dead:
			continue
		var d: float = ped.global_position.distance_to(global_position)
		if d < best_dist:
			best_dist = d
			best_ped = ped
	if best_ped != null and best_ped.has_method("talk_to_player"):
		best_ped.talk_to_player(global_position)

func _try_enter_nearest_vehicle() -> void:
	var best_veh: CharacterBody3D = null
	var best_dist := 4.8
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or v.is_destroyed:
			continue
		var d: float = v.global_position.distance_to(global_position)
		if d < best_dist:
			best_dist = d
			best_veh = v
	if best_veh:
		enter_vehicle(best_veh)

func _process(delta: float) -> void:
	if is_in_vehicle or GameManager.is_wasted or _skeleton == null:
		return
	var on_fl := is_on_floor()
	if not _was_on_floor_anim and on_fl:
		_land_squash = 1.0
	_was_on_floor_anim = on_fl
	_land_squash = lerpf(_land_squash, 0.0, 9.5 * delta)
	if not on_fl:
		_apply_jump_animation()
	elif _land_squash > 0.04:
		var sq := _land_squash
		_set_hero_bone("Spine1", Vector3(0.22 * sq, 0.0, 0.0))
		_set_hero_bone("LeftUpLeg", Vector3(-0.42 * sq, 0.0, 0.0))
		_set_hero_bone("RightUpLeg", Vector3(-0.42 * sq, 0.0, 0.0))
		_set_hero_bone("LeftLeg", Vector3(0.62 * sq, 0.0, 0.0))
		_set_hero_bone("RightLeg", Vector3(0.62 * sq, 0.0, 0.0))
		body_root.position.y = lerpf(body_root.position.y, -0.18 * sq, 18.0 * delta)

func _set_hero_bone(bname: String, euler: Vector3) -> void:
	if _skeleton == null or not _bone_ids.has(bname):
		return
	var idx: int = _bone_ids[bname]
	var base_q := _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
	_skeleton.set_bone_pose_rotation(idx, (base_q * Quaternion.from_euler(euler)).normalized())

func _apply_jump_animation() -> void:
	# Athletic GTA-style jump: rising knee-tuck + arms thrown up -> descending ready landing pose!
	var rising := clampf(velocity.y / 6.0, -1.0, 1.0)
	if rising > 0.05:
		var r := rising
		_set_hero_bone("Spine1", Vector3(0.18 * r, 0.0, 0.0))
		_set_hero_bone("LeftUpLeg", Vector3(-0.98 * r, 0.0, -0.06))
		_set_hero_bone("LeftLeg", Vector3(1.18 * r, 0.0, 0.0))
		_set_hero_bone("RightUpLeg", Vector3(0.24 * r, 0.0, 0.06))
		_set_hero_bone("RightLeg", Vector3(0.32 * r, 0.0, 0.0))
		_set_hero_bone("LeftArm", Vector3(-1.45 * r, 0.0, -0.35))
		_set_hero_bone("RightArm", Vector3(-1.15 * r, 0.0, 0.35))
		_set_hero_bone("LeftForeArm", Vector3(-0.55, 0.0, 0.0))
		_set_hero_bone("RightForeArm", Vector3(-0.55, 0.0, 0.0))
	else:
		var f := clampf(-rising, 0.0, 1.0)
		_set_hero_bone("Spine1", Vector3(-0.08 * f, 0.0, 0.0))
		_set_hero_bone("LeftUpLeg", Vector3(-0.32 * f, 0.0, -0.08))
		_set_hero_bone("LeftLeg", Vector3(0.45 * f, 0.0, 0.0))
		_set_hero_bone("RightUpLeg", Vector3(-0.22 * f, 0.0, 0.08))
		_set_hero_bone("RightLeg", Vector3(0.32 * f, 0.0, 0.0))
		_set_hero_bone("LeftArm", Vector3(-0.65, 0.0, -0.68 * f))
		_set_hero_bone("RightArm", Vector3(-0.65, 0.0, 0.68 * f))
		_set_hero_bone("LeftForeArm", Vector3(-0.45, 0.0, 0.0))
		_set_hero_bone("RightForeArm", Vector3(-0.45, 0.0, 0.0))

func enter_vehicle(veh: CharacterBody3D) -> void:
	if _is_carjacking:
		return
	var has_npc_driver: bool = (veh.is_ai_traffic or is_instance_valid(veh.npc_driver_node))
	if has_npc_driver:
		# GTA-style carjack: pull the NPC driver down out of the car before getting in!
		_is_carjacking = true
		veh.is_ai_traffic = false
		veh.current_speed = 0.0
		var door_pos: Vector3 = veh.global_position - veh.global_transform.basis.x * 1.95
		global_position = Vector3(door_pos.x, veh.global_position.y + 0.15, door_pos.z)
		body_root.look_at(Vector3(veh.global_position.x, global_position.y, veh.global_position.z), Vector3.UP)
		_action_anim = "Work"
		_action_anim_timer = 0.55
		GameManager.play_sfx("car_door", 0.90, -8.0)

		# Eject visible NPC driver stumbling onto the road & scolding you via Edge TTS
		if is_instance_valid(veh.npc_driver_node):
			var ejected: Node3D = veh.npc_driver_node
			veh.npc_driver_node = null
			var w_pos := veh.global_position - veh.global_transform.basis.x * 2.55 + Vector3(0.0, 0.05, 0.0)
			ejected.get_parent().remove_child(ejected)
			GameManager.main_scene.add_child(ejected)
			ejected.global_position = w_pos
			ejected.scale = Vector3.ONE
			var tw := create_tween()
			tw.tween_property(ejected, "global_position", w_pos - veh.global_transform.basis.x * 1.2, 0.35)
			tw.parallel().tween_property(ejected, "rotation:x", -PI * 0.48, 0.35)
			get_tree().create_timer(3.2).timeout.connect(func():
				if is_instance_valid(ejected):
					ejected.queue_free()
			)
		if veh.has_method("scold_player"):
			veh.scold_player()
		await get_tree().create_timer(0.45).timeout
		_is_carjacking = false
		if not is_instance_valid(veh) or veh.is_destroyed:
			return

	is_in_vehicle = true
	current_vehicle = veh
	GameManager.current_vehicle = veh
	visible = false
	col_shape.disabled = true
	veh.set_driver_player(self)
	GameManager.play_sfx("car_door", randf_range(0.92, 1.05), -10.0)
	GameManager.vehicle_entered.emit(veh)
	# Stealing a police car immediately gives 2 stars!
	if veh.is_police:
		GameManager.add_crime(130.0, 2)
		GameManager.push_notification("STOLEN POLICE CRUISER", "LSPD is in pursuit!", Color(1.0, 0.35, 0.35))
	elif veh.was_ai_driven:
		GameManager.add_crime(45.0, 1)

func exit_vehicle() -> void:
	if not is_in_vehicle or not is_instance_valid(current_vehicle):
		return
	var exit_pos := current_vehicle.global_position - current_vehicle.global_transform.basis.x * 2.4 + Vector3(0, 0.4, 0)
	current_vehicle.remove_driver_player()
	GameManager.play_sfx("car_door", randf_range(0.98, 1.12), -10.0)
	is_in_vehicle = false
	current_vehicle = null
	GameManager.current_vehicle = null
	global_position = exit_pos
	velocity = Vector3.ZERO
	visible = true
	col_shape.disabled = false
	camera.make_current()
	GameManager.vehicle_exited.emit()

func take_damage(amount: float, _dir: Vector3 = Vector3.ZERO) -> bool:
	if GameManager.is_wasted:
		return false
	if armor > 0.0:
		var absorbed := minf(armor, amount * 0.75)
		armor -= absorbed
		amount -= absorbed
	health = maxf(0.0, health - amount)
	GameManager.health_changed.emit(health, armor, stamina)
	if health <= 0.0:
		if is_in_vehicle:
			exit_vehicle()
		GameManager.trigger_wasted()
		return true
	return false

func respawn_at(pos: Vector3) -> void:
	health = max_health
	armor = max_armor * 0.5
	stamina = 100.0
	global_position = pos
	velocity = Vector3.ZERO
	visible = true
	col_shape.disabled = false
	camera.make_current()
	_emit_hud_state()

func _emit_hud_state() -> void:
	var w := weapons[current_weapon_idx]
	GameManager.health_changed.emit(health, armor, stamina)
	GameManager.weapon_changed.emit(w, w.get("mag", 0), w.get("reserve", 0))

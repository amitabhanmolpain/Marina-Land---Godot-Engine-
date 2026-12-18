extends CharacterBody3D

const GRAVITY := 22.0

var is_police: bool = false
var is_female: bool = false
var work_role: String = "" # "", "receptionist", "barista", "mechanic", "dancer", "fighter"
var work_anchor: Vector3 = Vector3.ZERO
var fight_opponent: Node3D = null
var _fight_phase: float = 0.0
var _skeleton: Skeleton3D = null
var _bone_ids: Dictionary = {}
var _custom_rig: Dictionary = {}
var _use_custom_rig: bool = false
var _gait_phase: float = 0.0
var _gait_blend: float = 0.0
var _walk_shader_mats: Array[ShaderMaterial] = []
var _walk_phase: float = 0.0
var _walk_amp: float = 0.0
var citizen_name: String = "Marcus"
var dialogue_text: String = "Beautiful morning in Los Santos!"
var dialogue_mp3: String = "res://assets/audio/dialogues/dlg_0.mp3"
var health: float = 65.0
var is_dead: bool = false
var walk_dir: Vector3 = Vector3.FORWARD
var _dir_timer: float = 0.0
var _flee_timer: float = 0.0
var _talk_timer: float = 0.0
var _talk_face_pos: Vector3 = Vector3.ZERO
var _flee_origin: Vector3 = Vector3.ZERO
var _shoot_cooldown: float = 0.0
var _anim_t: float = 0.0
var _life_state: String = "stroll" # "stroll", "pause", "chat"
var _life_timer: float = 0.0
var _chat_target: Vector3 = Vector3.ZERO
var _chat_cooldown: float = 0.0
var _stroll_speed: float = 1.15
var _prev_pos: Vector3 = Vector3.ZERO
var _knockback_vel: Vector3 = Vector3.ZERO

var body_root: Node3D
var left_leg: Node3D
var right_leg: Node3D
var right_arm: Node3D
var col_shape: CollisionShape3D
var anim_player: AnimationPlayer = null
var _current_anim: String = ""

func _ready() -> void:
	add_to_group("pedestrians")
	if is_police:
		add_to_group("police")
		health = 95.0
	_build_collision()
	_build_visuals()
	_pick_new_walk_dir()

func _build_collision() -> void:
	floor_snap_length = 0.40
	floor_max_angle = 0.85
	floor_stop_on_slope = true
	col_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.72
	col_shape.shape = cap
	col_shape.position.y = 0.86
	add_child(col_shape)

func _build_visuals() -> void:
	body_root = Node3D.new()
	add_child(body_root)

	# Mix 5 distinct realistic human 3D citizen models (Thrixel custom NPCs + ReadyPlayerMe humans + optional Hi3D NPC)!
	# 7 distinct rigged human citizens playing real motion-captured Mixamo walk/run/idle/talk/work/dance clips!
	var model_pool := [
		["res://assets/models/characters/avatar_1.glb", true, false],
		["res://assets/models/characters/avatar_2.glb", false, false],
		["res://assets/models/characters/avatar_3.glb", true, false],
		["res://assets/models/characters/avatar_4.glb", false, false],
		["res://assets/models/characters/avatar_5.glb", false, false],
		["res://assets/models/characters/avatar_6.glb", true, false],
		["res://assets/models/characters/citizen.glb", false, false],
	]

	var glb_ped: Node3D = null
	var start_pick := randi() % model_pool.size()
	for attempt in range(model_pool.size()):
		var entry: Array = model_pool[(start_pick + attempt) % model_pool.size()]
		var mpath: String = entry[0]
		var use_auto_scale: bool = entry[2]
		var t_size := randf_range(1.70, 1.82) if use_auto_scale else randf_range(0.95, 1.04)
		glb_ped = GameManager.load_glb_runtime(mpath, t_size, "y", use_auto_scale)
		if glb_ped != null:
			is_female = bool(entry[1])
			break
	if glb_ped == null:
		glb_ped = GameManager.load_glb_runtime("res://assets/models/characters/citizen.glb", randf_range(0.95, 1.04), "y", false)
		is_female = false
	_gait_phase = randf_range(0.0, TAU)

	_stroll_speed = randf_range(1.05, 1.32)
	_life_timer = randf_range(5.0, 12.0)
	if is_female:
		var f_lines := [
			["Elena", "Nothing beats a sunny morning on Ocean Beach! The water looks like pure turquoise glass today.", "res://assets/audio/dialogues/dlg_1.mp3"],
			["Sofia", "Love your suit and hat! Very classic Vice Coast style. You staying at the Ocean View Hotel?", "res://assets/audio/dialogues/dlg_3.mp3"],
			["Maya", "Hey! They are running the Ocean Drive coastal street race today. Press M if you think your ride is fast enough!", "res://assets/audio/dialogues/dlg_5.mp3"],
			["Chloe", "If you need a break, walk right inside Vice Coast Cafe. Their iced espresso will wake you right up!", "res://assets/audio/dialogues/dlg_7.mp3"],
		]
		var fl: Array = f_lines[randi() % f_lines.size()]
		citizen_name = fl[0]
		dialogue_text = fl[1]
		dialogue_mp3 = fl[2]
	else:
		var m_lines := [
			["Marcus", "Yo, check out that red Ferrari parked on Ocean Drive! If I had that kind of cash, I would never leave the beach.", "res://assets/audio/dialogues/dlg_0.mp3"],
			["Devon", "Careful crossing the boulevard, man. People in those Lamborghinis and Porsches drive like they own Vice Coast.", "res://assets/audio/dialogues/dlg_2.mp3"],
			["Carlos", "I just walked past Deacon Hotel and the Colony. Those pastel Art Deco balconies look straight out of a postcard.", "res://assets/audio/dialogues/dlg_4.mp3"],
			["Eric", "Palm trees swaying, warm ocean breeze, zero stress. Best decision I ever made was moving down to Vice Coast.", "res://assets/audio/dialogues/dlg_6.mp3"],
			["Mateo", "Look at the waves rolling onto the sand today! Everybody is heading down to the boardwalk and lifeguard tower.", "res://assets/audio/dialogues/dlg_11.mp3"],
		]
		var ml: Array = m_lines[randi() % m_lines.size()]
		citizen_name = ml[0]
		dialogue_text = ml[1]
		dialogue_mp3 = ml[2]

	if glb_ped != null:
		glb_ped.rotation.y = PI
		body_root.add_child(glb_ped)
		_skeleton = GameManager.find_skeleton(glb_ped)
		if _skeleton != null:
			for bname in ["Hips", "Spine", "Spine1", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm"]:
				var idx := _skeleton.find_bone(bname)
				if idx != -1:
					_bone_ids[bname] = idx

		# Realistic active worker & street roles with upgraded Edge TTS voice lines!
		if work_role == "receptionist":
			citizen_name = "Roger (Hotel Concierge)"
			dialogue_text = "Welcome to Ocean View Hotel, sir! Step right up to the front desk anytime you want to rest and recharge."
			dialogue_mp3 = "res://assets/audio/dialogues/dlg_8.mp3"
		elif work_role == "barista":
			citizen_name = "Michelle (Coffee Barista)"
			dialogue_text = "Morning! Fresh Vice Coast espresso and Cuban coffee right here at the counter. Step inside and grab a cup!"
			dialogue_mp3 = "res://assets/audio/dialogues/dlg_9.mp3"
		elif work_role == "mechanic":
			citizen_name = "Chris (Exotic Auto Specialist)"
			dialogue_text = "Just finished tuning the suspension on the Porsche GT3 RS. Drop by Ocean Drive Garage anytime to collect your showroom bonus!"
			dialogue_mp3 = "res://assets/audio/dialogues/dlg_10.mp3"
		elif work_role == "dancer":
			citizen_name = "Sofia (Beach Performer)"
			dialogue_text = "Look at the waves rolling onto the sand today! Everybody is heading down to the boardwalk and lifeguard tower."
			dialogue_mp3 = "res://assets/audio/dialogues/dlg_11.mp3"
		elif work_role == "fighter":
			citizen_name = "Marcus (Ocean Drive Local)"
			dialogue_text = "Careful crossing the boulevard, man. People in those Lamborghinis and Porsches drive like they own Vice Coast."
			dialogue_mp3 = "res://assets/audio/dialogues/dlg_2.mp3"
			_fight_phase = randf_range(0.0, TAU)

		if _skeleton != null:
			var has_mixamo_legs := (
				_skeleton.find_bone("LeftUpLeg") != -1
				or _skeleton.find_bone("mixamorig:LeftUpLeg") != -1
				or _skeleton.find_bone("mixamorig_LeftUpLeg") != -1
			)
			if has_mixamo_legs:
				var walk_path := "res://assets/models/animations/f_walk.glb" if is_female else "res://assets/models/animations/m_walk.glb"
				var idle_path := "res://assets/models/animations/f_idle.glb" if is_female else "res://assets/models/animations/m_idle.glb"
				var talk_path := "res://assets/models/animations/f_talk.glb" if is_female else "res://assets/models/animations/m_talk.glb"
				var dance_path := "res://assets/models/animations/f_dance.glb" if is_female else "res://assets/models/animations/m_dance.glb"
				var work_path := "res://assets/models/animations/f_talk.glb" if is_female else "res://assets/models/animations/m_work.glb"
				anim_player = GameManager.attach_external_animations(glb_ped, {
					"Idle": idle_path,
					"Walk": walk_path,
					"Run": "res://assets/models/animations/m_run.glb",
					"Talk": talk_path,
					"Work": work_path,
					"Dance": dance_path,
				})
				if anim_player != null:
					if work_role == "dancer" and anim_player.has_animation("Dance"):
						anim_player.play("Dance")
						_current_anim = "Dance"
					elif (work_role == "barista" or work_role == "mechanic") and anim_player.has_animation("Work"):
						anim_player.play("Work")
						_current_anim = "Work"
					elif work_role == "receptionist" and anim_player.has_animation("Talk"):
						anim_player.play("Talk")
						_current_anim = "Talk"
					elif work_role == "fighter" and anim_player.has_animation("Idle"):
						anim_player.play("Idle")
						_current_anim = "Idle"
					elif anim_player.has_animation("Walk"):
						anim_player.play("Walk")
						anim_player.seek(randf_range(0.0, 1.0), true)
						_current_anim = "Walk"
			else:
				_setup_custom_rig_bones(_skeleton)
		else:
			_apply_ped_walk_shader(glb_ped)
		left_leg = Node3D.new()
		right_leg = Node3D.new()
		right_arm = Node3D.new()
		return

	var skin_colors := [Color(0.88, 0.72, 0.58), Color(0.76, 0.58, 0.44), Color(0.55, 0.38, 0.28)]
	var skin_mat := _mat(skin_colors[randi() % skin_colors.size()])

	var shirt_col: Color
	var pants_col: Color
	if is_police:
		shirt_col = Color(0.10, 0.16, 0.32)
		pants_col = Color(0.08, 0.10, 0.18)
	else:
		var shirts := [
			Color(0.85, 0.24, 0.24),
			Color(0.22, 0.65, 0.36),
			Color(0.92, 0.78, 0.20),
			Color(0.88, 0.48, 0.18),
			Color(0.32, 0.52, 0.86),
			Color(0.88, 0.88, 0.90),
		]
		shirt_col = shirts[randi() % shirts.size()]
		pants_col = Color(0.20, 0.22, 0.28)

	var shirt_mat := _mat(shirt_col)
	var pants_mat := _mat(pants_col)

	# Sculpted Torso & Head
	_add_capsule(body_root, 0.18, 0.56, Vector3(0, 1.06, 0), Vector3(1.12, 1.0, 0.68), shirt_mat)
	_add_sphere(body_root, 0.135, Vector3(0, 1.50, 0), Vector3(0.92, 1.06, 0.96), skin_mat)
	if is_police:
		# Police cap + gold badge
		_add_sphere(body_root, 0.142, Vector3(0, 1.58, 0.0), Vector3(1.0, 0.55, 1.08), pants_mat)
		_add_box(body_root, Vector3(0.08, 0.08, 0.04), Vector3(0.10, 1.18, -0.14), _mat(Color(0.95, 0.80, 0.22)))

	# Sculpted Arms
	_add_capsule(body_root, 0.06, 0.50, Vector3(-0.25, 1.04, 0), Vector3.ONE, shirt_mat)
	right_arm = Node3D.new()
	right_arm.position = Vector3(0.25, 1.28, 0)
	body_root.add_child(right_arm)
	_add_capsule(right_arm, 0.06, 0.50, Vector3(0, -0.24, 0), Vector3.ONE, shirt_mat)

	# Sculpted Legs
	left_leg = Node3D.new()
	left_leg.position = Vector3(-0.105, 0.74, 0)
	body_root.add_child(left_leg)
	_add_capsule(left_leg, 0.078, 0.68, Vector3(0, -0.34, 0), Vector3.ONE, pants_mat)

	right_leg = Node3D.new()
	right_leg.position = Vector3(0.105, 0.74, 0)
	body_root.add_child(right_leg)
	_add_capsule(right_leg, 0.078, 0.68, Vector3(0, -0.34, 0), Vector3.ONE, pants_mat)

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)

func _add_capsule(parent: Node3D, radius: float, height: float, pos: Vector3, scl: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)

func _add_sphere(parent: Node3D, radius: float, pos: Vector3, scl: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	mi.material_override = mat
	parent.add_child(mi)

func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	return m

func _pick_new_walk_dir() -> void:
	# Walk cleanly along city cardinal sidewalk avenues (North/South/East/West) instead of wandering randomly into traffic!
	var dirs := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	walk_dir = dirs[randi() % dirs.size()]
	_dir_timer = randf_range(8.0, 16.0)

func apply_push(impulse: Vector3) -> void:
	if is_dead:
		return
	# Clean grounded horizontal push (no unrealistic vertical rocket launching!)
	velocity.x += clampf(impulse.x, -5.0, 5.0)
	velocity.z += clampf(impulse.z, -5.0, 5.0)

func talk_to_player(player_pos: Vector3) -> void:
	if is_dead:
		return
	_talk_timer = 5.2
	_talk_face_pos = player_pos
	GameManager.play_dialogue(citizen_name, dialogue_text, dialogue_mp3)

func flee_from(danger_pos: Vector3) -> void:
	if is_dead or is_police:
		return
	_flee_origin = danger_pos
	_flee_timer = randf_range(6.0, 10.0)

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var speed := 2.4
	var desired_dir := walk_dir

	if _talk_timer > 0.0:
		_talk_timer -= delta
		speed = 0.0
		var to_p := _talk_face_pos - global_position
		to_p.y = 0.0
		if to_p.length() > 0.1:
			desired_dir = to_p.normalized()
	elif is_police and GameManager.wanted_stars > 0 and not GameManager.is_wasted:
		var target_pos := GameManager.get_active_position()
		var to_player := target_pos - global_position
		var dist := to_player.length()
		if dist < 52.0:
			GameManager.report_police_sighting()
		desired_dir = Vector3(to_player.x, 0.0, to_player.z).normalized()
		if dist > 14.0:
			speed = 5.4
		else:
			speed = 0.0
		_shoot_cooldown = maxf(0.0, _shoot_cooldown - delta)
		if dist < 38.0 and _shoot_cooldown <= 0.0:
			_police_shoot_player(target_pos)
			_shoot_cooldown = randf_range(0.9, 1.5)
	elif _flee_timer > 0.0:
		_flee_timer -= delta
		desired_dir = (global_position - _flee_origin)
		desired_dir.y = 0.0
		desired_dir = desired_dir.normalized() if desired_dir.length() > 0.1 else walk_dir
		speed = 6.2
	elif work_role == "fighter":
		# Heated street confrontation using 100% real motion-capture Talk/Work gestures (no broken Euler arm twists!)
		speed = 0.0
		if is_instance_valid(fight_opponent):
			var to_opp := fight_opponent.global_position - global_position
			to_opp.y = 0.0
			if to_opp.length() > 0.1:
				desired_dir = to_opp.normalized()
	elif work_role == "barista" or work_role == "receptionist" or work_role == "dancer":
		speed = 0.0
		desired_dir = Vector3(0.0, 0.0, 1.0)
	elif work_role == "mechanic":
		# Mechanic inspects around the garage/car area and gestures realistically
		_life_timer -= delta
		if _life_state == "stroll":
			speed = 1.35
			if global_position.distance_to(work_anchor) > 4.5:
				var back := work_anchor - global_position
				back.y = 0.0
				walk_dir = back.normalized()
				desired_dir = walk_dir
			if _life_timer <= 0.0:
				_life_state = "pause"
				_life_timer = randf_range(4.0, 7.0)
		else:
			speed = 0.0
			if _life_timer <= 0.0:
				_life_state = "stroll"
				_life_timer = randf_range(3.0, 5.5)
				var ang := randf_range(0.0, TAU)
				walk_dir = Vector3(sin(ang), 0.0, cos(ang)).normalized()
	else:
		# Living their own life: calm stroll along sidewalks, pausing to admire shops/take a breather, or chatting with nearby citizens!
		_chat_cooldown = maxf(0.0, _chat_cooldown - delta)
		_life_timer -= delta
		if _life_state == "stroll":
			speed = _stroll_speed
			_dir_timer -= delta
			if _dir_timer <= 0.0:
				_pick_new_walk_dir()
			if _life_timer <= 0.0:
				_life_state = "pause"
				_life_timer = randf_range(3.5, 7.5)
			elif _chat_cooldown <= 0.0:
				for other in get_tree().get_nodes_in_group("pedestrians"):
					if other != self and is_instance_valid(other) and not other.is_dead:
						if other.global_position.distance_to(global_position) < 2.8:
							_life_state = "chat"
							_life_timer = randf_range(4.5, 7.0)
							_chat_target = other.global_position
							_chat_cooldown = 22.0
							break
		elif _life_state == "pause":
			speed = 0.0
			if _life_timer <= 0.0:
				_life_state = "stroll"
				_life_timer = randf_range(7.0, 15.0)
				_pick_new_walk_dir()
		elif _life_state == "chat":
			speed = 0.0
			var to_c := _chat_target - global_position
			to_c.y = 0.0
			if to_c.length() > 0.1:
				desired_dir = to_c.normalized()
			if _life_timer <= 0.0:
				_life_state = "stroll"
				_life_timer = randf_range(7.0, 14.0)
				_pick_new_walk_dir()

		if absf(global_position.x - 26.0) > 88.0 or global_position.z < -58.0 or global_position.z > 152.0:
			desired_dir = (Vector3(26.0, 0.0, 42.0) - global_position).normalized()
			desired_dir.y = 0.0

	# Real obstacle avoidance raycast + NPC-to-NPC physical separation so nobody clips or slides into obstacles!
	var sep_vec := Vector3.ZERO
	if speed > 0.2 and desired_dir.length() > 0.1:
		var space := get_world_3d().direct_space_state
		var ray_from := global_position + Vector3(0.0, 0.9, 0.0)
		var ray_q := PhysicsRayQueryParameters3D.create(ray_from, ray_from + desired_dir * 2.4)
		ray_q.exclude = [get_rid()]
		var hit := space.intersect_ray(ray_q)
		if not hit.is_empty():
			walk_dir = walk_dir.rotated(Vector3.UP, PI * 0.5).normalized()
			desired_dir = walk_dir
		for other in get_tree().get_nodes_in_group("pedestrians"):
			if other != self and is_instance_valid(other) and not other.is_dead:
				var diff: Vector3 = global_position - other.global_position
				diff.y = 0.0
				var dist := diff.length()
				if dist > 0.05 and dist < 1.15:
					sep_vec += diff.normalized() * (1.15 - dist) * 1.4

	# Crisp physical ground acceleration & stopping friction (zero ice-skating when stopping!)
	var target_vx := (desired_dir.x * speed) + sep_vec.x
	var target_vz := (desired_dir.z * speed) + sep_vec.z
	var accel := 14.0 if speed < 0.05 else 9.0
	velocity.x = lerpf(velocity.x, target_vx, accel * delta)
	velocity.z = lerpf(velocity.z, target_vz, accel * delta)
	if speed < 0.05 and Vector2(velocity.x, velocity.z).length() < 0.12:
		velocity.x = 0.0
		velocity.z = 0.0

	_prev_pos = global_position
	move_and_slide()

	if is_on_wall() and speed > 0.2:
		walk_dir = walk_dir.rotated(Vector3.UP, PI * 0.5).normalized()

	# Rotate smoothly toward actual movement direction (or target facing when stopped/talking)
	var actual_disp := Vector2(global_position.x - _prev_pos.x, global_position.z - _prev_pos.z)
	var moved_speed := actual_disp.length() / maxf(delta, 0.001)
	if moved_speed > 0.18:
		var move_rot := atan2(-actual_disp.x, -actual_disp.y)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, move_rot, 10.0 * delta)
	elif desired_dir.length() > 0.1:
		var target_rot := atan2(-desired_dir.x, -desired_dir.z)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, target_rot, 8.5 * delta)

	# Zero-slide Animation Sync: driven by ACTUAL physical ground displacement speed (moved_speed), not desired speed!
	if anim_player != null:
		var wanted := "Idle"
		if work_role == "fighter":
			wanted = "Talk" if (int(Time.get_ticks_msec() / 2200.0) % 2 == 0) else "Work"
		elif _talk_timer > 0.0 or _life_state == "chat" or work_role == "receptionist":
			wanted = "Talk"
		elif work_role == "dancer":
			wanted = "Dance"
		elif (work_role == "barista" or (work_role == "mechanic" and moved_speed < 0.18)):
			wanted = "Work"
		elif moved_speed > 3.6 and anim_player.has_animation("Run"):
			wanted = "Run"
			anim_player.speed_scale = clampf(moved_speed / 3.8, 0.9, 1.45)
		elif moved_speed > 0.18 and anim_player.has_animation("Walk"):
			wanted = "Walk"
			# Exact 1:1 stride lock for m_walk.glb (1.917s cycle -> ~1.05 m/s natural speed) — ZERO foot sliding!
			anim_player.speed_scale = clampf(moved_speed / 1.05, 0.75, 1.55)
		else:
			anim_player.speed_scale = 1.0
		if wanted != _current_anim and anim_player.has_animation(wanted):
			anim_player.play(wanted, 0.16)
			_current_anim = wanted
		return

	if _use_custom_rig and _skeleton != null:
		_animate_custom_rig(delta, moved_speed)
		return

	# GPU vertex-stride walk animation for unrigged meshes (synced 1:1 to moved_speed — zero sliding!)
	if not _walk_shader_mats.is_empty():
		if moved_speed > 0.18:
			_walk_phase += delta * clampf(moved_speed * 5.8, 3.0, 11.0)
			_walk_amp = lerpf(_walk_amp, clampf(moved_speed / 1.4, 0.4, 1.1), 10.0 * delta)
		else:
			_walk_amp = lerpf(_walk_amp, 0.0, 12.0 * delta)
		for sm in _walk_shader_mats:
			sm.set_shader_parameter("walk_phase", _walk_phase)
			sm.set_shader_parameter("walk_amp", _walk_amp)

func _apply_ped_walk_shader(node: Node) -> void:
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
	float leg_mask = smoothstep(0.02, -0.08, v.y);
	float side = sign(v.x);
	float leg_angle = s * 0.55 * side * leg_mask;
	vec2 leg_rel = vec2(v.y - (-0.02), v.z);
	float cl = cos(leg_angle);
	float sl = sin(leg_angle);
	v.y = -0.02 + leg_rel.x * cl - leg_rel.y * sl;
	v.z = leg_rel.x * sl + leg_rel.y * cl;

	float arm_x = smoothstep(0.11, 0.16, abs(v.x));
	float arm_y = smoothstep(-0.12, -0.02, v.y) * smoothstep(0.34, 0.24, v.y);
	float arm_mask = arm_x * arm_y;
	float arm_angle = -s * 0.40 * side * arm_mask;
	vec2 arm_rel = vec2(v.y - 0.24, v.z);
	float ca = cos(arm_angle);
	float sa = sin(arm_angle);
	v.y = mix(v.y, 0.24 + arm_rel.x * ca - arm_rel.y * sa, arm_mask);
	v.z = mix(v.z, arm_rel.x * sa + arm_rel.y * ca, arm_mask);
	v.y += abs(sin(walk_phase)) * 0.020 * walk_amp;
	VERTEX = v;
}

void fragment() {
	vec4 tex = has_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	ALBEDO = (tex * albedo_col).rgb;
	ROUGHNESS = rough_val;
	METALLIC = metal_val;
}
"""
	_attach_ped_shader_rec(node, sh)

func _attach_ped_shader_rec(node: Node, sh: Shader) -> void:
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
		_attach_ped_shader_rec(c, sh)

func _setup_custom_rig_bones(skel: Skeleton3D) -> void:
	var aliases := {
		"thigh_l": ["thigh.L", "Thigh.L", "UpperLeg.L", "upper_leg.L"],
		"thigh_r": ["thigh.R", "Thigh.R", "UpperLeg.R", "upper_leg.R"],
		"shin_l": ["shin.L", "Shin.L", "Calf.L", "LowerLeg.L", "lower_leg.L"],
		"shin_r": ["shin.R", "Shin.R", "Calf.R", "LowerLeg.R", "lower_leg.R"],
		"foot_l": ["foot.L", "Foot.L"],
		"foot_r": ["foot.R", "Foot.R"],
		"arm_l": ["upper_arm.L", "UpperArm.L", "Arm.L"],
		"arm_r": ["upper_arm.R", "UpperArm.R", "Arm.R"],
		"forearm_l": ["forearm.L", "Forearm.L", "LowerArm.L"],
		"forearm_r": ["forearm.R", "Forearm.R", "LowerArm.R"],
		"spine": ["spine", "Spine"],
		"chest": ["chest", "Chest", "Spine.001"],
	}
	for role in aliases:
		var names: Array = aliases[role]
		for cand in names:
			var idx := skel.find_bone(cand)
			if idx != -1:
				var g_rest := skel.get_bone_global_rest(idx)
				var l_rest := skel.get_bone_rest(idx)
				var inv_b := g_rest.basis.inverse()
				_custom_rig[role] = {
					"idx": idx,
					"rest_q": l_rest.basis.get_rotation_quaternion(),
					"pitch_axis": (inv_b * Vector3.RIGHT).normalized(),
					"yaw_axis": (inv_b * Vector3.UP).normalized(),
				}
				break
	_use_custom_rig = _custom_rig.has("thigh_l") and _custom_rig.has("thigh_r")

func _set_custom_bone(role: String, pitch: float, yaw: float = 0.0) -> void:
	if _skeleton == null or not _custom_rig.has(role):
		return
	var entry: Dictionary = _custom_rig[role]
	var idx: int = entry["idx"]
	var rest_q: Quaternion = entry["rest_q"]
	var p_axis: Vector3 = entry["pitch_axis"]
	var y_axis: Vector3 = entry["yaw_axis"]
	var q := rest_q * Quaternion(p_axis, pitch)
	if absf(yaw) > 0.0001:
		q = q * Quaternion(y_axis, yaw)
	_skeleton.set_bone_pose_rotation(idx, q)

func _animate_custom_rig(delta: float, moved_speed: float) -> void:
	if work_role == "fighter":
		return
	if moved_speed > 0.18:
		_gait_phase += delta * clampf(moved_speed * 4.8, 2.8, 12.5)
		_gait_blend = lerpf(_gait_blend, clampf(moved_speed / 1.25, 0.45, 1.25), 10.0 * delta)
	else:
		_gait_phase += delta * 1.8
		_gait_blend = lerpf(_gait_blend, 0.0, 10.0 * delta)

	var b := _gait_blend
	if b > 0.03:
		var s := sin(_gait_phase)
		var l_knee := (0.14 + 0.56 * maxf(0.0, cos(_gait_phase - 0.35))) * b
		var r_knee := (0.14 + 0.56 * maxf(0.0, -cos(_gait_phase - 0.35))) * b
		_set_custom_bone("thigh_l", -0.48 * s * b)
		_set_custom_bone("thigh_r", 0.48 * s * b)
		_set_custom_bone("shin_l", l_knee)
		_set_custom_bone("shin_r", r_knee)
		_set_custom_bone("foot_l", 0.14 * s * b)
		_set_custom_bone("foot_r", -0.14 * s * b)
		_set_custom_bone("arm_r", -0.34 * s * b)
		_set_custom_bone("arm_l", 0.34 * s * b)
		_set_custom_bone("forearm_r", -(0.16 + 0.24 * maxf(0.0, s)) * b)
		_set_custom_bone("forearm_l", -(0.16 + 0.24 * maxf(0.0, -s)) * b)
		_set_custom_bone("spine", 0.035 * b)
		_set_custom_bone("chest", 0.0, -0.09 * s * b)
		body_root.position.y = -absf(cos(_gait_phase)) * 0.026 * b
	else:
		body_root.position.y = lerpf(body_root.position.y, 0.0, 10.0 * delta)
		_set_custom_bone("thigh_l", 0.0)
		_set_custom_bone("thigh_r", 0.0)
		_set_custom_bone("shin_l", 0.03)
		_set_custom_bone("shin_r", 0.03)
		_set_custom_bone("foot_l", 0.0)
		_set_custom_bone("foot_r", 0.0)
		if work_role == "dancer":
			var d := sin(_gait_phase * 2.4)
			_set_custom_bone("arm_l", -0.45 + 0.25 * d)
			_set_custom_bone("arm_r", -0.45 - 0.25 * d)
			_set_custom_bone("forearm_l", -0.55)
			_set_custom_bone("forearm_r", -0.55)
			_set_custom_bone("chest", 0.0, 0.18 * d)
		elif _talk_timer > 0.0 or _life_state == "chat" or work_role != "":
			var g := sin(_gait_phase * 1.7)
			_set_custom_bone("arm_r", -0.22 + 0.12 * g)
			_set_custom_bone("forearm_r", -0.48 + 0.16 * g)
			_set_custom_bone("arm_l", -0.10 - 0.06 * g)
			_set_custom_bone("forearm_l", -0.24)
			_set_custom_bone("chest", 0.02 * g, 0.05 * g)
		else:
			var br := sin(_gait_phase) * 0.025
			_set_custom_bone("arm_l", br)
			_set_custom_bone("arm_r", -br)
			_set_custom_bone("forearm_l", -0.08)
			_set_custom_bone("forearm_r", -0.08)
			_set_custom_bone("spine", br * 0.5)
			_set_custom_bone("chest", 0.0, 0.0)

func _animate_street_fight(delta: float) -> void:
	_fight_phase += delta * 5.2
	# Dynamic boxing bob, weave, and alternating left/right punch lunges!
	var punch_cycle := sin(_fight_phase)
	var bob := absf(sin(_fight_phase * 2.0)) * 0.07
	body_root.position.y = bob
	if _skeleton == null:
		return
	if _use_custom_rig:
		var r_p := maxf(0.0, punch_cycle)
		var l_p := maxf(0.0, -punch_cycle)
		_set_custom_bone("chest", 0.10, punch_cycle * 0.34)
		_set_custom_bone("arm_r", -0.85 - r_p * 0.55)
		_set_custom_bone("forearm_r", -1.15 + r_p * 0.95)
		_set_custom_bone("arm_l", -0.85 - l_p * 0.55)
		_set_custom_bone("forearm_l", -1.15 + l_p * 0.95)
		_set_custom_bone("thigh_l", -0.18)
		_set_custom_bone("thigh_r", 0.18)
		_set_custom_bone("shin_l", 0.22)
		_set_custom_bone("shin_r", 0.22)
		return
	if _bone_ids.has("Spine1"):
		var twist := punch_cycle * 0.38
		_skeleton.set_bone_pose_rotation(_bone_ids["Spine1"], Quaternion.from_euler(Vector3(0.14, twist, 0.0)))
	if _bone_ids.has("RightArm"):
		var r_punch := maxf(0.0, punch_cycle)
		_skeleton.set_bone_pose_rotation(_bone_ids["RightArm"], Quaternion.from_euler(Vector3(-1.15 - r_punch * 0.45, 0.25, -0.35)))
	if _bone_ids.has("RightForeArm"):
		var r_ext := maxf(0.0, punch_cycle)
		_skeleton.set_bone_pose_rotation(_bone_ids["RightForeArm"], Quaternion.from_euler(Vector3(-1.35 + r_ext * 1.15, 0.0, 0.0)))
	if _bone_ids.has("LeftArm"):
		var l_punch := maxf(0.0, -punch_cycle)
		_skeleton.set_bone_pose_rotation(_bone_ids["LeftArm"], Quaternion.from_euler(Vector3(-1.15 - l_punch * 0.45, -0.25, 0.35)))
	if _bone_ids.has("LeftForeArm"):
		var l_ext := maxf(0.0, -punch_cycle)
		_skeleton.set_bone_pose_rotation(_bone_ids["LeftForeArm"], Quaternion.from_euler(Vector3(-1.35 + l_ext * 1.15, 0.0, 0.0)))

func _police_shoot_player(target_pos: Vector3) -> void:
	GameManager.play_sfx("pistol", randf_range(0.88, 0.96), -12.0)
	if randf() < 0.45 and is_instance_valid(GameManager.player):
		if not GameManager.player.is_in_vehicle:
			GameManager.player.take_damage(8.0)
		elif is_instance_valid(GameManager.current_vehicle):
			GameManager.current_vehicle.take_damage(8.0)

	# Visual tracer toward player
	if is_instance_valid(GameManager.main_scene):
		var from_p := global_position + Vector3(0, 1.35, 0)
		var to_p := target_pos + Vector3(randf_range(-0.8, 0.8), 1.0, randf_range(-0.8, 0.8))
		var dist := from_p.distance_to(to_p)
		if dist > 0.5:
			var tracer := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.03, 0.03, minf(dist, 50.0))
			tracer.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(1.0, 0.4, 0.25)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.3, 0.2)
			mat.emission_energy_multiplier = 3.5
			tracer.material_override = mat
			GameManager.main_scene.add_child(tracer)
			tracer.global_position = from_p.lerp(to_p, 0.5)
			tracer.look_at(to_p, Vector3.UP)
			get_tree().create_timer(0.06).timeout.connect(tracer.queue_free)

func take_damage(amount: float, hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if is_dead:
		return false
	health -= amount
	flee_from(global_position - hit_dir * 5.0)
	if is_police:
		GameManager.add_crime(95.0, 2)
	else:
		GameManager.add_crime(50.0, 1)

	if health <= 0.0:
		_die()
		return true
	return false

func _die() -> void:
	is_dead = true
	col_shape.disabled = true
	body_root.rotation_degrees.x = -90.0
	body_root.position.y = 0.25
	# Drop cash reward!
	var reward := randi_range(65, 220) if not is_police else randi_range(120, 300)
	GameManager.add_cash(reward)
	get_tree().create_timer(12.0).timeout.connect(queue_free)

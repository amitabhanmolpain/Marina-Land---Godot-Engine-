extends CharacterBody3D

const GRAVITY := 22.0
static var _next_style_idx: int = 0

var is_police: bool = false
var is_female: bool = false
var forced_gender: String = "" # "", "female", "male"
var is_beach_npc: bool = false
var work_role: String = "" # "", "receptionist", "barista", "mechanic", "dancer", "fighter", "volleyball", "couple", "chat"
var work_anchor: Vector3 = Vector3.ZERO
var chat_face_pos: Vector3 = Vector3.ZERO
var fight_opponent: Node3D = null
var _fight_phase: float = 0.0
var _fight_recoil: float = 0.0
var _fight_sfx_cd: float = 0.0
var volleyball_side: float = -1.0
var volleyball_hit_phase: float = 0.0
var volleyball_court_center: Vector3 = Vector3.ZERO
var volleyball_action: float = 0.0
var volleyball_hit_style: int = 0 # 0 = two-handed bump/dig, 1 = jump overhead set/spike
var _pause_timer: float = 0.0
var hand_partner: Node3D = null
var hand_side: float = 0.0 # +1.0 = partner on right, -1.0 = partner on left
var couple_leader: bool = false
var couple_patrol_a: Vector3 = Vector3.ZERO
var couple_patrol_b: Vector3 = Vector3.ZERO
var couple_dir_to_b: bool = true
var _skeleton: Skeleton3D = null
var _bone_ids: Dictionary = {}
var _custom_rig: Dictionary = {}
var _use_custom_rig: bool = false
var _gait_phase: float = 0.0
var _gait_blend: float = 0.0
var _face_meshes: Array[Dictionary] = []
var _eyelids: Array[MeshInstance3D] = []
var _blink_timer: float = 2.0
var _blink_prog: float = -1.0
var _blink_double: bool = false
var _talk_lip_t: float = 0.0
var _eye_look_t: float = 0.0
var _skin_color_cache: Color = Color(0.88, 0.76, 0.66)
var _walk_shader_mats: Array[ShaderMaterial] = []
var _walk_phase: float = 0.0
var _walk_amp: float = 0.0
var _last_moved_speed: float = 0.0
var _knockdown_timer: float = 0.0
var _hit_stage: int = 0 # 0=none, 1=airborne tumble, 2=bounced/sliding/down, 3=standing up
var _hit_bounced: bool = false
var _hit_spin_x: float = 0.0
var _hit_spin_z: float = 0.0
var _hit_flail_t: float = 0.0
var _hit_from_player: bool = false
var _hit_dir: Vector3 = Vector3.FORWARD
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
	safe_margin = 0.006
	floor_snap_length = 0.45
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

	# 4 verified rigged humanoid bases + unique per-NPC outfit/hair/skin/shoe/scale styling so NO TWO NPCs look alike!
	var female_pool := [
		"res://assets/models/characters/avatar_1.glb",
		"res://assets/models/characters/avatar_3.glb",
		"res://assets/models/characters/avatar_6.glb",
	]
	var model_pool := [
		["res://assets/models/characters/avatar_1.glb", true],
		["res://assets/models/characters/avatar_3.glb", true],
		["res://assets/models/characters/avatar_6.glb", true],
		["res://assets/models/characters/citizen.glb", false],
	]
	var style_idx := _next_style_idx
	_next_style_idx += 1
	var mpath := ""
	if forced_gender == "female":
		mpath = female_pool[style_idx % female_pool.size()]
		is_female = true
	elif forced_gender == "male":
		mpath = "res://assets/models/characters/citizen.glb"
		is_female = false
	else:
		var entry: Array = model_pool[style_idx % model_pool.size()]
		mpath = entry[0]
		is_female = bool(entry[1])
	var height_scale := 0.94 + float((style_idx * 7) % 13) * 0.011
	var glb_ped: Node3D = GameManager.load_glb_runtime(mpath, height_scale, "y", false)
	if glb_ped == null:
		glb_ped = GameManager.load_glb_runtime("res://assets/models/characters/citizen.glb", height_scale, "y", false)
		is_female = false
	if glb_ped != null:
		_apply_unique_npc_style(glb_ped, style_idx)
	_gait_phase = randf_range(0.0, TAU)

	_stroll_speed = randf_range(0.86, 1.48) if is_beach_npc else randf_range(1.02, 1.52)
	_life_timer = randf_range(4.0, 10.0)
	if is_female:
		# Strictly FEMALE names & FEMALE Edge TTS voices (dlg_1, dlg_3, dlg_5, dlg_7, dlg_9, dlg_11)!
		var f_lines := [
			["Elena", "Nothing beats a sunny evening on Ocean Beach! The water looks like pure turquoise glass today.", "res://assets/audio/dialogues/dlg_1.mp3"],
			["Sofia", "Love your suit and hat! Very classic Vice Coast style. You staying at the Ocean View Hotel?", "res://assets/audio/dialogues/dlg_3.mp3"],
			["Maya", "Hey! They are running the Ocean Drive coastal street race today. Press M if you think your ride is fast enough!", "res://assets/audio/dialogues/dlg_5.mp3"],
			["Chloe", "If you need a break, walk right inside Vice Coast Cafe. Their iced espresso will wake you right up!", "res://assets/audio/dialogues/dlg_7.mp3"],
			["Ava", "Look at the waves rolling onto the sand today! Everybody is heading down to the boardwalk and lifeguard tower.", "res://assets/audio/dialogues/dlg_11.mp3"],
		]
		var fl: Array = f_lines[randi() % f_lines.size()]
		citizen_name = fl[0]
		dialogue_text = fl[1]
		dialogue_mp3 = fl[2]
	else:
		# Strictly MALE names & MALE Edge TTS voices (dlg_0, dlg_2, dlg_4, dlg_6, dlg_8, dlg_10)!
		var m_lines := [
			["Marcus", "Yo, check out that red Ferrari parked on Ocean Drive! If I had that kind of cash, I would never leave the beach.", "res://assets/audio/dialogues/dlg_0.mp3"],
			["Devon", "Careful crossing the boulevard, man. People in those Lamborghinis and Porsches drive like they own Vice Coast.", "res://assets/audio/dialogues/dlg_2.mp3"],
			["Carlos", "I just walked past Deacon Hotel and the Colony. Those pastel Art Deco balconies look straight out of a postcard.", "res://assets/audio/dialogues/dlg_4.mp3"],
			["Eric", "Palm trees swaying, warm ocean breeze, zero stress. Best decision I ever made was moving down to Vice Coast.", "res://assets/audio/dialogues/dlg_6.mp3"],
		]
		var ml: Array = m_lines[randi() % m_lines.size()]
		citizen_name = ml[0]
		dialogue_text = ml[1]
		dialogue_mp3 = ml[2]

	if glb_ped != null:
		glb_ped.rotation.y = PI
		glb_ped.position.y = -0.025
		body_root.add_child(glb_ped)
		_skeleton = GameManager.find_skeleton(glb_ped)
		if _skeleton != null:
			for bname in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftEye", "RightEye", "LeftArm", "LeftForeArm", "RightArm", "RightForeArm"]:
				var idx := _skeleton.find_bone(bname)
				if idx != -1:
					_bone_ids[bname] = idx
			_setup_eyelids()
		_collect_face_morph_meshes(glb_ped)
		_blink_timer = randf_range(0.6, 4.2)

		# Realistic active worker & street roles with STRICTLY GENDER-MATCHED Edge TTS voice lines!
		if work_role == "receptionist":
			if is_female:
				citizen_name = "Elena (Hotel Concierge)"
				dialogue_text = "Love your suit and hat! Very classic Vice Coast style. You staying at the Ocean View Hotel?"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_3.mp3"
			else:
				citizen_name = "Roger (Hotel Concierge)"
				dialogue_text = "Welcome to Ocean View Hotel, sir! Step right up to the front desk anytime you want to rest and recharge."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_8.mp3"
		elif work_role == "barista":
			if is_female:
				citizen_name = "Michelle (Coffee Barista)"
				dialogue_text = "Morning! Fresh Vice Coast espresso and Cuban coffee right here at the counter. Step inside and grab a cup!"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_9.mp3"
			else:
				citizen_name = "Eric (Coffee Barista)"
				dialogue_text = "Palm trees swaying, warm ocean breeze, zero stress. Best decision I ever made was moving down to Vice Coast."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_6.mp3"
		elif work_role == "mechanic":
			if is_female:
				citizen_name = "Maya (Exotic Auto Specialist)"
				dialogue_text = "Hey! They are running the Ocean Drive coastal street race today. Press M if you think your ride is fast enough!"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_5.mp3"
			else:
				citizen_name = "Chris (Exotic Auto Specialist)"
				dialogue_text = "Just finished tuning the suspension on the Porsche GT3 RS. Drop by Ocean Drive Garage anytime to collect your showroom bonus!"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_10.mp3"
		elif work_role == "dancer":
			if is_female:
				citizen_name = "Sofia (Beach Performer)"
				dialogue_text = "Look at the waves rolling onto the sand today! Everybody is heading down to the boardwalk and lifeguard tower."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_11.mp3"
			else:
				citizen_name = "Carlos (Beach Performer)"
				dialogue_text = "I just walked past Deacon Hotel and the Colony. Those pastel Art Deco balconies look straight out of a postcard."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_4.mp3"
		elif work_role == "fighter":
			if is_female:
				citizen_name = "Chloe (Ocean Drive Local)"
				dialogue_text = "If you need a break, walk right inside Vice Coast Cafe. Their iced espresso will wake you right up!"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_7.mp3"
			else:
				citizen_name = "Marcus (Ocean Drive Local)"
				dialogue_text = "Careful crossing the boulevard, man. People in those Lamborghinis and Porsches drive like they own Vice Coast."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_2.mp3"
			_fight_phase = randf_range(0.0, TAU)
		elif work_role == "volleyball":
			if is_female:
				var vb_f := [["Elena (Beach Volleyball)", "res://assets/audio/dialogues/dlg_1.mp3"], ["Maya (Beach Volleyball)", "res://assets/audio/dialogues/dlg_5.mp3"], ["Chloe (Beach Volleyball)", "res://assets/audio/dialogues/dlg_7.mp3"], ["Sofia (Beach Volleyball)", "res://assets/audio/dialogues/dlg_3.mp3"]]
				var vpick: Array = vb_f[style_idx % vb_f.size()]
				citizen_name = vpick[0]
				dialogue_mp3 = vpick[1]
				dialogue_text = "Best evening match on Ocean Beach! Watch the serve!"
			else:
				citizen_name = "Devon (Beach Volleyball)"
				dialogue_text = "Careful crossing the boulevard, man. People in those Lamborghinis and Porsches drive like they own Vice Coast."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_2.mp3"
		elif work_role == "couple":
			if is_female:
				citizen_name = "Sofia (Ocean Beach Couple)"
				dialogue_text = "Love your suit and hat! Very classic Vice Coast style. You staying at the Ocean View Hotel?"
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_3.mp3"
			else:
				citizen_name = "Carlos (Ocean Beach Couple)"
				dialogue_text = "I just walked past Deacon Hotel and the Colony. Those pastel Art Deco balconies look straight out of a postcard."
				dialogue_mp3 = "res://assets/audio/dialogues/dlg_4.mp3"
			_stroll_speed = 0.92
		elif work_role == "chat":
			# Keep strictly matched random male/female voice already chosen above!
			pass

		if _skeleton != null:
			var has_mixamo_legs := (
				_skeleton.find_bone("LeftUpLeg") != -1
				or _skeleton.find_bone("mixamorig:LeftUpLeg") != -1
				or _skeleton.find_bone("mixamorig_LeftUpLeg") != -1
			)
			if has_mixamo_legs:
				var walk_path := "res://assets/models/animations/f_walk.glb" if is_female else "res://assets/models/animations/m_walk_swagger.glb"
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
					elif (work_role == "fighter" or work_role == "volleyball") and anim_player.has_animation("Idle"):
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

	left_leg = Node3D.new()
	right_leg = Node3D.new()
	right_arm = Node3D.new()

func _apply_unique_npc_style(root: Node3D, idx: int) -> void:
	# Realistic, cohesive coastal Miami wardrobe palettes (matte linen, denim, navy, khaki, earth tones — zero neon plastic look!)
	var top_palette := [
		Color(0.86, 0.84, 0.80), Color(0.18, 0.28, 0.42), Color(0.68, 0.34, 0.28),
		Color(0.24, 0.36, 0.30), Color(0.76, 0.68, 0.56), Color(0.16, 0.17, 0.20),
		Color(0.32, 0.44, 0.58), Color(0.58, 0.42, 0.34), Color(0.82, 0.72, 0.66),
		Color(0.36, 0.24, 0.28), Color(0.26, 0.48, 0.46), Color(0.64, 0.56, 0.44),
	]
	var bottom_palette := [
		Color(0.15, 0.19, 0.28), Color(0.72, 0.66, 0.56), Color(0.12, 0.13, 0.16),
		Color(0.26, 0.24, 0.22), Color(0.22, 0.34, 0.48), Color(0.46, 0.42, 0.36),
	]
	var shoe_palette := [
		Color(0.86, 0.85, 0.82), Color(0.14, 0.14, 0.16), Color(0.42, 0.26, 0.16),
		Color(0.24, 0.20, 0.18),
	]
	var hair_palette := [
		Color(0.09, 0.07, 0.06), Color(0.28, 0.18, 0.11), Color(0.58, 0.44, 0.26),
		Color(0.38, 0.18, 0.10), Color(0.18, 0.15, 0.13),
	]
	var skin_palette := [
		Color(0.96, 0.88, 0.82), Color(0.88, 0.76, 0.66), Color(0.78, 0.64, 0.52),
		Color(0.66, 0.50, 0.38), Color(0.54, 0.38, 0.28),
	]
	var top_col: Color = top_palette[idx % top_palette.size()]
	var bot_col: Color = bottom_palette[(idx * 3 + 1) % bottom_palette.size()]
	var shoe_col: Color = shoe_palette[(idx * 2 + 1) % shoe_palette.size()]
	var hair_col: Color = hair_palette[(idx * 5) % hair_palette.size()]
	var skin_col: Color = skin_palette[(idx * 2) % skin_palette.size()]
	_skin_color_cache = skin_col
	_tint_npc_materials_rec(root, top_col, bot_col, shoe_col, hair_col, skin_col)

func _tint_npc_materials_rec(node: Node, top_c: Color, bot_c: Color, shoe_c: Color, hair_c: Color, skin_c: Color) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				var mname := mat.resource_name.to_lower()
				var dup: BaseMaterial3D = mat.duplicate()
				if mname.contains("outfit_top"):
					dup.albedo_color = top_c
					dup.roughness = 0.88
					dup.metallic = 0.0
				elif mname.contains("outfit_bottom"):
					dup.albedo_color = bot_c
					dup.roughness = 0.90
					dup.metallic = 0.0
				elif mname.contains("footwear"):
					dup.albedo_color = shoe_c
					dup.roughness = 0.44
					dup.metallic = 0.05
				elif mname.contains("hair") or mname.contains("beard") or mname.contains("headwear"):
					dup.albedo_color = hair_c
					dup.roughness = 0.72
					dup.metallic = 0.0
				elif mname.contains("skin") or mname.contains("body"):
					dup.albedo_color = skin_c
					dup.roughness = 0.56
					dup.metallic = 0.0
				mi.set_surface_override_material(s, dup)
	for c in node.get_children():
		_tint_npc_materials_rec(c, top_c, bot_c, shoe_c, hair_c, skin_c)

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
	if is_beach_npc:
		# Free organic 360-degree wandering across Ocean Beach sand (NEVER one straight line!)
		var ang := randf_range(0.0, TAU)
		walk_dir = Vector3(cos(ang), 0.0, sin(ang)).normalized()
		_dir_timer = randf_range(3.5, 8.5)
		_stroll_speed = randf_range(0.78, 1.48)
		if randf() < 0.28:
			_pause_timer = randf_range(2.0, 4.8)
	else:
		# Varied city strolling with natural angles & pauses so NPCs never march like robots
		if randf() < 0.55:
			var dirs := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
			walk_dir = dirs[randi() % dirs.size()].rotated(Vector3.UP, randf_range(-0.35, 0.35)).normalized()
		else:
			var ang := randf_range(0.0, TAU)
			walk_dir = Vector3(cos(ang), 0.0, sin(ang)).normalized()
		_dir_timer = randf_range(4.5, 11.0)
		_stroll_speed = randf_range(0.95, 1.50)
		if randf() < 0.18:
			_pause_timer = randf_range(1.6, 3.6)

func apply_push(impulse: Vector3, from_player_car: bool = false) -> void:
	if is_dead:
		return
	var strength := impulse.length()
	var h_dir := Vector3(impulse.x, 0.0, impulse.z)
	if h_dir.length() > 0.05:
		_hit_dir = h_dir.normalized()
	else:
		_hit_dir = -global_transform.basis.z
	velocity.x += clampf(impulse.x * 1.45, -13.5, 13.5)
	velocity.z += clampf(impulse.z * 1.45, -13.5, 13.5)
	if strength > 2.2 and _hit_stage == 0:
		# Realistic 3-stage car-hit pedestrian physics: launch & tumble -> ground bounce & slide -> dazed stand-up!
		_hit_stage = 1
		_hit_bounced = false
		_hit_from_player = from_player_car
		_knockdown_timer = 3.2
		_hit_flail_t = 0.0
		velocity.y = clampf(strength * 0.85, 4.6, 7.6)
		_hit_spin_x = -clampf(strength * 0.72, 4.8, 8.2)
		_hit_spin_z = randf_range(-2.6, 2.6)
		# Turn face away from or toward impact naturally
		body_root.rotation.y = atan2(-_hit_dir.x, -_hit_dir.z)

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

	if _hit_stage > 0:
		_knockdown_timer -= delta
		_hit_flail_t += delta
		var fric := 1.4 if _hit_stage == 1 else 5.2
		velocity.x = lerpf(velocity.x, 0.0, fric * delta)
		velocity.z = lerpf(velocity.z, 0.0, fric * delta)
		move_and_slide()
		if anim_player != null and _current_anim != "Idle" and anim_player.has_animation("Idle"):
			anim_player.play("Idle", 0.10)
			_current_anim = "Idle"
		if _hit_stage == 1:
			# Mid-air tumble over the hood with realistic arm/leg flail!
			body_root.rotation.x += _hit_spin_x * delta
			body_root.rotation.z += _hit_spin_z * delta
			body_root.position.y = lerpf(body_root.position.y, 0.45, 10.0 * delta)
			_apply_ragdoll_flail_pose(true)
			if is_on_floor() and _hit_flail_t > 0.16:
				if not _hit_bounced:
					_hit_bounced = true
					velocity.y = 2.5
					_hit_spin_x *= 0.35
					_hit_spin_z *= 0.35
				else:
					_hit_stage = 2
					_knockdown_timer = 1.9
		elif _hit_stage == 2:
			# Flat crumpled slide/rest on pavement with relaxed splayed arms & head turned aside
			body_root.rotation.x = lerp_angle(body_root.rotation.x, -PI * 0.49, 8.5 * delta)
			body_root.rotation.z = lerp_angle(body_root.rotation.z, 0.18, 6.0 * delta)
			body_root.position.y = lerpf(body_root.position.y, 0.24, 9.0 * delta)
			_apply_ragdoll_flail_pose(false)
			if _knockdown_timer <= 0.0:
				_hit_stage = 3
				_knockdown_timer = 0.72
		elif _hit_stage == 3:
			# Dazed push-up & stand-up recovery!
			body_root.rotation.x = lerp_angle(body_root.rotation.x, 0.0, 6.5 * delta)
			body_root.rotation.z = lerp_angle(body_root.rotation.z, 0.0, 6.5 * delta)
			body_root.position.y = lerpf(body_root.position.y, 0.0, 7.5 * delta)
			_set_bone_rest_euler("Spine1", Vector3(0.28 * clampf(_knockdown_timer / 0.72, 0.0, 1.0), 0.0, 0.0))
			if _knockdown_timer <= 0.0:
				_hit_stage = 0
				body_root.rotation.x = 0.0
				body_root.rotation.z = 0.0
				body_root.position.y = 0.0
				flee_from(global_position - _hit_dir * 6.0)
		return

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
		speed = 0.0
		if is_instance_valid(fight_opponent):
			var to_opp := fight_opponent.global_position - global_position
			to_opp.y = 0.0
			if to_opp.length() > 0.1:
				desired_dir = to_opp.normalized()
	elif work_role == "volleyball":
		# Stay grounded on court side facing over the net with gentle lateral shuffle
		var side_z := -volleyball_side
		desired_dir = Vector3(0.0, 0.0, side_z).normalized()
		var t_vb := Time.get_ticks_msec() * 0.001 + volleyball_hit_phase
		var target_x := work_anchor.x + sin(t_vb * 1.35) * 0.72
		var target_z := work_anchor.z + cos(t_vb * 1.05) * 0.36
		var to_slot := Vector3(target_x - global_position.x, 0.0, target_z - global_position.z)
		if to_slot.length() > 0.12:
			speed = clampf(to_slot.length() * 2.2, 0.4, 1.35)
			walk_dir = to_slot.normalized()
		else:
			speed = 0.0
	elif work_role == "couple":
		speed = _stroll_speed
		if couple_leader:
			var target_pt := couple_patrol_b if couple_dir_to_b else couple_patrol_a
			var to_pt := target_pt - global_position
			to_pt.y = 0.0
			if to_pt.length() < 1.2:
				couple_dir_to_b = not couple_dir_to_b
				target_pt = couple_patrol_b if couple_dir_to_b else couple_patrol_a
				to_pt = target_pt - global_position
				to_pt.y = 0.0
			if to_pt.length() > 0.05:
				desired_dir = to_pt.normalized()
				walk_dir = desired_dir
		elif is_instance_valid(hand_partner):
			var p_dir: Vector3 = hand_partner.walk_dir
			p_dir.y = 0.0
			if p_dir.length() < 0.05:
				p_dir = Vector3(1.0, 0.0, 0.0)
			p_dir = p_dir.normalized()
			var p_right := p_dir.cross(Vector3.UP).normalized()
			# Stay tightly beside partner so inner arms actually clasp hands!
			var offset_sign: float = -hand_side
			var target_pos := hand_partner.global_position + p_right * (offset_sign * 0.56)
			var to_partner_slot := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
			if to_partner_slot.length() > 0.05:
				var follow_dir := to_partner_slot.normalized()
				speed = clampf(hand_partner._stroll_speed + to_partner_slot.length() * 2.6, 0.35, 2.4)
				walk_dir = p_dir
				desired_dir = follow_dir.lerp(p_dir, 0.52).normalized()
			else:
				speed = hand_partner._stroll_speed
				desired_dir = p_dir
				walk_dir = p_dir
	elif work_role == "chat":
		speed = 0.0
		var to_c := chat_face_pos - global_position
		to_c.y = 0.0
		if to_c.length() > 0.1:
			desired_dir = to_c.normalized()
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
		# Natural varied strolling with random directions & occasional scenic pauses (zero conga-line marching!)
		if _pause_timer > 0.0:
			_pause_timer -= delta
			speed = 0.0
			if is_beach_npc:
				desired_dir = Vector3(0.0, 0.0, 1.0) # Glance peacefully out toward the ocean waves!
		else:
			speed = _stroll_speed
			_dir_timer -= delta
			if _dir_timer <= 0.0:
				_pick_new_walk_dir()

		if is_beach_npc:
			# Roam freely across ALL of Ocean Beach sand (never pull beachgoers back onto the city avenue!)
			if global_position.x < -60.0 or global_position.x > 114.0 or global_position.z < 146.0 or global_position.z > 211.0:
				var rand_beach_pt := Vector3(randf_range(-46.0, 98.0), 0.0, randf_range(154.0, 204.0))
				desired_dir = (rand_beach_pt - global_position)
				desired_dir.y = 0.0
				desired_dir = desired_dir.normalized()
				walk_dir = desired_dir
				_pause_timer = 0.0
				_dir_timer = randf_range(4.0, 8.0)
		else:
			if global_position.x < -55.0 or global_position.x > 107.0 or global_position.z < -55.0 or global_position.z > 138.0:
				var rand_city_pt := Vector3(randf_range(-28.0, 74.0), 0.0, randf_range(-24.0, 82.0))
				desired_dir = (rand_city_pt - global_position)
				desired_dir.y = 0.0
				desired_dir = desired_dir.normalized()
				walk_dir = desired_dir
				_dir_timer = randf_range(5.0, 10.0)

	# Real obstacle avoidance raycast + NPC-to-NPC physical separation so nobody clips or slides into obstacles!
	var sep_vec := Vector3.ZERO
	if speed > 0.2 and desired_dir.length() > 0.1 and work_role != "couple" and work_role != "volleyball":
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

	# Smooth heading rotation & exact 1:1 stride-locked animation sync (zero foot skating or jerky turns!)
	var actual_disp := Vector2(global_position.x - _prev_pos.x, global_position.z - _prev_pos.z)
	var moved_speed := actual_disp.length() / maxf(delta, 0.001)
	if moved_speed > 0.22 and work_role != "volleyball":
		var move_rot := atan2(-actual_disp.x, -actual_disp.y)
		if work_role == "couple" and walk_dir.length() > 0.1:
			move_rot = atan2(-walk_dir.x, -walk_dir.z)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, move_rot, 6.5 * delta)
	elif desired_dir.length() > 0.1:
		var target_rot := atan2(-desired_dir.x, -desired_dir.z)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, target_rot, 6.0 * delta)

	if anim_player != null:
		var wanted := "Idle"
		if work_role == "fighter" or work_role == "volleyball":
			wanted = "Idle"
		elif _talk_timer > 0.0 or _life_state == "chat" or work_role == "receptionist" or work_role == "chat":
			wanted = "Talk"
		elif work_role == "dancer":
			wanted = "Dance"
		elif (work_role == "barista" or (work_role == "mechanic" and moved_speed < 0.22)):
			wanted = "Work"
		elif moved_speed > 3.6 and anim_player.has_animation("Run"):
			wanted = "Run"
			anim_player.speed_scale = clampf(moved_speed / 4.2, 0.85, 1.35)
		elif moved_speed > 0.22 and anim_player.has_animation("Walk"):
			wanted = "Walk"
			anim_player.speed_scale = clampf(moved_speed / (1.05 if is_female else 1.22), 0.72, 1.32)
		else:
			anim_player.speed_scale = 1.0
		if wanted != _current_anim and anim_player.has_animation(wanted):
			anim_player.play(wanted, 0.24)
			_current_anim = wanted
		# Store displacement speed so _process layers crisp arm-swing right after AnimationPlayer evaluates!
		_last_moved_speed = moved_speed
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

func _apply_ragdoll_flail_pose(airborne: bool) -> void:
	if _skeleton == null:
		return
	if airborne:
		var fl := sin(_hit_flail_t * 16.0)
		_set_bone_rest_euler("LeftArm", Vector3(-1.35 + fl * 0.55, 0.2, 0.78))
		_set_bone_rest_euler("RightArm", Vector3(-1.25 - fl * 0.55, -0.2, -0.78))
		_set_bone_rest_euler("LeftForeArm", Vector3(-0.45 - absf(fl) * 0.45, 0.0, 0.0))
		_set_bone_rest_euler("RightForeArm", Vector3(-0.45 - absf(fl) * 0.45, 0.0, 0.0))
		_set_bone_rest_euler("Spine1", Vector3(-0.22, fl * 0.25, 0.0))
		_set_bone_rest_euler("Head", Vector3(-0.32, fl * 0.35, 0.0))
	else:
		# Relaxed crumpled ground pose (arms splayed, head turned to the side)
		_set_bone_rest_euler("LeftArm", Vector3(-0.35, 0.15, 1.05))
		_set_bone_rest_euler("RightArm", Vector3(-0.55, -0.15, -0.82))
		_set_bone_rest_euler("LeftForeArm", Vector3(-0.55, 0.0, 0.0))
		_set_bone_rest_euler("RightForeArm", Vector3(-0.78, 0.0, 0.0))
		_set_bone_rest_euler("Spine1", Vector3(0.08, 0.0, 0.12))
		_set_bone_rest_euler("Head", Vector3(0.12, 0.48, 0.18))
	# Shocked open-mouth expression on impact!
	for fm in _face_meshes:
		var mi: MeshInstance3D = fm["mi"]
		var oi: int = fm["open"]
		if is_instance_valid(mi) and oi != -1:
			mi.set_blend_shape_value(oi, 0.85 if airborne else 0.22)

func _process(delta: float) -> void:
	if is_dead:
		return
	if _hit_stage == 1 or _hit_stage == 2:
		_apply_ragdoll_flail_pose(_hit_stage == 1)
		return
	if _hit_stage > 0:
		return
	_update_facial_animation(delta)
	if work_role == "fighter":
		_animate_street_fight(delta)
		return
	if work_role == "volleyball":
		_animate_volleyball(delta)
		return
	if work_role == "couple" and is_instance_valid(hand_partner):
		_apply_holding_hands(delta, _last_moved_speed)
		return
	_apply_natural_arm_swing(delta, _last_moved_speed)

func _collect_face_morph_meshes(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mi: MeshInstance3D = node
		var m_open := mi.find_blend_shape_by_name("mouthOpen")
		var m_smile := mi.find_blend_shape_by_name("mouthSmile")
		if m_open != -1 or m_smile != -1:
			_face_meshes.append({
				"mi": mi,
				"open": m_open,
				"smile": m_smile,
			})
	for c in node.get_children():
		_collect_face_morph_meshes(c)

func _setup_eyelids() -> void:
	if _skeleton == null:
		return
	var lid_mat := StandardMaterial3D.new()
	lid_mat.albedo_color = _skin_color_cache.darkened(0.08)
	lid_mat.roughness = 0.62
	for eye_bone in ["LeftEye", "RightEye"]:
		if not _bone_ids.has(eye_bone):
			continue
		var attach := BoneAttachment3D.new()
		attach.bone_name = eye_bone
		_skeleton.add_child(attach)
		var lid := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.0155
		sm.height = 0.031
		lid.mesh = sm
		lid.position = Vector3(0.0, 0.012, 0.008)
		lid.scale = Vector3(1.18, 0.01, 0.78)
		lid.visible = false
		lid.material_override = lid_mat
		attach.add_child(lid)
		_eyelids.append(lid)

func _update_facial_animation(delta: float) -> void:
	# 1. Natural random eye blinking (140ms close->open + occasional double-blink!)
	_blink_timer -= delta
	if _blink_prog < 0.0 and _blink_timer <= 0.0:
		_blink_prog = 0.0
		_blink_double = (randf() < 0.22)
	var blink_amt := 0.0
	if _blink_prog >= 0.0:
		_blink_prog += delta
		var dur := 0.14
		if _blink_prog < dur:
			var u := _blink_prog / dur
			blink_amt = sin(u * PI)
		else:
			_blink_prog = -1.0
			if _blink_double:
				_blink_double = false
				_blink_timer = 0.11
			else:
				_blink_timer = randf_range(2.4, 5.6)
	for lid in _eyelids:
		if is_instance_valid(lid):
			var closed := blink_amt > 0.04
			lid.visible = closed
			if closed:
				lid.scale.y = clampf(blink_amt * 1.15, 0.05, 1.18)
				lid.position.y = lerpf(0.013, 0.0, blink_amt)

	# 2. Subtle natural eye glance micro-movements
	_eye_look_t += delta
	var eye_yaw := sin(_eye_look_t * 0.65) * 0.06 + sin(_eye_look_t * 1.7) * 0.025
	var eye_pitch := sin(_eye_look_t * 0.45 + 1.1) * 0.03
	_set_bone_rest_euler("LeftEye", Vector3(eye_pitch, eye_yaw, 0.0))
	_set_bone_rest_euler("RightEye", Vector3(eye_pitch, eye_yaw, 0.0))

	# 3. Lip-sync mouthOpen / mouthSmile blend shapes + conversational head nods while speaking!
	var is_speaking := (_talk_timer > 0.0 or work_role == "receptionist")
	var target_open := 0.0
	var target_smile := 0.08
	if is_speaking:
		_talk_lip_t += delta * 11.5
		var syllables := 0.5 + 0.5 * sin(_talk_lip_t) * cos(_talk_lip_t * 0.43)
		var env := 0.55 + 0.45 * sin(_talk_lip_t * 0.24)
		target_open = clampf(syllables * env * 0.92, 0.04, 0.92)
		target_smile = 0.28 + 0.18 * sin(_talk_lip_t * 0.19)
		# Conversational head nods & natural slight tilt while speaking
		var nod_x := sin(_talk_lip_t * 0.34) * 0.08
		var tilt_z := sin(_talk_lip_t * 0.21) * 0.06
		var turn_y := sin(_talk_lip_t * 0.16) * 0.09
		_set_bone_rest_euler("Head", Vector3(nod_x, turn_y, tilt_z))
		_set_bone_rest_euler("Neck", Vector3(nod_x * 0.4, turn_y * 0.35, tilt_z * 0.3))
	elif work_role == "couple" or work_role == "dancer" or work_role == "volleyball":
		target_smile = 0.42
	elif work_role == "fighter":
		target_open = 0.35 * maxf(0.0, sin(_fight_phase))
		target_smile = 0.0

	for fm in _face_meshes:
		var mi: MeshInstance3D = fm["mi"]
		if not is_instance_valid(mi):
			continue
		var oi: int = fm["open"]
		var si: int = fm["smile"]
		if oi != -1:
			var cur_o := mi.get_blend_shape_value(oi)
			mi.set_blend_shape_value(oi, clampf(lerpf(cur_o, target_open, 18.0 * delta), 0.0, 1.0))
		if si != -1:
			var cur_s := mi.get_blend_shape_value(si)
			mi.set_blend_shape_value(si, clampf(lerpf(cur_s, target_smile, 8.0 * delta), 0.0, 1.0))

func _set_bone_rest_euler(bname: String, euler: Vector3) -> void:
	if _skeleton == null or not _bone_ids.has(bname):
		return
	var idx: int = _bone_ids[bname]
	var base_q := _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
	_skeleton.set_bone_pose_rotation(idx, (base_q * Quaternion.from_euler(euler)).normalized())

func _apply_holding_hands(delta: float, moved_speed: float) -> void:
	if _skeleton == null or _talk_timer > 0.0:
		return
	var swing_amp := clampf(moved_speed / 1.15, 0.0, 1.0)
	_gait_phase += delta * clampf(moved_speed * 5.0, 3.6, 8.0)
	var s := sin(_gait_phase) * 0.36 * swing_amp
	# Outer arm swings naturally while inner arm reaches slightly across to hold partner's hand!
	if hand_side > 0.0:
		# Partner is on our RIGHT -> hold RIGHT arm slightly forward/inward, swing LEFT arm freely
		_set_bone_rest_euler("LeftArm", Vector3(s, 0.0, -0.06))
		_set_bone_rest_euler("LeftForeArm", Vector3(-0.20 - maxf(0.0, -sin(_gait_phase)) * 0.28 * swing_amp, 0.0, 0.0))
		_set_bone_rest_euler("RightArm", Vector3(-0.34 + sin(_gait_phase) * 0.06, -0.18, -0.44))
		_set_bone_rest_euler("RightForeArm", Vector3(-0.36, -0.12, 0.0))
	else:
		# Partner is on our LEFT -> hold LEFT arm slightly forward/inward, swing RIGHT arm freely
		_set_bone_rest_euler("RightArm", Vector3(-s, 0.0, 0.06))
		_set_bone_rest_euler("RightForeArm", Vector3(-0.20 - maxf(0.0, sin(_gait_phase)) * 0.28 * swing_amp, 0.0, 0.0))
		_set_bone_rest_euler("LeftArm", Vector3(-0.34 + sin(_gait_phase) * 0.06, 0.18, 0.44))
		_set_bone_rest_euler("LeftForeArm", Vector3(-0.36, 0.12, 0.0))

func _animate_volleyball(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	volleyball_action = maxf(0.0, volleyball_action - delta * 2.15)
	var hit := sin(clampf(volleyball_action, 0.0, 1.0) * PI)
	var jump_h := 0.0
	if volleyball_action > 0.0:
		if volleyball_hit_style == 1:
			# Athletic jump & overhead two-handed set/spike!
			jump_h = hit * 0.52
		else:
			# Low crouched forearm bump/dig bouncing upward!
			jump_h = -0.05 * (1.0 - hit) + hit * 0.14
	else:
		# Energetic ready crouch bounce waiting for the ball
		jump_h = absf(sin((t + volleyball_hit_phase) * 4.8)) * 0.06
	body_root.position.y = lerpf(body_root.position.y, jump_h, 16.0 * delta)
	if _skeleton == null:
		return
	if volleyball_hit_style == 1 and volleyball_action > 0.0:
		# Overhead set / spike: both hands thrown straight above the head right into the ball!
		var arm_up := lerpf(-0.90, -2.42, hit)
		var elbow := lerpf(-0.85, -0.20, hit)
		_set_bone_rest_euler("Spine1", Vector3(lerpf(0.12, -0.10, hit), 0.0, 0.0))
		_set_bone_rest_euler("LeftArm", Vector3(arm_up, -0.14, 0.18))
		_set_bone_rest_euler("RightArm", Vector3(arm_up, 0.14, -0.18))
		_set_bone_rest_euler("LeftForeArm", Vector3(elbow, 0.0, 0.0))
		_set_bone_rest_euler("RightForeArm", Vector3(elbow, 0.0, 0.0))
	else:
		# Classic two-handed volleyball bump/dig: arms clasped together out front sweeping upward!
		var arm_fwd := lerpf(-0.88, -1.52, hit)
		var elbow_b := lerpf(-0.34, -0.12, hit)
		_set_bone_rest_euler("Spine1", Vector3(lerpf(0.22, 0.04, hit), 0.0, 0.0))
		_set_bone_rest_euler("LeftArm", Vector3(arm_fwd, -0.18, 0.28))
		_set_bone_rest_euler("RightArm", Vector3(arm_fwd, 0.18, -0.28))
		_set_bone_rest_euler("LeftForeArm", Vector3(elbow_b, 0.0, 0.0))
		_set_bone_rest_euler("RightForeArm", Vector3(elbow_b, 0.0, 0.0))

func _apply_natural_arm_swing(delta: float, moved_speed: float) -> void:
	if _skeleton == null or work_role == "dancer" or work_role == "receptionist" or work_role == "barista" or work_role == "chat" or _talk_timer > 0.0:
		return
	var swing_amp := clampf(moved_speed / 1.35, 0.0, 1.15)
	if swing_amp < 0.08:
		return
	_gait_phase += delta * clampf(moved_speed * 5.2, 3.8, 9.5)
	var s := sin(_gait_phase) * 0.44 * swing_amp
	# Natural hip/shoulder counter-twist during walking so stride feels fluid and grounded!
	_set_bone_rest_euler("Spine", Vector3(0.03 * swing_amp, -s * 0.14, 0.0))
	_set_bone_rest_euler("Spine1", Vector3(0.02 * swing_amp, -s * 0.12, 0.0))
	if _bone_ids.has("LeftArm"):
		var li: int = _bone_ids["LeftArm"]
		var base_l := _skeleton.get_bone_rest(li).basis.get_rotation_quaternion().normalized()
		_skeleton.set_bone_pose_rotation(li, (base_l * Quaternion.from_euler(Vector3(s, 0.0, -0.06))).normalized())
	if _bone_ids.has("RightArm"):
		var ri: int = _bone_ids["RightArm"]
		var base_r := _skeleton.get_bone_rest(ri).basis.get_rotation_quaternion().normalized()
		_skeleton.set_bone_pose_rotation(ri, (base_r * Quaternion.from_euler(Vector3(-s, 0.0, 0.06))).normalized())
	if _bone_ids.has("LeftForeArm"):
		var lfi: int = _bone_ids["LeftForeArm"]
		var base_lf := _skeleton.get_bone_rest(lfi).basis.get_rotation_quaternion().normalized()
		var bend_l := -0.22 - maxf(0.0, -sin(_gait_phase)) * 0.34 * swing_amp
		_skeleton.set_bone_pose_rotation(lfi, (base_lf * Quaternion.from_euler(Vector3(bend_l, 0.0, 0.0))).normalized())
	if _bone_ids.has("RightForeArm"):
		var rfi: int = _bone_ids["RightForeArm"]
		var base_rf := _skeleton.get_bone_rest(rfi).basis.get_rotation_quaternion().normalized()
		var bend_r := -0.22 - maxf(0.0, sin(_gait_phase)) * 0.34 * swing_amp
		_skeleton.set_bone_pose_rotation(rfi, (base_rf * Quaternion.from_euler(Vector3(bend_r, 0.0, 0.0))).normalized())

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
	var prev_sin := sin(_fight_phase)
	_fight_phase += delta * 5.8
	_fight_sfx_cd = maxf(0.0, _fight_sfx_cd - delta)
	_fight_recoil = lerpf(_fight_recoil, 0.0, 8.5 * delta)
	var punch_cycle := sin(_fight_phase)
	# Detect punch peak to trigger opponent recoil & soft close-range thud SFX
	if absf(prev_sin) < 0.92 and absf(punch_cycle) >= 0.92:
		if is_instance_valid(fight_opponent):
			fight_opponent._fight_recoil = 1.0
	var bob := absf(sin(_fight_phase * 2.0)) * 0.06
	body_root.position.y = bob
	# Slight forward/back bobbing lunge in local facing direction
	var lunge := absf(punch_cycle) * 0.16 - _fight_recoil * 0.12
	body_root.position.z = -lunge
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
	var r_punch := maxf(0.0, punch_cycle)
	var l_punch := maxf(0.0, -punch_cycle)
	var twist := punch_cycle * 0.36
	var lean_x := 0.14 - _fight_recoil * 0.22
	_set_bone_rest_euler("Spine1", Vector3(lean_x, twist, 0.0))
	_set_bone_rest_euler("RightArm", Vector3(-1.05 - r_punch * 0.62, 0.20, 0.22))
	_set_bone_rest_euler("RightForeArm", Vector3(-1.38 + r_punch * 1.18, 0.0, 0.0))
	_set_bone_rest_euler("LeftArm", Vector3(-1.05 - l_punch * 0.62, -0.20, -0.22))
	_set_bone_rest_euler("LeftForeArm", Vector3(-1.38 + l_punch * 1.18, 0.0, 0.0))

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

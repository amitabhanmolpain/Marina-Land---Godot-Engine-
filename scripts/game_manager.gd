extends Node

signal cash_changed(new_cash: int)
signal wanted_changed(stars: int, flashing: bool)
@warning_ignore("unused_signal")
signal health_changed(health: float, armor: float, stamina: float)
@warning_ignore("unused_signal")
signal weapon_changed(weapon_data: Dictionary, ammo_in_mag: int, reserve_ammo: int)
signal notification_pushed(title: String, subtitle: String, color: Color)
@warning_ignore("unused_signal")
signal vehicle_entered(vehicle: Node3D)
@warning_ignore("unused_signal")
signal vehicle_exited()
signal player_wasted()
signal player_respawned()
signal district_changed(district_name: String)
signal mission_updated(active: bool, title: String, objective: String, progress: String)
@warning_ignore("unused_signal")
signal hitmarker_triggered(is_kill: bool)
signal dialogue_shown(speaker: String, text: String, duration: float)

var cash: int = 5000
var wanted_stars: int = 0
var wanted_heat: float = 0.0
var wanted_cooldown: float = 0.0
var police_saw_player_timer: float = 0.0
var is_wasted: bool = false

var player: CharacterBody3D = null
var current_vehicle: CharacterBody3D = null
var city_world: Node3D = null
var main_scene: Node3D = null

var time_of_day: float = 18.5  # Iconic GTA Vice City Evening (6:30 PM) — vibrant pink/gold/purple sunset!
var time_scale: float = 0.0   # Locked to Vice City evening
var current_district: String = "OCEAN DRIVE — MARINA LAND"
var interactable_spots: Array[Dictionary] = []
var selected_starter_car: String = "super"
var start_in_race_mode: bool = false
var _tex_cache: Dictionary = {}
var _normal_cache: Dictionary = {}
var _glb_cache: Dictionary = {}

func load_texture_runtime(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img == null:
		return null
	if not res_path.to_lower().ends_with(".hdr"):
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex

func load_normal_runtime(res_path: String, strength: float = 2.0) -> Texture2D:
	var key := "%s|%.2f" % [res_path, strength]
	if _normal_cache.has(key):
		return _normal_cache[key]
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img == null:
		return null
	img.resize(mini(img.get_width(), 512), mini(img.get_height(), 512), Image.INTERPOLATE_BILINEAR)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_normal_cache[key] = tex
	return tex

func load_glb_runtime(res_path: String, target_size: float = 1.0, fit_axis: String = "y", auto_scale: bool = true) -> Node3D:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null

	# Parse each GLB once and cache an immutable PackedScene (never reuse mutable GLTFState across instances!)
	var scene_root: Node = null
	if _glb_cache.has(res_path):
		var cached_ps: PackedScene = _glb_cache[res_path]
		scene_root = cached_ps.instantiate()
	else:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(abs_path, state)
		if err != OK:
			return null
		var template := doc.generate_scene(state)
		if template == null:
			return null
		# Ensure all animations loop cleanly before packing
		var ap_t := find_animation_player(template)
		if ap_t != null:
			for anim_name in ap_t.get_animation_list():
				var anim := ap_t.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		_set_owner_recursive(template, template)
		var ps := PackedScene.new()
		if ps.pack(template) == OK:
			_glb_cache[res_path] = ps
			scene_root = ps.instantiate()
			template.queue_free()
		else:
			scene_root = template

	if scene_root == null:
		return null

	var holder := Node3D.new()
	holder.add_child(scene_root)

	if auto_scale:
		var bounds := _compute_aabb(scene_root, Transform3D.IDENTITY)
		if bounds.size.length() > 0.001:
			var ref_dim := bounds.size.y
			if fit_axis == "max_xz":
				ref_dim = maxf(bounds.size.x, bounds.size.z)
			elif fit_axis == "z":
				ref_dim = bounds.size.z
			if ref_dim > 0.001:
				var s := target_size / ref_dim
				scene_root.scale = Vector3(s, s, s)
				var center := bounds.position + bounds.size * 0.5
				scene_root.position = Vector3(-center.x * s, -bounds.position.y * s, -center.z * s)
	elif absf(target_size - 1.0) > 0.001:
		scene_root.scale = Vector3(target_size, target_size, target_size)

	return holder

func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_set_owner_recursive(c, owner_node)

func find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for c in root.get_children():
		var found := find_animation_player(c)
		if found != null:
			return found
	return null

func find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for c in root.get_children():
		var found := find_skeleton(c)
		if found != null:
			return found
	return null

func attach_external_animations(character_root: Node3D, anim_map: Dictionary) -> AnimationPlayer:
	var skel := find_skeleton(character_root)
	if skel == null:
		return find_animation_player(character_root)

	# Remove any old built-in AnimationPlayer so it doesn't fight our retargeted Walk/Run animations!
	var old_ap := find_animation_player(character_root)
	if old_ap != null:
		old_ap.stop()
		old_ap.queue_free()

	var ap := AnimationPlayer.new()
	ap.name = "RetargetedAnimPlayer"
	character_root.add_child(ap)
	var skel_path := str(character_root.get_path_to(skel))
	var lib := AnimationLibrary.new()

	# Build a lookup map from clean bone name (no mixamorig:/mixamorig_ prefix) -> actual Skeleton3D bone name
	var bone_lookup: Dictionary = {}
	for b_idx in range(skel.get_bone_count()):
		var bname := skel.get_bone_name(b_idx)
		var clean := bname.replace("mixamorig:", "").replace("mixamorig_", "")
		bone_lookup[clean] = bname

	for anim_key in anim_map:
		var glb_path: String = anim_map[anim_key]
		var src_node := load_glb_runtime(glb_path, 1.0, "y", false)
		if src_node == null:
			continue
		var src_ap := find_animation_player(src_node)
		if src_ap == null or src_ap.get_animation_list().is_empty():
			src_node.queue_free()
			continue
		var src_anim_name: String = src_ap.get_animation_list()[0]
		var anim: Animation = src_ap.get_animation(src_anim_name).duplicate()
		anim.loop_mode = Animation.LOOP_LINEAR

		for t_idx in range(anim.get_track_count()):
			var tp := str(anim.track_get_path(t_idx))
			var bone := ""
			var colon := tp.find(":")
			if colon != -1:
				bone = tp.substr(colon + 1)
			else:
				bone = tp.get_file()
			var clean_bone := bone.replace("mixamorig:", "").replace("mixamorig_", "")
			var ttype := anim.track_get_type(t_idx)

			if not bone_lookup.has(clean_bone):
				anim.track_set_enabled(t_idx, false)
				continue

			var target_bone: String = bone_lookup[clean_bone]
			if ttype == Animation.TYPE_ROTATION_3D:
				anim.track_set_path(t_idx, NodePath(skel_path + ":" + target_bone))
			else:
				anim.track_set_enabled(t_idx, false)

		lib.add_animation(anim_key, anim)
		src_node.queue_free()

	ap.add_animation_library("", lib)
	return ap

func _compute_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * node.transform
	var result := AABB()
	var has_any := false
	if node is MeshInstance3D and node.mesh != null:
		result = xform * node.mesh.get_aabb()
		has_any = true
	for child in node.get_children():
		var ca := _compute_aabb(child, xform)
		if ca.size.length() > 0.0001:
			if has_any:
				result = result.merge(ca)
			else:
				result = ca
				has_any = true
	return result

# Mission state
var mission_active: bool = false
var mission_type: String = ""
var mission_title: String = ""
var mission_objective: String = ""
var mission_checkpoints: Array[Vector3] = []
var mission_checkpoint_index: int = 0
var mission_timer: float = 0.0
var mission_marker_node: Node3D = null

# Procedural audio players
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _sfx_streams: Dictionary = {}
var _engine_loop_wav: AudioStreamWAV = null
var _engine_streams: Dictionary = {}
var _passby_wav: AudioStreamWAV = null
var _ocean_loop_wav: AudioStreamWAV = null
var _music_player: AudioStreamPlayer = null
var _dialogue_player: AudioStreamPlayer = null

func _ready() -> void:
	_setup_input_actions()
	_setup_procedural_audio()

func _setup_input_actions() -> void:
	var actions := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"crouch": [KEY_C, KEY_CTRL],
		"interact": [KEY_F],
		"talk": [KEY_E],
		"reload": [KEY_R],
		"horn": [KEY_H],
		"mission_toggle": [KEY_M],
		"skip_time": [KEY_T],
	}
	for action_name in actions:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in actions[action_name]:
			var ev := InputEventKey.new()
			ev.keycode = keycode
			InputMap.action_add_event(action_name, ev)

func _load_wav_runtime(res_path: String, loop: bool = false) -> AudioStreamWAV:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var wav := AudioStreamWAV.load_from_file(abs_path)
	if wav != null and loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch := 2 if wav.stereo else 1
		var total_frames := int(wav.data.size() / maxi(bytes_per_sample * ch, 1))
		wav.loop_begin = 0
		wav.loop_end = total_frames
	return wav

func _setup_procedural_audio() -> void:
	for i in range(8):
		var asp := AudioStreamPlayer.new()
		asp.volume_db = -8.0
		add_child(asp)
		_sfx_players.append(asp)
	# Real Godot 4 Demo Vehicle WAV Sound Effects
	var honk1 := _load_wav_runtime("res://assets/audio/sfx/honk_1.wav", false)
	var honk2 := _load_wav_runtime("res://assets/audio/sfx/honk_2.wav", false)
	var imp1 := _load_wav_runtime("res://assets/audio/sfx/impact_1.wav", false)
	var imp2 := _load_wav_runtime("res://assets/audio/sfx/impact_2.wav", false)
	_sfx_streams["horn"] = honk1 if honk1 != null else _make_tone_chirp(0.32, 340.0, 335.0, 0.55)
	_sfx_streams["horn_alt"] = honk2 if honk2 != null else _sfx_streams["horn"]
	_sfx_streams["impact"] = imp1 if imp1 != null else _make_noise_burst(0.18, 120.0, 40.0, 0.7)
	_sfx_streams["impact_heavy"] = imp2 if imp2 != null else _sfx_streams["impact"]
	# Clean Foley & UI Interaction SFX
	_sfx_streams["step_concrete"] = _make_noise_burst(0.065, 190.0, 75.0, 0.28)
	_sfx_streams["step_sand"] = _make_noise_burst(0.095, 420.0, 180.0, 0.18)
	_sfx_streams["jump"] = _make_noise_burst(0.11, 140.0, 65.0, 0.35)
	_sfx_streams["car_door"] = _make_noise_burst(0.16, 155.0, 48.0, 0.55)
	_sfx_streams["cash"] = _make_tone_chirp(0.18, 880.0, 1320.0, 0.42)
	_sfx_streams["checkpoint"] = _make_tone_chirp(0.24, 520.0, 1040.0, 0.48)
	_sfx_streams["wasted"] = _make_tone_chirp(0.8, 180.0, 62.0, 0.65)
	# Distinct Supercar Engine Loops (Ferrari flat-plane V8, Lamborghini V12, Porsche flat-6) + Pass-by Whoosh!
	var eng_real := _load_wav_runtime("res://assets/audio/sfx/engine.wav", true)
	_engine_loop_wav = eng_real if eng_real != null else _make_engine_loop_wav()
	# Use the clean real recorded engine.wav across all 3 cars with distinct pitch/EQ/gear profiles (no ugly synth loops!)
	_engine_streams["super"] = _engine_loop_wav
	_engine_streams["super_hi"] = _engine_loop_wav
	_engine_streams["race"] = _engine_loop_wav
	_engine_streams["race_hi"] = _engine_loop_wav
	_engine_streams["porsche"] = _engine_loop_wav
	_engine_streams["porsche_hi"] = _engine_loop_wav
	_engine_streams["startup_super"] = _load_wav_runtime("res://assets/audio/sfx/engine.wav", false)
	_engine_streams["startup_race"] = _load_wav_runtime("res://assets/audio/sfx/engine.wav", false)
	_engine_streams["startup_porsche"] = _load_wav_runtime("res://assets/audio/sfx/engine.wav", false)
	_engine_streams["road_roll"] = _load_wav_runtime("res://assets/audio/sfx/passby_whoosh.wav", true)
	_passby_wav = _load_wav_runtime("res://assets/audio/sfx/passby_whoosh.wav", false)
	_ocean_loop_wav = _make_ocean_surf_wav()
	_dialogue_player = AudioStreamPlayer.new()
	_dialogue_player.volume_db = -1.0
	add_child(_dialogue_player)
	# Lush Vice City sunset chillwave background music loop!
	var bg_wav := _load_wav_runtime("res://assets/audio/music/marina_land_bg.wav", true)
	if bg_wav != null:
		_music_player = AudioStreamPlayer.new()
		_music_player.stream = bg_wav
		_music_player.volume_db = -14.5
		add_child(_music_player)
		_music_player.play()

func get_ocean_loop_stream() -> AudioStreamWAV:
	return _ocean_loop_wav

func get_car_engine_stream(vtype: String) -> AudioStreamWAV:
	if _engine_streams.has(vtype):
		return _engine_streams[vtype]
	return _engine_loop_wav

func get_passby_stream() -> AudioStreamWAV:
	return _passby_wav

func _make_ocean_surf_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 6.0
	var sample_count := int(duration * mix_rate)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		# Gentle rolling surf envelope (two layered swells so the 6s loop is seamless)
		var env := 0.42 + 0.38 * sin(TAU * t / duration) + 0.20 * sin(TAU * 2.0 * t / duration + 1.1)
		var white := randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.06)
		lp2 = lerpf(lp2, lp1, 0.14)
		var s16 := int(clampf(lp2 * env * 1.65, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = sample_count
	wav.data = data
	return wav

func play_dialogue(speaker: String, text: String, mp3_res_path: String) -> void:
	var duration := 4.8
	var abs_path := ProjectSettings.globalize_path(mp3_res_path)
	if FileAccess.file_exists(abs_path) and _dialogue_player != null:
		var mp3 := AudioStreamMP3.load_from_file(abs_path)
		if mp3 != null:
			_dialogue_player.stream = mp3
			_dialogue_player.play()
			duration = maxf(mp3.get_length() + 0.5, 3.5)
	dialogue_shown.emit(speaker, text, duration)

func get_engine_loop_stream() -> AudioStreamWAV:
	return _engine_loop_wav

func get_car_engine_pair(vtype: String) -> Dictionary:
	var lo: AudioStreamWAV = _engine_streams.get(vtype, _engine_loop_wav)
	var hi: AudioStreamWAV = _engine_streams.get(vtype + "_hi", lo)
	return {"low": lo, "high": hi}

func get_car_startup_stream(vtype: String) -> AudioStreamWAV:
	return _engine_streams.get("startup_" + vtype, null)

func get_road_roll_stream() -> AudioStreamWAV:
	return _engine_streams.get("road_roll", null)

func _make_engine_loop_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var base_freq := 55.0 # Smooth seamless V8 fundamental
	var cycles := 22
	var sample_count := int((float(cycles) / base_freq) * mix_rate)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var p := TAU * base_freq * t
		# Rich multi-harmonic V8 engine rumble (perfectly periodic so zero loop click!)
		var s := sin(p) * 0.42 + sin(p * 2.0) * 0.30 + sin(p * 3.0) * 0.16 + sin(p * 4.0) * 0.08 + sin(p * 6.0) * 0.04
		var s16 := int(clampf(s * 0.72, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = sample_count
	wav.data = data
	return wav

func _make_noise_burst(duration: float, start_freq: float, end_freq: float, gain: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration * mix_rate)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	for i in range(sample_count):
		var t := float(i) / float(sample_count)
		var env := pow(1.0 - t, 2.2)
		var freq := lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(mix_rate)
		var sample := (sin(phase) * 0.45 + randf_range(-1.0, 1.0) * 0.55) * env * gain
		var s16 := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = data
	return wav

func _make_tone_chirp(duration: float, f0: float, f1: float, gain: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration * mix_rate)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	for i in range(sample_count):
		var t := float(i) / float(sample_count)
		var env := sin(t * PI) * (1.0 - t * 0.35)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(mix_rate)
		var sample := (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * gain
		var s16 := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = data
	return wav

func play_sfx(sfx_name: String, pitch_scale: float = 1.0, volume_db: float = -8.0) -> void:
	if not _sfx_streams.has(sfx_name) or _sfx_players.is_empty():
		return
	var asp := _sfx_players[_sfx_idx % _sfx_players.size()]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	asp.stream = _sfx_streams[sfx_name]
	asp.pitch_scale = pitch_scale
	asp.volume_db = volume_db
	asp.play()

func _process(delta: float) -> void:
	if is_wasted:
		return
	# Keep permanent golden-hour evening (no night time, no wanted stars)
	wanted_stars = 0

	# District tracking
	var focus_pos := get_active_position()
	var new_district := compute_district_name(focus_pos)
	if new_district != current_district:
		current_district = new_district
		district_changed.emit(current_district)

	# Mission tick
	if mission_active:
		_process_mission(delta)

func get_active_position() -> Vector3:
	if is_instance_valid(current_vehicle):
		return current_vehicle.global_position
	if is_instance_valid(player):
		return player.global_position
	return Vector3.ZERO

func get_active_forward() -> Vector3:
	if is_instance_valid(current_vehicle):
		return -current_vehicle.global_transform.basis.z
	if is_instance_valid(player):
		return -player.global_transform.basis.z
	return Vector3.FORWARD

func add_cash(amount: int) -> void:
	cash = maxi(0, cash + amount)
	cash_changed.emit(cash)
	if amount > 0:
		play_sfx("cash", randf_range(0.95, 1.08), -10.0)

func add_crime(_heat: float, _min_stars: int = 1) -> void:
	# Wanted system disabled per user request
	return

func report_police_sighting() -> void:
	if wanted_stars > 0:
		police_saw_player_timer = 8.0
		wanted_cooldown = 0.0

func set_wanted_stars(stars: int) -> void:
	wanted_stars = clampi(stars, 0, 5)
	if wanted_stars == 0:
		wanted_heat = 0.0
		wanted_cooldown = 0.0
		police_saw_player_timer = 0.0
	wanted_changed.emit(wanted_stars, false)

func push_notification(title: String, subtitle: String = "", color: Color = Color.WHITE) -> void:
	notification_pushed.emit(title, subtitle, color)

func get_formatted_time() -> String:
	var h := int(time_of_day) % 24
	var m := int((time_of_day - floor(time_of_day)) * 60.0)
	return "%02d:%02d" % [h, m]

func compute_district_name(pos: Vector3) -> String:
	if pos.z > 110.0:
		return "OCEAN BEACH"
	elif pos.x < -12.0:
		return "STARFISH BUNGALOWS"
	elif pos.x > 46.0:
		return "WASHINGTON BEACH"
	return "OCEAN DRIVE — MARINA LAND"

func start_checkpoint_race() -> void:
	if mission_active:
		return
	mission_active = true
	mission_type = "race"
	mission_title = "OCEAN DRIVE COASTAL CIRCUIT"
	mission_objective = "Drive through all pink/gold checkpoints!"
	mission_checkpoints = [
		Vector3(0, 0.2, 52),
		Vector3(52, 0.2, 52),
		Vector3(104, 0.2, 52),
		Vector3(104, 0.2, 0),
		Vector3(52, 0.2, -52),
		Vector3(0, 0.2, -52),
		Vector3(-52, 0.2, 0),
		Vector3(0, 0.2, 104),
		Vector3(0, 0.2, 0),
	]
	mission_checkpoint_index = 0
	mission_timer = 95.0
	_spawn_checkpoint_marker()
	play_sfx("checkpoint", 1.0, -6.0)
	push_notification("MISSION STARTED", "Los Santos Street Circuit ($2,500 Reward)", Color(1.0, 0.85, 0.2))
	mission_updated.emit(true, mission_title, mission_objective, "1 / %d  |  %.0fs" % [mission_checkpoints.size(), mission_timer])

func _spawn_checkpoint_marker() -> void:
	if is_instance_valid(mission_marker_node):
		mission_marker_node.queue_free()
	if not is_instance_valid(main_scene) or mission_checkpoint_index >= mission_checkpoints.size():
		return
	var marker := Node3D.new()
	marker.name = "ActiveCheckpoint"
	var cyl := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 4.2
	mesh.bottom_radius = 4.2
	mesh.height = 14.0
	cyl.mesh = mesh
	cyl.position.y = 7.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.1, 0.38)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.1)
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cyl.material_override = mat
	marker.add_child(cyl)
	main_scene.add_child(marker)
	marker.global_position = mission_checkpoints[mission_checkpoint_index]
	mission_marker_node = marker

func _process_mission(delta: float) -> void:
	mission_timer -= delta
	if mission_timer <= 0.0:
		fail_mission("Time ran out!")
		return
	var target := mission_checkpoints[mission_checkpoint_index]
	var pos := get_active_position()
	var dist_xz := Vector2(pos.x - target.x, pos.z - target.z).length()
	if dist_xz < 6.5:
		mission_checkpoint_index += 1
		play_sfx("checkpoint", 1.0 + mission_checkpoint_index * 0.05, -6.0)
		if mission_checkpoint_index >= mission_checkpoints.size():
			complete_mission(2500)
			return
		_spawn_checkpoint_marker()
	mission_updated.emit(true, mission_title, mission_objective, "%d / %d  |  %.0fs" % [mission_checkpoint_index + 1, mission_checkpoints.size(), mission_timer])

func complete_mission(reward: int) -> void:
	mission_active = false
	if is_instance_valid(mission_marker_node):
		mission_marker_node.queue_free()
	add_cash(reward)
	push_notification("MISSION PASSED!", "+$%d Respect" % reward, Color(0.3, 0.95, 0.45))
	mission_updated.emit(false, "", "", "")

func fail_mission(reason: String) -> void:
	mission_active = false
	if is_instance_valid(mission_marker_node):
		mission_marker_node.queue_free()
	push_notification("MISSION FAILED", reason, Color(1.0, 0.3, 0.3))
	mission_updated.emit(false, "", "", "")

func trigger_wasted() -> void:
	if is_wasted:
		return
	is_wasted = true
	if mission_active:
		fail_mission("You were WASTED")
	play_sfx("wasted", 1.0, -4.0)
	Engine.time_scale = 0.3
	player_wasted.emit()
	await get_tree().create_timer(3.2, true, false, true).timeout
	Engine.time_scale = 1.0
	is_wasted = false
	set_wanted_stars(0)
	cash = maxi(0, cash - 500)
	cash_changed.emit(cash)
	if is_instance_valid(player):
		player.respawn_at(Vector3(0.0, 1.2, 24.0))
	player_respawned.emit()
	push_notification("PILLBOX HILL MEDICAL CENTER", "Hospital bill: -$500", Color(0.85, 0.9, 1.0))

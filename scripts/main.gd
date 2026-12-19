extends Node3D

const CityWorldScript = preload("res://scripts/city_world.gd")
const PlayerScript = preload("res://scripts/player.gd")
const VehicleScript = preload("res://scripts/vehicle.gd")
const PedestrianScript = preload("res://scripts/pedestrian.gd")
const HudScript = preload("res://scripts/hud.gd")

var city_world: Node3D
var vehicles_container: Node3D
var peds_container: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var _volleyball_games: Array[Dictionary] = []

func _ready() -> void:
	GameManager.main_scene = self

	# 1. Compact Vice City Coastal Town
	city_world = Node3D.new()
	city_world.name = "CityWorld"
	city_world.set_script(CityWorldScript)
	add_child(city_world)

	vehicles_container = Node3D.new()
	vehicles_container.name = "Vehicles"
	add_child(vehicles_container)

	peds_container = Node3D.new()
	peds_container.name = "Pedestrians"
	add_child(peds_container)

	# 2. Player (starts on Ocean Drive right near bungalows, coffee stand & cars!)
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PlayerScript)
	add_child(player)
	player.global_position = Vector3(-4.0, 0.2, 16.0)

	# 3. Parked Exotic Cars right near spawn & enterable buildings
	var starter_type := GameManager.selected_starter_car
	if starter_type == "police":
		starter_type = "super"
	# Curbside parked supercars tucked neatly off the central avenue loop so NPC traffic flows freely!
	var parked_fleet := [
		[starter_type, Vector3(5.6, 0.02, 16.0), 0.0, Color(0.86, 0.08, 0.08)],
		["porsche", Vector3(-5.6, 0.02, 32.0), PI, Color(0.12, 0.62, 0.88)],
		["race", Vector3(26.0, 0.24, 42.0), PI * 0.5, Color(0.20, 0.78, 0.28)],
		["porsche", Vector3(26.0, 0.24, -40.5), PI * 0.5, Color(0.94, 0.95, 0.97)],
		["super", Vector3(5.6, 0.02, -24.0), 0.0, Color(0.96, 0.78, 0.10)],
	]
	for item in parked_fleet:
		_spawn_vehicle(item[0], item[1], item[2], item[3], false)

	# 4. Clean ONE-WAY Clockwise Outer Coastal Avenue Loop (zero head-on nose-to-nose gridlocks!)
	var road_loop: Array[Vector3] = [
		Vector3(-52.0, 0.02, 104.0),
		Vector3(0.0, 0.02, 104.0),
		Vector3(52.0, 0.02, 104.0),
		Vector3(104.0, 0.02, 104.0),
		Vector3(104.0, 0.02, 52.0),
		Vector3(104.0, 0.02, 0.0),
		Vector3(104.0, 0.02, -52.0),
		Vector3(52.0, 0.02, -52.0),
		Vector3(0.0, 0.02, -52.0),
		Vector3(-52.0, 0.02, -52.0),
		Vector3(-52.0, 0.02, 0.0),
		Vector3(-52.0, 0.02, 52.0),
	]
	var npc_cars := [
		["super", 0, Color(0.86, 0.08, 0.08)],
		["porsche", 2, Color(0.88, 0.16, 0.22)],
		["race", 4, Color(0.96, 0.58, 0.08)],
		["porsche", 6, Color(0.92, 0.94, 0.96)],
		["super", 8, Color(0.12, 0.36, 0.86)],
		["race", 10, Color(0.95, 0.82, 0.12)],
	]
	for nc in npc_cars:
		var start_idx: int = nc[1]
		var next_idx: int = (start_idx + 1) % road_loop.size()
		var sp_pos: Vector3 = road_loop[start_idx]
		var dir_v := (road_loop[next_idx] - sp_pos).normalized()
		var yaw := atan2(-dir_v.x, -dir_v.z)
		var nv := _spawn_vehicle(nc[0], sp_pos, yaw, nc[2], true)
		nv.npc_waypoints = road_loop
		nv.npc_wp_idx = next_idx
		nv.current_speed = 9.0

	# 4b. Inner Ocean Drive & Midtown Loop (4 extra live NPC drivers cruising right past spawn & hotels!)
	var inner_loop: Array[Vector3] = [
		Vector3(0.0, 0.02, 52.0),
		Vector3(0.0, 0.02, 0.0),
		Vector3(52.0, 0.02, 0.0),
		Vector3(52.0, 0.02, 52.0),
	]
	var inner_cars := [
		["race", 0, Color(0.98, 0.42, 0.14)],
		["super", 1, Color(0.95, 0.10, 0.16)],
		["porsche", 2, Color(0.18, 0.72, 0.92)],
		["super", 3, Color(0.96, 0.80, 0.12)],
	]
	for ic in inner_cars:
		var si: int = ic[1]
		var ni: int = (si + 1) % inner_loop.size()
		var sp_i: Vector3 = inner_loop[si]
		var dv_i := (inner_loop[ni] - sp_i).normalized()
		var yaw_i := atan2(-dv_i.x, -dv_i.z)
		var nv_i := _spawn_vehicle(ic[0], sp_i, yaw_i, ic[2], true)
		nv_i.npc_waypoints = inner_loop
		nv_i.npc_wp_idx = ni
		nv_i.npc_cruise_speed = 11.5
		nv_i.current_speed = 8.5

	# 5. Realistic Performing Workers inside & around buildings (STRICTLY GENDER-MATCHED models + voices!)
	_spawn_worker(Vector3(26.0, 0.36, 22.0), "receptionist", "male")   # Roger inside Ocean View Hotel
	_spawn_worker(Vector3(-26.0, 0.36, -30.0), "barista", "female")    # Michelle inside Vice Coast Cafe
	_spawn_worker(Vector3(-18.0, 0.25, 17.0), "barista", "female")     # Michelle at Ocean Drive Coffee Kiosk
	_spawn_worker(Vector3(24.0, 0.36, -24.0), "mechanic", "male")      # Chris inside Ocean Drive Garage
	_spawn_worker(Vector3(18.0, 0.15, 134.0), "dancer", "female")      # Sofia on Ocean Beach boardwalk

	# 6. Live Street Fights (3 pairs of male brawlers throwing jabs & crosses on the street!)
	var fight_pairs := [
		[Vector3(-9.5, 0.25, 22.0), Vector3(-8.05, 0.25, 22.0)],
		[Vector3(11.2, 0.25, 10.0), Vector3(12.65, 0.25, 10.0)],
		[Vector3(10.0, 0.15, 124.0), Vector3(11.45, 0.15, 124.0)],
	]
	for fp in fight_pairs:
		var fa := _spawn_worker(fp[0], "fighter", "male")
		var fb := _spawn_worker(fp[1], "fighter", "male")
		fa.fight_opponent = fb
		fb.fight_opponent = fa
		fb._fight_phase = fa._fight_phase + PI

	# 6b. Live Women's Beach Volleyball Games (2 courts, 2v2 WOMEN hitting the ball with their hands!)
	for c_idx in range(2):
		var court_x := -10.0 if c_idx == 0 else 58.0
		var court_center := Vector3(court_x, 0.05, 198.0)
		var slot_defs := [
			[Vector3(court_x - 1.85, 0.12, 194.2), -1.0, 0.0],
			[Vector3(court_x + 1.85, 0.12, 194.2), -1.0, 2.2],
			[Vector3(court_x - 1.85, 0.12, 201.8), 1.0, 1.1],
			[Vector3(court_x + 1.85, 0.12, 201.8), 1.0, 3.3],
		]
		var court_nodes: Array[Node3D] = []
		for sd in slot_defs:
			var vp := _spawn_worker(sd[0], "volleyball", "female", true)
			vp.volleyball_side = sd[1]
			vp.volleyball_hit_phase = sd[2]
			vp.volleyball_court_center = court_center
			court_nodes.append(vp)
		var ball := MeshInstance3D.new()
		var bmesh := SphereMesh.new()
		bmesh.radius = 0.16
		bmesh.height = 0.32
		ball.mesh = bmesh
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.98, 0.90, 0.24)
		bmat.roughness = 0.42
		ball.material_override = bmat
		add_child(ball)
		ball.global_position = court_center + Vector3(0.0, 2.8, 0.0)
		_volleyball_games.append({
			"ball": ball,
			"players": court_nodes,
			"phase": float(c_idx) * 1.4,
			"last_hit_step": -1,
		})

	# 6c. Male + Female Beach Couples Holding Hands strolling closely along the sand & boardwalk!
	var couple_routes := [
		[Vector3(-18.0, 0.12, 168.0), Vector3(16.0, 0.12, 168.0)],
		[Vector3(24.0, 0.12, 174.0), Vector3(62.0, 0.12, 174.0)],
		[Vector3(-10.0, 0.12, 186.0), Vector3(36.0, 0.12, 186.0)],
	]
	for cr in couple_routes:
		var pa: Vector3 = cr[0]
		var pb: Vector3 = cr[1]
		var ca := _spawn_worker(pa, "couple", "male", true)
		var cb := _spawn_worker(pa + Vector3(0.0, 0.0, 0.56), "couple", "female", true)
		ca.couple_leader = true
		cb.couple_leader = false
		ca.hand_partner = cb
		cb.hand_partner = ca
		ca.hand_side = 1.0
		cb.hand_side = -1.0
		ca.couple_patrol_a = pa
		ca.couple_patrol_b = pb
		cb.couple_patrol_a = pa
		cb.couple_patrol_b = pb

	# 6d. Lively Beach Hangout / Chatting Circles around the Fire Pit & Tiki Cabana Bar!
	var chat_spots := [
		[Vector3(-46.0, 0.12, 169.5), Vector3(-47.3, 0.12, 170.8), Vector3(-44.8, 0.12, 170.9)],
		[Vector3(26.0, 0.12, 204.0), Vector3(24.4, 0.12, 202.2), Vector3(27.7, 0.12, 202.4)],
	]
	for cs in chat_spots:
		var center_c: Vector3 = cs[0]
		var p_a := _spawn_worker(cs[1], "chat", "female", true)
		var p_b := _spawn_worker(cs[2], "chat", "male", true)
		p_a.chat_face_pos = center_c
		p_b.chat_face_pos = center_c

	# 7. City Sidewalk Citizens (stay in city avenues!) + Free-Roaming Beachgoers (wander randomly across ALL of Ocean Beach!)
	for i in range(18):
		var ppos: Vector3
		var beach_flag := false
		if i < 6:
			ppos = Vector3(randf_range(-16.0, 16.0), 0.25, randf_range(-12.0, 42.0))
		elif i < 12:
			ppos = Vector3(randf_range(-42.0, 92.0), 0.12, randf_range(150.0, 204.0))
			beach_flag = true
		else:
			ppos = city_world.get_random_sidewalk_spawn()
		_spawn_pedestrian(ppos, false, beach_flag)

	# Extra lively crowd dancing & roaming randomly across Ocean Beach sand, umbrellas, cabanas & shoreline!
	_spawn_worker(Vector3(-14.0, 0.12, 166.0), "dancer", "female", true)
	_spawn_worker(Vector3(44.0, 0.12, 170.0), "dancer", "female", true)
	_spawn_worker(Vector3(76.0, 0.12, 169.5), "dancer", "female", true)
	# Shopkeepers, performers & chatting locals filling ALL 3 beachfront hotel plazas (no empty grey lots!)
	for hx in [-26.0, 26.0, 78.0]:
		_spawn_worker(Vector3(hx, 0.25, 91.5), "barista", "female")
		_spawn_worker(Vector3(hx - 6.0, 0.25, 90.0), "dancer", "female")
		var c1 := _spawn_worker(Vector3(hx + 6.5, 0.25, 89.0), "chat", "male")
		var c2 := _spawn_worker(Vector3(hx + 8.0, 0.25, 89.2), "chat", "female")
		c1.chat_face_pos = c2.global_position
		c2.chat_face_pos = c1.global_position
		_spawn_pedestrian(Vector3(hx - 12.0, 0.25, 68.0), false)
		_spawn_pedestrian(Vector3(hx + 12.0, 0.25, 68.0), false)
	for b in range(16):
		var bx := randf_range(-56.0, 108.0)
		var bz := randf_range(150.0, 206.0)
		_spawn_pedestrian(Vector3(bx, 0.12, bz), false, true)

	# 6. HUD
	hud = CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(HudScript)
	add_child(hud)

	# Welcome Banner
	await get_tree().create_timer(0.6).timeout
	if GameManager.start_in_race_mode:
		GameManager.start_checkpoint_race()
	else:
		GameManager.push_notification("WELCOME TO MARINA LAND", "WASD Move | F Drive | E Talk to Citizens | M Beach Race", Color(1.0, 0.56, 0.80))

func _process(delta: float) -> void:
	# Animate beach volleyballs directly between each woman's synced hands (bump/dig & jump set/spike!)
	var rally_order := [0, 2, 1, 3]
	for g in _volleyball_games:
		var ball: Node3D = g["ball"]
		if not is_instance_valid(ball):
			continue
		g["phase"] = float(g["phase"]) + delta * 0.88
		var p_total: float = g["phase"]
		var step_i := int(floor(p_total))
		var idx_a: int = rally_order[step_i % rally_order.size()]
		var idx_b: int = rally_order[(step_i + 1) % rally_order.size()]
		var frac: float = fmod(p_total, 1.0)
		var players: Array = g["players"]
		var pa_node: Node3D = players[idx_a]
		var pb_node: Node3D = players[idx_b]
		if not is_instance_valid(pa_node) or not is_instance_valid(pb_node):
			continue
		var style_a: int = step_i % 2
		var style_b: int = (step_i + 1) % 2
		# Trigger hitting woman's exact hand swing right as the ball touches her!
		if step_i != int(g["last_hit_step"]):
			g["last_hit_step"] = step_i
			pa_node.set("volleyball_hit_style", style_a)
			pa_node.set("volleyball_action", 1.0)
		elif frac > 0.78 and float(pb_node.get("volleyball_action")) < 0.1:
			# Anticipation wind-up for receiver
			pb_node.set("volleyball_hit_style", style_b)
		var h_a := 2.15 if style_a == 1 else 1.28
		var h_b := 2.15 if style_b == 1 else 1.28
		var from_p := pa_node.global_position + Vector3(0.0, h_a, 0.0)
		var to_p := pb_node.global_position + Vector3(0.0, h_b, 0.0)
		var pos := from_p.lerp(to_p, frac)
		pos.y += sin(frac * PI) * 2.45
		ball.global_position = pos
		ball.rotation.x += delta * 5.5
		ball.rotation.z += delta * 3.8

func _spawn_vehicle(vtype: String, pos: Vector3, yaw: float, col: Color, ai_mode: bool) -> CharacterBody3D:
	var v := CharacterBody3D.new()
	v.set_script(VehicleScript)
	v.configure(vtype, col, ai_mode)
	vehicles_container.add_child(v)
	v.global_position = pos
	v.rotation.y = yaw
	v.current_speed = 0.0
	return v

func _spawn_worker(pos: Vector3, role: String, gender: String = "", beach_npc: bool = false) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.set_script(PedestrianScript)
	p.work_role = role
	p.work_anchor = pos
	p.forced_gender = gender
	p.is_beach_npc = beach_npc
	peds_container.add_child(p)
	p.global_position = pos
	return p

func _spawn_pedestrian(pos: Vector3, is_cop: bool, beach_npc: bool = false) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.set_script(PedestrianScript)
	p.is_police = is_cop
	p.is_beach_npc = beach_npc
	peds_container.add_child(p)
	p.global_position = pos
	return p

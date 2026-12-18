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
	var parked_fleet := [
		[starter_type, Vector3(4.2, 0.02, 14.0), 0.0, Color(0.86, 0.08, 0.08)],
		["mustang", Vector3(-4.2, 0.02, 34.0), PI, Color(0.10, 0.34, 0.82)],
		["race", Vector3(4.2, 0.02, 40.0), 0.0, Color(0.20, 0.78, 0.28)],
		["porsche", Vector3(-14.0, 0.02, 4.2), PI * 0.5, Color(0.12, 0.68, 0.86)],
		["super", Vector3(4.2, 0.02, -16.0), 0.0, Color(0.96, 0.78, 0.10)],
	]
	for item in parked_fleet:
		_spawn_vehicle(item[0], item[1], item[2], item[3], false)

	# 4. NPC-Driven Cruising Cars (Mix of Normal Everyday Cars + Sports Cars with visible human drivers!)
	var road_loop: Array[Vector3] = [
		Vector3(0.0, 0.02, 52.0),
		Vector3(52.0, 0.02, 52.0),
		Vector3(104.0, 0.02, 52.0),
		Vector3(104.0, 0.02, 104.0),
		Vector3(0.0, 0.02, 104.0),
		Vector3(-52.0, 0.02, 104.0),
		Vector3(-52.0, 0.02, 0.0),
		Vector3(-52.0, 0.02, -52.0),
		Vector3(52.0, 0.02, -52.0),
		Vector3(52.0, 0.02, 0.0),
		Vector3(0.0, 0.02, 0.0),
	]
	# Real supercars & GT muscle cars only (Ferrari 458, Lamborghini Aventador, Porsche 911 GT3 RS, Ford Mustang GT)
	var npc_cars := [
		["super", 0, Color(0.86, 0.08, 0.08)],
		["mustang", 2, Color(0.12, 0.14, 0.18)],
		["race", 4, Color(0.96, 0.58, 0.08)],
		["porsche", 6, Color(0.92, 0.94, 0.96)],
		["mustang", 8, Color(0.78, 0.08, 0.12)],
		["race", 9, Color(0.95, 0.82, 0.12)],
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

	# 5. Realistic Performing Workers inside & around buildings (ZERO fake blocky construction NPCs!)
	_spawn_worker(Vector3(26.0, 0.36, 22.0), "receptionist") # Inside Ocean View Hotel
	_spawn_worker(Vector3(-26.0, 0.36, -30.0), "barista")    # Inside Vice Coast Cafe
	_spawn_worker(Vector3(-18.0, 0.25, 17.0), "barista")     # Ocean Drive Coffee Kiosk
	_spawn_worker(Vector3(24.0, 0.36, -24.0), "mechanic")    # Inside Ocean Drive Garage
	_spawn_worker(Vector3(18.0, 0.15, 134.0), "dancer")      # Ocean Beach Street Performer

	# 6. Live Street Fights (2 pairs of brawlers throwing jabs & crosses on the street!)
	var f1a := _spawn_worker(Vector3(-9.5, 0.25, 22.0), "fighter")
	var f1b := _spawn_worker(Vector3(-7.6, 0.25, 22.0), "fighter")
	f1a.fight_opponent = f1b
	f1b.fight_opponent = f1a
	f1b._fight_phase = f1a._fight_phase + PI

	var f2a := _spawn_worker(Vector3(10.0, 0.15, 124.0), "fighter")
	var f2b := _spawn_worker(Vector3(11.9, 0.15, 124.0), "fighter")
	f2a.fight_opponent = f2b
	f2b.fight_opponent = f2a
	f2b._fight_phase = f2a._fight_phase + PI

	# 7. Calm Everyday Walking Citizens living their own lives along Vice Coast sidewalks & beach!
	for i in range(18):
		var ppos: Vector3
		if i < 6:
			ppos = Vector3(randf_range(-16.0, 16.0), 0.25, randf_range(-12.0, 42.0))
		elif i < 12:
			# Beachgoers strolling along Ocean Beach!
			ppos = Vector3(randf_range(-35.0, 85.0), 0.15, randf_range(120.0, 148.0))
		else:
			ppos = city_world.get_random_sidewalk_spawn()
		_spawn_pedestrian(ppos, false)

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

func _spawn_vehicle(vtype: String, pos: Vector3, yaw: float, col: Color, ai_mode: bool) -> CharacterBody3D:
	var v := CharacterBody3D.new()
	v.set_script(VehicleScript)
	v.configure(vtype, col, ai_mode)
	vehicles_container.add_child(v)
	v.global_position = pos
	v.rotation.y = yaw
	v.current_speed = 0.0
	return v

func _spawn_worker(pos: Vector3, role: String) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.set_script(PedestrianScript)
	p.work_role = role
	p.work_anchor = pos
	peds_container.add_child(p)
	p.global_position = pos
	return p

func _spawn_pedestrian(pos: Vector3, is_cop: bool) -> CharacterBody3D:
	var p := CharacterBody3D.new()
	p.set_script(PedestrianScript)
	p.is_police = is_cop
	peds_container.add_child(p)
	p.global_position = pos
	return p

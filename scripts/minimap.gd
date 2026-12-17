extends Control

const MAP_SCALE := 1.15 # Pixels per world meter
var _flash_t: float = 0.0

func _ready() -> void:
	clip_contents = true

func _process(delta: float) -> void:
	_flash_t += delta * 8.0
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	# Dark GTA radar background
	draw_rect(rect, Color(0.10, 0.12, 0.14, 0.88), true)

	var center := size * 0.5
	var focus := GameManager.get_active_position()

	# Draw Vice City Ocean Beach & Realistic Atlantic Ocean on minimap
	var sand_y := center.y + (140.0 - focus.z) * MAP_SCALE
	if sand_y < size.y:
		draw_rect(Rect2(0.0, maxf(0.0, sand_y), size.x, size.y - maxf(0.0, sand_y)), Color(0.84, 0.74, 0.52, 0.75), true)
	var ocean_y := center.y + (216.0 - focus.z) * MAP_SCALE
	if ocean_y < size.y:
		draw_rect(Rect2(0.0, maxf(0.0, ocean_y), size.x, size.y - maxf(0.0, ocean_y)), Color(0.04, 0.48, 0.68, 0.92), true)

	# Draw City Road Grid
	var road_col := Color(0.32, 0.35, 0.39, 0.95)
	if is_instance_valid(GameManager.city_world):
		var road_w: float = 14.0 * MAP_SCALE
		for rc_v in GameManager.city_world.road_coords:
			var rc: float = float(rc_v)
			var rx: float = center.x + (rc - focus.x) * MAP_SCALE
			if rx > -road_w and rx < size.x + road_w:
				draw_rect(Rect2(rx - road_w * 0.5, 0.0, road_w, size.y), road_col, true)
			var rz: float = center.y + (rc - focus.z) * MAP_SCALE
			if rz > -road_w and rz < size.y + road_w:
				draw_rect(Rect2(0.0, rz - road_w * 0.5, size.x, road_w), road_col, true)

	# Draw Mission Start or Active Checkpoint
	if GameManager.mission_active and GameManager.mission_checkpoint_index < GameManager.mission_checkpoints.size():
		var cp := GameManager.mission_checkpoints[GameManager.mission_checkpoint_index]
		var mp := _world_to_map(cp, focus, center)
		mp.x = clampf(mp.x, 8.0, size.x - 8.0)
		mp.y = clampf(mp.y, 8.0, size.y - 8.0)
		draw_circle(mp, 5.5, Color(1.0, 0.85, 0.12))
		draw_arc(mp, 7.0, 0.0, TAU, 16, Color(0.1, 0.1, 0.1), 1.5)
	elif is_instance_valid(GameManager.city_world):
		var mpos: Vector3 = GameManager.city_world.mission_trigger_pos
		var mp := _world_to_map(mpos, focus, center)
		if rect.has_point(mp):
			draw_circle(mp, 4.5, Color(1.0, 0.85, 0.15))

	# Draw Vehicles & Police Cruisers
	var flash_red := sin(_flash_t) > 0.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v) or v.is_player_driven or v.is_destroyed:
			continue
		var vp: Vector2 = _world_to_map(v.global_position, focus, center)
		if not rect.has_point(vp):
			continue
		if v.is_police:
			var pcol := Color(1.0, 0.18, 0.18) if flash_red else Color(0.18, 0.52, 1.0)
			draw_circle(vp, 4.2, pcol)
		else:
			draw_rect(Rect2(vp - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), Color(0.82, 0.84, 0.86, 0.85), true)

	# Draw Police Officers on foot
	for cop in get_tree().get_nodes_in_group("police"):
		if not is_instance_valid(cop) or cop.is_dead:
			continue
		var cp: Vector2 = _world_to_map(cop.global_position, focus, center)
		if rect.has_point(cp):
			var pcol := Color(1.0, 0.18, 0.18) if flash_red else Color(0.18, 0.52, 1.0)
			draw_circle(cp, 3.6, pcol)

	# Draw Player directional arrow at center
	var fwd := GameManager.get_active_forward()
	var ang := atan2(fwd.x, -fwd.z)
	var tip := center + Vector2(sin(ang), -cos(ang)) * 7.5
	var left := center + Vector2(sin(ang - 2.4), -cos(ang - 2.4)) * 5.5
	var right := center + Vector2(sin(ang + 2.4), -cos(ang + 2.4)) * 5.5
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color.WHITE)

	# Crisp GTA Radar Border (flashes red/blue when wanted!)
	var border_col := Color(0.08, 0.08, 0.09, 0.95)
	if GameManager.wanted_stars > 0:
		border_col = Color(0.95, 0.15, 0.15, 0.9) if flash_red else Color(0.15, 0.45, 0.98, 0.9)
	draw_rect(rect, border_col, false, 3.0)

func _world_to_map(world_pos: Vector3, focus: Vector3, center: Vector2) -> Vector2:
	return Vector2(
		center.x + (world_pos.x - focus.x) * MAP_SCALE,
		center.y + (world_pos.z - focus.z) * MAP_SCALE
	)

extends Node3D

# Compact, lively Vice City coastal town (3x3 blocks + Ocean Beach at the south end!)
const GRID_MIN: int = -1
const GRID_MAX: int = 2
const CELL_SIZE: float = 52.0
const ROAD_WIDTH: float = 14.0
const BLOCK_SIZE: float = CELL_SIZE - ROAD_WIDTH

var road_coords: Array[float] = []
var street_lamp_lights: Array[StandardMaterial3D] = []
var palm_trees: Array[Dictionary] = []
var _wind_time: float = 0.0
var sun_light: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var sky_mat: ProceduralSkyMaterial = null
var mission_trigger_pos: Vector3 = Vector3(-10.0, 0.18, 12.0)
var _rng := RandomNumberGenerator.new()
var _ocean_audio: AudioStreamPlayer = null
var _rgb_neon_items: Array[Dictionary] = []

func _ready() -> void:
	GameManager.city_world = self
	GameManager.interactable_spots.clear()
	_rng.seed = 20021029 # GTA Vice City release date seed!
	_setup_environment()
	_build_vice_city()
	_setup_ocean_audio()

func _setup_ocean_audio() -> void:
	var stream := GameManager.get_ocean_loop_stream()
	if stream == null:
		return
	_ocean_audio = AudioStreamPlayer.new()
	_ocean_audio.stream = stream
	_ocean_audio.volume_db = -26.0
	add_child(_ocean_audio)
	_ocean_audio.play()

func _setup_coastal_atmosphere_particles() -> void:
	# Subtle sunlit ocean mist / breeze dust motes drifting across Ocean Drive & Beach
	var p := GPUParticles3D.new()
	p.amount = 140
	p.lifetime = 6.5
	p.position = Vector3(26.0, 5.5, 55.0)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(95.0, 5.0, 120.0)
	pmat.direction = Vector3(1.0, 0.08, -0.35).normalized()
	pmat.spread = 22.0
	pmat.initial_velocity_min = 0.6
	pmat.initial_velocity_max = 1.8
	pmat.gravity = Vector3.ZERO
	pmat.scale_min = 0.05
	pmat.scale_max = 0.12
	p.process_material = pmat
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1.0, 0.96, 0.88, 0.22)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = mm
	p.draw_pass_1 = qm
	add_child(p)

	# Soft rolling shoreline sea-spray mist along Ocean Beach!
	var mist := GPUParticles3D.new()
	mist.amount = 75
	mist.lifetime = 4.8
	mist.position = Vector3(26.0, 0.8, 224.0)
	var m_pm := ParticleProcessMaterial.new()
	m_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m_pm.emission_box_extents = Vector3(105.0, 0.6, 5.0)
	m_pm.direction = Vector3(0.0, 0.35, -1.0).normalized()
	m_pm.spread = 28.0
	m_pm.initial_velocity_min = 0.4
	m_pm.initial_velocity_max = 1.2
	m_pm.gravity = Vector3.ZERO
	m_pm.scale_min = 0.6
	m_pm.scale_max = 1.5
	mist.process_material = m_pm
	var m_qm := QuadMesh.new()
	m_qm.size = Vector2(2.4, 1.2)
	var m_mm := StandardMaterial3D.new()
	m_mm.albedo_color = Color(0.92, 0.96, 1.0, 0.14)
	m_mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_qm.material = m_mm
	mist.draw_pass_1 = m_qm
	add_child(mist)

func _setup_environment() -> void:
	var root := get_parent()
	sun_light = root.get_node_or_null("SunLight")
	world_env = root.get_node_or_null("WorldEnvironment")
	if sun_light:
		sun_light.shadow_enabled = true
		sun_light.directional_shadow_max_distance = 240.0
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun_light.shadow_bias = 0.025
		# Iconic GTA Vice City tropical evening (6:30 PM) — warm peach-pink sunset light, still bright & crystal clear!
		sun_light.rotation_degrees = Vector3(-16.5, 42.0, 0.0)
		sun_light.light_energy = 1.24
		sun_light.light_color = Color(1.0, 0.68, 0.56)
	if world_env:
		var env := Environment.new()
		var sky := Sky.new()
		var sky_shader := Shader.new()
		sky_shader.code = """
shader_type sky;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, -0.2, 1.0);
	float t = TIME;

	// Iconic GTA Vice City Evening Sky: mango-gold horizon -> hot flamingo pink -> orchid purple -> twilight indigo!
	vec3 horizon_gold = vec3(1.00, 0.52, 0.24);
	vec3 lower_pink = vec3(0.98, 0.28, 0.62);
	vec3 mid_purple = vec3(0.56, 0.20, 0.72);
	vec3 zenith_indigo = vec3(0.11, 0.14, 0.44);

	vec3 col = mix(horizon_gold, lower_pink, smoothstep(0.0, 0.18, h));
	col = mix(col, mid_purple, smoothstep(0.14, 0.44, h));
	col = mix(col, zenith_indigo, smoothstep(0.38, 0.92, h));

	// Low radiant Vice City sunset sun disc + hot-pink/gold pulsing halo (clamped away from 0 so pow() never emits NaN on Vulkan!)
	vec3 sun_dir = normalize(vec3(-0.62, 0.16, -0.76));
	float sun_dot = max(dot(dir, sun_dir), 0.0001);
	float sun_pulse = 0.93 + 0.07 * sin(t * 0.75);
	col += vec3(1.0, 0.42, 0.58) * pow(sun_dot, 5.0) * 0.56 * sun_pulse;
	col += vec3(1.0, 0.68, 0.28) * pow(sun_dot, 22.0) * 0.68;
	col += vec3(1.0, 0.92, 0.72) * smoothstep(0.9960, 0.9982, sun_dot) * 1.9;

	// Drifting vibrant pink/gold-rimmed tropical sunset clouds
	if (dir.y > 0.02) {
		vec2 cuv = dir.xz / max(dir.y + 0.18, 0.18);
		float c1 = fbm(cuv * 0.60 + vec2(t * 0.020, t * 0.008));
		float c2 = fbm(cuv * 1.25 - vec2(t * 0.014, -t * 0.010));
		float clouds = smoothstep(0.42, 0.76, c1 * 0.72 + c2 * 0.34) * smoothstep(0.02, 0.22, dir.y);
		vec3 cloud_lit = mix(vec3(1.0, 0.38, 0.68), vec3(1.0, 0.78, 0.36), pow(sun_dot, 1.8));
		vec3 cloud_shade = vec3(0.34, 0.18, 0.52);
		vec3 cloud_col = mix(cloud_shade, cloud_lit, smoothstep(0.34, 0.78, c2 + sun_dot * 0.42));
		col = mix(col, cloud_col, clouds * 0.74);
	}

	// Subtle twinkling early-evening stars high in the purple zenith
	if (dir.y > 0.36) {
		vec2 s_uv = dir.xz / (dir.y + 0.1) * 48.0;
		vec2 s_id = floor(s_uv);
		float st = hash21(s_id);
		if (st > 0.986) {
			float tw = 0.5 + 0.5 * sin(t * 2.4 + st * 90.0);
			vec2 f = fract(s_uv) - 0.5;
			float dot_s = smoothstep(0.18, 0.0, length(f)) * smoothstep(0.36, 0.78, dir.y);
			col += vec3(1.0, 0.92, 0.98) * dot_s * tw * 1.35;
		}
	}

	// Warm sunset ocean bounce below horizon
	if (dir.y < 0.0) {
		col = mix(lower_pink * 0.68, vec3(0.12, 0.14, 0.36), clamp(-dir.y * 4.5, 0.0, 1.0));
	}
	COLOR = clamp(col, vec3(0.0), vec3(3.5));
}
"""
		var s_mat := ShaderMaterial.new()
		s_mat.shader = sky_shader
		sky.sky_material = s_mat
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.62
		env.ambient_light_sky_contribution = 0.90
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.95
		# Disable SSR & SSIL for rock-solid Intel Iris Xe Vulkan stability (prevents NaN/exploded geometry glitches!)
		env.ssr_enabled = false
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.8
		env.ssil_enabled = false
		env.glow_enabled = true
		env.glow_intensity = 0.22
		env.glow_bloom = 0.025
		env.glow_hdr_threshold = 1.35
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.12
		env.adjustment_saturation = 1.16
		env.fog_enabled = true
		env.fog_light_color = Color(0.95, 0.56, 0.68)
		env.fog_density = 0.00038
		env.fog_aerial_perspective = 0.72
		env.fog_sky_affect = 0.14
		world_env.environment = env

func _process(delta: float) -> void:
	# Gentle tropical Vice Coast ocean breeze swaying every palm tree!
	_wind_time += delta
	for pt in palm_trees:
		var node: Node3D = pt["node"]
		if is_instance_valid(node):
			var ph: float = pt["phase"]
			node.rotation.x = sin(_wind_time * 1.45 + ph) * 0.036
			node.rotation.z = cos(_wind_time * 1.15 + ph * 1.3) * 0.030
	# Dynamic ocean surf volume based on distance to the Marina Land shoreline
	if _ocean_audio != null:
		var p := GameManager.get_active_position()
		var d_south := maxf(0.0, 224.0 - p.z)
		var d_west := maxf(0.0, p.x - (-84.0))
		var d_east := maxf(0.0, 136.0 - p.x)
		var d_north := maxf(0.0, p.z - (-84.0))
		var d_coast := minf(minf(d_south, d_north), minf(d_west, d_east))
		var proximity := 1.0 - clampf(d_coast / 95.0, 0.0, 1.0)
		var target_db := lerpf(-28.0, -7.5, proximity * proximity)
		_ocean_audio.volume_db = lerpf(_ocean_audio.volume_db, target_db, 3.0 * delta)
	# Smooth animated Miami Beach RGB neon wave across pink Art Deco hotels & beach shops
	if not _rgb_neon_items.is_empty():
		for item in _rgb_neon_items:
			var ph: float = item["phase"]
			var spd: float = item["speed"]
			var h_val := fmod((_wind_time * spd + ph), 1.0)
			# Iconic Vice City coastal RGB cycle: magenta -> hot pink -> violet -> cyan -> aqua -> coral
			var col := Color.from_hsv(h_val, 0.88, 1.0)
			var mat: StandardMaterial3D = item.get("mat")
			if mat != null:
				mat.albedo_color = col
				mat.emission = col
			var lt: OmniLight3D = item.get("light")
			if is_instance_valid(lt):
				lt.light_color = col

func _build_vice_city() -> void:
	for i in range(GRID_MIN, GRID_MAX + 1):
		road_coords.append(float(i) * CELL_SIZE)

	# 1. Proper Asphalt Ground Plane with Nano Banana PBR Texture & Normal Map
	var ground := StaticBody3D.new()
	ground.name = "CityGround"
	var ground_mesh := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(220.0, 1.0, 198.0)
	ground_mesh.mesh = gbox
	ground_mesh.position = Vector3(26.0, -0.5, 15.0)
	var asphalt_mat := StandardMaterial3D.new()
	var asphalt_tex := GameManager.load_texture_runtime("res://assets/textures/ph_asphalt_diff.jpg")
	if asphalt_tex == null:
		asphalt_tex = GameManager.load_texture_runtime("res://assets/textures/asphalt_road.jpg")
	var asphalt_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_asphalt_nor.jpg")
	if asphalt_nrm == null:
		asphalt_nrm = GameManager.load_normal_runtime("res://assets/textures/asphalt_road.jpg", 2.2)
	var asphalt_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_asphalt_rough.jpg")
	if asphalt_tex:
		asphalt_mat.albedo_texture = asphalt_tex
		asphalt_mat.uv1_triplanar = true
		asphalt_mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
		asphalt_mat.albedo_color = Color(0.46, 0.47, 0.50)
	else:
		asphalt_mat.albedo_color = Color(0.14, 0.145, 0.16)
	if asphalt_nrm:
		asphalt_mat.normal_enabled = true
		asphalt_mat.normal_texture = asphalt_nrm
		asphalt_mat.normal_scale = 1.25
	if asphalt_rgh:
		asphalt_mat.roughness_texture = asphalt_rgh
		asphalt_mat.roughness = 0.92
	else:
		asphalt_mat.roughness = 0.82
	asphalt_mat.metallic = 0.02
	ground_mesh.material_override = asphalt_mat
	ground.add_child(ground_mesh)

	var gcol := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = gbox.size
	gcol.shape = gshape
	gcol.position = ground_mesh.position
	ground.add_child(gcol)
	add_child(ground)

	# 2. Proper Road Markings (Clean segment dividers that STOP at intersections + crisp zebra crosswalks!)
	_build_proper_roads()

	# 3. Cozy 3x3 Vice City Blocks (Pastel Tropical Bungalows, Villas, Plaza Park, Palm Trees!)
	var lamp_bulb_mat := StandardMaterial3D.new()
	lamp_bulb_mat.albedo_color = Color(1.0, 0.92, 0.85)
	lamp_bulb_mat.emission_enabled = true
	lamp_bulb_mat.emission = Color(1.0, 0.86, 0.72)
	lamp_bulb_mat.emission_energy_multiplier = 0.12
	street_lamp_lights.append(lamp_bulb_mat)

	for gx in range(GRID_MIN, GRID_MAX):
		for gz in range(GRID_MIN, GRID_MAX):
			var center_x := (float(gx) + 0.5) * CELL_SIZE
			var center_z := (float(gz) + 0.5) * CELL_SIZE
			_build_vice_block(gx, gz, Vector3(center_x, 0.0, center_z), lamp_bulb_mat)

	# 4. Outer Waterfront Coastal Houses with Real 3D Entry Doors + Sea-Wall Promenade + 3D Traffic Lights!
	_build_waterfront_coastal_edges()

	# 5. Wide Tropical Ocean Beach + 360° Flowing Surrounding Ocean Water!
	_build_ocean_beach()

	# 5. Ocean Drive Coffee Kiosk (removed fake construction props)
	_build_coffee_stand(Vector3(-18.0, 0.22, 18.0))

	# 6. Illuminated Vice City / Los Santos Coastal Billboards (placed clear of buildings & rear gardens!)
	_build_billboard(Vector3(-56.0, 0.0, 118.0), PI - 0.18)
	_build_billboard(Vector3(42.0, 0.0, 114.0), PI)

	# 7. Sleek Glowing Street Race Ring
	_build_mission_start_marker()

func _build_proper_roads() -> void:
	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.95, 0.76, 0.14)
	yellow_mat.roughness = 0.65

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.94, 0.94, 0.96)
	white_mat.roughness = 0.65

	var seg_len := BLOCK_SIZE - 4.0

	# Draw clean road segments BETWEEN intersections (never overlapping intersections!)
	for rc in road_coords:
		for i in range(GRID_MIN, GRID_MAX):
			var mid := (float(i) + 0.5) * CELL_SIZE
			# North-South segment double yellow centerlines + dashed white lane edges
			for off in [-0.18, 0.18]:
				var line := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.12, 0.018, seg_len)
				line.mesh = bm
				line.material_override = yellow_mat
				line.position = Vector3(rc + off, 0.012, mid)
				add_child(line)
			for dash in range(-3, 4):
				for lane_x in [-3.4, 3.4]:
					var dl := MeshInstance3D.new()
					var dbm := BoxMesh.new()
					dbm.size = Vector3(0.10, 0.016, 2.2)
					dl.mesh = dbm
					dl.material_override = white_mat
					dl.position = Vector3(rc + lane_x, 0.012, mid + float(dash) * 4.5)
					add_child(dl)

			# East-West segment double yellow centerlines + dashed white lane edges
			for off in [-0.18, 0.18]:
				var line2 := MeshInstance3D.new()
				var bm2 := BoxMesh.new()
				bm2.size = Vector3(seg_len, 0.018, 0.12)
				line2.mesh = bm2
				line2.material_override = yellow_mat
				line2.position = Vector3(mid, 0.012, rc + off)
				add_child(line2)
			for dash in range(-3, 4):
				for lane_z in [-3.4, 3.4]:
					var dl2 := MeshInstance3D.new()
					var dbm2 := BoxMesh.new()
					dbm2.size = Vector3(2.2, 0.016, 0.10)
					dl2.mesh = dbm2
					dl2.material_override = white_mat
					dl2.position = Vector3(mid + float(dash) * 4.5, 0.012, rc + lane_z)
					add_child(dl2)

	# Clean Zebra Crosswalks + White Stop Bars on all 4 approaches of every intersection
	for rx in road_coords:
		for rz in road_coords:
			for side in [-1.0, 1.0]:
				var sb_ns := MeshInstance3D.new()
				var sbm1 := BoxMesh.new()
				sbm1.size = Vector3(6.0, 0.018, 0.35)
				sb_ns.mesh = sbm1
				sb_ns.material_override = white_mat
				sb_ns.position = Vector3(rx + side * 3.5, 0.014, rz + side * (ROAD_WIDTH * 0.5 + 3.2))
				add_child(sb_ns)

				var sb_ew := MeshInstance3D.new()
				var sbm2 := BoxMesh.new()
				sbm2.size = Vector3(0.35, 0.018, 6.0)
				sb_ew.mesh = sbm2
				sb_ew.material_override = white_mat
				sb_ew.position = Vector3(rx + side * (ROAD_WIDTH * 0.5 + 3.2), 0.014, rz - side * 3.5)
				add_child(sb_ew)

			for s in range(-3, 4):
				for side in [-1.0, 1.0]:
					var cw_ns := MeshInstance3D.new()
					var m1 := BoxMesh.new()
					m1.size = Vector3(0.65, 0.018, 2.4)
					cw_ns.mesh = m1
					cw_ns.material_override = white_mat
					cw_ns.position = Vector3(rx + float(s) * 1.65, 0.015, rz + side * (ROAD_WIDTH * 0.5 + 1.2))
					add_child(cw_ns)

					var cw_ew := MeshInstance3D.new()
					var m2 := BoxMesh.new()
					m2.size = Vector3(2.4, 0.018, 0.65)
					cw_ew.mesh = m2
					cw_ew.material_override = white_mat
					cw_ew.position = Vector3(rx + side * (ROAD_WIDTH * 0.5 + 1.2), 0.015, rz + float(s) * 1.65)
					add_child(cw_ew)

func _build_vice_block(gx: int, gz: int, center: Vector3, lamp_mat: StandardMaterial3D) -> void:
	# Raised clean concrete sidewalk with curb border
	var sidewalk := StaticBody3D.new()
	var sw_mesh := MeshInstance3D.new()
	var sw_box := BoxMesh.new()
	sw_box.size = Vector3(BLOCK_SIZE, 0.22, BLOCK_SIZE)
	sw_mesh.mesh = sw_box
	sw_mesh.position = Vector3(center.x, 0.11, center.z)
	var sw_mat := StandardMaterial3D.new()
	var sw_tex := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_diff.jpg")
	if sw_tex == null:
		sw_tex = GameManager.load_texture_runtime("res://assets/textures/sidewalk_concrete.jpg")
	var sw_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_nor.jpg")
	if sw_nrm == null:
		sw_nrm = GameManager.load_normal_runtime("res://assets/textures/sidewalk_concrete.jpg", 2.0)
	var sw_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_rough.jpg")
	if sw_tex:
		sw_mat.albedo_texture = sw_tex
		sw_mat.uv1_triplanar = true
		sw_mat.uv1_scale = Vector3(0.26, 0.26, 0.26)
		sw_mat.albedo_color = Color(0.76, 0.75, 0.73)
	else:
		sw_mat.albedo_color = Color(0.68, 0.67, 0.65)
	if sw_nrm:
		sw_mat.normal_enabled = true
		sw_mat.normal_texture = sw_nrm
		sw_mat.normal_scale = 0.95
	if sw_rgh:
		sw_mat.roughness_texture = sw_rgh
	sw_mat.roughness = 0.84
	sw_mesh.material_override = sw_mat
	sidewalk.add_child(sw_mesh)

	var sw_col := CollisionShape3D.new()
	var sw_shape := BoxShape3D.new()
	sw_shape.size = sw_box.size
	sw_col.shape = sw_shape
	sw_col.position = sw_mesh.position
	sidewalk.add_child(sw_col)
	add_child(sidewalk)

	# Lush Vice City Street Life: Palms, Lamps, Benches, Trash Bins, Fire Hydrants, Cafe Patio Tables & Flower Planters!
	var corner_off := BLOCK_SIZE * 0.5 - 1.4
	_build_street_lamp(Vector3(center.x - corner_off, 0.22, center.z - corner_off), lamp_mat)
	_build_street_lamp(Vector3(center.x + corner_off, 0.22, center.z + corner_off), lamp_mat)
	_build_palm_tree(Vector3(center.x + corner_off, 0.22, center.z - corner_off))
	_build_palm_tree(Vector3(center.x - corner_off, 0.22, center.z + corner_off))
	_build_palm_tree(Vector3(center.x, 0.22, center.z - corner_off + 0.5))
	_build_pavement_bench(Vector3(center.x + 5.2 if (gz != 1) else center.x, 0.22, center.z + corner_off - 0.3), 0.0)
	_build_pavement_bench(Vector3(center.x - corner_off + 0.3, 0.22, center.z), PI * 0.5)
	_build_street_props(Vector3(center.x - corner_off + 2.2, 0.22, center.z + corner_off - 0.2))
	_build_street_props(Vector3(center.x + corner_off - 2.2, 0.22, center.z - corner_off + 0.2))
	# Sidewalk outdoor patio table & planter box to make avenues feel vibrant and lived-in
	if gz != 1:
		var patio := GameManager.load_glb_runtime("res://assets/models/godot_free/outdoor_table_chair_set_01.glb", 1.65, "max_xz", true)
		if patio != null:
			patio.position = Vector3(center.x + corner_off - 2.0, 0.22, center.z + corner_off - 5.2)
			add_child(patio)
	var fl_planter := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.4, "max_xz", true)
	if fl_planter != null:
		fl_planter.position = Vector3(center.x + 11.4, 0.22, center.z + corner_off - 0.4)
		add_child(fl_planter)
	# Fill open sidewalk gaps around every block with lush coastal greenery & extra street lamps
	_build_street_lamp(Vector3(center.x + corner_off, 0.22, center.z), lamp_mat)
	for gap_off in [Vector3(-corner_off + 0.6, 0.22, -6.5), Vector3(corner_off - 0.6, 0.22, 6.5)]:
		var shrub := GameManager.load_glb_runtime("res://assets/models/godot_free/searsia_lucida.glb", 1.65, "y", true)
		if shrub != null:
			shrub.position = center + gap_off
			add_child(shrub)
	var gap_fern := GameManager.load_glb_runtime("res://assets/models/godot_free/fern_02.glb", 0.9, "y", true)
	if gap_fern != null:
		gap_fern.position = Vector3(center.x - 6.5, 0.22, center.z + corner_off - 0.6)
		add_child(gap_fern)

	# Lush Central Plaza Park right next to spawn (gx == -1, gz == 0)
	if gx == -1 and gz == 0:
		_build_plaza_park(center)
		return

	# 3 FULL WALK-IN, ENTERABLE, INTERACTABLE VICE CITY BUILDINGS right around Ocean Drive!
	if gx == 0 and gz == 0:
		_build_enterable_building(center, "OCEAN VIEW HOTEL", Color(0.96, 0.94, 0.84), Color(0.18, 0.92, 0.88), "hotel", "REST AT HOTEL (+100 HP & ARMOR)")
		return
	if gx == -1 and gz == -1:
		_build_enterable_building(center, "VICE COAST CAFE", Color(0.78, 0.94, 0.90), Color(1.0, 0.42, 0.74), "cafe", "BUY VICE ESPRESSO (-$25)")
		return
	if gx == 0 and gz == -1:
		_build_enterable_building(center, "OCEAN DRIVE GARAGE", Color(0.96, 0.90, 0.78), Color(1.0, 0.72, 0.20), "garage", "COLLECT GARAGE BONUS (+$500)")
		return

	# Iconic Vice City Art Deco Beachfront Hotel Row + bustling flank shops, patio cafes & greenery (fills empty slabs!)
	if gz == 1:
		if gx == -1:
			_build_art_deco_hotel(center, "THE COLONY", Color(0.98, 0.94, 0.88), Color(0.92, 0.28, 0.24), Color(0.18, 0.76, 0.72), 11.5, true)
			_build_plaza_shops_and_life(center, "GELATO BAR", Color(1.0, 0.82, 0.86), Color(0.18, 0.88, 0.84), "SURF & GEAR", Color(0.80, 0.94, 0.92), Color(1.0, 0.44, 0.68))
		elif gx == 0:
			_build_art_deco_hotel(center, "DEACON HOTEL", Color(0.96, 0.84, 0.80), Color(0.98, 0.56, 0.44), Color(0.20, 0.78, 0.74), 16.5, false)
			_build_plaza_shops_and_life(center, "PALM PIZZA", Color(0.98, 0.90, 0.78), Color(1.0, 0.56, 0.22), "BEACH SHOP", Color(0.88, 0.84, 0.96), Color(0.96, 0.36, 0.78))
		else:
			_build_art_deco_hotel(center, "OCEAN VIEW", Color(0.94, 0.95, 0.84), Color(0.92, 0.54, 0.34), Color(0.16, 0.74, 0.68), 18.0, false)
			_build_plaza_shops_and_life(center, "MARINA CAFE", Color(0.82, 0.94, 0.88), Color(0.20, 0.88, 0.80), "SUNSET BAR", Color(0.98, 0.84, 0.78), Color(1.0, 0.48, 0.34))
		return

	# North-East Urban Architectural Apartment Block (real CC0 1K Photogrammetry Urban Facades + Shade Trees!)
	if gx == 1 and gz == -1:
		_build_urban_apartment_block(center)
		return

	# Populate remaining blocks with stylish 1-to-2 story Tropical Bungalows + lush bordered courtyard mini-gardens!
	var shade_tree := GameManager.load_glb_runtime("res://assets/models/godot_free/island_tree_01.glb", 7.2, "y", true)
	if shade_tree != null:
		shade_tree.position = Vector3(center.x, 0.22, center.z)
		add_child(shade_tree)
	# Lush central & side mini-gardens filling the bare grey courtyards & outer edges around the pastel bungalows!
	_build_mini_garden(center + Vector3(0.0, 0.22, 0.0), Vector2(6.0, 6.0), true, true)
	_build_mini_garden(center + Vector3(0.0, 0.22, 9.2), Vector2(4.2, 8.0), true, false)
	_build_mini_garden(center + Vector3(0.0, 0.22, -9.2), Vector2(4.2, 8.0), true, false)
	_build_mini_garden(center + Vector3(-9.2, 0.22, 0.0), Vector2(8.0, 4.2), true, false)
	_build_mini_garden(center + Vector3(9.2, 0.22, 0.0), Vector2(8.0, 4.2), true, false)
	# Manicured perimeter lawn & flowerbed strips framing each bungalow's outer walls (clear of sidewalk props!)
	for sgn_x: float in [-1.0, 1.0]:
		for sgn_z: float in [-1.0, 1.0]:
			_build_mini_garden(center + Vector3(sgn_x * 15.8, 0.22, sgn_z * 8.8), Vector2(1.8, 7.2), true, false)
			_build_mini_garden(center + Vector3(sgn_x * 9.2, 0.22, sgn_z * 15.8), Vector2(7.2, 1.8), true, false)
	for hpos in [Vector2(-15.5, 0.0), Vector2(15.5, 0.0), Vector2(-5.2, -15.5), Vector2(-5.2, 15.5)]:
		var planter := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.6, "max_xz", true)
		if planter != null:
			planter.position = Vector3(center.x + hpos.x, 0.22, center.z + hpos.y)
			add_child(planter)
	var bungalow_offsets := [
		Vector2(-8.8, -8.8),
		Vector2(8.8, -8.8),
		Vector2(-8.8, 8.8),
		Vector2(8.8, 8.8),
	]
	for off in bungalow_offsets:
		var bpos := Vector3(center.x + off.x, 0.22, center.z + off.y)
		_build_vice_bungalow(bpos)

func _build_plaza_shops_and_life(center: Vector3, shop_l: String, wall_l: Color, neon_l: Color, shop_r: String, wall_r: Color, neon_r: Color) -> void:
	# Fill the huge open concrete corners flanking every Art Deco beachfront hotel with cozy pastel shops, cafes & lush mini-gardens!
	_build_coastal_shop(center + Vector3(-11.8, 0.22, 7.6), shop_l, wall_l, neon_l)
	_build_coastal_shop(center + Vector3(11.8, 0.22, 7.6), shop_r, wall_r, neon_r)
	# Lush bordered greenery mini-gardens filling the bare grey rear corners & side strips around every pink hotel!
	_build_mini_garden(center + Vector3(-11.2, 0.22, -10.8), Vector2(9.2, 9.6), true, true)
	_build_mini_garden(center + Vector3(11.2, 0.22, -10.8), Vector2(9.2, 9.6), true, true)
	_build_mini_garden(center + Vector3(0.0, 0.22, -12.6), Vector2(9.2, 5.4), true, false)
	_build_mini_garden(center + Vector3(-6.2, 0.22, -1.0), Vector2(2.0, 6.0), true, false)
	_build_mini_garden(center + Vector3(6.2, 0.22, -1.0), Vector2(2.0, 6.0), true, false)
	_build_mini_garden(center + Vector3(-15.9, 0.22, -1.0), Vector2(2.0, 6.2), true, false)
	_build_mini_garden(center + Vector3(15.9, 0.22, -1.0), Vector2(2.0, 6.2), true, false)
	_build_mini_garden(center + Vector3(-12.2, 0.22, 14.3), Vector2(6.4, 2.0), true, false)
	_build_mini_garden(center + Vector3(12.2, 0.22, 14.3), Vector2(6.4, 2.0), true, false)
	# Extra outdoor patio cafe sets cleanly on the mid-plaza walkways (clear of gardens & shop planters!)
	for p_off in [Vector3(-11.8, 0.22, -1.0), Vector3(11.8, 0.22, -1.0), Vector3(-6.2, 0.22, 13.8), Vector3(6.2, 0.22, 13.8)]:
		var patio_set := GameManager.load_glb_runtime("res://assets/models/godot_free/outdoor_table_chair_set_01.glb", 1.75, "max_xz", true)
		if patio_set != null:
			patio_set.position = center + p_off
			add_child(patio_set)
	# Shade trees & lush coastal shrubs framing the sides of the hotel
	for t_off in [Vector3(-12.8, 0.22, -12.6), Vector3(12.8, 0.22, -12.6)]:
		var itree := GameManager.load_glb_runtime("res://assets/models/godot_free/island_tree_01.glb", 6.2, "y", true)
		if itree != null:
			itree.position = center + t_off
			add_child(itree)
	for s_off in [Vector3(-6.5, 0.22, -11.5), Vector3(6.5, 0.22, -11.5), Vector3(-15.5, 0.22, 0.0), Vector3(15.5, 0.22, 0.0)]:
		var shrub := GameManager.load_glb_runtime("res://assets/models/godot_free/searsia_lucida.glb", 1.8, "y", true)
		if shrub != null:
			shrub.position = center + s_off
			add_child(shrub)
	# Cozy plaza street-performer wooden kiosk cart on the front edge
	var kiosk := GameManager.load_glb_runtime("res://assets/models/godot_free/CoffeeCart_01.glb", 2.25, "max_xz", true)
	if kiosk != null:
		kiosk.position = center + Vector3(0.0, 0.22, 12.2)
		add_child(kiosk)

func _build_mini_garden(pos: Vector3, size_xz: Vector2, with_flowers: bool, with_bollards: bool) -> void:
	# Raised stone-bordered tropical mini-garden with real PBR grass, stepping stones, bushes, ferns, rocks & blossoms!
	var g_root := Node3D.new()
	g_root.position = pos
	var gw: float = size_xz.x
	var gd: float = size_xz.y
	var lawn_h := 0.14
	var curb_h := 0.26
	var curb_t := 0.26

	var grass_mat := StandardMaterial3D.new()
	var g_tex := GameManager.load_texture_runtime("res://assets/textures/ph_grass_diff.jpg")
	if g_tex == null:
		g_tex = GameManager.load_texture_runtime("res://assets/textures/park_grass.jpg")
	var g_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_grass_nor.jpg")
	if g_tex:
		grass_mat.albedo_texture = g_tex
		grass_mat.uv1_triplanar = true
		grass_mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	if g_nrm:
		grass_mat.normal_enabled = true
		grass_mat.normal_texture = g_nrm
		grass_mat.normal_scale = 0.85
	grass_mat.albedo_color = Color(0.56, 0.92, 0.46)
	grass_mat.roughness = 0.92

	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.92, 0.90, 0.86)
	curb_mat.roughness = 0.68

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.76, 0.72, 0.66)
	stone_mat.roughness = 0.78

	# Raised lush grass bed
	var bed := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(gw - curb_t * 1.2, lawn_h, gd - curb_t * 1.2)
	bed.mesh = bmesh
	bed.position = Vector3(0.0, lawn_h * 0.5, 0.0)
	bed.material_override = grass_mat
	g_root.add_child(bed)

	# Crisp low stone border curbs around all 4 edges
	var curb_n_s := BoxMesh.new()
	curb_n_s.size = Vector3(gw, curb_h, curb_t)
	var curb_e_w := BoxMesh.new()
	curb_e_w.size = Vector3(curb_t, curb_h, gd - curb_t * 2.0)
	for cz in [-1.0, 1.0]:
		var cm := MeshInstance3D.new()
		cm.mesh = curb_n_s
		cm.position = Vector3(0.0, curb_h * 0.5, cz * (gd * 0.5 - curb_t * 0.5))
		cm.material_override = curb_mat
		g_root.add_child(cm)
	for cx in [-1.0, 1.0]:
		var cm2 := MeshInstance3D.new()
		cm2.mesh = curb_e_w
		cm2.position = Vector3(cx * (gw * 0.5 - curb_t * 0.5), curb_h * 0.5, 0.0)
		cm2.material_override = curb_mat
		g_root.add_child(cm2)

	# Stepping stones along the longest axis (only on wide garden beds, skip narrow lawn strips)
	var is_narrow := minf(gw, gd) < 2.8
	if not is_narrow:
		var step_mesh := CylinderMesh.new()
		step_mesh.top_radius = 0.34
		step_mesh.bottom_radius = 0.38
		step_mesh.height = 0.05
		var along_x := gw >= gd
		var span: float = (gw if along_x else gd) - 2.2
		var step_count := maxi(2, int(span / 1.45))
		for si in range(step_count):
			var t: float = -0.5 + (float(si) + 0.5) / float(step_count)
			var st := MeshInstance3D.new()
			st.mesh = step_mesh
			st.material_override = stone_mat
			var wobble := sin(float(si) * 2.1) * 0.28
			st.position = Vector3(t * span if along_x else wobble, lawn_h + 0.025, wobble if along_x else t * span)
			g_root.add_child(st)

	# Layered greenery: bushes, ferns, potted accents & natural rocks tucked inside the lawn
	var bush_spots: Array[Vector3] = []
	if is_narrow:
		bush_spots.append(Vector3(0.0, lawn_h, 0.0))
	else:
		bush_spots.append(Vector3(-gw * 0.32, lawn_h, -gd * 0.30))
		bush_spots.append(Vector3(gw * 0.30, lawn_h, gd * 0.28))
		if gw >= 6.0 and gd >= 6.0:
			bush_spots.append(Vector3(gw * 0.28, lawn_h, -gd * 0.30))
			bush_spots.append(Vector3(-gw * 0.30, lawn_h, gd * 0.28))
	for bp: Vector3 in bush_spots:
		var b_node := GameManager.load_glb_runtime("res://assets/models/godot_free/searsia_lucida.glb", _rng.randf_range(1.20 if is_narrow else 1.45, 1.55 if is_narrow else 2.05), "y", true)
		if b_node != null:
			b_node.position = bp
			b_node.rotation.y = _rng.randf_range(0.0, TAU)
			g_root.add_child(b_node)

	var fern_count := clampi(int((gw * gd) / (6.0 if is_narrow else 9.0)), 2, 9)
	for fi in range(fern_count):
		var fx := _rng.randf_range(-gw * 0.36, gw * 0.36)
		var fz := _rng.randf_range(-gd * 0.36, gd * 0.36)
		var f_node := GameManager.load_glb_runtime("res://assets/models/godot_free/fern_02.glb", _rng.randf_range(0.68, 1.05), "y", true)
		if f_node != null:
			f_node.position = Vector3(fx, lawn_h, fz)
			f_node.rotation.y = _rng.randf_range(0.0, TAU)
			g_root.add_child(f_node)

	if not is_narrow:
		var rock := GameManager.load_glb_runtime("res://assets/models/godot_free/coast_rocks_01.glb", 0.95, "max_xz", true)
		if rock != null:
			rock.position = Vector3(-gw * 0.24, lawn_h - 0.05, gd * 0.24)
			g_root.add_child(rock)

	# Vibrant tropical garden flower mounds (hibiscus, bougainvillea, marigold, jasmine!)
	if with_flowers:
		var leaf_mat := StandardMaterial3D.new()
		leaf_mat.albedo_color = Color(0.20, 0.56, 0.22)
		leaf_mat.roughness = 0.80
		var leaf_m := SphereMesh.new()
		leaf_m.radius = 0.36
		leaf_m.height = 0.42
		var bloom_m := SphereMesh.new()
		bloom_m.radius = 0.14
		bloom_m.height = 0.22
		var f_colors := [
			Color(1.0, 0.28, 0.62), # Bougainvillea pink
			Color(1.0, 0.50, 0.26), # Coral hibiscus
			Color(1.0, 0.84, 0.22), # Marigold gold
			Color(0.98, 0.94, 0.98), # Jasmine white
		]
		var fl_count := clampi(int((gw * gd) / 7.5), 4, 12)
		for li in range(fl_count):
			var lx := _rng.randf_range(-gw * 0.38, gw * 0.38)
			var lz := _rng.randf_range(-gd * 0.38, gd * 0.38)
			var mound := MeshInstance3D.new()
			mound.mesh = leaf_m
			mound.material_override = leaf_mat
			mound.position = Vector3(lx, lawn_h + 0.12, lz)
			g_root.add_child(mound)
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = f_colors[li % f_colors.size()]
			fmat.roughness = 0.65
			for bi in range(3):
				var bl := MeshInstance3D.new()
				bl.mesh = bloom_m
				bl.material_override = fmat
				var ba := float(bi) * (TAU / 3.0) + float(li)
				bl.position = Vector3(lx + cos(ba) * 0.18, lawn_h + 0.30, lz + sin(ba) * 0.18)
				g_root.add_child(bl)

	# Low warm garden bollard lights along the stone corners for soft 18:30 evening ambience
	if with_bollards:
		var post_mat := StandardMaterial3D.new()
		post_mat.albedo_color = Color(0.16, 0.18, 0.20)
		post_mat.metallic = 0.6
		post_mat.roughness = 0.4
		var bulb_mat := StandardMaterial3D.new()
		bulb_mat.albedo_color = Color(1.0, 0.86, 0.56)
		bulb_mat.emission_enabled = true
		bulb_mat.emission = Color(1.0, 0.78, 0.38)
		bulb_mat.emission_energy_multiplier = 1.65
		var post_m := CylinderMesh.new()
		post_m.top_radius = 0.05
		post_m.bottom_radius = 0.06
		post_m.height = 0.58
		var cap_m := CylinderMesh.new()
		cap_m.top_radius = 0.08
		cap_m.bottom_radius = 0.08
		cap_m.height = 0.14
		for bx_s: float in [-1.0, 1.0]:
			for bz_s: float in [-1.0, 1.0]:
				var bx: float = bx_s * (gw * 0.5 - 0.55)
				var bz: float = bz_s * (gd * 0.5 - 0.55)
				var bp_m := MeshInstance3D.new()
				bp_m.mesh = post_m
				bp_m.material_override = post_mat
				bp_m.position = Vector3(bx, lawn_h + 0.29, bz)
				g_root.add_child(bp_m)
				var bl_m := MeshInstance3D.new()
				bl_m.mesh = cap_m
				bl_m.material_override = bulb_mat
				bl_m.position = Vector3(bx, lawn_h + 0.60, bz)
				g_root.add_child(bl_m)

	add_child(g_root)

func _build_coastal_shop(pos: Vector3, title: String, wall_col: Color, accent_col: Color) -> void:
	var root := StaticBody3D.new()
	root.position = pos
	var w := 9.2
	var d := 7.6
	var h := 4.4

	var col := CollisionShape3D.new()
	var csh := BoxShape3D.new()
	csh.size = Vector3(w, h, d)
	col.shape = csh
	col.position = Vector3(0.0, h * 0.5, 0.0)
	root.add_child(col)

	var wmat := StandardMaterial3D.new()
	var stucco := GameManager.load_texture_runtime("res://assets/textures/ph_plaster_diff.jpg")
	if stucco:
		wmat.albedo_texture = stucco
		wmat.uv1_triplanar = true
		wmat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	wmat.albedo_color = wall_col
	wmat.roughness = 0.72

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.96, 0.95, 0.94)
	trim.roughness = 0.45

	var awning_mat := StandardMaterial3D.new()
	awning_mat.albedo_color = accent_col.darkened(0.18)
	awning_mat.roughness = 0.55

	var glow_win := StandardMaterial3D.new()
	glow_win.albedo_color = Color(0.95, 0.72, 0.38)
	glow_win.emission_enabled = true
	glow_win.emission = Color(1.0, 0.66, 0.24)
	glow_win.emission_energy_multiplier = 0.58
	glow_win.roughness = 0.16

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.18, 0.16, 0.20)
	frame_mat.roughness = 0.42
	frame_mat.metallic = 0.35

	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.36, 0.20, 0.12)
	door_mat.roughness = 0.58

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	body.mesh = bm
	body.position = Vector3(0.0, h * 0.5, 0.0)
	body.material_override = wmat
	root.add_child(body)

	# Stepped coastal roof cornice + glowing subtle accent strip
	var cornice := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(w + 0.6, 0.42, d + 0.6)
	cornice.mesh = cm
	cornice.position = Vector3(0.0, h + 0.21, 0.0)
	cornice.material_override = trim
	root.add_child(cornice)

	var neon := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(w + 0.7, 0.12, d + 0.7)
	neon.mesh = nm
	neon.position = Vector3(0.0, h + 0.44, 0.0)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = accent_col
	nmat.emission_enabled = true
	nmat.emission = accent_col
	nmat.emission_energy_multiplier = 1.45
	neon.material_override = nmat
	root.add_child(neon)
	# Register shop roof rim & flush corner vertical RGB neon strips into animated coastal light wave!
	var shop_phase := fmod(absf(pos.x * 0.037 + pos.z * 0.019), 1.0)
	_rgb_neon_items.append({"mat": nmat, "light": null, "phase": shop_phase, "speed": 0.06})
	var corner_tube := BoxMesh.new()
	corner_tube.size = Vector3(0.11, h - 0.35, 0.11)
	for cx_s in [-1.0, 1.0]:
		for cz_s in [-1.0, 1.0]:
			var ct := MeshInstance3D.new()
			ct.mesh = corner_tube
			ct.position = Vector3(cx_s * (w * 0.5 + 0.04), h * 0.5, cz_s * (d * 0.5 + 0.04))
			ct.material_override = nmat
			root.add_child(ct)
	var under_led := MeshInstance3D.new()
	var ulm := BoxMesh.new()
	ulm.size = Vector3(w - 0.8, 0.07, 0.08)
	under_led.mesh = ulm
	under_led.position = Vector3(0.0, 2.90, d * 0.5 + 0.12)
	under_led.material_override = nmat
	root.add_child(under_led)

	# Front & back framed storefront windows with dark mullions
	var fwm := BoxMesh.new()
	fwm.size = Vector3(2.4, 1.85, 0.12)
	var wf_border := BoxMesh.new()
	wf_border.size = Vector3(2.62, 2.08, 0.10)
	var mull_v := BoxMesh.new()
	mull_v.size = Vector3(0.10, 1.88, 0.18)
	var mull_h := BoxMesh.new()
	mull_h.size = Vector3(2.44, 0.10, 0.18)
	for z_dir in [1.0, -1.0]:
		var wz: float = z_dir * (d * 0.5 + 0.06)
		for side_s in [-1.0, 1.0]:
			var wx: float = side_s * 2.45
			var fr := MeshInstance3D.new()
			fr.mesh = wf_border
			fr.position = Vector3(wx, 1.85, wz - z_dir * 0.02)
			fr.material_override = frame_mat
			root.add_child(fr)
			var fw := MeshInstance3D.new()
			fw.mesh = fwm
			fw.position = Vector3(wx, 1.85, wz)
			fw.material_override = glow_win
			root.add_child(fw)
			var mv := MeshInstance3D.new()
			mv.mesh = mull_v
			mv.position = Vector3(wx, 1.85, wz)
			mv.material_override = frame_mat
			root.add_child(mv)
			var mh := MeshInstance3D.new()
			mh.mesh = mull_h
			mh.position = Vector3(wx, 1.85, wz)
			mh.material_override = frame_mat
			root.add_child(mh)

	# Side framed storefront windows so shops look detailed from every angle
	var swm := BoxMesh.new()
	swm.size = Vector3(0.12, 1.75, 2.8)
	var sw_border := BoxMesh.new()
	sw_border.size = Vector3(0.10, 1.98, 3.04)
	var smull_v := BoxMesh.new()
	smull_v.size = Vector3(0.18, 1.78, 0.10)
	for x_dir in [-1.0, 1.0]:
		var sx: float = x_dir * (w * 0.5 + 0.06)
		var sfr := MeshInstance3D.new()
		sfr.mesh = sw_border
		sfr.position = Vector3(sx - x_dir * 0.02, 1.95, 0.0)
		sfr.material_override = frame_mat
		root.add_child(sfr)
		var sw := MeshInstance3D.new()
		sw.mesh = swm
		sw.position = Vector3(sx, 1.95, 0.0)
		sw.material_override = glow_win
		root.add_child(sw)
		var smv := MeshInstance3D.new()
		smv.mesh = smull_v
		smv.position = Vector3(sx, 1.95, 0.0)
		smv.material_override = frame_mat
		root.add_child(smv)

	# Framed wooden entry door + brass handle
	var d_frame := MeshInstance3D.new()
	var dfm := BoxMesh.new()
	dfm.size = Vector3(1.72, 2.68, 0.14)
	d_frame.mesh = dfm
	d_frame.position = Vector3(0.0, 1.34, d * 0.5 + 0.04)
	d_frame.material_override = frame_mat
	root.add_child(d_frame)

	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(1.48, 2.52, 0.18)
	door.mesh = dm
	door.position = Vector3(0.0, 1.26, d * 0.5 + 0.08)
	door.material_override = door_mat
	root.add_child(door)

	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.08, 0.28, 0.10)
	handle.mesh = hm
	handle.position = Vector3(0.46, 1.18, d * 0.5 + 0.20)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.92, 0.76, 0.32)
	hmat.metallic = 0.85
	hmat.roughness = 0.25
	handle.material_override = hmat
	root.add_child(handle)

	var awning := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(w - 0.6, 0.18, 1.75)
	awning.mesh = am
	awning.position = Vector3(0.0, 3.05, d * 0.5 + 0.85)
	awning.rotation_degrees.x = 12.0
	awning.material_override = awning_mat
	root.add_child(awning)

	# Bold dark fascia signboard so shop titles pop clearly against pastel stucco
	var sboard := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(5.6, 0.78, 0.16)
	sboard.mesh = sbm
	sboard.position = Vector3(0.0, 3.78, d * 0.5 + 0.14)
	sboard.material_override = frame_mat
	root.add_child(sboard)

	var sign_lbl := Label3D.new()
	sign_lbl.text = title
	sign_lbl.font_size = 56
	sign_lbl.pixel_size = 0.0085
	sign_lbl.modulate = accent_col.lightened(0.38)
	sign_lbl.outline_size = 10
	sign_lbl.position = Vector3(0.0, 3.78, d * 0.5 + 0.25)
	root.add_child(sign_lbl)

	# Sidewalk planters tucked neatly against storefront wall (clear of café patio chairs)
	for px in [-3.1, 3.1]:
		var pl := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.15, "max_xz", true)
		if pl != null:
			pl.position = Vector3(px, 0.0, d * 0.5 + 0.72)
			root.add_child(pl)

	add_child(root)

func _add_neon_ring(parent: Node3D, base_pos: Vector3, x_min: float, x_max: float, z_min: float, z_max: float, y: float, thick: float, mat: StandardMaterial3D) -> void:
	var w := x_max - x_min
	var d := z_max - z_min
	var cx := (x_min + x_max) * 0.5
	var cz := (z_min + z_max) * 0.5
	var m_fb := BoxMesh.new()
	m_fb.size = Vector3(w + thick, thick, thick)
	var m_lr := BoxMesh.new()
	m_lr.size = Vector3(thick, thick, d + thick)
	for z_edge in [z_min, z_max]:
		var bar := MeshInstance3D.new()
		bar.mesh = m_fb
		bar.material_override = mat
		bar.position = base_pos + Vector3(cx, y, z_edge)
		parent.add_child(bar)
	for x_edge in [x_min, x_max]:
		var bar2 := MeshInstance3D.new()
		bar2.mesh = m_lr
		bar2.material_override = mat
		bar2.position = base_pos + Vector3(x_edge, y, cz)
		parent.add_child(bar2)

func _make_rgb_mat(phase: float) -> StandardMaterial3D:
	var c := Color.from_hsv(fmod(phase, 1.0), 0.88, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.65
	m.roughness = 0.25
	return m

func _attach_hotel_rgb_lights(body: StaticBody3D, base_pos: Vector3, base_phase: float) -> void:
	# Exact-aligned Miami South Beach RGB neon outline hugged flush to hotel_thrixel.glb stucco corners!
	var tiers := [
		[-4.42, 4.42, -4.84, 4.44, 3.85, 0.14, 0.00],  # Lobby collar
		[-4.80, 4.80, -4.94, 4.46, 8.40, 0.14, 0.18],  # Floor 2 ledge
		[-4.84, 4.84, -4.98, 4.48, 13.0, 0.14, 0.36],  # Floor 3 ledge
		[-4.76, 4.76, -4.90, 4.42, 17.8, 0.16, 0.54],  # Roof cornice
		[-1.50, 1.50, 0.94, 4.18, 21.8, 0.14, 0.72],   # Art Deco crown tower
	]
	for t: Array in tiers:
		var ph: float = fmod(base_phase + float(t[6]), 1.0)
		var rmat := _make_rgb_mat(ph)
		_add_neon_ring(body, base_pos, float(t[0]), float(t[1]), float(t[2]), float(t[3]), float(t[4]), float(t[5]), rmat)
		_rgb_neon_items.append({"mat": rmat, "light": null, "phase": ph, "speed": 0.075})

	# 4 vertical RGB neon corner fins hugging the pink tower stucco corners (y=3.85 -> 17.8)
	var v_mat := _make_rgb_mat(base_phase + 0.28)
	var v_mesh := BoxMesh.new()
	v_mesh.size = Vector3(0.16, 13.95, 0.16)
	for vx in [-4.76, 4.76]:
		for vz in [-4.90, 4.42]:
			var fin := MeshInstance3D.new()
			fin.mesh = v_mesh
			fin.material_override = v_mat
			fin.position = base_pos + Vector3(vx, 10.82, vz)
			body.add_child(fin)
	_rgb_neon_items.append({"mat": v_mat, "light": null, "phase": fmod(base_phase + 0.28, 1.0), "speed": 0.075})

	# Glowing RGB crown spire beacon at exact top tip (y=25.4, z=+2.71)
	var b_mat := _make_rgb_mat(base_phase + 0.85)
	var beacon := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.28
	bm.height = 0.56
	beacon.mesh = bm
	beacon.material_override = b_mat
	beacon.position = base_pos + Vector3(0.0, 25.45, 2.71)
	body.add_child(beacon)
	_rgb_neon_items.append({"mat": b_mat, "light": null, "phase": fmod(base_phase + 0.85, 1.0), "speed": 0.11})

	# 4 soft shadowless RGB wall-wash OmniLight3Ds painting the pink Art Deco stucco facades!
	var wash_spots := [
		[Vector3(0.0, 10.2, 8.2), 0.00],    # Front facade (Ocean Beach side)
		[Vector3(0.0, 10.2, -8.8), 0.32],   # Back facade (city street side, seen in user screenshots!)
		[Vector3(-8.4, 10.2, 0.0), 0.55],   # West facade
		[Vector3(8.4, 10.2, 0.0), 0.78],    # East facade
	]
	for ws: Array in wash_spots:
		var lt := OmniLight3D.new()
		lt.position = base_pos + (ws[0] as Vector3)
		lt.omni_range = 17.5
		lt.light_energy = 1.85
		lt.shadow_enabled = false
		var wph: float = fmod(base_phase + float(ws[1]), 1.0)
		lt.light_color = Color.from_hsv(wph, 0.82, 1.0)
		body.add_child(lt)
		_rgb_neon_items.append({"mat": null, "light": lt, "phase": wph, "speed": 0.075})

func _build_art_deco_hotel(center: Vector3, title: String, wall_col: Color, accent_col: Color, awning_col: Color, h: float, has_medallions: bool) -> void:
	# Iconic Miami / Vice City Art Deco Beachfront Hotel (like Deacon Hotel & Ocean View Hotel in Images 2 & 3!)
	var body := StaticBody3D.new()
	var w := 28.0
	var d := 19.0
	var base_pos := Vector3(center.x, 0.22, center.z - 2.0)

	# Use real Thrixel 3D GLB Beachfront Hotel model with exact-aligned RGB Vice City neon lighting!
	var glb_hotel := GameManager.load_glb_runtime("res://assets/models/thrixel/hotel_thrixel.glb", 26.0, "y", true)
	if glb_hotel != null:
		glb_hotel.position = Vector3(base_pos.x, base_pos.y, base_pos.z)
		body.add_child(glb_hotel)
		# Properly aligned dark fascia sign right on the real front entrance canopy (z=+4.68 instead of floating +10.5!)
		var h_sboard := MeshInstance3D.new()
		var hsbm := BoxMesh.new()
		hsbm.size = Vector3(5.6, 0.76, 0.18)
		h_sboard.mesh = hsbm
		var hsm := StandardMaterial3D.new()
		hsm.albedo_color = Color(0.14, 0.10, 0.18)
		hsm.roughness = 0.42
		h_sboard.material_override = hsm
		h_sboard.position = Vector3(base_pos.x, base_pos.y + 4.35, base_pos.z + 4.72)
		body.add_child(h_sboard)
		var sign_g := Label3D.new()
		sign_g.text = title
		sign_g.font_size = 56
		sign_g.pixel_size = 0.0085
		sign_g.modulate = Color(1.0, 0.90, 0.76)
		sign_g.outline_size = 10
		sign_g.outline_modulate = Color(0.28, 0.08, 0.22)
		sign_g.position = Vector3(base_pos.x, base_pos.y + 4.35, base_pos.z + 4.86)
		body.add_child(sign_g)
		# Exact-aligned RGB neon outline & soft color-cycling wall wash lights around hotel_thrixel.glb!
		var hotel_phase := fmod(absf(center.x * 0.025 + 0.15), 1.0)
		_attach_hotel_rgb_lights(body, base_pos, hotel_phase)
		# Accurate collision box matching real measured GLB footprint (10.85 x 26.0 x 11.19)
		var col_g := CollisionShape3D.new()
		var sh_g := BoxShape3D.new()
		sh_g.size = Vector3(10.2, 20.0, 10.4)
		col_g.shape = sh_g
		col_g.position = Vector3(base_pos.x, base_pos.y + 10.0, base_pos.z - 0.1)
		body.add_child(col_g)
		add_child(body)
		return
	var wall_mat := StandardMaterial3D.new()
	var stucco_tex := GameManager.load_texture_runtime("res://assets/textures/stucco_facade.jpg")
	var stucco_nrm := GameManager.load_normal_runtime("res://assets/textures/stucco_facade.jpg", 1.6)
	if stucco_tex:
		wall_mat.albedo_texture = stucco_tex
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.06, 0.06, 0.06)
	if stucco_nrm:
		wall_mat.normal_enabled = true
		wall_mat.normal_texture = stucco_nrm
		wall_mat.normal_scale = 0.55
	wall_mat.albedo_color = wall_col
	wall_mat.roughness = 0.56

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = accent_col
	accent_mat.roughness = 0.45

	var awning_mat := StandardMaterial3D.new()
	awning_mat.albedo_color = awning_col
	awning_mat.roughness = 0.42

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(1.0, 0.86, 0.58)
	glass_mat.metallic = 0.18
	glass_mat.roughness = 0.12
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.74, 0.34)
	glass_mat.emission_energy_multiplier = 1.25

	# Main hotel facade block
	var main_m := MeshInstance3D.new()
	var mbm := BoxMesh.new()
	mbm.size = Vector3(w, h, d)
	main_m.mesh = mbm
	main_m.position = Vector3(base_pos.x, base_pos.y + h * 0.5, base_pos.z)
	main_m.material_override = wall_mat
	body.add_child(main_m)

	# Stepped Art Deco Center Crown Tower
	var crown := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(w * 0.42, 3.2, d * 0.82)
	crown.mesh = cbm
	crown.position = Vector3(base_pos.x, base_pos.y + h + 1.6, base_pos.z)
	crown.material_override = wall_mat
	body.add_child(crown)

	# Ground-floor terracotta/coral colonnade lobby base + panoramic lobby windows
	var lobby := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(w + 0.6, 3.8, d + 0.6)
	lobby.mesh = lbm
	lobby.position = Vector3(base_pos.x, base_pos.y + 1.9, base_pos.z)
	lobby.material_override = accent_mat
	body.add_child(lobby)

	var lobby_glass := MeshInstance3D.new()
	var lgm := BoxMesh.new()
	lgm.size = Vector3(w - 3.0, 2.5, 0.25)
	lobby_glass.mesh = lgm
	lobby_glass.position = Vector3(base_pos.x, base_pos.y + 1.85, base_pos.z + d * 0.5 + 0.35)
	lobby_glass.material_override = glass_mat
	body.add_child(lobby_glass)

	# Turquoise Art Deco Canopy Eyebrows + 3D Recessed Glass Window Bays & Balcony Railings across every floor!
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.95, 0.95, 0.96)
	rail_mat.metallic = 0.5
	rail_mat.roughness = 0.35

	var floor_y := 4.0
	while floor_y < h - 1.0:
		var eyebrow := MeshInstance3D.new()
		var ebm := BoxMesh.new()
		ebm.size = Vector3(w + 1.2, 0.32, 1.45)
		eyebrow.mesh = ebm
		eyebrow.position = Vector3(base_pos.x, base_pos.y + floor_y, base_pos.z + d * 0.5 + 0.60)
		eyebrow.material_override = awning_mat
		body.add_child(eyebrow)

		# 3D Recessed Glass Windows & Balcony Railings along front facade
		for wx in [-9.6, -4.8, 0.0, 4.8, 9.6]:
			var win := MeshInstance3D.new()
			var wbm := BoxMesh.new()
			wbm.size = Vector3(3.1, 2.0, 0.18)
			win.mesh = wbm
			win.position = Vector3(base_pos.x + wx, base_pos.y + floor_y + 1.65, base_pos.z + d * 0.5 + 0.04)
			win.material_override = glass_mat
			body.add_child(win)

			var rail := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(3.4, 0.85, 0.12)
			rail.mesh = rbm
			rail.position = Vector3(base_pos.x + wx, base_pos.y + floor_y + 0.58, base_pos.z + d * 0.5 + 1.15)
			rail.material_override = rail_mat
			body.add_child(rail)
		floor_y += 3.6

	# Vertical Art Deco Decorative Fins flanking center bay
	for fx in [-w * 0.22, w * 0.22]:
		var fin := MeshInstance3D.new()
		var fbm := BoxMesh.new()
		fbm.size = Vector3(0.65, h + 2.6, 0.95)
		fin.mesh = fbm
		fin.position = Vector3(base_pos.x + fx, base_pos.y + (h + 2.6) * 0.5, base_pos.z + d * 0.5 + 0.2)
		fin.material_override = accent_mat
		body.add_child(fin)

	# Iconic Circular Red/Coral Art Deco Medallions (like left building in Image 2!)
	if has_medallions:
		for mx in [-w * 0.34, w * 0.34]:
			var med := MeshInstance3D.new()
			var mcm := CylinderMesh.new()
			mcm.top_radius = 1.15
			mcm.bottom_radius = 1.15
			mcm.height = 0.28
			med.mesh = mcm
			med.rotation_degrees.x = 90.0
			med.position = Vector3(base_pos.x + mx, base_pos.y + h - 1.8, base_pos.z + d * 0.5 + 0.15)
			med.material_override = accent_mat
			body.add_child(med)

	# Iconic Glowing Vice City Hotel Sign facing Ocean Beach
	var sign_lbl := Label3D.new()
	sign_lbl.text = title
	sign_lbl.font_size = 56
	sign_lbl.modulate = Color(1.0, 0.86, 0.72)
	sign_lbl.outline_size = 10
	sign_lbl.outline_modulate = Color(0.28, 0.12, 0.12)
	sign_lbl.position = Vector3(base_pos.x, base_pos.y + 4.8, base_pos.z + d * 0.5 + 0.72)
	body.add_child(sign_lbl)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, h + 3.0, d)
	col.shape = shape
	col.position = Vector3(base_pos.x, base_pos.y + (h + 3.0) * 0.5, base_pos.z)
	body.add_child(col)
	add_child(body)

func _build_enterable_building(center: Vector3, title: String, wall_col: Color, neon_col: Color, action_id: String, prompt_label: String) -> void:
	# Walk-in enterable building with wide open doorway, tiled interior floor, furniture, warm interior light & [E] interactive station!
	var b_root := Node3D.new()
	b_root.position = Vector3(center.x, 0.22, center.z)
	add_child(b_root)

	# Wrap every enterable building (Hotel, Cafe, Garage) in lush side, rear & doorway-flanking grass gardens!
	_build_mini_garden(center + Vector3(-13.2, 0.22, 0.0), Vector2(6.0, 13.4), true, true)
	_build_mini_garden(center + Vector3(13.2, 0.22, 0.0), Vector2(6.0, 13.4), true, true)
	_build_mini_garden(center + Vector3(0.0, 0.22, -12.4), Vector2(16.0, 5.2), true, false)
	_build_mini_garden(center + Vector3(-6.8, 0.22, 11.6), Vector2(6.6, 3.4), true, false)
	_build_mini_garden(center + Vector3(6.8, 0.22, 11.6), Vector2(6.6, 3.4), true, false)

	var w := 18.0
	var d := 16.0
	var h := 6.2
	var wall_t := 0.55

	var wall_mat := StandardMaterial3D.new()
	var stucco_tex := GameManager.load_texture_runtime("res://assets/textures/ph_plaster_diff.jpg")
	if stucco_tex == null:
		stucco_tex = GameManager.load_texture_runtime("res://assets/textures/stucco_facade.jpg")
	var stucco_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_plaster_nor.jpg")
	if stucco_nrm == null:
		stucco_nrm = GameManager.load_normal_runtime("res://assets/textures/stucco_facade.jpg", 1.8)
	var stucco_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_plaster_rough.jpg")
	if stucco_tex:
		wall_mat.albedo_texture = stucco_tex
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	if stucco_nrm:
		wall_mat.normal_enabled = true
		wall_mat.normal_texture = stucco_nrm
		wall_mat.normal_scale = 0.90
	if stucco_rgh:
		wall_mat.roughness_texture = stucco_rgh
	wall_mat.albedo_color = wall_col.darkened(0.08)
	wall_mat.roughness = 0.72

	var floor_mat := StandardMaterial3D.new()
	var tile_tex := GameManager.load_texture_runtime("res://assets/textures/ph_interior_tile_diff.jpg")
	var tile_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_interior_tile_nor.jpg")
	var tile_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_interior_tile_rough.jpg")
	if tile_tex:
		floor_mat.albedo_texture = tile_tex
		floor_mat.uv1_triplanar = true
		floor_mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
		floor_mat.albedo_color = Color(0.90, 0.88, 0.84)
	else:
		floor_mat.albedo_color = Color(0.92, 0.88, 0.82)
	if tile_nrm:
		floor_mat.normal_enabled = true
		floor_mat.normal_texture = tile_nrm
		floor_mat.normal_scale = 0.65
	if tile_rgh:
		floor_mat.roughness_texture = tile_rgh
	floor_mat.roughness = 0.32
	floor_mat.metallic = 0.08

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.96, 0.96, 0.97)
	trim_mat.roughness = 0.4

	var neon_mat := StandardMaterial3D.new()
	neon_mat.albedo_color = neon_col
	neon_mat.emission_enabled = true
	neon_mat.emission = neon_col
	neon_mat.emission_energy_multiplier = 2.6

	# Interior polished tile floor
	var flr := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(w, 0.14, d)
	flr.mesh = fm
	flr.position = Vector3(0.0, 0.07, 0.0)
	flr.material_override = floor_mat
	b_root.add_child(flr)

	# Helper to add solid wall with collision
	var add_wall := func(sz: Vector3, pos: Vector3, mat: Material) -> void:
		var sb := StaticBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
		mi.position = pos
		mi.material_override = mat
		sb.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = sz
		col.shape = sh
		col.position = pos
		sb.add_child(col)
		b_root.add_child(sb)

	# Back wall, Left wall, Right wall, Roof ceiling
	add_wall.call(Vector3(w, h, wall_t), Vector3(0.0, h * 0.5, -d * 0.5), wall_mat)
	add_wall.call(Vector3(wall_t, h, d), Vector3(-w * 0.5, h * 0.5, 0.0), wall_mat)
	add_wall.call(Vector3(wall_t, h, d), Vector3(w * 0.5, h * 0.5, 0.0), wall_mat)
	add_wall.call(Vector3(w + 1.4, 0.6, d + 1.4), Vector3(0.0, h + 0.3, 0.0), trim_mat)

	# Front wall with WIDE OPEN 5.0m WALK-IN DOORWAY on +Z side!
	var side_w := (w - 5.0) * 0.5
	add_wall.call(Vector3(side_w, h, wall_t), Vector3(-(w * 0.5 - side_w * 0.5), h * 0.5, d * 0.5), wall_mat)
	add_wall.call(Vector3(side_w, h, wall_t), Vector3(w * 0.5 - side_w * 0.5, h * 0.5, d * 0.5), wall_mat)
	add_wall.call(Vector3(5.2, 2.0, wall_t), Vector3(0.0, h - 1.0, d * 0.5), wall_mat) # Header above doorway

	# Proper Coastal House Architecture: Stone Plinth, Pitched Terracotta Roof, Framed Mullioned Windows, Portico & Open Double Wooden Doors!
	var ext_glass_mat := StandardMaterial3D.new()
	ext_glass_mat.albedo_color = Color(1.0, 0.88, 0.62)
	ext_glass_mat.metallic = 0.16
	ext_glass_mat.roughness = 0.12
	ext_glass_mat.emission_enabled = true
	ext_glass_mat.emission = Color(1.0, 0.78, 0.38)
	ext_glass_mat.emission_energy_multiplier = 1.15

	var stone_plinth_mat := StandardMaterial3D.new()
	stone_plinth_mat.albedo_color = Color(0.76, 0.71, 0.63)
	stone_plinth_mat.roughness = 0.86

	var wood_door_mat := StandardMaterial3D.new()
	wood_door_mat.albedo_color = Color(0.36, 0.20, 0.11)
	wood_door_mat.roughness = 0.56

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.72, 0.32)
	brass_mat.metallic = 0.90
	brass_mat.roughness = 0.26

	var roof_mat := StandardMaterial3D.new()
	var roof_tex := GameManager.load_texture_runtime("res://assets/textures/ph_roof_diff.jpg")
	if roof_tex:
		roof_mat.albedo_texture = roof_tex
		roof_mat.uv1_triplanar = true
		roof_mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	roof_mat.albedo_color = Color(0.82, 0.38, 0.28)
	roof_mat.roughness = 0.78

	# Wrap-around stone plinth base
	for plinth_cfg in [
		[Vector3(w + 0.4, 0.68, 0.72), Vector3(0.0, 0.34, -d * 0.5 - 0.1)],
		[Vector3(0.72, 0.68, d + 0.4), Vector3(-w * 0.5 - 0.1, 0.34, 0.0)],
		[Vector3(0.72, 0.68, d + 0.4), Vector3(w * 0.5 + 0.1, 0.34, 0.0)],
		[Vector3(side_w + 0.25, 0.68, 0.72), Vector3(-(w * 0.5 - side_w * 0.5), 0.34, d * 0.5 + 0.1)],
		[Vector3(side_w + 0.25, 0.68, 0.72), Vector3(w * 0.5 - side_w * 0.5, 0.34, d * 0.5 + 0.1)],
	]:
		var pl := MeshInstance3D.new()
		var plbm := BoxMesh.new()
		plbm.size = plinth_cfg[0]
		pl.mesh = plbm
		pl.position = plinth_cfg[1]
		pl.material_override = stone_plinth_mat
		b_root.add_child(pl)

	# 3D Corner Pilasters
	for cx in [-w * 0.5, w * 0.5]:
		for cz in [-d * 0.5, d * 0.5]:
			var cp := MeshInstance3D.new()
			var cpm := BoxMesh.new()
			cpm.size = Vector3(0.85, h + 0.25, 0.85)
			cp.mesh = cpm
			cp.position = Vector3(cx, h * 0.5, cz)
			cp.material_override = trim_mat
			b_root.add_child(cp)

	# Pitched Terracotta Tile Roof with clean overhanging eaves!
	var pitched_roof := MeshInstance3D.new()
	var prm := PrismMesh.new()
	prm.size = Vector3(d + 2.6, 2.8, w + 2.6)
	pitched_roof.mesh = prm
	pitched_roof.rotation.y = PI * 0.5
	pitched_roof.position = Vector3(0.0, h + 1.98, 0.0)
	pitched_roof.material_override = roof_mat
	b_root.add_child(pitched_roof)

	# Front Entrance Portico Porch + Two Columns + Open Double Wooden Entry Doors!
	var canopy := MeshInstance3D.new()
	var cpbm := BoxMesh.new()
	cpbm.size = Vector3(6.8, 0.36, 2.55)
	canopy.mesh = cpbm
	canopy.position = Vector3(0.0, 4.32, d * 0.5 + 1.18)
	canopy.material_override = trim_mat
	b_root.add_child(canopy)

	var canopy_cap := MeshInstance3D.new()
	var ccm := BoxMesh.new()
	ccm.size = Vector3(7.1, 0.24, 2.8)
	canopy_cap.mesh = ccm
	canopy_cap.position = Vector3(0.0, 4.58, d * 0.5 + 1.18)
	canopy_cap.material_override = roof_mat
	b_root.add_child(canopy_cap)

	for col_x in [-2.85, 2.85]:
		var pcol := MeshInstance3D.new()
		var pcm := CylinderMesh.new()
		pcm.top_radius = 0.20
		pcm.bottom_radius = 0.24
		pcm.height = 4.25
		pcol.mesh = pcm
		pcol.position = Vector3(col_x, 2.12, d * 0.5 + 2.15)
		pcol.material_override = trim_mat
		b_root.add_child(pcol)
		# Brass warm wall sconce flanking entry doors
		var sconce := MeshInstance3D.new()
		var scm := BoxMesh.new()
		scm.size = Vector3(0.22, 0.42, 0.24)
		sconce.mesh = scm
		sconce.position = Vector3(col_x * 1.05, 2.65, d * 0.5 + 0.35)
		var sc_mat := StandardMaterial3D.new()
		sc_mat.albedo_color = Color(1.0, 0.90, 0.65)
		sc_mat.emission_enabled = true
		sc_mat.emission = Color(1.0, 0.80, 0.42)
		sc_mat.emission_energy_multiplier = 2.6
		sconce.material_override = sc_mat
		b_root.add_child(sconce)

	# White Door Frame & Open Double Wooden Doors (swung inward/open so player walks right inside!)
	var door_header := MeshInstance3D.new()
	var dhm := BoxMesh.new()
	dhm.size = Vector3(5.35, 0.36, 0.78)
	door_header.mesh = dhm
	door_header.position = Vector3(0.0, 4.12, d * 0.5)
	door_header.material_override = trim_mat
	b_root.add_child(door_header)
	for side_s in [-1.0, 1.0]:
		var jamb := MeshInstance3D.new()
		var jbm := BoxMesh.new()
		jbm.size = Vector3(0.28, 4.15, 0.76)
		jamb.mesh = jbm
		jamb.position = Vector3(side_s * 2.55, 2.08, d * 0.5)
		jamb.material_override = trim_mat
		b_root.add_child(jamb)
		# Hinged wooden door panel swung open into the lobby!
		var d_pivot := Node3D.new()
		d_pivot.position = Vector3(side_s * 2.38, 0.0, d * 0.5 - 0.08)
		d_pivot.rotation.y = side_s * 1.18 # Wide open welcoming doors!
		var d_leaf := MeshInstance3D.new()
		var dlm := BoxMesh.new()
		dlm.size = Vector3(1.85, 3.85, 0.14)
		d_leaf.mesh = dlm
		d_leaf.position = Vector3(-side_s * 0.92, 1.95, 0.0)
		d_leaf.material_override = wood_door_mat
		d_pivot.add_child(d_leaf)
		# Glass window insert on upper half of door
		var d_win := MeshInstance3D.new()
		var dwm := BoxMesh.new()
		dwm.size = Vector3(1.18, 1.55, 0.18)
		d_win.mesh = dwm
		d_win.position = Vector3(-side_s * 0.92, 2.65, 0.0)
		d_win.material_override = ext_glass_mat
		d_pivot.add_child(d_win)
		# Brass door handle
		var d_knob := MeshInstance3D.new()
		var dkm := SphereMesh.new()
		dkm.radius = 0.08
		d_knob.mesh = dkm
		d_knob.position = Vector3(-side_s * 1.62, 1.48, 0.12)
		d_knob.material_override = brass_mat
		d_pivot.add_child(d_knob)
		b_root.add_child(d_pivot)

	# Helper to build crisp framed + mullioned residential/coastal windows (replaces flat black boxes!)
	var add_framed_window := func(pos: Vector3, win_w: float, win_h: float, rot_y: float) -> void:
		var wr := Node3D.new()
		wr.position = pos
		wr.rotation.y = rot_y
		var frame := MeshInstance3D.new()
		var frbm := BoxMesh.new()
		frbm.size = Vector3(win_w + 0.34, win_h + 0.34, 0.22)
		frame.mesh = frbm
		frame.material_override = trim_mat
		wr.add_child(frame)
		var glass := MeshInstance3D.new()
		var gbm := BoxMesh.new()
		gbm.size = Vector3(win_w, win_h, 0.26)
		glass.mesh = gbm
		glass.material_override = ext_glass_mat
		wr.add_child(glass)
		var sill := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(win_w + 0.52, 0.18, 0.42)
		sill.mesh = sbm
		sill.position = Vector3(0.0, -(win_h * 0.5 + 0.16), 0.10)
		sill.material_override = trim_mat
		wr.add_child(sill)
		var m_v := MeshInstance3D.new()
		var mvbm := BoxMesh.new()
		mvbm.size = Vector3(0.08, win_h, 0.30)
		m_v.mesh = mvbm
		m_v.material_override = trim_mat
		wr.add_child(m_v)
		var m_h := MeshInstance3D.new()
		var mhbm := BoxMesh.new()
		mhbm.size = Vector3(win_w, 0.08, 0.30)
		m_h.mesh = mhbm
		m_h.material_override = trim_mat
		wr.add_child(m_h)
		b_root.add_child(wr)

	for wx in [-5.85, 5.85]:
		add_framed_window.call(Vector3(wx, 2.35, d * 0.5 + 0.24), 2.85, 2.15, 0.0)
		add_framed_window.call(Vector3(wx, 4.75, d * 0.5 + 0.24), 2.35, 1.35, 0.0)
		var ent_planter := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.35, "max_xz", true)
		if ent_planter != null:
			ent_planter.position = Vector3(wx * 0.72, 0.0, d * 0.5 + 1.35)
			b_root.add_child(ent_planter)

	for wz in [-4.5, 0.0, 4.5]:
		for sx in [-1.0, 1.0]:
			add_framed_window.call(Vector3(sx * (w * 0.5 + 0.24), 3.15, wz), 2.55, 2.0, PI * 0.5)

	var neon_bar := MeshInstance3D.new()
	var nbm := BoxMesh.new()
	nbm.size = Vector3(w + 0.55, 0.16, d + 0.55)
	neon_bar.mesh = nbm
	neon_bar.position = Vector3(0.0, h + 0.06, 0.0)
	neon_bar.material_override = neon_mat
	b_root.add_child(neon_bar)

	var ext_sign := Label3D.new()
	ext_sign.text = title + "\n(WALK INSIDE)"
	ext_sign.font_size = 42
	ext_sign.modulate = neon_col.lightened(0.35)
	ext_sign.outline_size = 10
	ext_sign.position = Vector3(0.0, h + 1.1, d * 0.5 + 0.45)
	b_root.add_child(ext_sign)

	# Interior Reception / Service Counter + Real Photogrammetry Cash Register, Laptop, Chandelier & Wall TV!
	var counter_mat := StandardMaterial3D.new()
	counter_mat.albedo_color = Color(0.24, 0.18, 0.14)
	counter_mat.roughness = 0.35
	add_wall.call(Vector3(5.6, 1.15, 1.2), Vector3(0.0, 0.58, -3.5), counter_mat)
	var cash_reg := GameManager.load_glb_runtime("res://assets/models/godot_free/CashRegister_01.glb", 0.46, "max_xz", true)
	if cash_reg != null:
		cash_reg.position = Vector3(1.4, 1.16, -3.5)
		b_root.add_child(cash_reg)
	var laptop := GameManager.load_glb_runtime("res://assets/models/godot_free/classic_laptop.glb", 0.42, "max_xz", true)
	if laptop != null:
		laptop.position = Vector3(-1.2, 1.16, -3.5)
		b_root.add_child(laptop)
	var wall_tv := GameManager.load_glb_runtime("res://assets/models/godot_free/Television_01.glb", 1.25, "max_xz", true)
	if wall_tv != null:
		wall_tv.position = Vector3(0.0, 2.8, -d * 0.5 + 0.45)
		b_root.add_child(wall_tv)
	var chand := GameManager.load_glb_runtime("res://assets/models/godot_free/Chandelier_01.glb", 1.15, "y", true)
	if chand != null:
		chand.position = Vector3(0.0, h - 1.25, 0.0)
		b_root.add_child(chand)

	var wood_f := StandardMaterial3D.new()
	wood_f.albedo_color = Color(0.45, 0.28, 0.16)
	wood_f.roughness = 0.5
	var chrome_f := StandardMaterial3D.new()
	chrome_f.albedo_color = Color(0.84, 0.86, 0.90)
	chrome_f.metallic = 0.9
	chrome_f.roughness = 0.18

	if action_id == "hotel":
		# Real CC0 Photogrammetry Hotel Lobby Furniture: Center Coffee Table, Club Armchairs & Potted Indoor Plants!
		add_wall.call(Vector3(0.65, 0.45, 0.08), Vector3(-1.4, 1.42, -3.5), chrome_f)
		var ctable := GameManager.load_glb_runtime("res://assets/models/godot_free/modern_coffee_table_01.glb", 1.35, "max_xz", true)
		if ctable != null:
			ctable.position = Vector3(0.0, 0.14, 1.0)
			b_root.add_child(ctable)
		else:
			add_wall.call(Vector3(2.2, 0.45, 1.2), Vector3(0.0, 0.24, 0.8), chrome_f)
		for ax in [-1.8, 1.8]:
			var achair := GameManager.load_glb_runtime("res://assets/models/godot_free/modern_arm_chair_01.glb", 1.0, "y", true)
			if achair != null:
				achair.position = Vector3(ax, 0.14, 1.0)
				achair.rotation.y = -PI * 0.5 if ax > 0.0 else PI * 0.5
				b_root.add_child(achair)
		for px in [-7.2, 7.2]:
			var plant_h := GameManager.load_glb_runtime("res://assets/models/godot_free/potted_plant_02.glb", 1.25, "y", true)
			if plant_h != null:
				plant_h.position = Vector3(px, 0.14, -6.2)
				b_root.add_child(plant_h)
			else:
				add_wall.call(Vector3(0.7, 0.8, 0.7), Vector3(px, 0.4, -6.5), wood_f)
	elif action_id == "cafe":
		# Real CC0 Photogrammetry Cafe Interior: Espresso Bar Cart, 4 Round Wooden Dining Tables + Pairs of Dining Chairs!
		var bar_cart := GameManager.load_glb_runtime("res://assets/models/godot_free/CoffeeCart_01.glb", 2.1, "max_xz", true)
		if bar_cart != null:
			bar_cart.position = Vector3(-4.2, 0.14, -5.6)
			b_root.add_child(bar_cart)
		add_wall.call(Vector3(1.1, 0.65, 0.65), Vector3(-1.6, 1.48, -3.5), chrome_f)
		add_wall.call(Vector3(1.4, 0.55, 0.75), Vector3(1.5, 1.42, -3.5), neon_mat)
		for tx in [-4.8, 4.8]:
			for tz in [-0.6, 3.0]:
				var rtable := GameManager.load_glb_runtime("res://assets/models/godot_free/round_wooden_table_01.glb", 1.25, "max_xz", true)
				if rtable != null:
					rtable.position = Vector3(tx, 0.14, tz)
					b_root.add_child(rtable)
					for side_c in [-0.88, 0.88]:
						var dchair := GameManager.load_glb_runtime("res://assets/models/godot_free/dining_chair_02.glb", 0.96, "y", true)
						if dchair != null:
							dchair.position = Vector3(tx + side_c, 0.14, tz)
							dchair.rotation.y = -PI * 0.5 if side_c > 0.0 else PI * 0.5
							b_root.add_child(dchair)
				else:
					add_wall.call(Vector3(1.2, 0.78, 1.2), Vector3(tx, 0.39, tz), wood_f)
	elif action_id == "garage":
		# Real CC0 Photogrammetry Garage Workshop: Metal Tool Chests, Rolling Mechanic Tool Carts, Lift Pillars & Stacked Tires!
		var tool_red := StandardMaterial3D.new()
		tool_red.albedo_color = Color(0.84, 0.10, 0.10)
		tool_red.metallic = 0.6
		tool_red.roughness = 0.3
		var tchest := GameManager.load_glb_runtime("res://assets/models/godot_free/metal_tool_chest.glb", 1.15, "max_xz", true)
		if tchest != null:
			tchest.position = Vector3(-5.8, 0.95, -5.8)
			b_root.add_child(tchest)
		for cx in [-5.8, 5.4]:
			var tcart := GameManager.load_glb_runtime("res://assets/models/godot_free/tool_cart.glb", 1.35, "max_xz", true)
			if tcart != null:
				tcart.position = Vector3(cx, 0.14, -5.6 if cx < 0.0 else -2.2)
				b_root.add_child(tcart)
		add_wall.call(Vector3(0.35, 3.6, 0.35), Vector3(-4.2, 1.8, 1.2), tool_red)
		add_wall.call(Vector3(0.35, 3.6, 0.35), Vector3(4.2, 1.8, 1.2), tool_red)
		var tire_m := StandardMaterial3D.new()
		tire_m.albedo_color = Color(0.08, 0.08, 0.09)
		for ty in [0.22, 0.55, 0.88]:
			var tr_m := MeshInstance3D.new()
			var tcm := CylinderMesh.new()
			tcm.top_radius = 0.42
			tcm.bottom_radius = 0.42
			tcm.height = 0.28
			tr_m.mesh = tcm
			tr_m.position = Vector3(6.8, ty, -5.6)
			tr_m.material_override = tire_m
			b_root.add_child(tr_m)

	# Lounge sofas on left & right walls inside (Hi3D or CC0 Photogrammetry sofa_03.glb!)
	var lounge_l := GameManager.load_glb_runtime("res://assets/models/hi3d/interior_lounge_hi3d.glb", 2.2, "max_xz", true)
	var lounge_r := GameManager.load_glb_runtime("res://assets/models/hi3d/interior_lounge_hi3d.glb", 2.2, "max_xz", true)
	if lounge_l == null or lounge_r == null:
		lounge_l = GameManager.load_glb_runtime("res://assets/models/godot_free/sofa_03.glb", 2.75, "max_xz", true)
		lounge_r = GameManager.load_glb_runtime("res://assets/models/godot_free/sofa_03.glb", 2.75, "max_xz", true)
	if lounge_l != null and lounge_r != null:
		lounge_l.position = Vector3(-7.4, 0.14, 1.2)
		lounge_l.rotation.y = PI * 0.5
		b_root.add_child(lounge_l)
		lounge_r.position = Vector3(7.4, 0.14, 1.2)
		lounge_r.rotation.y = -PI * 0.5
		b_root.add_child(lounge_r)
	else:
		var sofa_mat := StandardMaterial3D.new()
		sofa_mat.albedo_color = neon_col.darkened(0.25)
		sofa_mat.roughness = 0.75
		add_wall.call(Vector3(1.2, 0.85, 3.6), Vector3(-6.8, 0.42, 0.5), sofa_mat)
		add_wall.call(Vector3(1.2, 0.85, 3.6), Vector3(6.8, 0.42, 0.5), sofa_mat)

	# Warm interior chandelier light
	var ilight := OmniLight3D.new()
	ilight.light_color = Color(1.0, 0.90, 0.74)
	ilight.light_energy = 2.6
	ilight.omni_range = 18.0
	ilight.position = Vector3(0.0, h - 1.2, 0.0)
	b_root.add_child(ilight)

	# Glowing Interactive Floor Ring in front of counter
	var spot_local := Vector3(0.0, 0.18, -1.2)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.05
	ring.mesh = tm
	ring.position = spot_local
	ring.material_override = neon_mat
	b_root.add_child(ring)

	var in_lbl := Label3D.new()
	in_lbl.text = "[E] " + prompt_label
	in_lbl.font_size = 28
	in_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	in_lbl.modulate = Color(1.0, 0.95, 0.80)
	in_lbl.outline_size = 6
	in_lbl.position = Vector3(0.0, 2.2, -2.5)
	b_root.add_child(in_lbl)

	GameManager.interactable_spots.append({
		"pos": b_root.position + spot_local,
		"action": action_id,
		"label": prompt_label,
	})

func _build_urban_apartment_block(center: Vector3) -> void:
	# Replaced broken disassembled floating GLB kit with 4 solid, photorealistic Miami Art Deco / Coastal Villas!
	var offsets := [
		[Vector3(-9.0, 0.22, -8.5), 0.0, 0],
		[Vector3(9.0, 0.22, -8.5), 0.0, 1],
		[Vector3(-9.0, 0.22, 8.5), PI, 2],
		[Vector3(9.0, 0.22, 8.5), PI, 3],
	]
	for item in offsets:
		var off_v: Vector3 = item[0]
		var yaw_v: float = item[1]
		var c_idx: int = item[2]
		_build_coastal_house_with_door(center + off_v, yaw_v, c_idx)
	for sx in [-15.2, 15.2]:
		var tree_u := GameManager.load_glb_runtime("res://assets/models/godot_free/island_tree_01.glb", 6.5, "y", true)
		if tree_u != null:
			tree_u.position = Vector3(center.x + sx, 0.22, center.z)
			add_child(tree_u)
	# Lush grass boulevard, inner courtyard dividers & outer backyard flowerbed strips around all 4 coastal villas!
	_build_mini_garden(center + Vector3(0.0, 0.22, 0.0), Vector2(24.0, 3.6), true, true)
	_build_mini_garden(center + Vector3(0.0, 0.22, -8.5), Vector2(2.4, 8.8), true, false)
	_build_mini_garden(center + Vector3(0.0, 0.22, 8.5), Vector2(2.4, 8.8), true, false)
	for vx: float in [-9.0, 9.0]:
		_build_mini_garden(center + Vector3(vx, 0.22, -15.6), Vector2(8.0, 1.9), true, false)
		_build_mini_garden(center + Vector3(vx, 0.22, 15.6), Vector2(8.0, 1.9), true, false)

func _build_vice_bungalow(base_pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var glb_b := GameManager.load_glb_runtime("res://assets/models/thrixel/bungalow_thrixel.glb", 13.5, "max_xz", true)
	if glb_b != null:
		glb_b.position = base_pos
		glb_b.rotation.y = float(_rng.randi() % 4) * (PI * 0.5)
		body.add_child(glb_b)
		var bush := GameManager.load_glb_runtime("res://assets/models/godot_free/searsia_lucida.glb", 1.85, "y", true)
		if bush != null:
			bush.position = base_pos + Vector3(5.6, 0.0, 5.2)
			body.add_child(bush)
		var fern := GameManager.load_glb_runtime("res://assets/models/godot_free/fern_02.glb", 0.95, "y", true)
		if fern != null:
			fern.position = base_pos + Vector3(-5.4, 0.0, 5.2)
			body.add_child(fern)
		var col_b := CollisionShape3D.new()
		var sh_b := BoxShape3D.new()
		sh_b.size = Vector3(12.5, 6.5, 12.5)
		col_b.shape = sh_b
		col_b.position = Vector3(base_pos.x, base_pos.y + 3.25, base_pos.z)
		body.add_child(col_b)
		add_child(body)
		return

	var w := _rng.randf_range(11.5, 13.8)
	var d := _rng.randf_range(11.5, 13.8)
	var is_two_story := (_rng.randi() % 3 == 0)
	var h := _rng.randf_range(6.8, 8.2) if is_two_story else _rng.randf_range(4.2, 5.2)

	# Iconic Vice City Pastel Art Deco Palette!
	var pastel_palette := [
		Color(0.98, 0.78, 0.76), # Coral Pink
		Color(0.76, 0.94, 0.90), # Mint Teal
		Color(0.98, 0.92, 0.80), # Warm Miami Cream
		Color(0.98, 0.84, 0.68), # Sunset Peach
		Color(0.80, 0.90, 0.98), # Pastel Sky Blue
		Color(0.95, 0.95, 0.94), # Art Deco White
	]
	var wall_col: Color = pastel_palette[_rng.randi() % pastel_palette.size()]

	var wall_mat := StandardMaterial3D.new()
	var stucco_tex := GameManager.load_texture_runtime("res://assets/textures/stucco_facade.jpg")
	var stucco_nrm := GameManager.load_normal_runtime("res://assets/textures/stucco_facade.jpg", 1.8)
	if stucco_tex:
		wall_mat.albedo_texture = stucco_tex
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.08, 0.08, 0.08)
	if stucco_nrm:
		wall_mat.normal_enabled = true
		wall_mat.normal_texture = stucco_nrm
		wall_mat.normal_scale = 0.65
	wall_mat.albedo_color = wall_col
	wall_mat.roughness = 0.58

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.96, 0.96, 0.97)
	trim_mat.roughness = 0.45

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.76, 0.34, 0.24) # Mediterranean terracotta tile roof!
	roof_mat.roughness = 0.75

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(1.0, 0.86, 0.56)
	glass_mat.metallic = 0.16
	glass_mat.roughness = 0.12
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.72, 0.30)
	glass_mat.emission_energy_multiplier = 1.22

	# Main Bungalow House Body
	var main_box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	main_box.mesh = bm
	main_box.position = Vector3(base_pos.x, base_pos.y + h * 0.5, base_pos.z)
	main_box.material_override = wall_mat
	body.add_child(main_box)

	# White Corner Pillars & Art Deco Trim Band
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var pil := MeshInstance3D.new()
			var pbm := BoxMesh.new()
			pbm.size = Vector3(0.55, h + 0.2, 0.55)
			pil.mesh = pbm
			pil.position = Vector3(base_pos.x + cx * (w * 0.5), base_pos.y + h * 0.5, base_pos.z + cz * (d * 0.5))
			pil.material_override = trim_mat
			body.add_child(pil)

	# Terracotta Overhanging Coastal Roof Slab / Parapet
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(w + 1.4, 0.55, d + 1.4)
	roof.mesh = rm
	roof.position = Vector3(base_pos.x, base_pos.y + h + 0.28, base_pos.z)
	roof.material_override = roof_mat
	body.add_child(roof)

	# Second-tier terracotta hip roof cap
	var roof_cap := MeshInstance3D.new()
	var rcm := BoxMesh.new()
	rcm.size = Vector3(w * 0.72, 0.95, d * 0.72)
	roof_cap.mesh = rcm
	roof_cap.position = Vector3(base_pos.x, base_pos.y + h + 0.95, base_pos.z)
	roof_cap.material_override = roof_mat
	body.add_child(roof_cap)

	# Shaded Front Porch Awning + Dark Glass Sliding Patio Doors
	var porch := MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = Vector3(w * 0.65, 0.22, 2.2)
	porch.mesh = prm
	porch.position = Vector3(base_pos.x, base_pos.y + 3.1, base_pos.z + d * 0.5 + 1.0)
	porch.material_override = trim_mat
	body.add_child(porch)

	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(w * 0.42, 2.6, 0.14)
	door.mesh = dm
	door.position = Vector3(base_pos.x, base_pos.y + 1.3, base_pos.z + d * 0.5 + 0.04)
	door.material_override = glass_mat
	body.add_child(door)

	# Subtle Vice City Pastel Neon Accent Strip along roofline
	var neon_colors := [Color(1.0, 0.35, 0.75), Color(0.18, 0.95, 0.92), Color(1.0, 0.65, 0.25)]
	var ncol: Color = neon_colors[_rng.randi() % neon_colors.size()]
	var neon := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(w + 0.3, 0.16, d + 0.3)
	neon.mesh = nm
	neon.position = Vector3(base_pos.x, base_pos.y + h - 0.12, base_pos.z)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = ncol
	nmat.emission_enabled = true
	nmat.emission = ncol
	nmat.emission_energy_multiplier = 1.6
	neon.material_override = nmat
	body.add_child(neon)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(w, h + 1.0, d)
	col.shape = shape
	col.position = Vector3(base_pos.x, base_pos.y + (h + 1.0) * 0.5, base_pos.z)
	body.add_child(col)
	add_child(body)

func _build_plaza_park(center: Vector3) -> void:
	var lawn := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(BLOCK_SIZE - 4.0, 0.14, BLOCK_SIZE - 4.0)
	lawn.mesh = bm
	lawn.position = Vector3(center.x, 0.25, center.z)
	var gmat := StandardMaterial3D.new()
	var grass_tex := GameManager.load_texture_runtime("res://assets/textures/ph_grass_diff.jpg")
	if grass_tex == null:
		grass_tex = GameManager.load_texture_runtime("res://assets/textures/park_grass.jpg")
	var grass_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_grass_nor.jpg")
	var grass_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_grass_rough.jpg")
	if grass_tex:
		gmat.albedo_texture = grass_tex
		gmat.uv1_triplanar = true
		gmat.uv1_scale = Vector3(0.28, 0.28, 0.28)
		gmat.albedo_color = Color(0.72, 0.80, 0.66)
	else:
		gmat.albedo_color = Color(0.22, 0.50, 0.24)
	if grass_nrm:
		gmat.normal_enabled = true
		gmat.normal_texture = grass_nrm
		gmat.normal_scale = 0.85
	if grass_rgh:
		gmat.roughness_texture = grass_rgh
	gmat.roughness = 0.90
	lawn.material_override = gmat
	add_child(lawn)

	# Dark granite fountain basin crowned with real CC0 Photogrammetry Bronze Whale Marine Sculpture!
	var ftn := StaticBody3D.new()
	var fm := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 3.8
	fc.bottom_radius = 4.1
	fc.height = 0.62
	fm.mesh = fc
	fm.position = Vector3(center.x, 0.56, center.z)
	var fmat := StandardMaterial3D.new()
	var st_tex := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_diff.jpg")
	if st_tex:
		fmat.albedo_texture = st_tex
		fmat.uv1_triplanar = true
		fmat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	fmat.albedo_color = Color(0.38, 0.40, 0.44)
	fmat.roughness = 0.42
	fm.material_override = fmat
	ftn.add_child(fm)

	var ped := MeshInstance3D.new()
	var pcm := CylinderMesh.new()
	pcm.top_radius = 1.05
	pcm.bottom_radius = 1.25
	pcm.height = 1.15
	ped.mesh = pcm
	ped.position = Vector3(center.x, 1.05, center.z)
	ped.material_override = fmat
	ftn.add_child(ped)

	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 3.45
	wm.bottom_radius = 3.45
	wm.height = 0.14
	water.mesh = wm
	water.position = Vector3(center.x, 0.84, center.z)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.06, 0.58, 0.68)
	wmat.roughness = 0.05
	wmat.metallic = 0.25
	water.material_override = wmat
	ftn.add_child(water)

	var whale := GameManager.load_glb_runtime("res://assets/models/godot_free/bronze_whale_statue.glb", 3.4, "max_xz", true)
	if whale != null:
		whale.position = Vector3(center.x, 1.58, center.z)
		whale.rotation.y = 0.55
		ftn.add_child(whale)

	# Real arcing water spray particles shooting out of the Plaza Park fountain!
	var spray := GPUParticles3D.new()
	spray.amount = 90
	spray.lifetime = 1.25
	spray.position = Vector3(center.x, 1.15, center.z)
	var sp_mat := ParticleProcessMaterial.new()
	sp_mat.direction = Vector3(0.0, 1.0, 0.0)
	sp_mat.spread = 34.0
	sp_mat.initial_velocity_min = 3.2
	sp_mat.initial_velocity_max = 4.6
	sp_mat.gravity = Vector3(0.0, -9.8, 0.0)
	sp_mat.scale_min = 0.08
	sp_mat.scale_max = 0.16
	spray.process_material = sp_mat
	var sp_qm := QuadMesh.new()
	sp_qm.size = Vector2(0.22, 0.22)
	var sp_mm := StandardMaterial3D.new()
	sp_mm.albedo_color = Color(0.84, 0.96, 1.0, 0.55)
	sp_mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sp_qm.material = sp_mm
	spray.draw_pass_1 = sp_qm
	ftn.add_child(spray)

	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 4.1
	sh.height = 1.8
	col.shape = sh
	col.position = Vector3(center.x, 0.9, center.z)
	ftn.add_child(col)
	add_child(ftn)

	# 4 Park Benches + Flower Planters + Tropical Ferns + Island Shade Trees & Royal Palms!
	_build_pavement_bench(Vector3(center.x, 0.30, center.z + 6.4), PI)
	_build_pavement_bench(Vector3(center.x, 0.30, center.z - 6.4), 0.0)
	_build_pavement_bench(Vector3(center.x + 6.4, 0.30, center.z), -PI * 0.5)
	_build_pavement_bench(Vector3(center.x - 6.4, 0.30, center.z), PI * 0.5)

	for poff in [Vector2(-7.8, -7.8), Vector2(7.8, -7.8), Vector2(-7.8, 7.8), Vector2(7.8, 7.8)]:
		var itree := GameManager.load_glb_runtime("res://assets/models/godot_free/island_tree_01.glb", 6.8, "y", true)
		if itree != null:
			itree.position = Vector3(center.x + poff.x, 0.28, center.z + poff.y)
			add_child(itree)
		var pbox := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.55, "max_xz", true)
		if pbox != null:
			pbox.position = Vector3(center.x + poff.x * 0.58, 0.28, center.z + poff.y * 0.58)
			add_child(pbox)

	for toff in [Vector2(-13, -13), Vector2(13, -13), Vector2(-13, 13), Vector2(13, 13)]:
		_build_palm_tree(Vector3(center.x + toff.x, 0.28, center.z + toff.y))

func _build_waterfront_coastal_edges() -> void:
	# Stone sidewalk mat + seawall mat + terracotta roof mat
	var sw_mat := StandardMaterial3D.new()
	var sw_tex := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_diff.jpg")
	var sw_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_nor.jpg")
	if sw_tex:
		sw_mat.albedo_texture = sw_tex
		sw_mat.uv1_triplanar = true
		sw_mat.uv1_scale = Vector3(0.26, 0.26, 0.26)
	if sw_nrm:
		sw_mat.normal_enabled = true
		sw_mat.normal_texture = sw_nrm
		sw_mat.normal_scale = 0.9
	sw_mat.albedo_color = Color(0.76, 0.75, 0.73)
	sw_mat.roughness = 0.84

	var wall_rail_mat := StandardMaterial3D.new()
	if sw_tex:
		wall_rail_mat.albedo_texture = sw_tex
		wall_rail_mat.uv1_triplanar = true
		wall_rail_mat.uv1_scale = Vector3(0.4, 0.4, 0.4)
	wall_rail_mat.albedo_color = Color(0.86, 0.84, 0.80)
	wall_rail_mat.roughness = 0.70

	# Raised waterfront sidewalks & stone sea-wall barriers along West (x=-84..-59), East (x=111..136), and North (z=-84..-59)!
	var strips := [
		[Vector3(25.0, 0.22, 196.0), Vector3(-71.5, 0.11, 14.0)],
		[Vector3(25.0, 0.22, 196.0), Vector3(123.5, 0.11, 14.0)],
		[Vector3(170.0, 0.22, 25.0), Vector3(26.0, 0.11, -71.5)],
	]
	for st in strips:
		var sb := StaticBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz_s: Vector3 = st[0]
		var pos_s: Vector3 = st[1]
		bm.size = sz_s
		mi.mesh = bm
		mi.position = pos_s
		mi.material_override = sw_mat
		sb.add_child(mi)
		var col := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = sz_s
		col.shape = sh
		col.position = pos_s
		sb.add_child(col)
		add_child(sb)

	# Low coastal stone sea-walls overlooking the flowing blue ocean
	var seawalls := [
		[Vector3(0.75, 0.95, 224.0), Vector3(-83.6, 0.48, 26.0)],
		[Vector3(0.75, 0.95, 224.0), Vector3(135.6, 0.48, 26.0)],
		[Vector3(220.0, 0.95, 0.75), Vector3(26.0, 0.48, -83.6)],
	]
	for sw in seawalls:
		var rsb := StaticBody3D.new()
		var rmi := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		var rsz: Vector3 = sw[0]
		var rpos: Vector3 = sw[1]
		rbm.size = rsz
		rmi.mesh = rbm
		rmi.position = rpos
		rmi.material_override = wall_rail_mat
		rsb.add_child(rmi)
		var rcol := CollisionShape3D.new()
		var rsh := BoxShape3D.new()
		rsh.size = rsz
		rcol.shape = rsh
		rcol.position = rpos
		rsb.add_child(rcol)
		add_child(rsb)

	# 18 Waterfront Coastal Houses WITH Real 3D Wooden Doors, Porches, Windows & Terracotta Roofs facing the outer avenues!
	var west_z := [-42.0, -14.0, 14.0, 42.0, 70.0, 96.0]
	for idx in range(west_z.size()):
		_build_coastal_house_with_door(Vector3(-71.5, 0.22, west_z[idx]), PI * 0.5, idx)
		_build_palm_tree(Vector3(-62.2, 0.22, west_z[idx] + 10.5))

	for idx in range(west_z.size()):
		_build_coastal_house_with_door(Vector3(123.5, 0.22, west_z[idx]), -PI * 0.5, idx + 2)
		_build_palm_tree(Vector3(114.2, 0.22, west_z[idx] - 10.5))

	var north_x := [-38.0, -12.0, 14.0, 40.0, 66.0, 92.0]
	for idx in range(north_x.size()):
		_build_coastal_house_with_door(Vector3(north_x[idx], 0.22, -71.5), 0.0, idx + 4)
		_build_palm_tree(Vector3(north_x[idx] + 10.5, 0.22, -62.2))

	# Free Godot AssetLib #2123 (KayKit City Builder) 3D Traffic Lights on avenue corners
	for rx in road_coords:
		for rz in road_coords:
			var tl := GameManager.load_glb_runtime("res://assets/models/godot_free/kk_trafficlight_A.glb", 4.6, "y", true)
			if tl != null:
				tl.position = Vector3(rx + ROAD_WIDTH * 0.5 + 0.85, 0.22, rz + ROAD_WIDTH * 0.5 + 0.85)
				tl.rotation.y = PI
				add_child(tl)

func _build_coastal_house_with_door(pos: Vector3, yaw: float, color_idx: int) -> void:
	var h_root := StaticBody3D.new()
	h_root.position = pos
	h_root.rotation.y = yaw
	add_child(h_root)

	var palette := [
		Color(0.96, 0.88, 0.78),
		Color(0.84, 0.93, 0.90),
		Color(0.96, 0.82, 0.78),
		Color(0.93, 0.92, 0.86),
		Color(0.82, 0.89, 0.96),
		Color(0.96, 0.86, 0.72),
	]
	var wall_col: Color = palette[color_idx % palette.size()]

	var facade_paths := [
		"res://assets/textures/house_facade_modern.jpg",
		"res://assets/textures/house_facade_deco.jpg",
		"res://assets/textures/house_facade_vice.jpg",
	]
	var facade_path: String = facade_paths[color_idx % facade_paths.size()]
	var wall_mat := StandardMaterial3D.new()
	var fac_tex := GameManager.load_texture_runtime(facade_path)
	var fac_nrm := GameManager.load_normal_runtime(facade_path, 1.8)
	if fac_tex:
		wall_mat.albedo_texture = fac_tex
		wall_mat.albedo_color = wall_col.lerp(Color.WHITE, 0.72)
	else:
		wall_mat.albedo_color = wall_col
	if fac_nrm:
		wall_mat.normal_enabled = true
		wall_mat.normal_texture = fac_nrm
		wall_mat.normal_scale = 0.72
	wall_mat.roughness = 0.64
	wall_mat.uv1_scale = Vector3(1.0, 1.0, 1.0)

	var roof_mat := StandardMaterial3D.new()
	var rf_tex := GameManager.load_texture_runtime("res://assets/textures/ph_roof_diff.jpg")
	var rf_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_roof_nor.jpg")
	var rf_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_roof_rough.jpg")
	if rf_tex:
		roof_mat.albedo_texture = rf_tex
		roof_mat.uv1_triplanar = true
		roof_mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
		roof_mat.albedo_color = Color(0.88, 0.56, 0.44)
	else:
		roof_mat.albedo_color = Color(0.74, 0.34, 0.22)
	if rf_nrm:
		roof_mat.normal_enabled = true
		roof_mat.normal_texture = rf_nrm
		roof_mat.normal_scale = 1.0
	if rf_rgh:
		roof_mat.roughness_texture = rf_rgh
	roof_mat.roughness = 0.78

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.95, 0.94, 0.92)
	trim_mat.roughness = 0.48

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(1.0, 0.88, 0.60)
	glass_mat.metallic = 0.18
	glass_mat.roughness = 0.10
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(1.0, 0.74, 0.32)
	glass_mat.emission_energy_multiplier = 1.30

	var w := 14.5
	var d := 11.5
	var is_two := (color_idx % 2 == 0)
	var h := 6.6 if is_two else 4.5

	# Main coastal villa body + stone base plinth + Art Deco corner pilasters & balcony band
	var main_m := MeshInstance3D.new()
	var mbm := BoxMesh.new()
	mbm.size = Vector3(w, h, d)
	main_m.mesh = mbm
	main_m.position = Vector3(0.0, h * 0.5, 0.0)
	main_m.material_override = wall_mat
	h_root.add_child(main_m)

	var plinth := MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(w + 0.35, 0.52, d + 0.35)
	plinth.mesh = pbm
	plinth.position = Vector3(0.0, 0.26, 0.0)
	plinth.material_override = trim_mat
	h_root.add_child(plinth)

	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var pil := MeshInstance3D.new()
			var pilm := BoxMesh.new()
			pilm.size = Vector3(0.55, h + 0.12, 0.55)
			pil.mesh = pilm
			pil.position = Vector3(cx * (w * 0.5), h * 0.5, cz * (d * 0.5))
			pil.material_override = trim_mat
			h_root.add_child(pil)

	if is_two:
		var band := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(w + 0.45, 0.24, d + 0.45)
		band.mesh = bbm
		band.position = Vector3(0.0, 3.35, 0.0)
		band.material_override = trim_mat
		h_root.add_child(band)

	# Subtle Vice City pastel neon trim tube tucked cleanly under the eaves
	var vc_neons := [Color(0.18, 0.92, 0.92), Color(1.0, 0.42, 0.72), Color(1.0, 0.72, 0.30)]
	var n_col: Color = vc_neons[color_idx % vc_neons.size()]
	var n_mat := StandardMaterial3D.new()
	n_mat.albedo_color = n_col
	n_mat.emission_enabled = true
	n_mat.emission = n_col
	n_mat.emission_energy_multiplier = 1.65
	var n_bar := MeshInstance3D.new()
	var nbm := BoxMesh.new()
	nbm.size = Vector3(w + 0.52, 0.12, d + 0.52)
	n_bar.mesh = nbm
	n_bar.position = Vector3(0.0, h - 0.08, 0.0)
	n_bar.material_override = n_mat
	h_root.add_child(n_bar)

	# Proper Sloped Pitched 3D Terracotta Tile Roof (PrismMesh — never a flat stacked box!)
	var eaves := MeshInstance3D.new()
	var ebm := BoxMesh.new()
	ebm.size = Vector3(w + 1.1, 0.26, d + 1.1)
	eaves.mesh = ebm
	eaves.position = Vector3(0.0, h + 0.13, 0.0)
	eaves.material_override = trim_mat
	h_root.add_child(eaves)

	var roof_pitch := MeshInstance3D.new()
	var prm := PrismMesh.new()
	prm.left_to_right = 0.5
	prm.size = Vector3(d + 1.2, 2.35, w + 1.0)
	roof_pitch.mesh = prm
	roof_pitch.rotation.y = PI * 0.5
	roof_pitch.position = Vector3(0.0, h + 1.40, 0.0)
	roof_pitch.material_override = roof_mat
	h_root.add_child(roof_pitch)

	# Front entry porch step, white columns, canopy, and REAL 3D Photogrammetry Wooden Front Door!
	var step_m := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(3.4, 0.22, 1.8)
	step_m.mesh = sbm
	step_m.position = Vector3(0.0, 0.11, d * 0.5 + 0.85)
	step_m.material_override = trim_mat
	h_root.add_child(step_m)

	var canopy := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(3.6, 0.22, 1.9)
	canopy.mesh = cbm
	canopy.position = Vector3(0.0, 2.95, d * 0.5 + 0.90)
	canopy.material_override = roof_mat
	h_root.add_child(canopy)

	for px in [-1.45, 1.45]:
		var col_p := MeshInstance3D.new()
		var pcm := CylinderMesh.new()
		pcm.top_radius = 0.10
		pcm.bottom_radius = 0.11
		pcm.height = 2.75
		col_p.mesh = pcm
		col_p.position = Vector3(px, 1.48, d * 0.5 + 1.55)
		col_p.material_override = trim_mat
		h_root.add_child(col_p)

	var door_frame := MeshInstance3D.new()
	var dfm := BoxMesh.new()
	dfm.size = Vector3(1.65, 2.65, 0.16)
	door_frame.mesh = dfm
	door_frame.position = Vector3(0.0, 1.42, d * 0.5 + 0.05)
	door_frame.material_override = trim_mat
	h_root.add_child(door_frame)

	var glb_door := GameManager.load_glb_runtime("res://assets/models/godot_free/wooden_entry_door.glb", 2.42, "y", true)
	if glb_door != null:
		glb_door.position = Vector3(0.0, 0.22, d * 0.5 + 0.14)
		h_root.add_child(glb_door)

	# Framed glass windows flanking the front door (+ upper floor windows on 2-story houses)
	var win_ys := [1.65, 4.45] if is_two else [1.65]
	for wy in win_ys:
		for wx in [-4.3, 4.3]:
			var wframe := MeshInstance3D.new()
			var wfm := BoxMesh.new()
			wfm.size = Vector3(2.45, 1.55, 0.12)
			wframe.mesh = wfm
			wframe.position = Vector3(wx, wy, d * 0.5 + 0.04)
			wframe.material_override = trim_mat
			h_root.add_child(wframe)

			var wglass := MeshInstance3D.new()
			var wgm := BoxMesh.new()
			wgm.size = Vector3(2.15, 1.28, 0.16)
			wglass.mesh = wgm
			wglass.position = Vector3(wx, wy, d * 0.5 + 0.06)
			wglass.material_override = glass_mat
			h_root.add_child(wglass)

	for fx in [-2.6, 2.6]:
		var pbox := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.35, "max_xz", true)
		if pbox != null:
			pbox.position = Vector3(fx, 0.0, d * 0.5 + 0.85)
			h_root.add_child(pbox)

	var hcol := CollisionShape3D.new()
	var hsh := BoxShape3D.new()
	hsh.size = Vector3(w, h + 1.2, d)
	hcol.shape = hsh
	hcol.position = Vector3(0.0, (h + 1.2) * 0.5, 0.0)
	h_root.add_child(hcol)

func _build_ocean_beach() -> void:
	# 1. Wide Lush Grassy Coastal Park Strip with solid ground collision (zero sinking!)
	var park_body := StaticBody3D.new()
	var park_lawn := MeshInstance3D.new()
	var plm := BoxMesh.new()
	plm.size = Vector3(220.0, 0.24, 24.0)
	park_lawn.mesh = plm
	park_lawn.position = Vector3(26.0, 0.10, 122.0)
	var gmat := StandardMaterial3D.new()
	var grass_tex := GameManager.load_texture_runtime("res://assets/textures/ph_grass_diff.jpg")
	if grass_tex == null:
		grass_tex = GameManager.load_texture_runtime("res://assets/textures/park_grass.jpg")
	var grass_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_grass_nor.jpg")
	if grass_tex:
		gmat.albedo_texture = grass_tex
		gmat.uv1_triplanar = true
		gmat.uv1_scale = Vector3(0.22, 0.22, 0.22)
		gmat.albedo_color = Color(0.72, 0.80, 0.64)
	else:
		gmat.albedo_color = Color(0.32, 0.52, 0.20)
	if grass_nrm:
		gmat.normal_enabled = true
		gmat.normal_texture = grass_nrm
		gmat.normal_scale = 0.85
	gmat.roughness = 0.90
	park_lawn.material_override = gmat
	park_body.add_child(park_lawn)
	var pl_col := CollisionShape3D.new()
	var pl_sh := BoxShape3D.new()
	pl_sh.size = plm.size
	pl_col.shape = pl_sh
	pl_col.position = park_lawn.position
	park_body.add_child(pl_col)
	add_child(park_body)

	# 2. Sunlit Stone Beachfront Promenade / Boardwalk with solid collision!
	var prom_body := StaticBody3D.new()
	var prom := MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = Vector3(220.0, 0.26, 8.5)
	prom.mesh = prm
	prom.position = Vector3(26.0, 0.11, 138.0)
	var pmat := StandardMaterial3D.new()
	var sw_tex := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_diff.jpg")
	if sw_tex == null:
		sw_tex = GameManager.load_texture_runtime("res://assets/textures/sidewalk_concrete.jpg")
	var sw_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_nor.jpg")
	if sw_tex:
		pmat.albedo_texture = sw_tex
		pmat.uv1_triplanar = true
		pmat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	if sw_nrm:
		pmat.normal_enabled = true
		pmat.normal_texture = sw_nrm
		pmat.normal_scale = 0.85
	pmat.albedo_color = Color(0.80, 0.78, 0.74)
	pmat.roughness = 0.82
	prom.material_override = pmat
	prom_body.add_child(prom)
	var pr_col := CollisionShape3D.new()
	var pr_sh := BoxShape3D.new()
	pr_sh.size = prm.size
	pr_col.shape = pr_sh
	pr_col.position = prom.position
	prom_body.add_child(pr_col)
	add_child(prom_body)

	# 3. Expansive Rippled Golden Miami Ocean Beach (Nano Banana beach_sand.jpg + PBR Normal Map, like Image 4!)
	var sand_body := StaticBody3D.new()
	var sand := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(220.0, 0.4, 84.0)
	sand.mesh = sm
	sand.position = Vector3(26.0, -0.15, 183.0)
	var smat := StandardMaterial3D.new()
	var sand_tex := GameManager.load_texture_runtime("res://assets/textures/ph_beach_sand_diff.jpg")
	if sand_tex == null:
		sand_tex = GameManager.load_texture_runtime("res://assets/textures/beach_sand.jpg")
	var sand_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_beach_sand_nor.jpg")
	if sand_nrm == null:
		sand_nrm = GameManager.load_normal_runtime("res://assets/textures/beach_sand.jpg", 2.0)
	var sand_rgh := GameManager.load_texture_runtime("res://assets/textures/ph_beach_sand_rough.jpg")
	if sand_tex:
		smat.albedo_texture = sand_tex
		smat.uv1_triplanar = true
		smat.uv1_scale = Vector3(0.14, 0.14, 0.14)
		smat.albedo_color = Color(0.98, 0.90, 0.76)
	else:
		smat.albedo_color = Color(0.94, 0.85, 0.66)
	if sand_nrm:
		smat.normal_enabled = true
		smat.normal_texture = sand_nrm
		smat.normal_scale = 0.95
	if sand_rgh:
		smat.roughness_texture = sand_rgh
	smat.roughness = 0.88
	sand.material_override = smat
	sand_body.add_child(sand)
	var scol := CollisionShape3D.new()
	var ssh := BoxShape3D.new()
	ssh.size = sm.size
	scol.shape = ssh
	scol.position = sand.position
	sand_body.add_child(scol)
	add_child(sand_body)

	# 4. Seamless 360° Flowing Marina Island Ocean Water (Godot AssetLib Boujie Water Shader textures + 2D Island Shoreline Surf!)
	var ocean := MeshInstance3D.new()
	var om := PlaneMesh.new()
	om.size = Vector2(2400.0, 2400.0)
	om.subdivide_width = 160
	om.subdivide_depth = 160
	ocean.mesh = om
	ocean.position = Vector3(26.0, -0.16, 70.0)
	var water_shader := Shader.new()
	water_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec3 shallow_col : source_color = vec3(0.05, 0.58, 0.68);
uniform vec3 deep_col : source_color = vec3(0.02, 0.19, 0.40);
uniform vec3 foam_col : source_color = vec3(0.93, 0.97, 0.99);
uniform sampler2D boujie_foam_tex : source_color;
uniform bool has_boujie_foam = false;

varying float v_shore_dist;
varying float v_wave_h;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	// 2D signed distance outside Marina Land island rectangle: x in [-84..136], z in [-84..225]
	vec2 q = abs(wp.xz - vec2(26.0, 70.5)) - vec2(110.0, 154.5);
	float d_island = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);

	float w1 = sin(wp.x * 0.14 + t * 1.45) * cos(wp.z * 0.16 + t * 1.2) * 0.24;
	float w2 = sin(wp.z * 0.32 - t * 2.15 + wp.x * 0.09) * 0.13;
	float w3 = cos(wp.x * 0.38 - t * 1.75 - wp.z * 0.24) * 0.08;
	float shore_amp = clamp(d_island / 26.0, 0.0, 1.0);
	float h = (w1 + w2 + w3) * (0.20 + 0.80 * shore_amp) * step(-2.0, d_island);
	VERTEX.y += h;
	v_wave_h = h;
	v_shore_dist = d_island;
	v_world_pos = wp;
}

void fragment() {
	float t = TIME;
	vec2 uv1 = v_world_pos.xz * 0.16 + vec2(t * 0.28, -t * 0.34);
	vec2 uv2 = v_world_pos.xz * 0.36 + vec2(-t * 0.22, -t * 0.28);
	float n1 = noise2(uv1);
	float n2 = noise2(uv2);
	float n3 = noise2(v_world_pos.xz * 0.90 + vec2(t * 0.36, -t * 0.44));

	float eps = 0.08;
	float nx = (noise2(uv1 + vec2(eps, 0.0)) - n1) + (noise2(uv2 + vec2(eps, 0.0)) - n2) * 0.65;
	float nz = (noise2(uv1 + vec2(0.0, eps)) - n1) + (noise2(uv2 + vec2(0.0, eps)) - n2) * 0.65;
	NORMAL_MAP = normalize(vec3(nx * 2.3 + 0.5, nz * 2.3 + 0.5, 1.0));
	NORMAL_MAP_DEPTH = 0.88;

	float fresnel = pow(max(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.0001), 3.6);
	float depth_t = clamp(max(v_shore_dist, 0.0) / 56.0, 0.0, 1.0);
	vec3 water_col = mix(shallow_col, deep_col, depth_t);
	water_col = mix(water_col, vec3(0.56, 0.78, 0.94), fresnel * 0.42);

	// Shoreline surf foam ONLY in the 0..14m band around the 4 island coastlines (never floods open water white!)
	float valid_shore = smoothstep(-1.5, 0.4, v_shore_dist);
	float surf_wave = sin(v_shore_dist * 0.58 - t * 2.5 + n1 * 2.4);
	float foam_lace = has_boujie_foam ? texture(boujie_foam_tex, v_world_pos.xz * 0.10 + vec2(t * 0.08, -t * 0.20)).r : n3;
	float shore_foam = valid_shore * smoothstep(14.0, 0.5, v_shore_dist) * smoothstep(0.22, 0.76, surf_wave + foam_lace * 0.50);
	float edge_foam = valid_shore * smoothstep(3.2, 0.0, abs(v_shore_dist)) * (0.50 + 0.50 * foam_lace);
	float crest_foam = smoothstep(0.26, 0.44, v_wave_h + foam_lace * 0.12) * 0.30;
	float foam = clamp(shore_foam + edge_foam + crest_foam, 0.0, 0.92);

	ALBEDO = mix(water_col, foam_col, foam);
	ROUGHNESS = mix(0.045, 0.52, foam);
	METALLIC = mix(0.18, 0.0, foam);
	SPECULAR = 0.95;
}
"""
	var wmat := ShaderMaterial.new()
	wmat.shader = water_shader
	var boujie_foam := GameManager.load_texture_runtime("res://addons/boujie_water_shader/shader/foam_2.png")
	if boujie_foam != null:
		wmat.set_shader_parameter("boujie_foam_tex", boujie_foam)
		wmat.set_shader_parameter("has_boujie_foam", true)
	ocean.material_override = wmat
	add_child(ocean)

	# Natural low coastal shoreline boulders at the two corners of Ocean Beach (no floating cliff slabs!)
	for rx_pos in [-78.0, 130.0]:
		var crock := GameManager.load_glb_runtime("res://assets/models/godot_free/coast_rocks_01.glb", 14.0, "max_xz", true)
		if crock != null:
			crock.position = Vector3(rx_pos, -0.35, 222.0)
			crock.rotation.y = rx_pos * 0.1
			add_child(crock)

	# 5. Tall Vice City Royal Palm Trees lining the grassy park & boardwalk (like Images 1 & 2!)
	for x in range(-60, 120, 16):
		_build_palm_tree(Vector3(float(x), 0.22, 124.0 + _rng.randf_range(-4.0, 4.0)))

	# 6. Lively Ocean Beach: Two Staggered Rows of Beach Umbrellas, Loungers, Patio Sets, Promenade Benches & 2 Volleyball Courts!
	var umbrella_cols := [Color(0.98, 0.32, 0.52), Color(0.16, 0.82, 0.84), Color(1.0, 0.78, 0.18), Color(0.98, 0.52, 0.24), Color(0.24, 0.74, 0.44)]
	var lounger_mat := StandardMaterial3D.new()
	lounger_mat.albedo_color = Color(0.96, 0.96, 0.98)
	for row_idx in range(2):
		var base_z := 156.0 if row_idx == 0 else 182.0
		for i in range(12):
			var ux := -62.0 + float(i) * 16.5 + (6.0 if row_idx == 1 else 0.0)
			var uz := base_z + float(i % 2) * 5.0
			if row_idx == 0 and i % 2 == 0:
				_build_pavement_bench(Vector3(ux, 0.24, 136.5), 0.0)
			var patio_set := GameManager.load_glb_runtime("res://assets/models/godot_free/outdoor_table_chair_set_01.glb", 1.85, "max_xz", true)
			if patio_set != null:
				patio_set.position = Vector3(ux, 0.05, uz + 0.35)
				add_child(patio_set)
			var pole := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.05
			pm.bottom_radius = 0.05
			pm.height = 2.6
			pole.mesh = pm
			pole.position = Vector3(ux, 1.3, uz)
			add_child(pole)
			var top := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.15
			tm.bottom_radius = 1.9
			tm.height = 0.55
			top.mesh = tm
			top.position = Vector3(ux, 2.55, uz)
			var umat := StandardMaterial3D.new()
			umat.albedo_color = umbrella_cols[(i + row_idx * 2) % umbrella_cols.size()]
			top.material_override = umat
			add_child(top)
			for lx in [-1.15, 1.15]:
				var chair := MeshInstance3D.new()
				var chm := BoxMesh.new()
				chm.size = Vector3(0.72, 0.22, 1.85)
				chair.mesh = chm
				chair.position = Vector3(ux + lx, 0.22, uz + 0.4)
				chair.material_override = lounger_mat
				add_child(chair)

	# Second pastel Lifeguard Tower on the west side of Ocean Beach!
	var lg_west := GameManager.load_glb_runtime("res://assets/models/thrixel/lifeguard_thrixel.glb", 5.8, "y", true)
	if lg_west != null:
		lg_west.position = Vector3(-28.0, 0.05, 174.0)
		add_child(lg_west)

	# Rich Vice City Evening Beach Elements: Wooden Boardwalk, Tiki Cabana Bars, Surfboards, Fire-Pit Lounges & Tiki Torches!
	_build_rich_evening_beach_props()

	# Two Beach Volleyball Nets on the golden sand
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.95, 0.95, 0.96, 0.72)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for court_x in [-10.0, 58.0]:
		for nx in [-4.5, 4.5]:
			var npost := MeshInstance3D.new()
			var npm := CylinderMesh.new()
			npm.top_radius = 0.06
			npm.bottom_radius = 0.06
			npm.height = 2.5
			npost.mesh = npm
			npost.position = Vector3(court_x + nx, 1.25, 198.0)
			add_child(npost)
		var net := MeshInstance3D.new()
		var nbm := BoxMesh.new()
		nbm.size = Vector3(9.0, 0.95, 0.06)
		net.mesh = nbm
		net.position = Vector3(court_x, 1.85, 198.0)
		net.material_override = net_mat
		add_child(net)

	# Wet-sand shoreline strip where the Fresnel waves roll in
	var wet_sand := MeshInstance3D.new()
	var wsm := BoxMesh.new()
	wsm.size = Vector3(220.0, 0.04, 10.0)
	wet_sand.mesh = wsm
	wet_sand.position = Vector3(26.0, 0.04, 222.0)
	var wsmat := StandardMaterial3D.new()
	wsmat.albedo_color = Color(0.62, 0.52, 0.38)
	wsmat.roughness = 0.24
	wsmat.metallic = 0.12
	wet_sand.material_override = wsmat
	add_child(wet_sand)

	# Nano Banana "MARINA SURF CLUB" Bespoke 3D Art Deco Beachfront Landmark!
	_build_marina_surf_club(Vector3(-34.0, 0.22, 126.0))

	# Classic Pastel Vice City Lifeguard Tower (Thrixel 3D GLB + CC0 Lifebuoy!)
	var lg_pos := Vector3(26.0, 0.05, 178.0)
	var glb_lg := GameManager.load_glb_runtime("res://assets/models/thrixel/lifeguard_thrixel.glb", 5.8, "y", true)
	if glb_lg != null:
		glb_lg.position = lg_pos
		add_child(glb_lg)
		var buoy := GameManager.load_glb_runtime("res://assets/models/godot_free/lifebuoy.glb", 0.78, "max_xz", true)
		if buoy != null:
			buoy.position = lg_pos + Vector3(1.55, 1.35, 1.45)
			add_child(buoy)
		return
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.82, 0.78, 0.72)
	for lx in [-1.4, 1.4]:
		for lz in [-1.4, 1.4]:
			var stilt := MeshInstance3D.new()
			var stm := BoxMesh.new()
			stm.size = Vector3(0.22, 3.2, 0.22)
			stilt.mesh = stm
			stilt.position = lg_pos + Vector3(lx, 1.6, lz)
			stilt.material_override = wood_mat
			add_child(stilt)
	var cabin := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(3.2, 2.4, 3.2)
	cabin.mesh = cbm
	cabin.position = lg_pos + Vector3(0, 4.2, 0)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.22, 0.86, 0.82)
	cabin.material_override = cmat
	add_child(cabin)
	var lroof := MeshInstance3D.new()
	var lrm := BoxMesh.new()
	lrm.size = Vector3(4.0, 0.35, 4.0)
	lroof.mesh = lrm
	lroof.position = lg_pos + Vector3(0, 5.55, 0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.98, 0.42, 0.58)
	lroof.material_override = rmat
	add_child(lroof)

func _build_rich_evening_beach_props() -> void:
	var wood_mat := StandardMaterial3D.new()
	var bw_nrm := GameManager.load_texture_runtime("res://assets/textures/ph_sidewalk_nor.jpg")
	wood_mat.albedo_color = Color(0.46, 0.34, 0.25)
	if bw_nrm:
		wood_mat.normal_enabled = true
		wood_mat.normal_texture = bw_nrm
		wood_mat.normal_scale = 0.65
		wood_mat.uv1_triplanar = true
		wood_mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	wood_mat.roughness = 0.88

	var dark_wood := StandardMaterial3D.new()
	dark_wood.albedo_color = Color(0.36, 0.24, 0.16)
	dark_wood.roughness = 0.82

	var thatch_mat := StandardMaterial3D.new()
	thatch_mat.albedo_color = Color(0.76, 0.62, 0.36)
	thatch_mat.roughness = 0.94

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.42, 0.40, 0.38)
	stone_mat.roughness = 0.92

	var warm_bulb_mat := StandardMaterial3D.new()
	warm_bulb_mat.albedo_color = Color(1.0, 0.90, 0.62)
	warm_bulb_mat.emission_enabled = true
	warm_bulb_mat.emission = Color(1.0, 0.72, 0.28)
	warm_bulb_mat.emission_energy_multiplier = 2.4

	var fire_mat := StandardMaterial3D.new()
	fire_mat.albedo_color = Color(1.0, 0.56, 0.14)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.46, 0.08)
	fire_mat.emission_energy_multiplier = 5.5

	# 1. Wooden Beach Boardwalk Walkway linking promenade (z=138) to main lifeguard tower (z=182)
	var bwalk := MeshInstance3D.new()
	var bwm := BoxMesh.new()
	bwm.size = Vector3(5.2, 0.12, 46.0)
	bwalk.mesh = bwm
	bwalk.position = Vector3(26.0, 0.08, 162.0)
	bwalk.material_override = wood_mat
	add_child(bwalk)

	# 2. Glowing Tiki Torches / Warm Promenade Lantern Posts along the boardwalk & sand edge!
	for tz in [144.0, 156.0, 168.0, 180.0]:
		for sx in [-3.1, 3.1]:
			var tp := MeshInstance3D.new()
			var tpm := CylinderMesh.new()
			tpm.top_radius = 0.06
			tpm.bottom_radius = 0.08
			tpm.height = 2.6
			tp.mesh = tpm
			tp.position = Vector3(26.0 + sx, 1.32, tz)
			tp.material_override = dark_wood
			add_child(tp)
			var flame := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.11
			flame.mesh = fm
			flame.position = Vector3(26.0 + sx, 2.70, tz)
			flame.material_override = warm_bulb_mat
			add_child(flame)
			if tz == 156.0 or tz == 180.0:
				var tl := OmniLight3D.new()
				tl.position = Vector3(26.0 + sx, 2.75, tz)
				tl.light_color = Color(1.0, 0.72, 0.34)
				tl.light_energy = 1.05
				tl.omni_range = 8.5
				tl.shadow_enabled = false
				add_child(tl)

	# 3. Two Vibrant Glowing Tiki Cabana / Beach Juice Bar Huts!
	for hut_x in [-46.0, 76.0]:
		var hpos := Vector3(hut_x, 0.05, 166.0)
		for px in [-2.6, 2.6]:
			for pz in [-2.0, 2.0]:
				var post := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.11
				pm.bottom_radius = 0.13
				pm.height = 3.2
				post.mesh = pm
				post.position = hpos + Vector3(px, 1.6, pz)
				post.material_override = dark_wood
				add_child(post)
		var counter := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(5.0, 1.05, 0.95)
		counter.mesh = cm
		counter.position = hpos + Vector3(0.0, 0.55, 1.35)
		counter.material_override = wood_mat
		add_child(counter)
		var roof := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.45
		rm.bottom_radius = 4.25
		rm.height = 1.65
		roof.mesh = rm
		roof.position = hpos + Vector3(0.0, 3.85, 0.0)
		roof.material_override = thatch_mat
		add_child(roof)
		# Hanging glowing warm bulbs under the tiki roof
		for bx in [-1.8, 0.0, 1.8]:
			var bulb := MeshInstance3D.new()
			var bsm := SphereMesh.new()
			bsm.radius = 0.12
			bulb.mesh = bsm
			bulb.position = hpos + Vector3(bx, 3.02, 1.55)
			bulb.material_override = warm_bulb_mat
			add_child(bulb)
		var hlight := OmniLight3D.new()
		hlight.position = hpos + Vector3(0.0, 2.85, 1.25)
		hlight.light_color = Color(1.0, 0.74, 0.36)
		hlight.light_energy = 2.6
		hlight.omni_range = 14.5
		add_child(hlight)

	# 4. Colorful Surfboards propped upright near both lifeguard towers & the west cabana!
	var board_cols := [Color(0.98, 0.28, 0.58), Color(0.14, 0.88, 0.86), Color(1.0, 0.80, 0.16), Color(0.98, 0.48, 0.20), Color(0.42, 0.32, 0.96)]
	var board_clusters := [Vector3(21.2, 0.05, 177.5), Vector3(-23.2, 0.05, 173.5), Vector3(-40.5, 0.05, 166.5)]
	for ci in range(board_clusters.size()):
		var bc: Vector3 = board_clusters[ci]
		for bi in range(4):
			var sb := MeshInstance3D.new()
			var sbm := CapsuleMesh.new()
			sbm.radius = 0.24
			sbm.height = 2.25
			sb.mesh = sbm
			sb.scale = Vector3(1.0, 1.0, 0.22)
			sb.position = bc + Vector3(float(bi) * 0.62, 1.08, 0.0)
			sb.rotation.z = -0.08 + float(bi % 2) * 0.16
			sb.rotation.x = -0.14
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = board_cols[(ci * 2 + bi) % board_cols.size()]
			bmat.roughness = 0.22
			bmat.clearcoat = 0.8
			sb.material_override = bmat
			add_child(sb)

	# 5. Three Warm Glowing Beach Fire-Pit Lounge Circles on the sand!
	var pit_centers: Array[Vector3] = [Vector3(-20.0, 0.05, 194.0), Vector3(26.0, 0.05, 204.0), Vector3(72.0, 0.05, 194.0)]
	for pc: Vector3 in pit_centers:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 1.05
		rm.bottom_radius = 1.15
		rm.height = 0.36
		ring.mesh = rm
		ring.position = pc + Vector3(0.0, 0.18, 0.0)
		ring.material_override = stone_mat
		add_child(ring)
		var embers := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.52
		embers.mesh = em
		embers.position = pc + Vector3(0.0, 0.42, 0.0)
		embers.scale = Vector3(1.0, 0.55, 1.0)
		embers.material_override = fire_mat
		add_child(embers)
		var plight := OmniLight3D.new()
		plight.position = pc + Vector3(0.0, 0.95, 0.0)
		plight.light_color = Color(1.0, 0.58, 0.22)
		plight.light_energy = 2.8
		plight.omni_range = 12.5
		add_child(plight)
		for ang_i in range(4):
			var ang := float(ang_i) * PI * 0.5 + 0.4
			var bench_p := pc + Vector3(cos(ang) * 2.8, 0.05, sin(ang) * 2.8)
			_build_pavement_bench(bench_p, -ang + PI * 0.5)

	# 6. Extra Palm Tree Clusters framing the west & east beach wings!
	for px_pos in [
		Vector3(-64.0, 0.08, 162.0), Vector3(-56.0, 0.08, 186.0),
		Vector3(92.0, 0.08, 160.0), Vector3(104.0, 0.08, 182.0),
		Vector3(-8.0, 0.08, 162.0), Vector3(48.0, 0.08, 162.0),
	]:
		_build_palm_tree(px_pos)

func _build_marina_surf_club(pos: Vector3) -> void:
	# Proper 3D architectural model built around our Nano Banana Art Deco storefront facade image!
	var root := StaticBody3D.new()
	root.name = "MarinaSurfClub"
	root.position = pos
	var w := 14.0
	var h := 9.2
	var d := 8.5

	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, h, d)
	col.shape = sh
	col.position = Vector3(0.0, h * 0.5, 0.0)
	root.add_child(col)

	var pink_mat := StandardMaterial3D.new()
	pink_mat.albedo_color = Color(0.95, 0.68, 0.66)
	pink_mat.roughness = 0.78
	var teal_mat := StandardMaterial3D.new()
	teal_mat.albedo_color = Color(0.28, 0.74, 0.74)
	teal_mat.roughness = 0.62
	var white_trim := StandardMaterial3D.new()
	white_trim.albedo_color = Color(0.96, 0.95, 0.93)
	white_trim.roughness = 0.55

	# Core 3D building volume
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	body.mesh = bm
	body.position = Vector3(0.0, h * 0.5, 0.0)
	body.material_override = pink_mat
	root.add_child(body)

	# Front face mapped crisply with our Nano Banana marina_surf_club_facade.jpg
	var facade_tex := GameManager.load_texture_runtime("res://assets/textures/marina_surf_club_facade.jpg")
	if facade_tex != null:
		var front_panel := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		front_panel.mesh = qm
		front_panel.position = Vector3(0.0, h * 0.5, d * 0.5 + 0.06)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = facade_tex
		fmat.roughness = 0.65
		front_panel.material_override = fmat
		root.add_child(front_panel)

	# 3D stepped Art Deco parapet crown for true silhouette depth
	for step_i in range(3):
		var sw := w - float(step_i) * 4.2
		var sh_y := 0.65 + float(step_i) * 0.45
		var parapet := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(sw, sh_y, d + 0.45 - float(step_i) * 0.15)
		parapet.mesh = pbm
		parapet.position = Vector3(0.0, h + sh_y * 0.5, 0.0)
		parapet.material_override = white_trim if step_i % 2 == 0 else pink_mat
		root.add_child(parapet)

	# 3D fluted corner pilasters projecting from the facade
	for px in [-6.75, -2.55, 2.55, 6.75]:
		var pil := MeshInstance3D.new()
		var plm := BoxMesh.new()
		plm.size = Vector3(0.55, h + 0.4, 0.45)
		pil.mesh = plm
		pil.position = Vector3(px, (h + 0.4) * 0.5, d * 0.5 + 0.18)
		pil.material_override = white_trim
		root.add_child(pil)

	# 3D projecting turquoise marquee canopy + glowing warm sunset trim strip
	var marquee := MeshInstance3D.new()
	var mqm := BoxMesh.new()
	mqm.size = Vector3(6.8, 0.62, 1.85)
	marquee.mesh = mqm
	marquee.position = Vector3(0.0, 4.35, d * 0.5 + 0.85)
	marquee.material_override = teal_mat
	root.add_child(marquee)

	var neon_trim := MeshInstance3D.new()
	var ntm := BoxMesh.new()
	ntm.size = Vector3(6.95, 0.12, 1.92)
	neon_trim.mesh = ntm
	neon_trim.position = Vector3(0.0, 4.02, d * 0.5 + 0.85)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color(1.0, 0.82, 0.48)
	nmat.emission_enabled = true
	nmat.emission = Color(1.0, 0.72, 0.34)
	nmat.emission_energy_multiplier = 2.4
	neon_trim.material_override = nmat
	root.add_child(neon_trim)

	# Flanking CC0 photogrammetry planters at the entrance
	for plx in [-3.1, 3.1]:
		var pl := GameManager.load_glb_runtime("res://assets/models/godot_free/planter_box_01.glb", 1.35, "max_xz", true)
		if pl != null:
			pl.position = Vector3(plx, 0.0, d * 0.5 + 1.05)
			root.add_child(pl)

	add_child(root)

func _build_pavement_bench(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	var glb_bench := GameManager.load_glb_runtime("res://assets/models/hi3d/bench_hi3d.glb", 1.9, "max_xz", true)
	if glb_bench == null:
		glb_bench = GameManager.load_glb_runtime("res://assets/models/godot_free/painted_wooden_bench.glb", 1.85, "max_xz", true)
	if glb_bench != null:
		root.add_child(glb_bench)
		add_child(root)
		return
	var wood_m := StandardMaterial3D.new()
	wood_m.albedo_color = Color(0.46, 0.28, 0.16)
	wood_m.roughness = 0.65
	var iron_m := StandardMaterial3D.new()
	iron_m.albedo_color = Color(0.12, 0.13, 0.15)
	iron_m.metallic = 0.75
	iron_m.roughness = 0.35

	var seat := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.9, 0.08, 0.52)
	seat.mesh = sm
	seat.position = Vector3(0, 0.46, 0)
	seat.material_override = wood_m
	root.add_child(seat)

	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.9, 0.42, 0.08)
	back.mesh = bm
	back.position = Vector3(0, 0.72, -0.22)
	back.rotation_degrees.x = -10.0
	back.material_override = wood_m
	root.add_child(back)

	for lx in [-0.82, 0.82]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.08, 0.46, 0.52)
		leg.mesh = lm
		leg.position = Vector3(lx, 0.23, 0)
		leg.material_override = iron_m
		root.add_child(leg)
	add_child(root)

func _build_street_props(pos: Vector3) -> void:
	# Real CC0 Photogrammetry Trash Can, Red Fire Hydrant & Sidewalk Potted Plant!
	var glb_bin := GameManager.load_glb_runtime("res://assets/models/godot_free/metal_trash_can.glb", 0.92, "y", true)
	var glb_hyd := GameManager.load_glb_runtime("res://assets/models/godot_free/fire_hydrant.glb", 0.78, "y", true)
	if glb_bin != null and glb_hyd != null:
		glb_bin.position = pos
		add_child(glb_bin)
		glb_hyd.position = pos + Vector3(1.15, 0.0, 0.0)
		add_child(glb_hyd)
		var glb_plant := GameManager.load_glb_runtime("res://assets/models/godot_free/potted_plant_02.glb", 0.75, "y", true)
		if glb_plant != null:
			glb_plant.position = pos + Vector3(-1.1, 0.0, 0.0)
			add_child(glb_plant)
		return
	var bin_m := StandardMaterial3D.new()
	bin_m.albedo_color = Color(0.16, 0.38, 0.28)
	bin_m.roughness = 0.45
	var bin := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 0.26
	bcm.bottom_radius = 0.24
	bcm.height = 0.85
	bin.mesh = bcm
	bin.position = pos + Vector3(0.0, 0.425, 0.0)
	bin.material_override = bin_m
	add_child(bin)

	var hyd_m := StandardMaterial3D.new()
	hyd_m.albedo_color = Color(0.86, 0.12, 0.10)
	hyd_m.metallic = 0.4
	hyd_m.roughness = 0.3
	var hyd := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.14
	hcm.bottom_radius = 0.18
	hcm.height = 0.72
	hyd.mesh = hcm
	hyd.position = pos + Vector3(1.1, 0.36, 0.0)
	hyd.material_override = hyd_m
	add_child(hyd)

func _build_street_lamp(pos: Vector3, bulb_mat: StandardMaterial3D) -> void:
	var glb_lamp := GameManager.load_glb_runtime("res://assets/models/godot_free/street_lamp_01.glb", 5.6, "y", true)
	if glb_lamp != null:
		glb_lamp.position = pos
		add_child(glb_lamp)
		return
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09
	pm.bottom_radius = 0.14
	pm.height = 6.8
	pole.mesh = pm
	pole.position = pos + Vector3(0, 3.4, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.22, 0.25, 0.28)
	pmat.metallic = 0.6
	pole.material_override = pmat
	add_child(pole)

	var bulb := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.30
	bulb.mesh = bm
	bulb.position = pos + Vector3(0, 6.9, 0)
	bulb.material_override = bulb_mat
	add_child(bulb)

func _build_palm_tree(pos: Vector3) -> void:
	# Tall Iconic Vice City Royal Palm (Thrixel 3D GLB with ocean breeze sway!)
	var tree_root := Node3D.new()
	tree_root.position = pos
	tree_root.rotation.y = _rng.randf_range(0.0, TAU)
	add_child(tree_root)
	palm_trees.append({"node": tree_root, "phase": _rng.randf_range(0.0, TAU)})

	var glb_palm := GameManager.load_glb_runtime("res://assets/models/thrixel/palm_thrixel.glb", _rng.randf_range(11.5, 14.0), "y", true)
	if glb_palm != null:
		tree_root.add_child(glb_palm)
		return

	var tmat := StandardMaterial3D.new()
	var bark_tex := GameManager.load_texture_runtime("res://assets/textures/palm_bark.jpg")
	var bark_nrm := GameManager.load_normal_runtime("res://assets/textures/palm_bark.jpg", 2.4)
	if bark_tex:
		tmat.albedo_texture = bark_tex
		tmat.uv1_scale = Vector3(2.0, 6.0, 2.0)
		tmat.albedo_color = Color(0.76, 0.62, 0.50)
	else:
		tmat.albedo_color = Color(0.42, 0.28, 0.18)
	if bark_nrm:
		tmat.normal_enabled = true
		tmat.normal_texture = bark_nrm
		tmat.normal_scale = 1.0
	tmat.roughness = 0.88

	# Tall slender gently curving ringed trunk (~12.5m tall!)
	var cur_pos := Vector3.ZERO
	var lean := _rng.randf_range(0.06, 0.14)
	for seg in range(6):
		var seg_h := 2.15
		var r_bot := lerpf(0.30, 0.15, float(seg) / 6.0)
		var r_top := lerpf(0.26, 0.13, float(seg + 1) / 6.0)
		var part := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bot
		cm.height = seg_h
		cm.radial_segments = 12
		part.mesh = cm
		part.position = cur_pos + Vector3(0.0, seg_h * 0.5, 0.0)
		part.rotation.z = -lean * float(seg) * 0.42
		part.material_override = tmat
		tree_root.add_child(part)
		cur_pos += Vector3(sin(lean * float(seg) * 0.42) * seg_h * 0.62, seg_h - 0.06, 0.0)

	# Hanging brown coconut / date clusters right under the crown (exact Vice City detail from Image 1!)
	var nut_mat := StandardMaterial3D.new()
	nut_mat.albedo_color = Color(0.48, 0.28, 0.12)
	nut_mat.roughness = 0.78
	for c in range(4):
		var cang := float(c) * (TAU / 4.0) + 0.4
		var cluster := MeshInstance3D.new()
		var csm := CapsuleMesh.new()
		csm.radius = 0.11
		csm.height = 0.75
		cluster.mesh = csm
		cluster.position = cur_pos + Vector3(sin(cang) * 0.24, -0.45, cos(cang) * 0.24)
		cluster.rotation = Vector3(0.18, cang, 0.0)
		cluster.material_override = nut_mat
		tree_root.add_child(cluster)

	# Lush 2-Tier Arching Feathered Palm Crown (18 curved 2-segment fronds — rising inner burst + gracefully drooping outer umbrella!)
	var frond_tex := GameManager.load_texture_runtime("res://assets/textures/palm_frond.png")
	var leaf_mat := StandardMaterial3D.new()
	if frond_tex:
		leaf_mat.albedo_texture = frond_tex
		leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaf_mat.alpha_scissor_threshold = 0.32
		leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_mat.albedo_color = Color(0.88, 0.96, 0.78)
	else:
		leaf_mat.albedo_color = Color(0.18, 0.54, 0.20)
	leaf_mat.roughness = 0.60

	# Outer 11 gracefully drooping umbrella fronds (each 2 angled segments so it arcs like Image 1!)
	for i in range(11):
		var ang := float(i) * (TAU / 11.0) + _rng.randf_range(-0.10, 0.10)
		var f_root := Node3D.new()
		f_root.position = cur_pos
		f_root.rotation = Vector3(0.0, ang, 0.0)
		tree_root.add_child(f_root)

		var seg1 := MeshInstance3D.new()
		var qm1 := QuadMesh.new()
		qm1.size = Vector2(1.85, 2.6)
		seg1.mesh = qm1
		seg1.position = Vector3(0.0, 0.42, 1.15)
		seg1.rotation_degrees = Vector3(-68.0, 0.0, 0.0)
		seg1.material_override = leaf_mat
		f_root.add_child(seg1)

		var seg2 := MeshInstance3D.new()
		var qm2 := QuadMesh.new()
		qm2.size = Vector2(1.55, 2.5)
		seg2.mesh = qm2
		seg2.position = Vector3(0.0, -0.35, 3.05)
		seg2.rotation_degrees = Vector3(-124.0, 0.0, 0.0)
		seg2.material_override = leaf_mat
		f_root.add_child(seg2)

	# Inner 7 upright crown fronds catching the sky
	for j in range(7):
		var ang := float(j) * (TAU / 7.0) + 0.35
		var f_in := Node3D.new()
		f_in.position = cur_pos + Vector3(0.0, 0.15, 0.0)
		f_in.rotation = Vector3(0.0, ang, 0.0)
		tree_root.add_child(f_in)

		var seg_up := MeshInstance3D.new()
		var qm_up := QuadMesh.new()
		qm_up.size = Vector2(1.65, 3.1)
		seg_up.mesh = qm_up
		seg_up.position = Vector3(0.0, 1.05, 1.1)
		seg_up.rotation_degrees = Vector3(-36.0, 0.0, 0.0)
		seg_up.material_override = leaf_mat
		f_in.add_child(seg_up)

func _build_construction_site(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(0.98, 0.42, 0.06)
	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.95, 0.78, 0.10)
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.58, 0.42, 0.24)
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.32, 0.35, 0.40)
	steel_mat.metallic = 0.75

	for off in [Vector3(-3.5, 0, -3.0), Vector3(-3.5, 0, 0.0), Vector3(-3.5, 0, 3.0), Vector3(0.0, 0, -3.5)]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.25
		cm.height = 0.75
		cone.mesh = cm
		cone.position = off + Vector3(0, 0.375, 0)
		cone.material_override = orange_mat
		root.add_child(cone)

	var barrier := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 1.0, 3.4)
	barrier.mesh = bm
	barrier.position = Vector3(-3.2, 0.52, 1.5)
	barrier.material_override = yellow_mat
	root.add_child(barrier)

	for cpos in [Vector3(1.2, 0.6, -1.0), Vector3(2.4, 0.6, -0.8), Vector3(1.8, 1.75, -0.9)]:
		var crate := MeshInstance3D.new()
		var crm := BoxMesh.new()
		crm.size = Vector3(1.15, 1.15, 1.15)
		crate.mesh = crm
		crate.position = cpos
		crate.material_override = wood_mat
		root.add_child(crate)

	var beam := MeshInstance3D.new()
	var bmm := BoxMesh.new()
	bmm.size = Vector3(0.4, 0.32, 4.5)
	beam.mesh = bmm
	beam.position = Vector3(0.3, 0.20, 2.0)
	beam.material_override = steel_mat
	root.add_child(beam)

	var lbl := Label3D.new()
	lbl.text = "ROADWORK AHEAD"
	lbl.font_size = 26
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.85, 0.22)
	lbl.outline_size = 6
	lbl.position = Vector3(-3.2, 1.75, 1.5)
	root.add_child(lbl)

func _build_coffee_stand(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

	var glb_cart := GameManager.load_glb_runtime("res://assets/models/godot_free/CoffeeCart_01.glb", 2.35, "max_xz", true)
	if glb_cart != null:
		root.add_child(glb_cart)
		for px in [-2.8, 2.8]:
			var patio := GameManager.load_glb_runtime("res://assets/models/godot_free/outdoor_table_chair_set_01.glb", 1.75, "max_xz", true)
			if patio != null:
				patio.position = Vector3(px, 0.0, 0.4)
				root.add_child(patio)
		var cart_lbl := Label3D.new()
		cart_lbl.text = "OCEAN DRIVE COFFEE"
		cart_lbl.font_size = 28
		cart_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		cart_lbl.modulate = Color(1.0, 0.82, 0.86)
		cart_lbl.outline_size = 6
		cart_lbl.position = Vector3(0, 2.45, 0)
		root.add_child(cart_lbl)
		return

	var counter_mat := StandardMaterial3D.new()
	counter_mat.albedo_color = Color(0.95, 0.90, 0.84)
	var awning_mat := StandardMaterial3D.new()
	awning_mat.albedo_color = Color(0.16, 0.82, 0.78) # Vice City turquoise awning!

	var counter := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(3.6, 1.15, 1.4)
	counter.mesh = cm
	counter.position = Vector3(0, 0.575, 0)
	counter.material_override = counter_mat
	root.add_child(counter)

	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(4.0, 0.18, 2.2)
	roof.mesh = rm
	roof.position = Vector3(0, 2.65, 0.1)
	roof.rotation_degrees.x = 8.0
	roof.material_override = awning_mat
	root.add_child(roof)

	for px in [-1.6, 1.6]:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.06
		pm.bottom_radius = 0.06
		pm.height = 2.6
		pole.mesh = pm
		pole.position = Vector3(px, 1.3, -0.5)
		pole.material_override = counter_mat
		root.add_child(pole)

	var sign_lbl := Label3D.new()
	sign_lbl.text = "OCEAN DRIVE COFFEE"
	sign_lbl.font_size = 28
	sign_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_lbl.modulate = Color(1.0, 0.82, 0.86)
	sign_lbl.outline_size = 6
	sign_lbl.position = Vector3(0, 3.15, 0)
	root.add_child(sign_lbl)

func _build_billboard(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.20, 0.22, 0.25)
	pole_mat.metallic = 0.7
	for px in [-5.5, 5.5]:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.30
		pm.bottom_radius = 0.40
		pm.height = 10.0
		pole.mesh = pm
		pole.position = Vector3(px, 5.0, 0.0)
		pole.material_override = pole_mat
		root.add_child(pole)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(15.5, 7.6, 0.5)
	frame.mesh = fm
	frame.position = Vector3(0.0, 11.8, 0.0)
	frame.material_override = pole_mat
	root.add_child(frame)
	var face := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(14.8, 7.0)
	face.mesh = qm
	face.position = Vector3(0.0, 11.8, 0.30)
	var bmat := StandardMaterial3D.new()
	var btex := GameManager.load_texture_runtime("res://assets/textures/billboard_ls.jpg")
	if btex:
		bmat.albedo_texture = btex
		bmat.emission_enabled = true
		bmat.emission_texture = btex
		bmat.emission_energy_multiplier = 0.65
	face.material_override = bmat
	root.add_child(face)
	# Double-sided graphic so billboard isn't a flat black rectangle from Ocean Beach!
	var back_face := MeshInstance3D.new()
	back_face.mesh = qm
	back_face.position = Vector3(0.0, 11.8, -0.30)
	back_face.rotation.y = PI
	back_face.material_override = bmat
	root.add_child(back_face)
	add_child(root)

func _build_mission_start_marker() -> void:
	var ring := MeshInstance3D.new()
	ring.name = "MissionStartRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.8
	torus.outer_radius = 2.15
	ring.mesh = torus
	ring.position = mission_trigger_pos + Vector3(0.0, 0.14, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.78, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.38, 0.74)
	mat.emission_energy_multiplier = 1.8
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	add_child(ring)

	var lbl := Label3D.new()
	lbl.text = "OCEAN DRIVE RACE [M]"
	lbl.font_size = 32
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.84, 0.92)
	lbl.outline_size = 8
	lbl.position = mission_trigger_pos + Vector3(0.0, 2.0, 0.0)
	add_child(lbl)

func get_random_sidewalk_spawn() -> Vector3:
	var rc := road_coords[_rng.randi() % road_coords.size()]
	var side := 1.0 if (_rng.randi() % 2 == 0) else -1.0
	var along := _rng.randf_range(-42.0, 96.0)
	if _rng.randi() % 2 == 0:
		return Vector3(rc + side * (ROAD_WIDTH * 0.5 + 1.8), 0.25, along)
	else:
		return Vector3(along, 0.25, rc + side * (ROAD_WIDTH * 0.5 + 1.8))

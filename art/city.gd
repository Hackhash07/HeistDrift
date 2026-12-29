extends Node3D

const Boxes = preload("res://art/boxes.gd")
const ASPHALT = preload("res://art/asphalt.gdshader")
const TOWER = preload("res://art/tower.gdshader")
const Architecture = preload("res://art/architecture.gd")
const DistrictLayout = preload("res://art/district_layout.gd")
# District hues change the scene's mood while retaining road visibility.
# Never dim the world to disguise geometry or change gameplay collision.
const DISTRICT_AIR := [
	["24233e","a4b1cc","35314e","c0d1ff",Vector3(1.0,1.0,1.0)],
	["1c2e35","b4d2c3","314b47","c4e3d3",Vector3(0.94,1.09,0.99)],
	["382e37","d4baa4","56433e","f1cda8",Vector3(1.10,1.01,0.93)],
	["302d46","c2bddf","42405a","d6d2ff",Vector3(1.04,0.98,1.10)],
	["1a3448","a4c9de","2c485d","b5e4f5",Vector3(0.96,1.06,1.12)]
]
const INK := "141a2b"
const METAL := "475576"
const CYAN := "4ee7ff"
const GOLD := "ffc582"
const SIGNS := ["ARCADE", "BAY  09", "NOCTURNE", "MOTEL", "KAIRO", "UPLINK", "CENTRAL", "NORTH STAR"]
const LIGHTS := ["ff568d","7effff","c398ff","ffd194"]
# Shared shader mapping of the measured photographic sun centroid.
const SUN_AZIMUTH := -1.10
const SOURCE_SUN_ALT := 0.062893
const SKY_ALTITUDE_POWER := 1.94

var expanded := false
var road_only := false
var plain_asphalt := false
var open_road_scene:Node3D
var environment_pack := preload("res://art/environment_pack.gd").new()
var outside := preload("res://art/outskirts.gd").new()
var surface := MeshInstance3D.new()
var dry_terrain:Node3D
var road := ShaderMaterial.new()
var env := Environment.new()
var moon := DirectionalLight3D.new()
var road_hue := Vector3.ONE
var blocks := Boxes.new()
var details := Boxes.new()
var rng := RandomNumberGenerator.new()
var architecture_counts := [0,0,0,0,0,0]
var streets := Architecture.new()


func _ready() -> void:
	rng.seed = 4172
	if road_only:
		build_open_road()
		return
	var world := WorldEnvironment.new()
	# Actual user-supplied 2K Poly Haven sky, used for visible background
	# and IBL. Static radiance avoids per-frame cubemap regeneration.
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8095ab")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c3c8ce")
	env.ambient_light_energy = 0.69
	var sky_asset := "res://assets/environment/citrus_orchard_road_puresky_2k.hdr"
	if ResourceLoader.exists(sky_asset):
		var panorama:=PanoramaSkyMaterial.new()
		panorama.panorama=load(sky_asset)
		panorama.energy_multiplier=0.82
		var natural_sky:=Sky.new()
		natural_sky.sky_material=panorama
		natural_sky.radiance_size=Sky.RADIANCE_SIZE_128
		natural_sky.process_mode=Sky.PROCESS_MODE_QUALITY
		env.sky=natural_sky
		env.background_mode=Environment.BG_SKY
		env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution=0.75
		env.ambient_light_energy=0.64
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color("8d9ca8")
	env.fog_density = 0.0038
	# Keep the actual cloud image visible; fog still affects city geometry.
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.67
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	add_child(world)
	moon.light_color = Color("f5e1cf")
	moon.light_energy = 0.62
	moon.rotation_degrees = Vector3(-20, -32, 0)
	add_child(moon)
	add_child(outside)
	add_child(environment_pack)
	var asphalt := PlaneMesh.new()
	asphalt.size = Vector2.ONE*620.0
	road.shader = ASPHALT
	road.set_shader_parameter("metro",expanded)
	if expanded and ResourceLoader.exists("res://assets/environment/clean_asphalt_diffuse.jpg"):
		road.set_shader_parameter("source_asphalt",load("res://assets/environment/clean_asphalt_diffuse.jpg"))
		road.set_shader_parameter("source_normal",load("res://assets/environment/clean_asphalt_normal.png"))
		road.set_shader_parameter("asphalt_asset",true)
	asphalt.material = road
	surface.mesh = asphalt
	add_child(surface)

	for x in range(-2, 3):
		for z in range(-2, 3):
			if expanded and maxi(absi(x),absi(z))>1: continue
			# Two deliberate opening waterfront lots are provided by the
			# actual streamed river geometry, not hidden behind core towers.
			if expanded and DistrictLayout.feature(Vector2i(x,z))==DistrictLayout.RIVER: continue
			city_block(Vector3(x*72,0,z*72))
	for i in range(4):
		var frame := Transform3D(Basis(Vector3.UP, i*PI/2), Vector3.ZERO)
		details.frame = frame
		blocks.frame = frame
		if expanded: continue
		perimeter()
		for j in range(-8,9):
			var h := rng.randf_range(31,141)
			blocks.box(Vector3(24*j,h/2,rng.randf_range(185,235)),Vector3(23,h,23),INK)
	viaduct()
	var material := ShaderMaterial.new()
	material.shader = TOWER
	blocks.build(self, material)
	details.build(self)
	streets.build(self)
	street_lighting()


func build_open_road()->void:
	# Release unused, unattached city nodes rather than loading assets.
	outside.source_assets.free()
	outside.free()
	outside=null
	environment_pack.free()
	environment_pack=null
	var world:=WorldEnvironment.new()
	var sky:=Sky.new()
	var panorama:=ShaderMaterial.new()
	panorama.shader=preload("res://art/daylight_sky.gdshader")
	panorama.set_shader_parameter("panorama",load("res://assets/environment/citrus_orchard_road_puresky_2k.hdr"))
	panorama.set_shader_parameter("cinematic_daylight",plain_asphalt)
	panorama.set_shader_parameter("sun_azimuth",SUN_AZIMUTH)
	sky.sky_material=panorama
	sky.process_mode=Sky.PROCESS_MODE_QUALITY
	sky.radiance_size=Sky.RADIANCE_SIZE_128
	env.sky=sky
	env.background_mode=Environment.BG_SKY
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy=0.85
	if plain_asphalt:
		env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color=Color("c7d6e8")
		env.ambient_light_energy=0.62
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled=true
	env.fog_density=0.0026 if plain_asphalt else 0.002
	env.fog_light_color=Color("9e9a94") if plain_asphalt else Color("d9b68c")
	env.fog_sky_affect=0.0
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.glow_enabled=false
	world.environment=env
	add_child(world)
	moon.light_color=Color("fff1d5") if plain_asphalt else Color("ffdb9d")
	moon.light_energy=1.14 if plain_asphalt else 1.35
	moon.rotation_degrees=Vector3(-33,-38,0)
	moon.shadow_enabled=true
	moon.directional_shadow_max_distance=90.0
	moon.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(moon)
	if plain_asphalt:
		moon.basis=Basis.looking_at(-daylight_sun_direction(),Vector3.UP)
		configure_daylight_quality(false)
		road.shader=preload("res://art/plain_asphalt.gdshader")
		road.set_shader_parameter("asphalt_color",load("res://assets/environment/plain_asphalt_diffuse_2k.jpg"))
		road.set_shader_parameter("asphalt_pbr",load("res://assets/environment/plain_asphalt_pbr_2k.png"))
		configure_daylight_quality(false)
		surface.name="DryRoadSurface"
		add_child(surface)
		dry_terrain=preload("res://art/dry_road_terrain.gd").new()
		dry_terrain.name="ContinuousDryTerrain"
		dry_terrain.material=road
		dry_terrain.far_surface=surface
		add_child(dry_terrain)
		dry_terrain.around(Vector2.ZERO)
	else:
		var asphalt:=PlaneMesh.new()
		asphalt.size=Vector2.ONE*1100.0
		road.shader=preload("res://art/dry_road.gdshader")
		road.set_shader_parameter("source_asphalt",load("res://assets/environment/clean_asphalt_diffuse.jpg"))
		road.set_shader_parameter("asphalt_asset",true)
		asphalt.material=road
		surface.mesh=asphalt
		surface.name="DryRoadSurface"
		add_child(surface)
		open_road_scene=preload("res://art/open_road.gd").new()
		open_road_scene.name="OpenRoad"
		add_child(open_road_scene)


static func daylight_sun_direction()->Vector3:
	var elevation:=PI/2.0*pow(SOURCE_SUN_ALT/(PI/2.0),1.0/SKY_ALTITUDE_POWER)
	return Vector3(sin(SUN_AZIMUTH)*cos(elevation),sin(elevation),cos(SUN_AZIMUTH)*cos(elevation))

# Main's responsive layout calls this instead of overriding shadow settings.
# Web GL and mobile always stay in a bounded compatibility lighting path.
# On native Forward+, --cinematic opts into more expensive contact AO and
# solar penumbrae; no unsupported screen-space effects on WebGL.
func configure_daylight_quality(mobile:bool)->void:
	if not plain_asphalt:return
	var high:=not mobile and not OS.has_feature("web") and not OS.has_feature("mobile") and OS.get_cmdline_user_args().has("--cinematic") and RenderingServer.get_current_rendering_method()=="forward_plus"
	moon.directional_shadow_max_distance=42.0 if mobile else (100.0 if high else 68.0)
	moon.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL if mobile else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_split_1=0.30
	moon.directional_shadow_blend_splits=not mobile
	moon.shadow_bias=0.06
	moon.shadow_normal_bias=0.65
	moon.shadow_blur=1.45 if high else 1.15
	moon.light_angular_distance=0.6 if high else 0.0
	env.ssao_enabled=high
	env.ssao_radius=0.85
	env.ssao_intensity=1.2
	env.ssao_power=1.35
	env.ssao_detail=0.65
	env.ssao_horizon=0.13
	# Optional native dynamic, screen-space bounce and object reflections.
	# Visible geometry only; static photographed IBL is the fallback.
	# Rendering cost is deliberately opt-in on the 8GB Air.
	env.ssil_enabled=high
	env.ssil_radius=0.95
	env.ssil_intensity=0.55
	env.ssil_sharpness=0.90
	env.ssil_normal_rejection=1.0
	env.ssr_enabled=high
	env.ssr_max_steps=24
	env.ssr_fade_in=0.18
	env.ssr_fade_out=1.8
	env.ssr_depth_tolerance=0.16
	if road.shader!=null:road.set_shader_parameter("high_detail",high)



# Main calls this instead of moving the actual plain terrain. World-fixed
# chunks stream only when crossing a tile; legacy scenes retain old plane
# movement, so no shared collision/route behavior changes.
func update_road_surface(point:Vector2)->void:
	if plain_asphalt and is_instance_valid(dry_terrain):dry_terrain.around(point)
	else:surface.position=Vector3(point.x,0,point.y)


# Smooth regional atmosphere from the same seeded landscape classifier.
# Colors shift over seconds; fog density, source energy and lane marking
# contrast are held constant. The photographed sky and radiance stay unchanged.
func update_atmosphere(point:Vector2,dt:float)->void:
	if not expanded or road_only:return
	var kind:=DistrictLayout.district(Vector2i((point/72.0).round()))
	var palette:Array=DISTRICT_AIR[kind]
	var weight:=1.0-exp(-maxf(0.0,dt)*1.1)
	env.background_color=env.background_color.lerp(Color(palette[0]),weight)
	env.ambient_light_color=env.ambient_light_color.lerp(Color(palette[1]),weight)
	env.fog_light_color=env.fog_light_color.lerp(Color("8d9ca8").lerp(Color(palette[2]),0.30),weight)
	moon.light_color=moon.light_color.lerp(Color("f5e1cf").lerp(Color(palette[3]),0.30),weight)
	road_hue=road_hue.lerp(palette[4],weight)
	road.set_shader_parameter("district_hue",road_hue)


func city_block(origin: Vector3) -> void:
	var frame := Transform3D(Basis.IDENTITY, origin)
	details.frame = frame
	blocks.frame = frame
	details.box(Vector3.ZERO,Vector3(52,0.42,52),"65718a")
	var archetype := posmod(int(origin.x/72.0)*3+int(origin.z/72.0)*5,6)
	architecture_counts[archetype] += 1
	var h := rng.randf_range(31,76)
	match archetype:
		0: # modern glass office, offset upper slab
			blocks.box(Vector3(0,h*0.36,0),Vector3(27,h*0.72,27),INK)
			blocks.box(Vector3(3,h*0.86,-2),Vector3(19,h*0.28,20),INK)
			details.box(Vector3(3,h+0.3,-2),Vector3(19.3,0.6,20.3),METAL)
		1: # stepped heritage hotel
			blocks.box(Vector3(0, h*0.31,0),Vector3(27,h*0.62,27),INK)
			blocks.box(Vector3(0,h*0.72,0),Vector3(22,h*0.20,22),INK)
			blocks.box(Vector3(0,h*0.91,0),Vector3(15,h*0.18,15),INK)
			for v in [h*0.62,h*0.82,h]:
				details.box(Vector3(0,v,0),Vector3(27.3 if v<h*0.8 else (22.3 if v<h*0.9 else 15.3),0.65,27.3 if v<h*0.8 else (22.3 if v<h*0.9 else 15.3)),"92796f")
		2: # low industrial / market hall with rooftop plant
			h *= 0.48
			blocks.box(Vector3(0,h*0.5,0),Vector3(28,h,26),INK)
			details.box(Vector3(0,h+0.4,0),Vector3(28.5,0.8,26.5),"737178")
			for x in [-7,7]:
				details.box(Vector3(x,h+1.6,0),Vector3(7,2.6,9),"41414a")
		3: # staggered residential twin tower
			blocks.box(Vector3(-6,h*0.5,0),Vector3(14,h,24),INK)
			blocks.box(Vector3(7,h*0.36,-2),Vector3(13,h*0.72,20),INK)
			details.box(Vector3(-6,h+0.2,0),Vector3(14.5,0.4,24.5),METAL)
		4: # tall corporate tower with crown and mast
			h *= 1.22
			blocks.box(Vector3(0,h/2,0),Vector3(24,h,24),INK)
			details.box(Vector3(0,h+0.8,0),Vector3(24.5,1.6,24.5),METAL)
			details.box(Vector3(0,h+2,0),Vector3(18,0.24,18),CYAN,0.8)
			details.box(Vector3(0,h+5.5,0),Vector3(0.24,10,0.24),METAL)
			details.box(Vector3(0,h+10.8,0),Vector3(0.45,0.35,0.45),"ff3153",2.0)
		5: # broad concrete civic slab with dark rooftop equipment
			blocks.box(Vector3(0,h*0.5,0),Vector3(28,h,17),INK)
			details.box(Vector3(0,h+0.25,0),Vector3(28.4,0.5,17.4),"8e8d8b")
			details.box(Vector3(0,h+1.8,0),Vector3(13,3.0,8),"4b5262")
	for side in range(4):
		var row := frame * Transform3D(Basis(Vector3.UP, side*PI/2.0),Vector3.ZERO)
		details.frame = row
		blocks.frame = row
		# All nine playable district blocks get genuine near-field geometry.
		# The unplayable skyline uses the low-cost procedural mass shader.
		var near := absf(origin.x)<=72.0 and absf(origin.z)<=72.0
		if near:
			streets.wall(self,row,archetype,side,int(origin.x/72.0)*17+int(origin.z/72.0)*13)
			street_furniture()
		else:
			var outer_height := minf(h*0.52,24.0)
			blocks.box(Vector3(0,outer_height*0.5,18),Vector3(48,outer_height,10),INK)


func store_sign(row: Transform3D) -> void:
	var signboard := Label3D.new()
	signboard.text = SIGNS[rng.randi()%SIGNS.size()]
	signboard.font_size = 72
	signboard.pixel_size = 0.012
	signboard.outline_size = 0
	signboard.modulate = Color(LIGHTS[rng.randi()%4])*2.2
	signboard.transform = row * Transform3D(Basis.IDENTITY, Vector3(-6,4.49,24.06))
	signboard.visibility_range_end = 78.0
	add_child(signboard)


func street_furniture() -> void:
	details.box(Vector3(0,0.14,25.93),Vector3(52,0.2,0.18),"a2b1c2")
	for x in range(-25,26,3):
		details.box(Vector3(x,0.216,25),Vector3(0.027,0.013,2),METAL)
	if not expanded:
		for x in [-18,18]:
			details.box(Vector3(x,3.13,25.33),Vector3(0.13,6.26,0.13),METAL)
			details.box(Vector3(x,0.68,25.33),Vector3(0.36,1,0.36),INK)
			details.box(Vector3(x,6.14,26.63),Vector3(0.15,0.13,2.74),METAL)
			details.box(Vector3(x,6.02,27.98),Vector3(0.51,0.16,1.23),GOLD,4.2)
	for x in [-24, -22, 22, 24]:
		details.box(Vector3(x,0.69,25.49),Vector3(0.24,1.04,0.24),INK)
		details.box(Vector3(x,1,25.49),Vector3(0.25,0.09,0.25),GOLD,0.7)
	details.box(Vector3(23.9,3.05,25.32),Vector3(0.18,5.91,0.18),INK)
	details.box(Vector3(23.9,5.81,29.42),Vector3(0.17,0.19,8.2),METAL)
	details.box(Vector3(23.9,5.09,32.73),Vector3(0.41,1.44,0.53),INK)
	details.box(Vector3(23.9,4.65,32.73),Vector3(0.45,0.31,0.35),CYAN,2.0)


func perimeter() -> void:
	# Close the far exits with roadwork barricades. Streets continue visually.
	for cross in [-108,-36,36,108]:
		for i in range(-5,5):
			var x := float(cross + i*2 + 1)
			details.box(Vector3(x,0.52,118.4),Vector3(1.96,1.04,0.79),METAL)
			details.box(Vector3(x,0.76,118.4),Vector3(1.68,0.29,0.84),"ff7539",0.88)
			details.box(Vector3(x,1.16,118.4),Vector3(0.25,0.18,0.26),GOLD,2.2)
	for x in [-72,0,72]:
		details.box(Vector3(x,5.4,122),Vector3(8,10.8,5),METAL)
	details.box(Vector3(0,10.1,124),Vector3(319,1.93,9),METAL)
	details.box(Vector3(0,10.78,119.42),Vector3(319,0.13,0.28),CYAN,1.8)


func viaduct() -> void:
	# A high, continuous transit deck creates the layered street silhouette.
	# Supports are inside sidewalk/building footprints, never in drive lanes.
	details.frame = Transform3D.IDENTITY
	for z in [-108.0,-36.0,36.0,108.0]:
		details.box(Vector3(-36,12.1,z),Vector3(7.5,1.4,72.1),"29324b")
		for x in [-39.6,-32.4]:
			details.box(Vector3(x,12.95,z),Vector3(0.2,0.45,72.1),METAL)
			details.box(Vector3(x,11.64,z),Vector3(0.16,0.14,71.9),CYAN,0.65)
		for offset in [-22.0,22.0]:
			details.box(Vector3(-36,11.26,z+offset),Vector3(7.42,0.3,0.46),METAL)
	# Pier positions sit within the blocked footprint (|x| around 24).
	for z in [-144.0,-72.0,0.0,72.0,144.0]:
		for x in [-48.4,-23.6]:
			details.box(Vector3(x,5.75,z),Vector3(1.1,11.5,1.25),"34394c")
		details.box(Vector3(-36,11.0,z),Vector3(26,0.75,1.6),"34394c")


func architectural_detail(archetype: int) -> void:
	# Low-cost building-specific details are behind the curb at |local Z|<26.
	match archetype:
		0: # lobby fins and glass entrance canopy
			for x in [-8,-4,4,8]:
				details.box(Vector3(x,6.3,24.45),Vector3(0.28,12.4,0.6),METAL)
			details.box(Vector3(0,4.1,24.9),Vector3(9,0.2,1.45),"395c78")
		1: # heavier stone cornice and pilasters
			for x in [-22,-10,2,14]:
				details.box(Vector3(x,3.2,24.27),Vector3(0.65,6.4,0.49),"887269")
			details.box(Vector3(0,5.3,24.3),Vector3(47.8,0.44,0.58),"a18b7c")
		2: # roller doors, ventilation and low awning
			for x in [-12,12]:
				details.box(Vector3(x,2.0,24.12),Vector3(6.6,3.7,0.23),"42454d")
				for y in range(1,7): details.box(Vector3(x,0.5*y,24.27),Vector3(6.6,0.03,0.08),"77808c")
		3: # residential balcony rails, inset panels
			for y in [7.2,10.45,13.7]:
				for x in [-17,-5,7,19]:
					details.box(Vector3(x,y,24.7),Vector3(7.6,0.22,1.2),"595c67")
					details.box(Vector3(x,y+0.6,25.19),Vector3(7.6,0.13,0.12),METAL)
		4: # corporate entry and illuminated vertical mullions
			for x in [-18,-6,6,18]:
				details.box(Vector3(x,5.4,24.12),Vector3(0.21,10.8,0.32),"76929f")
			details.box(Vector3(0,4.6,24.6),Vector3(11,0.31,1.2),CYAN,0.8)
		5: # civic building base, recessed entry and subdued accents
			for x in [-17,-8,8,17]:
				details.box(Vector3(x,2.5,24.13),Vector3(0.8,5,0.25),"8c8c91")
			details.box(Vector3(0,4.8,24.32),Vector3(46,0.35,0.47),"706b69")


func street_lighting() -> void:
	# Small number of cheap, non-shadowed local pools, not one light for
	# every neon pane. Gives actual depth to the built geometry at street level.
	var points := [Vector3(-36,4.8,36),Vector3(36,4.8,36),Vector3(-36,4.8,-36),Vector3(36,4.8,-36),Vector3(36,4.8,-108),Vector3(-108,4.8,36)]
	var tones := ["ffe2b9","a0dff3","f1cca6","bba4e6","9bdfd7","ffd9b5"]
	for i in points.size():
		var lamp := OmniLight3D.new()
		lamp.position=points[i]
		lamp.light_color=Color(tones[i])
		lamp.light_energy=0.94
		lamp.omni_range=25.0
		lamp.omni_attenuation=1.65
		lamp.shadow_enabled=false
		add_child(lamp)

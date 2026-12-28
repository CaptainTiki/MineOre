extends Node3D

const RADIUS = 139.0
const STEP = 2.5
const WIDTH = 161
const PALETTES = [
	# zenith, dusk, mist, planet, basalt, gravel, glints, key, fill
	["0c0b31", "713f92", "ffa98b", "fb834d", "232047", "827398", "5fffe0", "ffd0a8", "a5b5ff"],
	["200f31", "b23939", "ffae56", "ffcc99", "501f2c", "cf643b", "ff681e", "ffcf8e", "dba5e3"],
	["051636", "3266ba", "9ae7ff", "79f4ff", "183957", "9dd7ef", "37d5ff", "c4fbff", "a8adfa"],
	["100727", "63178f", "ec65b1", "af7cff", "271839", "744886", "f45af0", "ff99c9", "9f9dff"]
]
var heights = PackedFloat32Array()
var rng = RandomNumberGenerator.new()
var noise = FastNoiseLite.new()
var region = 0
var surfaces = []


func build(index: int, world_seed: int):
	region = index
	for item in surfaces:
		item.free()
	surfaces.clear()
	rng.seed = world_seed
	noise.seed = world_seed
	noise.frequency = .012
	noise.fractal_octaves = 3
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var colors = PALETTES[index]
	var env = $World.environment
	var sky_mat = env.sky.sky_material
	for i in range(4):
		sky_mat.set_shader_parameter(["zenith", "dusk", "mist", "globe"][i], Color(colors[i]))
	sky_mat.set_shader_parameter("orbit", [0.0, .56, .05, .51][index])
	env.ambient_light_color = Color(colors[8])
	env.fog_light_color = Color(colors[2]).lerp(Color(colors[1]), .6)
	env.fog_density = [.0041, .005, .0043, .006][index]
	$Sun.light_color = Color(colors[7])
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://art/Regolith.gdshader")
	mat.set_shader_parameter("biome", index)
	for i in range(3):
		mat.set_shader_parameter(["rock", "grit", "vein"][i], Color(colors[4 + i]))
	heights.resize(WIDTH * WIDTH)
	var v = PackedVector3Array()
	var col = PackedColorArray()
	var inds = PackedInt32Array()
	for z in WIDTH:
		for x in WIDTH:
			var p = Vector2(x - 80, z - 80) * STEP
			var i = z * WIDTH + x
			var broad = noise.get_noise_2d(p.x, p.y)
			var detail = noise.get_noise_2d(p.y * 2.15 + 300, p.x * 2.15)
			var h = broad * [9., 12., 10., 13.][index] + detail * .87 + sin(p.x * .096 + index) * 1.2
			h *= smoothstep(5., 53., p.distance_to(Vector2(0, 38)))
			h += (
				smoothstep(RADIUS - 1., RADIUS + 44., p.length())
				* (14. + broad * 19. + rng.randf_range(-1., 1.))
			)
			heights[i] = h
			v.append(Vector3(p.x, h, p.y))
			col.append(
				Color(
					clampf(.52 + detail * .52 + broad * .26, 0., 1.),
					.5 + .43 * noise.get_noise_2d(p.x * 1.8, p.y * 1.8 + 134.),
					0
				)
			)
			if x < WIDTH - 1 and z < WIDTH - 1:
				inds.append_array(
					PackedInt32Array([i, i + 1, i + WIDTH, i + WIDTH, i + 1, i + WIDTH + 1])
				)
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = inds
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, mat)
	$Ground.mesh = mesh
	scatter_detail()
	build_horizon()


func floor_at(x: float, z: float) -> float:
	var u = clampf(x / STEP + 80., 0., 159.99)
	var v = clampf(z / STEP + 80., 0., 159.99)
	var i = int(v) * WIDTH + int(u)
	u -= int(u)
	v -= int(v)
	if u + v < 1.:
		return heights[i] + (heights[i + 1] - heights[i]) * u + (heights[i + WIDTH] - heights[i]) * v
	return (
		heights[i + WIDTH + 1]
		+ (heights[i + WIDTH] - heights[i + WIDTH + 1]) * (1. - u)
		+ (heights[i + 1] - heights[i + WIDTH + 1]) * (1. - v)
	)


func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p.x, p.z), p.z)


func normal(p: Vector3) -> Vector3:
	var dx = floor_at(p.x - .3, p.z) - floor_at(p.x + .3, p.z)
	var dz = floor_at(p.x, p.z - .3) - floor_at(p.x, p.z + .3)
	return Vector3(dx, .6, dz).normalized()


func batch(id: String, transforms: Array):
	if transforms.is_empty():
		return
	var b = MultiMeshInstance3D.new()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = load("res://art/" + id + ".res")
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	b.multimesh = mm
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(b)
	surfaces.append(b)


func scatter_detail():
	# Partition the scatter into cells so whole patches can be culled together.
	for ix in range(-3, 3):
		for iz in range(-3, 3):
			for species in range(5):
				var transforms = []
				var count = [122, 21, 0, 0, 29][species]
				for j in count:
					var x = (ix + rng.randf()) * 54.
					var z = (iz + rng.randf()) * 54.
					if x * x + z * z > 22500.:
						continue
					var h = floor_at(x, z)
					var v = Vector3(x, h - .03, z)
					var sz = rng.randf_range(.13, .63)
					if species == 1:
						sz = rng.randf_range(.4, .87)
					if species == 3:
						sz = rng.randf_range(.24, .94)
					if species == 4:
						sz = rng.randf_range(.49, 1.14)
						if noise.get_noise_2d(x * 3., z * 3.) < .01:
							continue
					transforms.append(
						Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sz), v)
					)
				if transforms.size():
					batch(
						["Rock%d_0", "Rock%d_1", "Rock%d_2", "Crystal%d", "Flora%d"][species] % region,
						transforms
					)


func build_horizon():
	var shapes = []
	for i in 198:
		var a = rng.randf() * TAU
		var r = rng.randf_range(164, 223)
		var p = Vector3(cos(a) * r, 0, sin(a) * r)
		var width = rng.randf_range(7., 25.)
		var h = (1. + sin(a * 8.) * .28) * rng.randf_range(10., 30.)
		shapes.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3(width, h, width)), p))
	batch("Rock%d_2" % region, shapes)
	var forms = []
	for i in 85:
		var a = rng.randf() * TAU
		var p = Vector3(cos(a), 0, sin(a)) * rng.randf_range(145, 162)
		forms.append(
			Transform3D(Basis(Vector3.UP, a).scaled(Vector3(5, rng.randf_range(3., 11.), 5)), ground(p))
		)
	batch(("Crystal%d" if region == 2 else "Rock%d_2") % region, forms)

extends Node3D

const RADIUS = 195.0
const STEP = 2.5
# Leave room for the berm and the scenery outside the playable boundary.
const WIDTH = 2 * ceili((RADIUS + 60.) / STEP) + 1
const HALF = (WIDTH - 1) / 2
const MAX_SLOPE = .82
const LANDING = Vector2(0, 38)
# Allow for the full camera orbit, including a slide jump and the starter jet.
const LANDING_VIEW_RADIUS = 9.
const LANDING_VIEW_HEIGHT = 16.
const PALETTES = [
	# zenith, dusk, mist, planet, basalt, gravel, glints, key, fill
	["0c0b31", "713f92", "ffa98b", "fb834d", "232047", "827398", "5fffe0", "ffd0a8", "a5b5ff"],
	["200f31", "b23939", "ffae56", "ffcc99", "501f2c", "cf643b", "ff681e", "ffcf8e", "dba5e3"],
	["051636", "3266ba", "9ae7ff", "79f4ff", "183957", "9dd7ef", "37d5ff", "c4fbff", "a8adfa"],
	["100727", "63178f", "ec65b1", "af7cff", "271839", "744886", "f45af0", "ff99c9", "9f9dff"]
]
var heights := PackedFloat32Array()
var rng = RandomNumberGenerator.new()
var noise = FastNoiseLite.new()
var region = 0
var surfaces = []
var mesas = []
var tree_sites: Array[Vector3] = []
var ore_sites: Array[Vector3] = []
var pad_sites: Array[Vector3] = []
var trails := AStarGrid2D.new()
var tree_patches: Dictionary[Vector2i, Vector3] = {}


# Each mesa has a broad walkable cap, a broken rim and a ramp cut into
# one flank. Some of the longer ridges have a second approach.
class Mesa:
	var center: Vector2
	var axis: Vector2
	var extent: Vector2
	var height: float
	var paired: bool
	var direction := 1.

	func _init(at: Vector2, angle: float, size: Vector2, rise: float, crossing := false):
		center = at
		axis = Vector2.from_angle(angle)
		extent = size
		height = rise
		paired = crossing

	func clearance(p: Vector2) -> float:
		var delta := p - center
		var local := Vector2(axis.dot(delta), axis.cross(delta))
		return (local.abs() - extent).max(Vector2.ZERO).length()

	func sample(p: Vector2, erosion: float) -> float:
		var delta := p - center
		var q := Vector2(axis.dot(delta) * direction, axis.cross(delta))
		var edge := extent - q.abs()
		var rim := minf(minf(edge.x, edge.y), (edge.x + edge.y - 11.) * .71) + erosion
		if rim < -2.:
			return 0.
		var top := height * clampf(.5 + rim / 4., 0., 1.)
		# Leave a strip of tall rock along one side of the incline. Recess
		# the foot inside the rim so it always meets the valley floor.
		top = minf(top, ramp(q))
		if paired:
			top = minf(top, ramp(-q))
		return top

	func ramp(q: Vector2) -> float:
		return maxf(0., (extent.x - 8. - q.x) * .47 + maxf(-q.y, 0.) * 3.2)


func lay_out_mesas():
	mesas.clear()
	# Give the landing valley three distinct cliff faces. Vary the passes
	# between them, keeping the first vein and the opening pack in the clear.
	var grain := rng.randf_range(-PI, PI)
	for i in 3:
		var angle := grain + i * TAU / 3. + rng.randf_range(-.16, .16)
		var normal := Vector2.from_angle(angle)
		var width := rng.randf_range(18., 24.)
		var length := rng.randf_range(61., 70.) if i == 0 else rng.randf_range(44., 62.)
		var distance := rng.randf_range(39., 50.) + width
		var center := LANDING + normal * distance + normal.orthogonal() * rng.randf_range(-8., 8.)
		var rise := rng.randf_range(24., 29.) if i == 0 else rng.randf_range(18., 25.)
		# Put the long approach on the far side of the main bluff. Another
		# shelf has a ramp on the valley side that leads up to an overlook.
		var ridge := Mesa.new(center, angle - PI / 2., Vector2(length, width), rise, i == 1)
		ridge.direction = 1. if rng.randf() < .5 else -1.
		mesas.append(ridge)
	# Long ridges and smaller shelves break up the routes beyond the passes.
	var ridges := rng.randi_range(2, 3)
	var count := rng.randi_range(12, 16)
	for i in count:
		for attempt in 64:
			var long_ridge := i < ridges
			var length := rng.randf_range(48., 64.) if long_ridge else rng.randf_range(29., 46.)
			var size := Vector2(length, rng.randf_range(16., 27.))
			var angle := grain + rng.randf_range(-.58, .58) if long_ridge else rng.randf_range(-PI, PI)
			var center := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * (RADIUS - 19.)
			var rise := rng.randf_range(16., 23.) if long_ridge else rng.randf_range(9., 20.)
			var paired := length > 40. and rng.randf() < .65
			var shelf := Mesa.new(center, angle, size, rise, paired)
			if shelf.clearance(LANDING) < 65.:
				continue
			var crowded := false
			for other: Mesa in mesas:
				if other.clearance(center) < 16. or shelf.clearance(other.center) < 16.:
					crowded = true
					break
			if crowded:
				continue
			shelf.direction = 1. if rng.randf() < .5 else -1.
			# A ramp that would run off the map should face inland.
			var toe := shelf.axis * (length - 7.)
			if (center + toe * shelf.direction).length() > RADIUS - 12.:
				shelf.direction *= -1.
			mesas.append(shelf)
			break


func relief(p: Vector2, detail: float) -> float:
	var h := 0.
	var erosion := detail * 4. + noise.get_noise_2d(p.x * 6., p.y * 6.) * 2.8
	for mesa in mesas:
		if p.distance_squared_to(mesa.center) < 76. * 76.:
			h = maxf(h, mesa.sample(p, erosion))
	return h


func build(index: int, world_seed: int):
	region = index
	for item in surfaces:
		item.free()
	surfaces.clear()
	rng.seed = world_seed
	noise.seed = world_seed
	noise.frequency = rng.randf_range(.009, .014)
	noise.fractal_octaves = 3
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	lay_out_mesas()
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
			var p = Vector2(x - HALF, z - HALF) * STEP
			var i = z * WIDTH + x
			var broad = noise.get_noise_2d(p.x, p.y)
			var detail = noise.get_noise_2d(p.y * 2.15 + 300, p.x * 2.15)
			var h = broad * 3.8 + detail * .76 + sin(p.x * .096 + index) * .6
			h *= smoothstep(6., 34., p.distance_to(LANDING))
			h += relief(p, detail)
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
	find_sites()
	scatter_detail()
	build_horizon()


func floor_at(x: float, z: float) -> float:
	var u = clampf(x / STEP + HALF, 0., WIDTH - 1.001)
	var v = clampf(z / STEP + HALF, 0., WIDTH - 1.001)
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


func gradient_at(x: float, z: float) -> Vector2:
	var u := clampf(x / STEP + HALF, 0., WIDTH - 1.001)
	var v := clampf(z / STEP + HALF, 0., WIDTH - 1.001)
	var i := int(v) * WIDTH + int(u)
	var opposite := (u - int(u)) + (v - int(v)) >= 1.
	return triangle_gradient(i, opposite)


func triangle_gradient(i: int, opposite: bool) -> Vector2:
	if opposite:
		var high := heights[i + WIDTH + 1]
		return Vector2(high - heights[i + WIDTH], high - heights[i + 1]) / STEP
	return Vector2(heights[i + 1] - heights[i], heights[i + WIDTH] - heights[i]) / STEP


func normal(p: Vector3) -> Vector3:
	var slope := gradient_at(p.x, p.z)
	return Vector3(-slope.x, 1., -slope.y).normalized()


static func next_edge(at: float, delta: float) -> float:
	if delta > 0.:
		return (floorf(at) + 1. - at) / delta
	if delta < 0.:
		return (ceilf(at) - 1. - at) / delta
	return INF


# Intersect the same triangles as floor_at. Height along a ray is linear
# between successive X, Z and diagonal grid crossings.
func line_fraction(a: Vector3, b: Vector3, clearance := 0.) -> float:
	var gap := a.y - floor_at(a.x, a.z) - clearance
	if gap < 0.:
		return 0.
	var u := a.x / STEP
	var v := a.z / STEP
	var dx := (b.x - a.x) / STEP
	var dz := (b.z - a.z) / STEP
	var tx := next_edge(u, dx)
	var tz := next_edge(v, dz)
	var td := next_edge(u + v, dx + dz)
	var prev := 0.
	while prev < 1.:
		var t := minf(1., minf(tx, minf(tz, td)))
		var p := a.lerp(b, t)
		var above := p.y - floor_at(p.x, p.z) - clearance
		if above < 0.:
			return lerpf(prev, t, gap / (gap - above))
		if t == tx:
			tx += 1. / absf(dx)
		if t == tz:
			tz += 1. / absf(dz)
		if t == td:
			td += 1. / absf(dx + dz)
		gap = above
		prev = t
	return 1.


func clear_line(a: Vector3, b: Vector3) -> bool:
	return line_fraction(a, b) >= 1.


func camera_point(anchor: Vector3, desired: Vector3) -> Vector3:
	var distance := line_fraction(anchor, desired, .42)
	var point := anchor.lerp(desired, distance)
	return point.move_toward(anchor, .24) if distance < 1. else point


func screens_landing(tip: Vector3) -> bool:
	# Find a continuous wall of rock across the entire view corridor.
	# A single ray to the pad center misses the nose and angled camera views.
	var delta := Vector2(tip.x, tip.z) - LANDING
	var along := 0 if absf(delta.x) >= absf(delta.y) else 1
	var across := 1 - along
	var span := absf(delta[along])
	if span <= LANDING_VIEW_RADIUS * 2.:
		return false
	var width := LANDING_VIEW_RADIUS * delta.length() / span
	var top := maxf(LANDING_VIEW_HEIGHT, tip.y + .5)
	var start := roundi(LANDING[along] / STEP)
	var margin := ceili(LANDING_VIEW_RADIUS / STEP) + 1
	for i in range(margin, floori(span / STEP) - margin):
		var row := start + i * signi(roundi(delta[along]))
		var fraction := (row * STEP - LANDING[along]) / delta[along]
		var center := LANDING[across] + delta[across] * fraction
		var covered := true
		# On a grid line, height varies linearly between adjacent vertices.
		for col in range(floori((center - width) / STEP), ceili((center + width) / STEP) + 1):
			var cell := Vector2i(row, col) if along == 0 else Vector2i(col, row)
			if heights[(cell.y + HALF) * WIDTH + cell.x + HALF] < top:
				covered = false
				break
		if covered:
			return true
	return false


func walking_distance(a: Vector3, b: Vector3) -> float:
	var path := walking_route(a, b)
	if path.is_empty():
		return INF
	var prev := Vector2(a.x, a.z)
	var length := 0.
	for cell in path:
		var next := (Vector2(cell) + Vector2(.5, .5)) * STEP
		length += prev.distance_to(next)
		prev = next
	return length + prev.distance_to(Vector2(b.x, b.z))


# Only offer sites connected to the landing by walkable triangles. Keep
# more level ground around mining rings and the freight rocket than trees.
func find_sites():
	tree_sites.clear()
	tree_patches.clear()
	ore_sites.clear()
	pad_sites.clear()
	var walkable := PackedByteArray()
	var level := PackedByteArray()
	walkable.resize(heights.size())
	level.resize(heights.size())
	var span := floori(RADIUS / STEP)
	# Use the same connected cells for site selection and for placing trees
	# on routes between them. These paths are only queried during generation.
	trails.region = Rect2i(-span, -span, span * 2, span * 2)
	trails.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	trails.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	trails.update()
	trails.fill_solid_region(trails.region, true)
	for z in range(-span, span):
		for x in range(-span, span):
			if Vector2(x + .5, z + .5).length() * STEP > RADIUS - 2.:
				continue
			var i := (z + HALF) * WIDTH + x + HALF
			var grade := maxf(triangle_gradient(i, false).length_squared(),
				triangle_gradient(i, true).length_squared())
			walkable[i] = int(grade <= MAX_SLOPE * MAX_SLOPE)
			level[i] = int(grade <= .31 * .31)
	var start := (floori(LANDING.y / STEP) + HALF) * WIDTH + floori(LANDING.x / STEP) + HALF
	if not walkable[start]:
		return
	var queue: Array[int] = [start]
	walkable[start] = 0
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for next in [cell - 1, cell + 1, cell - WIDTH, cell + WIDTH]:
			if walkable[next]:
				walkable[next] = 0
				queue.append(next)
		# Sample every other cell. A 5m lattice is finer than any resource spacing.
		var x := cell % WIDTH
		var z := cell / WIDTH
		var at := Vector2i(x - HALF, z - HALF)
		trails.set_point_solid(at, false)
		if x % 2 or z % 2 or not level[cell]:
			continue
		var p := ground(Vector3(x - HALF + .5, 0., z - HALF + .5) * STEP)
		if not level_ring(level, cell, 1):
			continue
		tree_sites.append(p)
		# The centers of adjacent cells are within pickup range.
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				tree_patches[at + Vector2i(dx, dz)] = p
		if not level_ring(level, cell, 2):
			continue
		ore_sites.append(p)
		if level_ring(level, cell, 3) and fits_platform(cell, p.y):
			pad_sites.append(p)


func fits_platform(cell: int, height: float) -> bool:
	# The platform is 11.6 m wide. Check every vertex of the 12.5 m
	# square covering its base, including the corners between samples.
	for dz in range(-2, 4):
		for dx in range(-2, 4):
			if absf(heights[cell + dz * WIDTH + dx] - height) > .55:
				return false
	return true


func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / STEP), floori(p.z / STEP))


func walking_route(a: Vector3, b: Vector3) -> Array[Vector2i]:
	var start := cell_at(a)
	var finish := cell_at(b)
	if not trails.is_in_boundsv(start) or not trails.is_in_boundsv(finish):
		return []
	if trails.is_point_solid(start) or trails.is_point_solid(finish):
		return []
	return trails.get_id_path(start, finish)


func tree_on_route(a: Vector3, b: Vector3) -> Vector3:
	var path := walking_route(a, b)
	# Favor the middle of the crossing, moving off a steep ramp if needed.
	var middle := path.size() / 2
	for offset in range(middle / 2):
		for cell in [path[middle - offset], path[middle + offset]]:
			if tree_patches.has(cell):
				return tree_patches[cell]
	return Vector3.INF


static func level_ring(level: PackedByteArray, cell: int, radius: int) -> bool:
	for i in range(-radius, radius + 1):
		if not (level[cell + i + radius * WIDTH] and level[cell + i - radius * WIDTH]
				and level[cell + i * WIDTH + radius] and level[cell + i * WIDTH - radius]):
			return false
	return true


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
	var limit := RADIUS + 11.
	var cells := ceili(limit / 54.)
	for ix in range(-cells, cells):
		for iz in range(-cells, cells):
			for species in range(5):
				var transforms = []
				var count = [48, 9, 0, 0, 10][species]
				for j in count:
					var x = (ix + rng.randf()) * 54.
					var z = (iz + rng.randf()) * 54.
					if x * x + z * z > limit * limit or Vector2(x, z).distance_squared_to(LANDING) < 10. ** 2:
						continue
					# Leave stretches of open ground between patches of loose rock.
					if noise.get_noise_2d(x * 2.6, z * 2.6) < -.18:
						continue
					if gradient_at(x, z).length_squared() > MAX_SLOPE * MAX_SLOPE:
						continue
					var h = floor_at(x, z)
					var v = Vector3(x, h - .03, z)
					var sz = rng.randf_range(.13, .63)
					if species == 1:
						sz = rng.randf_range(.4, .87)
					if species == 4:
						sz = rng.randf_range(.35, .75)
						if noise.get_noise_2d(x * 3., z * 3.) < .13:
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
		var r = RADIUS + rng.randf_range(25., 84.)
		var p = Vector3(cos(a) * r, 0, sin(a) * r)
		var width = rng.randf_range(7., 25.)
		var h = (1. + sin(a * 8.) * .28) * rng.randf_range(10., 30.)
		shapes.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3(width, h, width)), p))
	batch("Rock%d_2" % region, shapes)
	var forms = []
	for i in 85:
		var a = rng.randf() * TAU
		var p = Vector3(cos(a), 0, sin(a)) * (RADIUS + rng.randf_range(6., 23.))
		forms.append(
			Transform3D(Basis(Vector3.UP, a).scaled(Vector3(5, rng.randf_range(3., 11.), 5)), ground(p))
		)
	batch(("Crystal%d" if region == 2 else "Rock%d_2") % region, forms)

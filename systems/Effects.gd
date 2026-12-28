extends Node3D


# Batched primitives. A temporary effect never needs its own scene or physics body.
class Batch:
	var mesh: MultiMesh
	var count = 0

	func _init(parent, shape: Mesh, limit: int, shader):
		var view = MultiMeshInstance3D.new()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh = MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.mesh = shape
		mesh.instance_count = limit
		mesh.visible_instance_count = 0
		view.multimesh = mesh
		view.material_override = shader
		parent.add_child(view)

	func push(t: Transform3D, c: Color):
		if count >= mesh.instance_count:
			return
		mesh.set_instance_transform(count, t)
		mesh.set_instance_color(count, c)
		count += 1

	func finish():
		mesh.visible_instance_count = count
		count = 0


var lines = []
var bits = []
var waves = []
var stains = []
var points = []
var lights = []
var batch = []
var pools = []
var beams: Batch
var chunks: Batch
var splats: Batch
var hoops: Batch
var stars: Batch
var light_id = 0


func _ready():
	var shader = ShaderMaterial.new()
	shader.shader = preload("res://art/Plasma.gdshader")
	var sphere = SphereMesh.new()
	sphere.radial_segments = 7
	sphere.rings = 3
	var ring = TorusMesh.new()
	ring.inner_radius = .962
	ring.outer_radius = 1.
	ring.rings = 42
	ring.ring_segments = 4
	var gem = PrismMesh.new()
	beams = Batch.new(self, BoxMesh.new(), 880, shader)
	chunks = Batch.new(self, gem, 1300, shader)
	splats = Batch.new(self, puddle(), 1300, shader)
	hoops = Batch.new(self, ring, 96, shader)
	stars = Batch.new(self, sphere, 850, shader)
	batch = [beams, chunks, splats, hoops, stars]
	pools = [lines, bits, waves, stains, points]
	for i in 5:
		var l = OmniLight3D.new()
		l.visible = false
		l.omni_range = 8.
		l.omni_attenuation = 1.6
		add_child(l)
		lights.append(l)


func puddle():
	var verts = PackedVector3Array()
	var last = Vector3.RIGHT
	for i in range(1, 23):
		var p = (
			Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 22.) * (1. if i == 22 else randf_range(.57, 1.19))
		)
		verts.append_array(PackedVector3Array([Vector3.ZERO, last, p]))
		last = p
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	var m = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func clear():
	for pool in pools:
		pool.clear()
	for b in batch:
		b.finish()
	for l in lights:
		l.visible = false


func beam(a: Vector3, b: Vector3, c: Color, w: float, life: float = .09):
	if lines.size() >= 870:
		return
	var z = b - a
	if z.length_squared() < .00001:
		return
	var x = z.cross(Vector3.RIGHT if absf(z.normalized().y) > .96 else Vector3.UP).normalized() * w
	var y = z.cross(x).normalized() * w
	lines.append([Basis(x, y, z), (a + b) * .5, c, life, life])


func burst(p: Vector3, c: Color, n: int, speed: float):
	for i in mini(n, 1250 - bits.size()):
		var v = Vector3(randf_range(-1., 1.), randf_range(.13, 1.5), randf_range(-1., 1.)) * speed
		var s = randf_range(.045, .25)
		bits.append([p, v, Color(c, randf_range(.2, .95)), s, randf_range(.48, 1.14)])


func splatter(p: Vector3, c: Color, scale_factor: float, land):
	var sz = minf(scale_factor, 2.)
	for j in 6:
		var q = land.ground(
			(
				p
				+ (
					Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
					* (0. if j == 0 else randf_range(.56, 1.55) * sz)
				)
			)
		)
		var r = randf_range(.83, 1.22) * sz * (1. if j == 0 else randf_range(.09, .35))
		var b = Basis(Quaternion(Vector3.UP, land.normal(q))) * Basis(Vector3.UP, randf() * TAU)
		stains.append(
			[
				Transform3D(b.scaled(Vector3.ONE * r), q + Vector3.UP * .043),
				Color(c, randf_range(.062, .16))
			]
		)
		if stains.size() > 1200:
			stains.pop_front()


func pulse(p: Vector3, c: Color, r: float, t: float = .36):
	if waves.size() < 94:
		waves.append([p, c, r, t, t])


func flash(p: Vector3, c: Color, r: float):
	var l = lights[light_id]
	light_id = (light_id + 1) % lights.size()
	l.position = p + Vector3.UP * .91
	l.light_color = c
	l.light_energy = 5.
	l.omni_range = 2. + r * 1.37
	l.visible = true
	points.append([p, c, r * .63, .17, .17])


func orb(p: Vector3, c: Color, size: float):
	stars.push(Transform3D(Basis().scaled(Vector3.ONE * size), p), c)


func circle(p: Vector3, c: Color, r: float):
	hoops.push(Transform3D(Basis().scaled(Vector3(r, 2., r)), p), c)


func tick(dt: float, land):
	for l in lights:
		if l.visible:
			l.light_energy -= dt * 24.
			if l.light_energy <= 0.:
				l.visible = false
	for i in range(lines.size() - 1, -1, -1):
		var a = lines[i]
		var w = maxf(.08, a[3] / a[4])
		beams.push(Transform3D(a[0] * Basis.from_scale(Vector3(w, w, 1)), a[1]), a[2])
		a[3] -= dt
		if a[3] <= 0.:
			lines.remove_at(i)
	for i in range(bits.size() - 1, -1, -1):
		var a = bits[i]
		a[1].y -= dt * 21.
		a[0] += a[1] * dt
		a[4] -= dt
		if a[4] <= 0. or a[0].y < land.floor_at(a[0].x, a[0].z):
			bits.remove_at(i)
			continue
		var b = (
			Basis(Vector3(.70710678, 0, .70710678), a[4] * 9.)
			* Basis.from_scale(Vector3(.71, 1.5, .83) * a[3])
		)
		chunks.push(Transform3D(b, a[0]), a[2])
	for a in stains:
		splats.push(a[0], a[1])
	for i in range(waves.size() - 1, -1, -1):
		var a = waves[i]
		var f = a[3] / a[4]
		circle(a[0], Color(a[1], f), a[2] * (1. - f * f))
		a[3] -= dt
		if a[3] <= 0.:
			waves.remove_at(i)
	for i in range(points.size() - 1, -1, -1):
		var a = points[i]
		orb(a[0], a[1], a[2] * a[3] / a[4])
		a[3] -= dt
		if a[3] <= 0.:
			points.remove_at(i)
	for b in batch:
		b.finish()


func fragments(p: Vector3, tint: Color, sz: float):
	# Broken pieces of shell follow the same ballistic path as the smaller droplets.
	for i in 6:
		if bits.size() >= 1240:
			return
		var v = Vector3(randf_range(-4.4, 4.4), randf_range(3.7, 9.), randf_range(-4.4, 4.4))
		var shell = Color("623c7d").lerp(tint, randf_range(.15, .67))
		bits.append([p, v, Color(shell, .18), randf_range(.17, .45) * minf(1.66, sz), 1.42])

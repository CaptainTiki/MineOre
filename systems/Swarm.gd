extends Node3D
signal contact(damage: float)
signal surge(count: int)
signal ground_slam
const LIMIT = 320
const BLOOD = ["adff31", "31e9ff", "ff7331"]
const HEALTH = [32., 44., 178.]
const SPEED = [7.2, 11.2, 5.6]
const CONTACT_DAMAGE = [9., 12., 21.]
const RAMP_SECONDS = 600.
const OPEN_RATE = 1.6
const END_RATE = 16.
const RUSH_TIMES = [30., 75., 135., 210., 300., 390.]
const RUSH_SIZES = [8, 12, 16, 22, 30, 40]
const FIRST_MAJOR_RUSH = 480.
const PERIOD = 120.
const ARENA_RADIUS = 34.
const SLAM_RADIUS = 6.
const SLAM_TIME = .95


class Bug:
	var p := Vector3.ZERO
	var up = Vector3.UP
	var kind = 0
	var size = 1.
	var hp = 0.
	var peak = 0.
	var speed = 0.
	var flash = 0.
	var phase = 0.
	var wait = 0.
	var heading = 0.
	var rush = Vector3.ZERO
	var saw_cooldown = 0.
	var wind = 0.
	var locked = Vector3.ZERO
	var drift = Vector3.ZERO
	var air = 0.
	var blocked_from = Vector3.INF

	func center() -> Vector3:
		return p + up * size * .69


var bugs = []
var groups = []
var warden: Bug
var guard_post := Vector3.ZERO
var warden_home := Vector3.ZERO
var slam := 0.

var t = 0.
var scheduled = 0
var next_rush = RUSH_TIMES[0]
var rushes = 0
var spawned = 0
var mix = [0, 0, 0]
var rng = RandomNumberGenerator.new()


func _ready():
	for i in 3:
		var m = MultiMesh.new()
		m.mesh = load("res://art/Beast%d.res" % i)
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.instance_count = LIMIT
		m.visible_instance_count = 0
		var node = MultiMeshInstance3D.new()
		node.multimesh = m
		add_child(node)
		groups.append(m)


func clear():
	bugs.clear()
	warden = null
	slam = 0.
	t = 0.
	scheduled = 0
	next_rush = RUSH_TIMES[0]
	rushes = 0
	spawned = 0
	mix = [0, 0, 0]
	rng.seed = 90343
	for m in groups:
		m.visible_instance_count = 0


func add(p: Vector3, kind: int, land):
	var b = Bug.new()
	b.p = land.ground(p)
	b.kind = kind
	b.size = [.93, .87, 1.38][kind]
	b.hp = HEALTH[kind]
	b.peak = b.hp
	b.speed = SPEED[kind]
	b.wait = 1.9
	b.phase = rng.randf()
	b.air = 1.6 if kind == 1 else 0.
	b.p.y += b.air
	if kind != 1:
		b.up = land.normal(b.p)
	spawned += 1
	mix[kind] += 1
	if bugs.size() < LIMIT:
		bugs.append(b)
	return b


func opening(land, hero):
	# Stagger the approach and leave the back of the pod clear for a retreat.
	var pack: Array[Vector2] = [
		Vector2(-4, -8), Vector2(6, -11), Vector2(-10, -6), Vector2(2, -13),
		Vector2(12, -9), Vector2(-6, -15), Vector2(-14, -12), Vector2(7, -18),
		Vector2(-1, -19), Vector2(17, -7), Vector2(-18, -4), Vector2(-10, -22),
		Vector2(5, -25), Vector2(15, -19)
	]
	for p in pack:
		add(hero + Vector3(p.x, 0., p.y), 0, land)
	for side in [-1., 1.]:
		add(hero + Vector3(side * 17., 0., -22.), 1, land)


# Integral of the quadratic ramp. Keep arrivals clock-driven, even on a
# frame hitch, with a sustained supply for strong builds after minute ten.
static func due(at: float) -> int:
	var t = minf(at, RAMP_SECONDS)
	var ramp = (END_RATE - OPEN_RATE) * t * (t / RAMP_SECONDS) ** 2 / 3.
	return floori(OPEN_RATE * t + ramp + END_RATE * (at - t) + .000001)


static func rate(at: float) -> float:
	return lerpf(OPEN_RATE, END_RATE, minf(at / RAMP_SECONDS, 1.) ** 2)


static func species(i: int) -> int:
	var slot = (i * 37) % 100
	if i <= due(45.):
		return 1 if slot < 16 else 0
	if i <= due(120.):
		return 2 if slot < 4 else (1 if slot < 24 else 0)
	if i <= due(240.):
		return 2 if slot < 6 else (1 if slot < 30 else 0)
	# Absolute charger numbers keep increasing as the arrival rate ramps.
	var heavy = 8 if i <= due(360.) else 12
	return 2 if slot < heavy else (1 if slot < heavy + 27 else 0)


func place(land, hero, forward, i, rush = false):
	var angle = rng.randf_range(-PI, PI) if rush or i % 4 == 0 else rng.randf_range(-1.35, 1.35)
	var dist = rng.randf_range(22., 32.) if rush else rng.randf_range(14., 23.)
	var offset = forward.rotated(Vector3.UP, angle) * dist
	var p = hero + offset
	if Vector2(p.x, p.z).length() > land.RADIUS:
		p = hero - offset
		# At the edge a nearly tangential offset can miss on both sides.
		if Vector2(p.x, p.z).length() > land.RADIUS:
			p = hero - Vector3(hero.x, 0., hero.z).normalized() * dist
	add(p, species(i), land)


func ambush(land, hero: Vector3, forward: Vector3, count: int):
	# Use the current enemy mix without consuming scheduled waves.
	for i in mini(count, LIMIT - bugs.size()):
		place(land, hero, forward, scheduled + i + 1, true)


func guarding() -> bool:
	return warden != null and warden.hp > 0.


func in_duel(hero: Vector3) -> bool:
	return guarding() and hero.distance_to(guard_post) <= ARENA_RADIUS


func _warden_site(land, pad: Vector3, hero: Vector3, forward: Vector3) -> Vector3:
	# Search the clearing for a visible approach, even on platforms at the map edge.
	var best := pad
	var score := -INF
	for radius in [14., 11., 8., 6.]:
		for i in 24:
			var point: Vector3 = land.ground(pad + forward.rotated(Vector3.UP, i * TAU / 24.) * radius)
			if Vector2(point.x, point.z).length() > land.RADIUS - 1. or land.normal(point).y < .85:
				continue
			var eye := point + Vector3.UP * 1.5
			if not land.clear_line(pad + Vector3.UP, eye):
				continue
			var delta := point - hero
			var rank := -absf(delta.length() - 14.) + 4. * forward.dot(delta.normalized())
			if delta.length_squared() < 100.:
				rank -= 20.
			# Avoid bringing it up behind the rocket when the player faces the pad.
			var closest := Geometry2D.get_closest_point_to_segment(
				Vector2(pad.x, pad.z), Vector2(hero.x, hero.z), Vector2(point.x, point.z)
			)
			if closest.distance_to(Vector2(pad.x, pad.z)) > 3.:
				rank += 5.
			if land.clear_line(hero + Vector3.UP, eye):
				rank += 12.
			if rank > score:
				best = point
				score = rank
	return best


func summon_warden(land, pad: Vector3, hero: Vector3, forward: Vector3, fx):
	if warden != null:
		return
	guard_post = pad
	# A packed late-game swarm must never leave extraction locked without a target.
	if bugs.size() >= LIMIT:
		var farthest = bugs[0]
		for b in bugs:
			if b.p.distance_squared_to(hero) > farthest.p.distance_squared_to(hero):
				farthest = b
		bugs.erase(farthest)
	warden_home = _warden_site(land, pad, hero, forward)
	warden = add(warden_home, 2, land)
	warden.size = 2.15
	warden.speed = 6.6
	warden.peak = 360. + minf(t, RAMP_SECONDS) * .5
	warden.hp = warden.peak
	warden.wait = .95
	fx.pulse(warden.center(), Color("ffc751"), 6.)
	fx.burst(warden.p, Color("ffc751"), 36, 7.)


func advance(dt: float, land, hero: Vector3, forward: Vector3):
	t += dt
	# Keep the current pack during the duel. Consume arrivals on the clock
	# so a deferred wave can't ambush the player as soon as the Warden dies.
	var duel := in_duel(hero)
	var target = due(t)
	if duel:
		scheduled = target
	while scheduled < target:
		scheduled += 1
		place(land, hero, forward, scheduled)
	while next_rush <= t + .000001:
		var major = rushes - RUSH_TIMES.size()
		var amount = RUSH_SIZES[rushes] if major < 0 else mini(100, 54 + 10 * major)
		if not duel:
			for i in amount:
				place(land, hero, forward, due(next_rush) + i, true)
			surge.emit(amount)
		rushes += 1
		if rushes < RUSH_TIMES.size():
			next_rush = RUSH_TIMES[rushes]
		else:
			next_rush = FIRST_MAJOR_RUSH + PERIOD * (rushes - RUSH_TIMES.size())


func crawl(b: Bug, step: Vector3, dt: float, land):
	# On a cliff spend travel distance climbing the surface. Simply snapping
	# to the new floor after a horizontal step would teleport bugs up the wall.
	var slope: Vector2 = land.gradient_at(b.p.x, b.p.z)
	var normal = Vector3(-slope.x, 1., -slope.y).normalized()
	b.up = b.up.lerp(normal, minf(dt * 22., 1.)).normalized()
	var horizontal = Vector2(step.x, step.z)
	var budget = horizontal.length()
	var next = land.ground(b.p + step)
	# Include the starting face so a step across a sharp crest can't skip it.
	step.y = maxf(absf(slope.dot(horizontal)), absf(next.y - b.p.y))
	if step.y > budget * land.MAX_SLOPE:
		b.rush = Vector3.ZERO
		budget = minf(budget, b.speed * dt)
		for i in 3:
			step = step.limit_length(budget)
			next = land.ground(b.p + step)
			step.y = next.y - b.p.y
			if absf(step.y) <= budget + .001:
				break
	b.p = next


func fly(b: Bug, step: Vector3, lift: float, dt: float, land):
	var next = land.ground(b.p + step)
	var altitude = move_toward(b.p.y, next.y + lift, b.speed * dt * 1.5)
	# Rise in front of steep faces and glide down off the far edge.
	if altitude >= next.y + .25:
		b.p = next
	b.p.y = altitude


func _slam(dt: float, land, hero: Vector3, fx):
	slam = maxf(0., slam - dt)
	var origin := warden.p + Vector3.UP * .35
	var warning := Color("ffc751")
	fx.circle(origin, warning, SLAM_RADIUS)
	fx.circle(origin, Color.WHITE, SLAM_RADIUS * (1. - slam / SLAM_TIME))
	if slam > 0.:
		return
	fx.pulse(origin, warning, SLAM_RADIUS)
	fx.burst(origin, warning, 32, 8.)
	ground_slam.emit()
	var delta := hero - warden.p
	if Vector2(delta.x, delta.z).length() <= SLAM_RADIUS and hero.y - land.floor_at(hero.x, hero.z) < 1.:
		if land.clear_line(origin, hero + Vector3.UP):
			contact.emit(24.)


func _charge(b: Bug, dt: float, land, hero: Vector3, dir: Vector3, dist: float, fx):
	var elite := b == warden
	if b.wait <= 0. and b.wind <= 0. and dist < (18. if elite else 35.):
		b.wait = .2
		if b.up.y > .77 and land.clear_line(b.center(), hero + Vector3.UP):
			b.wait = (2.65 if b.hp <= b.peak * .5 else 3.6) if elite else 4.3
			if elite and dist <= SLAM_RADIUS:
				slam = SLAM_TIME
				b.drift = Vector3.ZERO
			else:
				b.locked = dir
				b.wind = .85 if elite else .62
	if elite and slam > 0.:
		_slam(dt, land, hero, fx)
	elif b.wind > 0.:
		b.wind -= dt
		var src = b.p + Vector3.UP * .36
		fx.circle(src, Color("ff334f"), b.size * 1.53)
		var reach := 15. if elite else minf(dist + 3., 18.)
		var aim = land.ground(b.p + b.locked * reach) + Vector3.UP * .56
		var end = src.lerp(aim, land.line_fraction(src, aim))
		fx.beam(src, end, Color("ff353f"), .17 if elite else .068, .072)
		if b.wind <= 0.:
			b.rush = b.locked * (32. if elite else 30.)


func tick(dt: float, land, hero: Vector3, forward: Vector3, fx):
	advance(dt, land, hero, forward)
	var cells = {}
	var returning := guarding() and not in_duel(hero)
	for i in range(bugs.size() - 1, -1, -1):
		var b: Bug = bugs[i]
		if b.hp <= 0.:
			bugs.remove_at(i)
			continue
		var retreat := b == warden and returning
		var d = (warden_home if retreat else hero) - b.p
		d.y = 0
		var dist = d.length()
		if dist > 69. and b != warden:
			bugs.remove_at(i)
			continue
		var dir = d / maxf(dist, .0001)
		var j = b.phase * TAU
		b.flash = maxf(0., b.flash - 6. * dt)
		b.wait -= dt
		b.saw_cooldown -= dt
		if retreat:
			b.rush = Vector3.ZERO
			b.wind = 0.
			slam = 0.
		elif b.kind == 2:
			_charge(b, dt, land, hero, dir, dist, fx)
		var v = dir.rotated(Vector3.UP, sin(j + t * 2.6) * (.11 if b.kind >= 2 else .35)) * b.speed
		if dist < b.size * .69 and (retreat or absf(hero.y - b.p.y) < 1.):
			v = Vector3.ZERO
		if b.wind > 0. or (b == warden and slam > 0.):
			v = Vector3.ZERO
		if b.rush.length_squared() > .15:
			v = b.rush
			b.rush = b.rush.move_toward(Vector3.ZERO, 35. * dt)
		# Local separation stays bounded during dense waves.
		var key = Vector2i(floori(b.p.x / 1.75), floori(b.p.z / 1.75))
		if cells.has(key) and b != warden:
			var apart = b.p - cells[key]
			apart.y = 0.
			if apart.length_squared() < 2.95:
				v += apart.normalized() * 3.4
		cells[key] = b.p
		var step = (v + b.drift) * dt
		b.drift = b.drift.move_toward(Vector3.ZERO, dt * 50.)
		if b.kind == 1:
			var lift = lerpf(.7, b.air, smoothstep(1., 10., dist)) + .39 * sin(5. * t + j)
			fly(b, step, lift, dt, land)
		else:
			crawl(b, step, dt, land)
		b.blocked_from = Vector3.INF
		b.heading = atan2(-dir.x, -dir.z)
		# Standing near the Warden during its tell must be safe for melee builds.
		if b == warden:
			if b.rush.length_squared() <= .15:
				continue
			dist = Vector2(hero.x - b.p.x, hero.z - b.p.z).length()
		if (dist < b.size * .81 + .68 and absf(hero.y + .93 - b.center().y) < .81 + b.size * .62
				and land.clear_line(b.center(), hero + Vector3.UP * .93)):
			contact.emit(CONTACT_DAMAGE[b.kind])


func render(camera):
	var counts = [0, 0, 0]
	for b in bugs:
		if b.hp <= 0.:
			continue
		if b.p.distance_squared_to(camera.position) < pow(1.35 + b.size * .8, 2.):
			continue
		var k = b.kind
		var i = counts[k]
		var m = groups[k]
		if i >= m.instance_count:
			continue
		var basis3 = (
			Basis(Quaternion(Vector3.UP, b.up))
			* Basis(Vector3.UP, b.heading) * Basis(Vector3.RIGHT, .043 * sin(b.phase * TAU + t * 12.))
		)
		m.set_instance_transform(i, Transform3D(basis3.scaled(Vector3.ONE * b.size), b.p))
		m.set_instance_custom_data(i, Color(b.phase, b.flash, 1. if b == warden else 0., 1.))
		counts[k] += 1
	for k in 3:
		groups[k].visible_instance_count = counts[k]


func target(p: Vector3, reach: float, land, skip: Array = []):
	var best = null
	var nearest = INF
	for b in bugs:
		# Idle weapons share the same sightline until the next movement tick.
		if b.hp <= 0. or b.blocked_from == p or skip.has(b):
			continue
		var center = b.center()
		var dist = center.distance_squared_to(p)
		if dist <= reach * reach and dist < nearest:
			if not land.clear_line(p, center):
				b.blocked_from = p
				continue
			nearest = dist
			best = b
	return best

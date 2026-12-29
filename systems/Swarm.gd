extends Node3D
signal contact(damage: float)
signal surge(count: int)
signal ground_slam
signal cue(key: String, pitch: float)

enum { CRAWLER, FLYER, CHARGER, SPITTER, MORTAR }
const LIMIT = 320
const BLOOD = ["adff31", "31e9ff", "ff7331", "ff3473", "acff30"]
const HEALTH = [24., 44., 178., 36., 56.]
const SPEED = [7.2, 11.2, 5.6, 6.1, 4.9]
const SIZE = [.93, .87, 1.38, 1.06, 1.14]
const CONTACT_DAMAGE = [9., 12., 21.]
const XP = [4., 6., 11., 7., 9.]
const OPEN_RATE = 1.5
const END_RATE = 10.
const RAMP_SECONDS = 204.  # +1 enemy/s every 24 seconds, capped at 10/s.
const PERIOD = 75.
const RING_RADIUS = 22.
const HALF_GAP = PI / 6.
const WRAP_DISTANCE = 69.
const ELITE_START = 90.
const ELITE_CHANCE = .075
const ELITE_HEALTH = 4.5
const KNOCKBACK_DELAY = .35
const ALTAR_PENALTY = .10
const ARENA_RADIUS = 34.
const SLAM_RADIUS = 6.
const SLAM_TIME = .95
const Ranged = preload("res://systems/Ranged.gd")


class Bug:
	var p := Vector3.ZERO
	var up = Vector3.UP
	var kind = CRAWLER
	var elite := false
	var knockback_left := 0.
	var sight_delay := 0.
	var has_sight := false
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
var ranged := Ranged.new()
var altars := 0
var ring_center := Vector3.ZERO
var gap_dir := Vector3.ZERO
var gap_until := 0.
var next_rush = PERIOD
var rushes = 0
var spawned = 0
var mix = [0, 0, 0, 0, 0]
var rng = RandomNumberGenerator.new()


func _ready():
	ranged.hit.connect(_damage)
	ranged.cue.connect(cue.emit)
	for i in HEALTH.size():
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
	ranged.clear()
	altars = 0
	gap_dir = Vector3.ZERO
	gap_until = 0.
	next_rush = PERIOD
	rushes = 0
	spawned = 0
	mix.fill(0)
	rng.seed = 90343
	for m in groups:
		m.visible_instance_count = 0


func _damage(base: float):
	contact.emit(base * damage_scale(t) * (1. + altars * ALTAR_PENALTY))


static func health_scale(seconds: float) -> float:
	var minutes := seconds / 60.
	return 1. + .6 * minutes + .15 * minutes * minutes


static func damage_scale(seconds: float) -> float:
	return 1. + .12 * seconds / 60.


func _position(b: Bug, p: Vector3, land):
	b.p = land.ground(p)
	b.p.y += b.air
	b.up = Vector3.UP if b.kind == FLYER else land.normal(b.p)
	b.rush = Vector3.ZERO
	b.drift = Vector3.ZERO
	b.wind = 0.
	b.wait = 1.9
	b.sight_delay = 0.
	b.blocked_from = Vector3.INF


func add(p: Vector3, kind: int, land, elite := false) -> Bug:
	if bugs.size() >= LIMIT:
		return null
	var b := Bug.new()
	b.kind = kind
	b.elite = elite
	b.size = SIZE[kind] * (1.26 if elite else 1.)
	b.peak = HEALTH[kind] * health_scale(t) * (ELITE_HEALTH if elite else 1.)
	b.hp = b.peak
	b.speed = SPEED[kind]
	b.phase = rng.randf()
	b.air = 1.6 if kind == FLYER else 0.
	_position(b, p, land)
	spawned += 1
	mix[kind] += 1
	bugs.append(b)
	return b


func _spawn(p: Vector3, kind: int, land):
	add(p, kind, land, t + .000001 >= ELITE_START and rng.randf() < ELITE_CHANCE)


func opening(land, hero):
	# Stagger the approach and leave the back of the pod clear for a retreat.
	var pack: Array[Vector2] = [
		Vector2(-4, -8), Vector2(6, -11), Vector2(-10, -6), Vector2(2, -13),
		Vector2(12, -9), Vector2(-6, -15), Vector2(-14, -12), Vector2(7, -18),
		Vector2(-1, -19), Vector2(17, -7), Vector2(-18, -4), Vector2(-10, -22),
		Vector2(5, -25), Vector2(15, -19)
	]
	for p in pack:
		add(hero + Vector3(p.x, 0., p.y), CRAWLER, land)
	for side in [-1., 1.]:
		add(hero + Vector3(side * 17., 0., -22.), FLYER, land)


# Integrate the linear ramp so the number due is independent of frame rate.
static func due(at: float) -> int:
	var ramp := minf(at, RAMP_SECONDS)
	return floori((OPEN_RATE + rate(ramp)) * .5 * ramp + END_RATE * (at - ramp) + .000001)


static func rate(at: float) -> float:
	return lerpf(OPEN_RATE, END_RATE, minf(at / RAMP_SECONDS, 1.))


static func minimum(at: float) -> int:
	at += .000001
	return 12 if at < 60. else (25 if at < 180. else 45)


func species(i: int) -> int:
	var slot := (i * 37) % 100
	if t >= 75. and slot < 3:
		return MORTAR
	if t >= 30. and slot >= 3 and slot < 10:
		return SPITTER
	if t >= 45. and slot >= 10 and slot < (14 if t < 120. else 17):
		return CHARGER
	if slot >= 17 and slot < (33 if t < 60. else 39):
		return FLYER
	return CRAWLER


func _in_gap(p: Vector3) -> bool:
	if t >= gap_until:
		return false
	var delta := p - ring_center
	delta.y = 0.
	return delta.length_squared() <= (RING_RADIUS + 12.) ** 2 and delta.normalized().dot(gap_dir) > cos(HALF_GAP)


func _approach(land, hero: Vector3, forward: Vector3, far: bool) -> Vector3:
	var dist := rng.randf_range(22., 32.) if far else rng.randf_range(15., 24.)
	# Half ahead of travel and a quarter on either flank. At the rim search
	# the playable arc without reflecting an arrival into the escape lane.
	var angle := rng.randf_range(-.78, .78)
	if not far and rng.randf() < .5:
		angle = rng.randf_range(1., 1.55) * (-1. if rng.randf() < .5 else 1.)
	for i in 12:
		var p := hero + forward.rotated(Vector3.UP, angle) * dist
		if Vector2(p.x, p.z).length() <= land.RADIUS and not _in_gap(p):
			return p
		angle += TAU / 12.
	return hero - Vector3(hero.x, 0., hero.z).normalized() * dist


func _reserve(hero: Vector3, count: int) -> Array:
	# At capacity reform the farthest crawlers, preserving wounds and elite status.
	var reserve := []
	if LIMIT - bugs.size() < count:
		for b in bugs:
			if b.kind == CRAWLER and b.hp > 0.:
				reserve.append(b)
		reserve.sort_custom(func(a, b): return a.p.distance_squared_to(hero) < b.p.distance_squared_to(hero))
	return reserve


func ambush(land, hero: Vector3, forward: Vector3, count: int):
	var reserve := _reserve(hero, count)
	for i in mini(count, LIMIT - bugs.size() + reserve.size()):
		var point := _approach(land, hero, forward, false)
		if bugs.size() < LIMIT:
			_spawn(point, species(spawned + 1), land)
		else:
			_position(reserve.pop_back(), point, land)


func _escape_angle(land, hero: Vector3, axis: Vector3, arc: float, forward: Vector3) -> float:
	# Prefer a walkable route in the direction of travel over a gap facing a cliff.
	var best := -INF
	var angle := 0.
	var span := PI if arc == PI else arc - HALF_GAP - .18
	for i in 25:
		var a := lerpf(-span, span, i / 24.)
		var dir := axis.rotated(Vector3.UP, a)
		var score := forward.dot(dir) * .5
		for step in range(1, 12):
			var cell: Vector2i = land.cell_at(hero + dir * (step * 2.))
			if not land.trails.is_in_boundsv(cell) or land.trails.is_point_solid(cell):
				break
			score += 1.
		if score > best:
			best = score
			angle = a
	return angle


func _ring(land, hero: Vector3, forward: Vector3):
	var radius := Vector2(hero.x, hero.z).length()
	var axis := forward
	var arc := PI
	if radius + RING_RADIUS > land.RADIUS:
		axis = -Vector3(hero.x, 0., hero.z).normalized()
		arc = acos((radius ** 2 + RING_RADIUS ** 2 - land.RADIUS ** 2) / (2. * radius * RING_RADIUS))
	var gap := _escape_angle(land, hero, axis, arc, forward)
	gap_dir = axis.rotated(Vector3.UP, gap)
	if arc == PI:
		axis = gap_dir
		gap = 0.
	ring_center = hero
	gap_until = t + 3.
	var count := mini(36, 22 + 4 * rushes)
	var reserve := _reserve(hero, count)
	count = mini(count, LIMIT - bugs.size() + reserve.size())
	for i in count:
		var angle := -arc + (i + .5) * 2. * (arc - HALF_GAP) / count
		if angle >= gap - HALF_GAP:
			angle += HALF_GAP * 2.
		var point := hero + axis.rotated(Vector3.UP, angle) * RING_RADIUS
		if bugs.size() < LIMIT:
			_spawn(point, CRAWLER, land)
		else:
			_position(reserve.pop_back(), point, land)
	surge.emit(count)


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
	warden = add(warden_home, CHARGER, land)
	warden.size = 2.15
	warden.speed = 6.6
	warden.peak = 360. * health_scale(t)
	warden.hp = warden.peak
	warden.wait = .95
	fx.pulse(warden.center(), Color("ffc751"), 6.)
	fx.burst(warden.p, Color("ffc751"), 36, 7.)


func advance(dt: float, land, hero: Vector3, forward: Vector3):
	t += dt
	var duel := in_duel(hero)
	if (hero - ring_center).dot(gap_dir) >= RING_RADIUS:
		gap_until = 0.
	while next_rush <= t + .000001:
		if not duel:
			_ring(land, hero, forward)
		rushes += 1
		next_rush += PERIOD
	# Consume the clock even in a duel or at capacity. Never bank missed spawns.
	var target := due(t)
	if not duel:
		var count := maxi(target - scheduled, minimum(t) - bugs.size())
		for i in mini(count, LIMIT - bugs.size()):
			_spawn(_approach(land, hero, forward, false), species(spawned + 1), land)
	scheduled = target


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
			_damage(24.)


func _charge(b: Bug, dt: float, land, hero: Vector3, dir: Vector3, dist: float, fx):
	var boss := b == warden
	if b.wait <= 0. and b.wind <= 0. and dist < (18. if boss else 35.):
		b.wait = .2
		if b.up.y > .77 and land.clear_line(b.center(), hero + Vector3.UP):
			b.wait = (2.65 if b.hp <= b.peak * .5 else 3.6) if boss else 4.3
			if boss and dist <= SLAM_RADIUS:
				slam = SLAM_TIME
				b.drift = Vector3.ZERO
			else:
				b.locked = dir
				b.wind = .85 if boss else .62
	if boss and slam > 0.:
		_slam(dt, land, hero, fx)
	elif b.wind > 0.:
		b.wind -= dt
		var src = b.p + Vector3.UP * .36
		fx.circle(src, Color("ff334f"), b.size * 1.53)
		var reach := 15. if boss else minf(dist + 3., 18.)
		var aim = land.ground(b.p + b.locked * reach) + Vector3.UP * .56
		var end = src.lerp(aim, land.line_fraction(src, aim))
		fx.beam(src, end, Color("ff353f"), .17 if boss else .068, .072)
		if b.wind <= 0.:
			b.rush = b.locked * (32. if boss else 30.)


func tick(dt: float, land, hero: Vector3, forward: Vector3, fx, velocity := Vector3.ZERO):
	for i in range(bugs.size() - 1, -1, -1):
		if bugs[i].hp <= 0.:
			bugs.remove_at(i)
	var travel := Vector3(velocity.x, 0., velocity.z)
	if travel.length_squared() > 1.:
		forward = travel.normalized()
	advance(dt, land, hero, forward)
	ranged.tick(dt, land, hero, velocity, fx)
	var cells = {}
	var duel := in_duel(hero)
	var returning := guarding() and not duel
	for b: Bug in bugs:
		var retreat := b == warden and returning
		var d := (warden_home if retreat else hero) - b.p
		d.y = 0.
		var dist := d.length()
		if dist > WRAP_DISTANCE and b != warden:
			# Leave distant bugs parked during the extraction duel.
			if not duel:
				_position(b, _approach(land, hero, forward, true), land)
			continue
		var dir := d / maxf(dist, .0001)
		var j = b.phase * TAU
		b.flash = maxf(0., b.flash - 6. * dt)
		b.wait -= dt
		b.saw_cooldown -= dt
		b.knockback_left = maxf(0., b.knockback_left - dt)
		b.sight_delay -= dt
		if retreat:
			b.rush = Vector3.ZERO
			b.wind = 0.
			slam = 0.
		elif b.kind == CHARGER:
			_charge(b, dt, land, hero, dir, dist, fx)
		var shooter := b.kind == SPITTER or b.kind == MORTAR
		var v := Vector3.ZERO
		if shooter:
			v = ranged.steer(b, b.kind == MORTAR, dt, land, hero, velocity, dir, dist, fx)
		elif b.wind <= 0. and not (b == warden and slam > 0.):
			if dist >= b.size * .69 or (not retreat and absf(hero.y - b.p.y) >= 1.):
				var turn := sin(j + t * 2.6) * (.11 if b.kind == CHARGER else .35)
				v = dir.rotated(Vector3.UP, turn) * b.speed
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
		if b.kind == FLYER:
			var lift = lerpf(.7, b.air, smoothstep(1., 10., dist)) + .39 * sin(5. * t + j)
			fly(b, step, lift, dt, land)
		else:
			crawl(b, step, dt, land)
		b.blocked_from = Vector3.INF
		b.heading = atan2(-dir.x, -dir.z)
		if shooter:
			if b.wind > 0.:
				b.heading = atan2(b.p.x - b.locked.x, b.p.z - b.locked.z)
			continue
		# Standing near the Warden during its tell must be safe for melee builds.
		if b == warden:
			if b.rush.length_squared() <= .15:
				continue
			dist = Vector2(hero.x - b.p.x, hero.z - b.p.z).length()
		if (dist < b.size * .81 + .68 and absf(hero.y + .93 - b.center().y) < .81 + b.size * .62
				and land.clear_line(b.center(), hero + Vector3.UP * .93)):
			_damage(CONTACT_DAMAGE[b.kind])


func render(camera):
	var counts = [0, 0, 0, 0, 0]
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
		m.set_instance_custom_data(i, Color(b.phase, b.flash, 1. if b.elite or b == warden else 0., 1.))
		counts[k] += 1
	for k in groups.size():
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

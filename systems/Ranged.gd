extends RefCounted

signal hit(damage: float)
signal cue(key: String, pitch: float)

const WINDUP = .6
const BOLT_SPEED = 25.
const BOLT_REACH = 44.
const BOLT_DAMAGE = 12.
const BLAST_TIME = 1.
const BLAST_RADIUS = 3.8
const BLAST_DAMAGE = 18.
const SPIT = Color("ff4287")
const SHELL = Color("ff842e")


class Bolt:
	var p: Vector3
	var velocity: Vector3
	var left := BOLT_REACH

	func _init(from: Vector3, aim: Vector3):
		p = from
		velocity = from.direction_to(aim) * BOLT_SPEED


var bolts: Array[Bolt] = []
# Stagger the tells even if dozens of shooters enter range on the same frame.
var next_shot := 0.
var next_shell := 0.


func clear():
	bolts.clear()
	next_shot = 0.
	next_shell = 0.


# Solve for the intercept after the windup. Fast slides can outrun the shot.
static func lead(origin: Vector3, target: Vector3, velocity: Vector3) -> Vector3:
	var v := Vector3(velocity.x, 0., velocity.z).limit_length(16.)
	var offset := target + v * WINDUP - origin
	var closing := BOLT_SPEED * BOLT_SPEED - v.length_squared()
	var radial := offset.dot(v)
	var flight := (radial + sqrt(radial * radial + closing * offset.length_squared())) / closing
	return target + v * (WINDUP + minf(flight, BOLT_REACH / BOLT_SPEED))


func tick(dt: float, land, hero: Vector3, velocity: Vector3, fx):
	next_shot = maxf(0., next_shot - dt)
	next_shell = maxf(0., next_shell - dt)
	var chest := hero + Vector3.UP
	for i in range(bolts.size() - 1, -1, -1):
		var bolt := bolts[i]
		var from := bolt.p
		var travel := minf(dt, bolt.left / BOLT_SPEED)
		var dest := from + bolt.velocity * travel
		var fraction: float = land.line_fraction(from, dest, .12)
		bolt.p = from.lerp(dest, fraction)
		bolt.left -= travel * BOLT_SPEED
		# Sweep both bodies over the unobstructed part of the frame.
		var a := from - (chest - velocity * dt)
		var end := bolt.p - (chest - velocity * (dt - travel * fraction))
		var nearest := a if a == end else Geometry3D.get_closest_point_to_segment(Vector3.ZERO, a, end)
		var struck := nearest.length_squared() < .85 * .85
		if struck:
			hit.emit(BOLT_DAMAGE)
		fx.beam(from, bolt.p, SPIT, .18, .1)
		if struck or fraction < 1. or bolt.left <= .00001:
			fx.burst(bolt.p, SPIT, 6, 3.)
			bolts.remove_at(i)
		else:
			fx.orb(bolt.p, Color.WHITE, .49)


# A blocked shooter closes the distance to regain sight. Once committed,
# the aim stays fixed and the pilot can step off the line or leave the circle.
func steer(b, mortar: bool, dt: float, land, hero: Vector3, velocity: Vector3, dir: Vector3, dist: float, fx) -> Vector3:
	var near := 18. if mortar else 12.
	var far := 26. if mortar else 18.
	var origin: Vector3 = b.center() + Vector3.UP * .45
	if b.wind <= 0.:
		if dist > far or b.up.y < .77:
			return dir * b.speed
		if b.sight_delay <= 0.:
			b.has_sight = land.clear_line(origin, hero + Vector3.UP)
			b.sight_delay = .18
		if not b.has_sight:
			return dir * b.speed
		if dist < near:
			var back: Vector3 = b.p - dir * b.speed * dt
			if Vector2(back.x, back.z).length() < land.RADIUS:
				return -dir * b.speed
		if b.wait > 0. or (next_shell if mortar else next_shot) > 0.:
			return Vector3.ZERO
		if not land.clear_line(origin, hero + Vector3.UP):
			b.has_sight = false
			return dir * b.speed
		if mortar:
			b.locked = land.ground(hero)
			b.wind = BLAST_TIME
			next_shell = 1.35
			cue.emit("Latch", .65)
		else:
			b.locked = lead(origin, hero + Vector3.UP, velocity)
			b.wind = WINDUP
			next_shot = .48
			cue.emit("Arc", .68)
	else:
		b.wind = maxf(0., b.wind - dt)
	if mortar:
		_bombard(b, land, hero, fx)
	else:
		_spit(b, origin, land, fx)
	return Vector3.ZERO


func _spit(b, origin: Vector3, land, fx):
	if b.wind > 0.:
		var end := origin.lerp(b.locked, land.line_fraction(origin, b.locked))
		fx.beam(origin, end, SPIT, .045, .035)
		fx.orb(origin, SPIT, .35 + .72 * (1. - b.wind / WINDUP))
	else:
		bolts.append(Bolt.new(origin, b.locked))
		b.wait = 3.2 + b.phase
		cue.emit("Slug", .71)


func _bombard(b, land, hero: Vector3, fx):
	var target: Vector3 = b.locked
	var center := target + Vector3.UP * .25
	if b.wind > 0.:
		# Trace the blast edge over the terrain. A flat hoop disappears into ramps.
		var last: Vector3 = land.ground(target + Vector3.RIGHT * BLAST_RADIUS) + Vector3.UP * .15
		for i in range(1, 33):
			var offset := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 32.) * BLAST_RADIUS
			var point: Vector3 = land.ground(target + offset) + Vector3.UP * .15
			fx.beam(last, point, SHELL, .13, .035)
			last = point
		fx.circle(center, Color.WHITE, BLAST_RADIUS * (1. - b.wind / BLAST_TIME))
		fx.orb(center + Vector3.UP * 16. * b.wind / BLAST_TIME, SHELL, .8)
		return
	b.wait = 5. + b.phase
	fx.pulse(center, SHELL, BLAST_RADIUS)
	fx.burst(center, SHELL, 24, 6.)
	cue.emit("Blast", .8)
	var delta := hero - target
	if (Vector2(delta.x, delta.z).length() <= BLAST_RADIUS
			and hero.y - land.floor_at(hero.x, hero.z) < 1.3
			and land.clear_line(center, hero + Vector3.UP)):
		hit.emit(BLAST_DAMAGE)

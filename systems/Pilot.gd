extends Node3D


static func stride(sprinting: bool, boosters: float) -> float:
	return (RUN if sprinting else WALK) * (1. + boosters)


static func thrust(boosters: float) -> float:
	# Jump height varies with the square of launch speed.
	return 11.5 * sqrt(1. + boosters)


const JUMP_BUFFER = .10
const WALK = 8.6
const RUN = 13.6
const SLIDE_SPEED = 23.
const SLIDE_DURATION = .57
const SLIDE_IFRAMES = .2
const MAX_SPEED = 32.
const GRAVITY = 26.
const AIR_ACCEL = 24.
const SLIDE_DRAG = 5.
const RUN_DRAG = 6.
var velocity = Vector3.ZERO
var grounded = true
var slide = 0.
var cooldown = 0.
var jets = 0
var coyote = 0.
var jump_buffer := 0.
var step = 0.
var muzzle_tilt = 0.
var slots = {}
var rigs = []
var ports = [Vector3(.43, 1.69, .17), Vector3(-.43, 1.69, .17), Vector3(.56, 1.28, .38)]
@onready var body = $Body
@onready var arms = [$Body/ArmL, $Body/ArmR]
@onready var legs = [$Body/LegL, $Body/LegR]


func _ready():
	for i in range(8):
		rigs.append(body.get_node("Rig" + str(i)))


func standing_height() -> float:
	var helmet = $Body/Helmet
	return helmet.position.y + helmet.get_aabb().end.y


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func dodging() -> bool:
	return slide > SLIDE_DURATION - SLIDE_IFRAMES + .000001


func fit(weapons: Dictionary):
	slots.clear()
	for item in rigs:
		item.visible = false
		item.rotation = Vector3.ZERO
	for id in weapons:
		var part = rigs[id]
		part.visible = true
		part.position = ports[slots.size()]
		part.scale = Vector3.ONE * (.93 + .067 * min(weapons[id], 6))
		slots[id] = part


func muzzle(id: int, at: Vector3) -> Vector3:
	var part = rigs[id]
	if id in [0, 1, 5] and part.global_position.distance_squared_to(at) > .4:
		var d = at - part.global_position
		if Vector2(d.x, d.z).length_squared() > .01:
			part.global_rotation.y = atan2(-d.x, -d.z)
			part.rotation.x = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -.33, .46)
	muzzle_tilt = .1
	return part.to_global(Vector3(0, .29, -.59) if id in [0, 5] else Vector3(0, .62, -.05))


func place(p: Vector3):
	position = p
	velocity = Vector3.ZERO
	step = 0.
	rotation = Vector3.ZERO
	body.rotation = Vector3.ZERO
	body.position = Vector3.ZERO
	grounded = true
	coyote = .11
	jump_buffer = 0.
	jets = 0
	slide = 0.
	cooldown = 0.
	for leg in legs:
		leg.rotation = Vector3.ZERO
		leg.get_node("Boot").rotation = Vector3.ZERO
	for arm in arms:
		arm.rotation = Vector3.ZERO


# Where two steep faces meet, slide down their common edge. If there is
# no steep descent left underfoot, the pilot can stand in the trough.
func _crease_exit(terrain, flat: Vector2, radius: float) -> Vector2:
	var dest := flat
	var lowest: float = terrain.floor_at(flat.x, flat.y) - radius * terrain.MAX_SLOPE
	for k in 8:
		var dir := Vector2.from_angle(k * PI / 4.)
		var p := (flat + dir * radius).limit_length(terrain.RADIUS)
		var h: float = terrain.floor_at(p.x, p.y)
		if h < lowest:
			dest = p
			lowest = h
	return dest


func _traverse(dt: float, terrain):
	var flat := Vector2(position.x, position.z)
	var speed := Vector2(velocity.x, velocity.z)
	var y := position.y
	var limit: float = terrain.MAX_SLOPE
	# Short steps keep a fast slide or a low frame rate from skipping a cliff face.
	var steps := maxi(1, ceili(velocity.length() * dt / .35))
	var step_time := dt / steps
	for i in steps:
		var dest := (flat + speed * step_time).limit_length(terrain.RADIUS)
		var falling_y: float = y + velocity.y * step_time
		var floor_y: float = terrain.floor_at(dest.x, dest.y)
		var slope: Vector2 = terrain.gradient_at(dest.x, dest.y)
		if floor_y > falling_y and slope.length_squared() > limit * limit:
			# Resolve penetration horizontally. Keep tangential momentum and let
			# gravity slide the pilot down the rock without recharging the jets.
			if speed.dot(slope) > 0.:
				speed = speed.slide(slope.normalized())
			var push := slope * ((floor_y - falling_y + .01) / slope.length_squared())
			dest -= push.limit_length(.48)
			dest = dest.limit_length(terrain.RADIUS)
			floor_y = terrain.floor_at(dest.x, dest.y)
			slope = terrain.gradient_at(dest.x, dest.y)
			if floor_y > falling_y and slope.length_squared() > limit * limit and velocity.y < 0.:
				dest = _crease_exit(terrain, flat, minf(.35, y - falling_y + .04))
				floor_y = terrain.floor_at(dest.x, dest.y)
				slope = Vector2.ZERO if dest == flat else terrain.gradient_at(dest.x, dest.y)
		# At a triangle seam the correction can hit a second face.
		if floor_y > maxf(falling_y, y + limit * flat.distance_to(dest) + .0001):
			dest = flat
			floor_y = terrain.floor_at(flat.x, flat.y)
			slope = terrain.gradient_at(flat.x, flat.y)
		grounded = slope.length_squared() <= limit * limit and (
			falling_y <= floor_y or (grounded and falling_y < floor_y + .46)
		)
		if grounded:
			velocity.y = 0.
		y = floor_y if grounded else maxf(falling_y, floor_y)
		flat = dest
	position = Vector3(flat.x, y, flat.y)
	velocity.x = speed.x
	velocity.z = speed.y


# Turn the heading separately so steering cannot shorten the velocity vector.
static func _steer(v: Vector3, input: Vector3, angle: float) -> Vector3:
	if input.is_zero_approx() or v.is_zero_approx():
		return v
	var turn := v.signed_angle_to(input, Vector3.UP)
	return v.rotated(Vector3.UP, clampf(turn, -angle, angle))


func _air_move(v: Vector3, wish: Vector3, dt: float) -> Vector3:
	if wish.is_zero_approx():
		return v
	var speed := v.length()
	if speed < .01:
		return v.move_toward(wish, AIR_ACCEL * dt)
	var heading := _steer(v / speed, wish, AIR_ACCEL * dt / maxf(speed, WALK))
	var gain := clampf(wish.length() - speed, 0., AIR_ACCEL * dt)
	return heading * (speed + gain)


func _ground_move(
	v: Vector3, wish: Vector3, dt: float, terrain, sprint: bool, boosters: float
) -> Vector3:
	if slide > 0.:
		v = _steer(v, wish, dt * .85).move_toward(Vector3.ZERO, SLIDE_DRAG * dt)
	else:
		# Ease out of excess speed on landing. Braking and sharp turns stay responsive.
		var carrying := (
			v.dot(wish) > wish.length_squared() and v.normalized().dot(wish.normalized()) > .9
		)
		v = v.move_toward(wish, dt * (RUN_DRAG if carrying else 60.))
		if not sprint or wish.is_zero_approx():
			return v
	# Project gravity onto the ground, then along travel. Cross slopes don't steer the pilot.
	var heading := v.normalized()
	var downhill := Vector3.DOWN.slide(terrain.normal(position))
	var accel := GRAVITY * downhill.dot(heading)
	if slide <= 0.:
		accel = maxf(0., accel)
	return heading * clampf(v.length() + accel * dt, 0., MAX_SPEED * (1. + boosters))


func move(
	dt: float, terrain, move_dir: Vector3, sprint: bool, leap: bool, crouch: bool,
	boosters: float, fx, jet_capacity := 1
):
	cooldown -= dt
	slide = maxf(0., slide - dt)
	muzzle_tilt = maxf(muzzle_tilt - dt, 0.)
	if grounded:
		coyote = .12
		jets = jet_capacity
	else:
		coyote -= dt
	if move_dir.length_squared() > .01:
		rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), minf(dt * 13., 1.))
	var v := Vector3(velocity.x, 0, velocity.z)
	var wish := move_dir * stride(sprint, boosters)
	if crouch and cooldown <= 0.:
		slide = SLIDE_DURATION
		cooldown = 1.08
		var direction := move_dir.normalized() if move_dir.length() > .05 else -basis.z
		v = direction * maxf(v.length(), SLIDE_SPEED * (1. + boosters))
	# A valid jump fires immediately. Keep an unspent press through a close landing.
	if leap:
		jump_buffer = JUMP_BUFFER
	if jump_buffer > 0. and (coyote > 0. or jets > 0):
		jump_buffer = 0.
		if coyote <= 0.:
			jets -= 1
		# Launch before drag. The normal jump assist must never overwrite slide momentum.
		if slide <= 0. and v.length() <= wish.length() and v.dot(move_dir) >= 0.:
			v += move_dir * 2.
		velocity.y = thrust(boosters) * (1.12 if slide > 0. else 1.)
		grounded = false
		coyote = -1.
		slide = 0.
		fx.burst(position + Vector3.UP * .32, Color("75eaff"), 11, 5)
	elif not grounded:
		v = _air_move(v, wish, dt)
	else:
		v = _ground_move(v, wish, dt, terrain, sprint, boosters)
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = maxf(-36., velocity.y - dt * GRAVITY)
	var origin := position
	var fall_speed: float = velocity.y
	_traverse(dt, terrain)
	# Keep a press that reached the ground in time. If the 100 ms deadline
	# fell inside the landing frame, check the floor at that instant.
	if not grounded:
		jump_buffer = maxf(0., jump_buffer - dt)
	elif jump_buffer > 0. and jump_buffer < dt:
		var at := origin.lerp(position, jump_buffer / dt)
		if origin.y + fall_speed * jump_buffer > terrain.floor_at(at.x, at.z) + .00001:
			jump_buffer = 0.
	var sp = horizontal_speed()
	var active = clampf(sp / 9., 0., 1.)
	step += dt * maxf(6., sp * 1.27)
	var duck = slide > 0. and grounded
	body.rotation.x = lerpf(
		body.rotation.x, (-.75 if duck else -active * .13) + muzzle_tilt * .57, minf(dt * 17., 1.)
	)
	body.position.y = lerpf(
		body.position.y,
		-.18 if duck else (.032 * abs(sin(step)) * active if grounded else .087),
		minf(dt * 16., 1.)
	)
	for i in range(2):
		var s = i * 2. - 1.
		var phase = sin(step) * s * active
		var knee = -(.18 + maxf(0., cos(step) * s) * .93) * active
		if not grounded:
			phase = .51 + s * .5
			knee = -.88
		if duck:
			phase = .18 + .58 * s
			knee = -1.09
		legs[i].rotation.x = phase * .81 - knee * .35
		legs[i].get_node("Boot").rotation.x = knee
		arms[i].rotation.x = -phase * .69 + .17
		arms[i].rotation.z = s * (.08 if grounded else .69)
		if not grounded or slide > 0.:
			var from = body.to_global(Vector3(s * .302, 1.044, .373))
			fx.beam(
				from,
				from + body.global_basis * Vector3(0, -randf_range(.45, 1.26), .27),
				Color("39ddff"),
				.105,
				.078
			)

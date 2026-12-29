extends Node3D


static func stride(sprinting: bool, boosters: float) -> float:
	return (RUN if sprinting else WALK) * (1. + boosters)


static func thrust(boosters: float) -> float:
	# Jump height varies with the square of launch speed.
	return 11.5 * sqrt(1. + boosters)


static func jet_count(boosters: float) -> int:
	return 1 + floori(boosters)


const WALK = 8.6
const RUN = 13.6
var velocity = Vector3.ZERO
var grounded = true
var slide = 0.
var cooldown = 0.
var jets = 0
var coyote = 0.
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
	jets = 0
	slide = 0.
	cooldown = 0.
	for leg in legs:
		leg.rotation = Vector3.ZERO
		leg.get_node("Boot").rotation = Vector3.ZERO
	for arm in arms:
		arm.rotation = Vector3.ZERO


func move(
	dt: float, terrain, move_dir: Vector3, sprint: bool, leap: bool, crouch: bool, boosters: float, fx
):
	cooldown -= dt
	slide = maxf(0., slide - dt)
	muzzle_tilt = maxf(muzzle_tilt - dt, 0.)
	if grounded:
		coyote = .12
		jets = jet_count(boosters)
	else:
		coyote -= dt
	if move_dir.length_squared() > .01:
		rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), minf(dt * 13., 1.))
	var v = Vector3(velocity.x, 0, velocity.z)
	if crouch and cooldown <= 0.:
		slide = .57
		cooldown = 1.08
		v = (move_dir if move_dir.length() > .05 else -basis.z) * 23. * (1. + boosters)
	if slide > 0.:
		v = v.move_toward(move_dir * 19. * (1. + boosters), dt * 13.)
	else:
		v = v.move_toward(move_dir * stride(sprint, boosters), dt * (60. if grounded else 24.))
	if leap and (coyote > 0. or jets > 0):
		if coyote <= 0.:
			jets -= 1
		velocity.y = thrust(boosters) * (1.12 if slide > 0. else 1.)
		grounded = false
		coyote = -1.
		slide = 0.
		v += move_dir * 2.
		fx.burst(position + Vector3.UP * .32, Color("75eaff"), 11, 5)
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = maxf(-36., velocity.y - dt * 26.)
	position += velocity * dt
	var flat = Vector2(position.x, position.z).limit_length(terrain.RADIUS)
	position.x = flat.x
	position.z = flat.y
	var h = terrain.floor_at(position.x, position.z)
	grounded = position.y <= h or (grounded and position.y < h + .46)
	if grounded:
		position.y = h
		velocity.y = 0.
	var sp = v.length()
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

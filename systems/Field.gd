extends Node3D

signal ore_collected(value: int)
signal tree_harvested
signal discovered
signal cue(key: String, pitch: float)
signal drill_stopped
const ORE = preload("res://art/Ore.res")
const BIO = preload("res://art/Lung.res")
const AMBER = Color("ffbf36")
const MINT = Color("71ffd7")
const START = Vector3(0, 0, 38)
const MINE_RANGE = 4.6
const DEPOSIT_RANGE = 7.6
const SCANNER = 52.
const VEIN_COUNT = 10
const TREE_COUNT = 24
const VEIN_GAP = 52.
const TREE_GAP = 22.
const MIN_ORE = 5
const MAX_ORE = 10
const SCATTER_RADIUS = 132.
var rng = RandomNumberGenerator.new()
var veins = []
var plants = []
var shards = []
var ore_remainder = 0.
var found = false
var active = null
var progress = 0.
var pad: Vector3
var land
var fx
var panels = []
var touched = false
var biocount = 0
@onready var ship = $Pad/Ship
@onready var pod = $Pod
@onready var drone = $Drone
@onready var pack = $Pack


func _ready():
	for i in 4:
		panels.append(pod.get_node("Side%d/Panel" % i))


func clear():
	for n in $Veins.get_children() + $Plants.get_children():
		n.free()
	veins.clear()
	plants.clear()
	shards.clear()
	ore_remainder = 0.
	active = null
	progress = 0.
	found = false
	biocount = 0
	touched = false
	visible = false


func place(seed_value, terrain, effects, pilot_height: float):
	clear()
	visible = true
	land = terrain
	fx = effects
	rng.seed = seed_value + 431
	var angle = rng.randf_range(-.86, .86)
	pad = land.ground(START + Vector3.FORWARD.rotated(Vector3.UP, angle) * rng.randf_range(112., 136.))
	$Pad.position = pad
	ship.position = Vector3.ZERO
	drone.hide()
	pack.hide()
	pod.position = START
	pod.show()
	pod.get_node("Cap").position = Vector3(0, 3.05, 0)
	pod.get_node("Cap").rotation = Vector3.ZERO
	for p in panels:
		p.rotation = Vector3.ZERO
		p.position = Vector3(0, .31, 1.05)
	# One find in sight on landing. The rest require leaving the drop zone.
	var forward = Vector3.FORWARD.rotated(Vector3.UP, rng.randf_range(-.36, .36))
	var first = START + forward * rng.randf_range(22., 26.)
	var deposits = [first]
	deposits.append_array(scatter(VEIN_COUNT - 1, VEIN_GAP, [START, first]))
	for p in deposits:
		make_resource(p, ORE, $Veins, veins, rng.randf_range(.89, 1.18))
	for p in scatter(TREE_COUNT, TREE_GAP, deposits + [START]):
		var height = pilot_height * rng.randf_range(1.5, 2.)
		# The roots are buried. Scale from the ground to the top of the crown.
		make_resource(p, BIO, $Plants, plants, height / BIO.get_aabb().end.y)
	# Roll once per vein after placement. Leaving and returning cannot reroll it.
	for vein in veins:
		vein.yield_ore = rng.randi_range(MIN_ORE, MAX_ORE)


func scatter(count: int, gap: float, excluded: Array) -> Array:
	# Rotate a triangular grid and jitter each point. Even two points shifted
	# directly towards each other still have the requested gap between them.
	const JITTER = 4.5
	var stride = gap + 2. * JITTER
	var angle = rng.randf() * TAU
	var candidates = []
	var pad_center = Vector3(pad.x, 0., pad.z)
	var rows = ceili(SCATTER_RADIUS / (stride * sqrt(.75)))
	for row in range(-rows, rows + 1):
		for col in range(-rows, rows + 1):
			var p = Vector3(col + .5 * (row & 1), 0., row * sqrt(.75)) * stride
			p = p.rotated(Vector3.UP, angle)
			p += Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0., JITTER)
			if p.length() > SCATTER_RADIUS or p.distance_to(pad_center) < TREE_GAP:
				continue
			if excluded.any(func(other): return p.distance_to(other) < gap):
				continue
			candidates.append(p)
	var result = []
	assert(candidates.size() >= count, "Resource budget exceeds available space")
	for i in mini(count, candidates.size()):
		result.append(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
	return result


func make_resource(p, mesh, parent, records, scale_y):
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)
	instance.position = land.ground(p)
	instance.rotation.y = rng.randf() * TAU
	var width = rng.randf_range(.86, 1.04) if mesh == BIO else scale_y
	instance.scale = Vector3(width, scale_y, width)
	var record = {"p": instance.position, "mesh": instance, "height": mesh.get_aabb().end.y * scale_y}
	if mesh == ORE:
		record.ring = mining_ring(p)
	records.append(record)


func mining_ring(center: Vector3) -> PackedVector3Array:
	var ring = PackedVector3Array()
	for i in 40:
		var offset = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 40.) * MINE_RANGE
		ring.append(land.ground(center + offset) + Vector3.UP * .12)
	return ring


func near_pad(p):
	return p.distance_to(pad) < DEPOSIT_RANGE


func harvest(p, r):
	for i in range(plants.size() - 1, -1, -1):
		var q = plants[i].p + Vector3.UP * 1.24
		if p.distance_squared_to(q) > pow(r + .81, 2.):
			continue
		plants[i].mesh.hide()
		plants.remove_at(i)
		biocount += 1
		fx.burst(q, MINT, 22, 5.)
		fx.pulse(q, MINT, 3.)
		tree_harvested.emit()


func break_vein(v, kit):
	# Bank partial bonus ore until it makes a whole, collectible shard.
	ore_remainder = snappedf(ore_remainder + v.yield_ore * kit.effect(kit.BONUS), .000001)
	var amount = v.yield_ore + floori(ore_remainder)
	ore_remainder -= floori(ore_remainder)
	var at = v.p + Vector3.UP * 1.35
	veins.erase(v)
	v.mesh.hide()
	fx.flash(at, AMBER, 4.)
	fx.pulse(at, AMBER, 4.)
	fx.burst(at, AMBER, 48, 6.)
	cue.emit("Crack", 1.)
	drill_stopped.emit()
	for i in amount:
		var dir = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / float(amount))
		shards.append([at, dir * 5. + Vector3.UP * rng.randf_range(2., 5.), .0])
	active = null
	progress = 0.


func update_shards(dt, p):
	var received = 0
	for i in range(shards.size() - 1, -1, -1):
		var s = shards[i]
		s[2] += dt
		var old = s[0]
		if s[2] < .23:
			s[1].y -= 12. * dt
			s[0] += s[1] * dt
		else:
			s[0] = s[0].move_toward(p, dt * (17. + s[2] * 40.))
		fx.orb(s[0], AMBER, .29)
		fx.beam(old, s[0], AMBER, .083, .074)
		if (s[2] > .23 and s[0].distance_to(p) < .26) or s[2] > 1.15:
			shards.remove_at(i)
			received += 1
	if received:
		ore_collected.emit(received)
		cue.emit("Pickup", .76)


func tick(dt, hero, kit, t):
	var p = hero.position
	var suit = p + Vector3.UP * 1.22
	update_shards(dt, suit)
	harvest(suit, 1.75)
	if not found and pad.distance_to(p) < SCANNER + 5.:
		found = true
		discovered.emit()
	if found:
		fx.beam(pad + Vector3.UP * 12.2, pad + Vector3.UP * 50., MINT, .13, .038)
	if p.length() > 126.:
		for j in range(-8, 9):
			var edge = land.ground(p.normalized().rotated(Vector3.UP, j * .017) * 139.)
			fx.beam(edge, edge + Vector3.UP * 2., Color("ff7951"), .067, .07)
	var candidate = null
	var best = MINE_RANGE
	for v in veins:
		# The ground ring marks the full mining zone, including during a dodge or jump.
		var dist = Vector2(v.p.x - p.x, v.p.z - p.z).length()
		if dist < 15.:
			for i in v.ring.size():
				fx.beam(v.ring[i - 1], v.ring[i], AMBER, .06, dt)
		if dist < best:
			candidate = v
			best = dist
	if active != candidate:
		if active:
			active.mesh.position = active.p
			drill_stopped.emit()
		active = candidate
		progress = 0.
		if active:
			cue.emit("Drill", 2.15 / kit.drill_time())
	if active:
		progress += dt / kit.drill_time()
		var q = active.p + Vector3.UP * 1.55
		active.mesh.position = active.p + Vector3(sin(52. * t), 0, cos(63. * t)) * progress * .12
		fx.beam(suit, q, AMBER, .042 + .062 * progress, .05)
		fx.circle(q, MINT, 1.4 - progress * 1.19)
		fx.burst(q, AMBER, 2, 2. + 3. * progress)
		if progress >= 1.:
			break_vein(active, kit)


func fall(t, hero, cam):
	var duration = 1.66
	var h = pow(maxf(0., 1. - t / duration), 1.6) * 58.
	pod.position = START + Vector3.UP * h
	var open = clampf((t - duration - .18) / .83, 0., 1.)
	hero.visible = t > duration
	var eye = pod.position + Vector3.UP * 1.7
	var a = lerpf(-1., .0, smoothstep(.2, 2.94, t))
	var pos = eye + Vector3(0, 4.1, 11.).rotated(Vector3.UP, a)
	pos.y += minf(h * .46, 9.)
	var mix = smoothstep(2.35, 3.5, t)
	cam.position = pos.lerp(START + Vector3(0, 3.94, 6.3), mix)
	cam.fov = 63.
	cam.look_at(eye.lerp(START + Vector3(0, 1.74, -4.), mix), Vector3.UP)
	if t < duration:
		fx.beam(pod.position, pod.position - Vector3.UP * 2.5, AMBER, .67, .09)
		fx.burst(pod.position + Vector3.DOWN * .32, AMBER, 4, 5.)
	elif not touched:
		touched = true
		cue.emit("Drop", 1.)
		fx.burst(START + Vector3.UP * .3, Color("f2bab1"), 93, 8.)
		fx.pulse(START, AMBER, 7.)
		fx.flash(START, AMBER, 3.)
	for i in 4:
		var m = panels[i]
		m.rotation.x = open * 1.64
		m.position = Vector3(0, .31 + sin(open * PI) * .33, 1.05 + open * 1.26)
	var cap = pod.get_node("Cap")
	cap.position = Vector3(-open * 5., 3.05 + sin(open * PI) * 3. - open * 2.83, 0)
	cap.rotation.x = open * TAU
	if open > .01 and open < .08:
		fx.burst(eye, CYAN_COLOR, 15, 6.)
	if t > 2.75:
		pod.position.y = -smoothstep(2.75, 3.47, t) * 1.25


const CYAN_COLOR = Color("94ecff")


func recover(t, hero, cam):
	var at = hero.position
	var fall_time = smoothstep(0., .63, t)
	hero.body.rotation.x = -1.52 * fall_time
	hero.body.position = Vector3.UP * .39 * fall_time
	hero.rotation.y = 0.
	var position_on_body = at + Vector3(0, .93, -1.37)
	var lift = smoothstep(2.53, 4.52, t)
	drone.visible = true
	drone.position = (
		position_on_body
		+ Vector3(2.45 * lift, 1.26 + 11. * (1. - smoothstep(.15, 1.65, t)) + 10. * lift, .21)
	)
	drone.rotation.y = 2.49
	cam.position = at + Vector3(4.7, 2.1 + lift * 2.3, 3.5)
	cam.fov = 53.
	cam.look_at(position_on_body + Vector3.UP * (.47 + lift * 3.6))
	if t >= 1.45 and t < 2.42:
		for k in [-1, 1]:
			var q = position_on_body + Vector3(k * .3, 0, .6 * (t - 1.87))
			fx.beam(drone.position + Vector3(k * .31, -.34, 0), q, Color("ff5a37"), .044, .063)
			fx.burst(q, AMBER, 2, 2.)
	if t >= 2.42:
		if not pack.visible:
			cue.emit("Latch", .77)
		hero.body.get_node("LifePack").hide()
		pack.show()
		pack.rotation.x = -1.52
		pack.position = drone.position + Vector3(0, -1.39, 1.16)
		if lift > 0.:
			fx.burst(drone.position, MINT, 4, 2.7)


func launch(t, hero, cam):
	var h = pow(maxf(0., t - 1.16), 2.) * 8.
	var n = pad.direction_to(hero.position)
	n.y = 0.
	n = n.normalized() if n.length() > .1 else Vector3.BACK
	cam.position = pad + n.rotated(Vector3.UP, .59 + t * .19) * 19. + Vector3.UP * (6. + h * .13)
	cam.position.y = maxf(cam.position.y, land.floor_at(cam.position.x, cam.position.z) + 1.6)
	cam.look_at(pad + Vector3.UP * (5.6 + .56 * h))
	cam.fov = 54.
	ship.position.y = h
	if t < .83:
		fx.beam(hero.position + Vector3.UP, pad + Vector3.UP * 1.9, AMBER, .048, .05)
		fx.orb((hero.position + Vector3.UP).lerp(pad + Vector3.UP * 1.9, fposmod(t * 4., 1.)), AMBER, .42)
	if t > .72:
		fx.beam(
			ship.global_position + Vector3.UP,
			ship.global_position + Vector3.DOWN * minf(8., h + .15),
			AMBER,
			1.54,
			.12
		)
		fx.flash(ship.global_position, AMBER, 2.)
		fx.burst(ship.global_position + Vector3.UP * .3, Color("ffc684"), 12, 8.)

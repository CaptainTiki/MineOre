extends Node3D

signal ore_collected(value: int)
signal tree_harvested
signal discovered
signal cue(key: String, pitch: float)
signal drill_stopped
signal reinforcements(count: int)
signal altar_cleared
const ORE = preload("res://art/Ore.res")
const BIO = preload("res://art/Lung.res")
const CRATE = preload("res://art/Crate.res")
const ALTAR = preload("res://scenes/Altar.tscn")
const ALTAR_COLOR = Color("f5aeff")
const ALTAR_RANGE = 4.6
const HOLD_RADIUS = 12.
const HOLD_TIME = 18.
const CRATE_RANGE = 3.8
const AMBER = Color("ffbf36")
const MINT = Color("71ffd7")
const LANDING = preload("res://systems/Terrain.gd").LANDING
const START = Vector3(LANDING.x, 0, LANDING.y)
const MINE_RANGE = 4.6
const DRILL_DECAY = .08
const SHATTER_SPEED = 18.
const MESA_HEIGHT = 8.
const DEPOSIT_RANGE = 7.6
const SCANNER = 52.
const VEIN_COUNT = 12
const TREE_COUNT = 16
const ROUTE_TREES = 12
const TREE_MIN_HEIGHT = 3.4 # Multiples of standing pilot height.
const TREE_MAX_HEIGHT = 4.1
const TREE_RADIUS = .81
const TREE_REACH = 4.
const VEIN_GAP = 56.
const PREFERRED_GAP = 66.
const ALTAR_COUNT = 2
const ALTAR_GAP = 92.
const MIN_PAD_DISTANCE = 130.
const MAX_PAD_DISTANCE = 195.
const MIN_ROUTE_LENGTH = 210.
const MAX_ROUTE_LENGTH = 390.
const MIN_DETOUR = 1.4
const TREE_GAP = 32.
const MIN_ORE = 5
const MAX_ORE = 10
var rng = RandomNumberGenerator.new()
var veins = []
var plants = []
var altars = []
var crates: Array[MeshInstance3D] = []
var holdout = null
var hold_left := 0.
var in_zone := false
var next_wave := 0.
var shards = []
var ore_remainder = 0.
var found = false
var active = null
var pad := Vector3.INF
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
	for n in $Veins.get_children() + $Plants.get_children() + $Altars.get_children() + $Crates.get_children():
		n.free()
	veins.clear()
	plants.clear()
	altars.clear()
	crates.clear()
	holdout = null
	hold_left = 0.
	in_zone = false
	shards.clear()
	ore_remainder = 0.
	active = null
	pad = Vector3.INF
	found = false
	biocount = 0
	touched = false
	visible = false


func place(seed_value, terrain, effects, pilot_height: float) -> bool:
	clear()
	land = terrain
	fx = effects
	rng.seed = seed_value + 431
	# Plan the entire shift before instantiating any resources. A failed
	# scatter can try another set of locations on the same terrain.
	var plan = {}
	for gap in [PREFERRED_GAP, 61., VEIN_GAP]:
		plan = plan_sites(gap)
		if not plan.is_empty():
			break
	if plan.is_empty():
		return false
	pad = plan.pad
	visible = true
	$Pad.position = pad
	# Keep the high-altitude fly-in from revealing the destination.
	$Pad.hide()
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
	for p in plan.ore:
		make_resource(p, ORE, $Veins, veins, rng.randf_range(.89, 1.18))
	for p in plan.trees:
		var height = pilot_height * rng.randf_range(TREE_MIN_HEIGHT, TREE_MAX_HEIGHT)
		# The roots are buried. Scale from the ground to the top of the crown.
		make_resource(p, BIO, $Plants, plants, height / BIO.get_aabb().end.y)
	# Roll once per vein after placement. Leaving and returning cannot reroll it.
	for vein in veins:
		vein.yield_ore = rng.randi_range(MIN_ORE, MAX_ORE)
	for p in plan.altars:
		var altar = ALTAR.instantiate()
		$Altars.add_child(altar)
		altar.position = p
		altar.rotation.y = rng.randf() * TAU
		altars.append({"p": p, "node": altar, "core": altar.get_node("Beacon/Core")})
	return true


func deploy():
	pod.hide()
	$Pad.show()


func plan_sites(gap: float) -> Dictionary:
	var first := opening_vein()
	if not first.is_finite():
		return {}
	var rocket := choose_pad(first)
	if not rocket.is_finite():
		return {}
	var minerals: Array[Vector3] = []
	for site: Vector3 in land.ore_sites:
		var flat := Vector2(site.x, site.z)
		if flat.distance_to(LANDING) >= SCANNER and flat.distance_to(Vector2(rocket.x, rocket.z)) >= TREE_GAP:
			minerals.append(site)
	var deposits = [first]
	deposits.append_array(scatter(minerals, VEIN_COUNT - 1, gap, [first], 3))
	if deposits.size() < VEIN_COUNT:
		return {}
	var stops = deposits + [START, rocket]
	var clearings: Array[Vector3] = []
	for site: Vector3 in land.ore_sites:
		if spacing(site, deposits) >= TREE_GAP:
			clearings.append(site)
	var shrines := scatter(clearings, ALTAR_COUNT, ALTAR_GAP, [START, rocket], 1)
	if shrines.size() < ALTAR_COUNT:
		return {}
	stops.append_array(shrines)
	var trees := scatter(route_sites(stops), ROUTE_TREES, TREE_GAP, stops)
	if trees.size() < TREE_COUNT / 2:
		return {}
	trees.append_array(scatter(land.tree_sites, TREE_COUNT - trees.size(), TREE_GAP, stops + trees))
	if trees.size() < TREE_COUNT:
		return {}
	return {"pad": rocket, "ore": deposits, "altars": shrines, "trees": trees}


func choose_pad(first := START) -> Vector3:
	# The terrain must hide the whole ship from the landing and the first
	# mining stop, with a real detour and a finish reachable on foot.
	var height: float = ship.get_aabb().end.y
	var sites: Array[Vector3] = []
	for p: Vector3 in land.pad_sites:
		var distance := Vector2(p.x, p.z).distance_to(LANDING)
		if distance >= MIN_PAD_DISTANCE and distance <= MAX_PAD_DISTANCE:
			sites.append(p)
	while not sites.is_empty():
		var p: Vector3 = sites.pop_at(rng.randi_range(0, sites.size() - 1))
		var tip := p + Vector3.UP * height
		if not land.screens_landing(tip) or land.clear_line(first + Vector3.UP * 9., tip):
			continue
		var direct := Vector2(p.x, p.z).distance_to(LANDING)
		var walk: float = land.walking_distance(START, p)
		if walk >= maxf(MIN_ROUTE_LENGTH, direct * MIN_DETOUR) and walk <= MAX_ROUTE_LENGTH:
			return p
	return Vector3.INF


func opening_vein() -> Vector3:
	# Keep one visible, reachable tutorial vein in front of the pod.
	var sites: Array[Vector3] = []
	for p: Vector3 in land.ore_sites:
		var delta := Vector2(p.x, p.z) - LANDING
		if delta.length() < 21. or delta.length() > 28. or absf(delta.angle_to(Vector2.UP)) > .42:
			continue
		if land.clear_line(START + Vector3.UP * 2., p + Vector3.UP * 1.5):
			sites.append(p)
	return sites[rng.randi_range(0, sites.size() - 1)] if not sites.is_empty() else Vector3.INF


static func spacing(p: Vector3, others: Array) -> float:
	var nearest := INF
	for other: Vector3 in others:
		var delta := p - other
		nearest = minf(nearest, delta.x * delta.x + delta.z * delta.z)
	return sqrt(nearest)


func route_sites(stops: Array) -> Array[Vector3]:
	# A tree halfway along a trail can be well away from the straight line
	# between two nearby veins, especially when they are on different levels.
	var sites: Array[Vector3] = []
	for i in stops.size():
		var a: Vector3 = stops[i]
		for j in i:
			var b: Vector3 = stops[j]
			var distance := a.distance_to(b)
			if distance < TREE_GAP * 2. or distance > SCANNER * 3.:
				continue
			var site: Vector3 = land.tree_on_route(a, b)
			if site.is_finite():
				sites.append(site)
	return sites


func scatter(
	sites: Array[Vector3], count: int, gap: float, excluded: Array, high_every := 0
) -> Array[Vector3]:
	# Choose among well-separated clearings. Give some veins high ground
	# so there is a reason to climb, while keeping every spacing test in XZ.
	var candidates: Array[Vector3] = []
	var nearest := PackedFloat32Array()
	for site in sites:
		var p := Vector3(site.x, 0., site.z)
		if p.length() > land.RADIUS - 7.:
			continue
		var distance := spacing(p, excluded)
		if distance >= gap:
			candidates.append(site)
			nearest.append(distance)
	var result: Array[Vector3] = []
	for n in count:
		var best := -1
		var score := -INF
		for i in candidates.size():
			if nearest[i] < gap:
				continue
			var rank := minf(nearest[i], gap * 1.5) + rng.randf() * gap * .38
			if high_every > 0 and n % high_every == 0 and candidates[i].y > MESA_HEIGHT:
				rank += gap
			if rank > score:
				best = i
				score = rank
		if best < 0:
			break
		result.append(candidates[best])
		for i in candidates.size():
			var delta := candidates[best] - candidates[i]
			nearest[i] = minf(nearest[i], Vector2(delta.x, delta.z).length())
	return result


func make_resource(p, mesh, parent, records, scale_y):
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)
	instance.position = land.ground(p)
	instance.rotation.y = rng.randf() * TAU
	var width = scale_y * rng.randf_range(.72, .84) if mesh == BIO else scale_y
	instance.scale = Vector3(width, scale_y, width)
	var record = {"p": instance.position, "mesh": instance, "height": mesh.get_aabb().end.y * scale_y}
	if mesh == ORE:
		record.ring = ground_ring(p, MINE_RANGE, 40)
		record.progress = 0.
		record.mesa = instance.position.y > MESA_HEIGHT
	records.append(record)


func ground_ring(center: Vector3, radius: float, sides: int) -> PackedVector3Array:
	var ring = PackedVector3Array()
	for i in sides:
		var offset = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides) * radius
		ring.append(land.ground(center + offset) + Vector3.UP * .12)
	return ring


func drop_crate(p: Vector3):
	# A flying or wall-climbing elite can die above an unreachable face.
	var cell: Vector2i = land.cell_at(p)
	if not land.trails.is_in_boundsv(cell) or land.trails.is_point_solid(cell):
		var nearest := INF
		var site: Vector3 = START
		for candidate: Vector3 in land.tree_sites:
			var distance := candidate.distance_squared_to(p)
			if distance < nearest:
				nearest = distance
				site = candidate
		p = site
	var chest := MeshInstance3D.new()
	chest.mesh = CRATE
	chest.position = land.ground(p) + Vector3.UP * .15
	chest.basis = Basis(Quaternion(Vector3.UP, land.normal(p)))
	$Crates.add_child(chest)
	crates.append(chest)
	fx.pulse(chest.position + Vector3.UP, AMBER, 3.)


func nearby_crate(p: Vector3) -> MeshInstance3D:
	for chest in crates:
		if (p.distance_squared_to(chest.position) <= CRATE_RANGE ** 2
				and land.clear_line(p + Vector3.UP, chest.position + Vector3.UP * .7)):
			return chest
	return null


func claim_crate(p: Vector3) -> bool:
	var chest := nearby_crate(p)
	if not chest:
		return false
	crates.erase(chest)
	chest.free()
	return true


func near_pad(p):
	return p.distance_to(pad) < DEPOSIT_RANGE


func nearby_altar(p: Vector3):
	for altar in altars:
		if p.distance_to(altar.p) <= ALTAR_RANGE and land.clear_line(p + Vector3.UP, altar.p + Vector3.UP):
			return altar
	return null


func use_altar(p: Vector3) -> bool:
	if holdout:
		return false
	holdout = nearby_altar(p)
	if not holdout:
		return false
	holdout.ring = ground_ring(holdout.p, HOLD_RADIUS, 72)
	hold_left = HOLD_TIME
	next_wave = HOLD_TIME * 2. / 3.
	in_zone = true
	fx.pulse(holdout.p + Vector3.UP, ALTAR_COLOR, HOLD_RADIUS)
	return true


func _hold(dt: float, p: Vector3):
	var delta: Vector3 = p - holdout.p
	var distance := Vector2(delta.x, delta.z).length()
	in_zone = distance <= HOLD_RADIUS and land.clear_line(p + Vector3.UP, holdout.p + Vector3.UP * 2.)
	if distance < SCANNER:
		var ring: PackedVector3Array = holdout.ring
		for i in ring.size():
			fx.beam(ring[i - 1], ring[i], ALTAR_COLOR, .12, dt)
		fx.beam(holdout.p + Vector3.UP * 3., holdout.p + Vector3.UP * 15., ALTAR_COLOR, .1, dt)
	if not in_zone:
		return
	hold_left = maxf(0., hold_left - dt)
	while next_wave > 0. and hold_left <= next_wave + .000001:
		reinforcements.emit(8)
		next_wave -= HOLD_TIME / 3.
	if hold_left > .000001:
		return
	hold_left = 0.
	holdout.node.get_node("Beacon").hide()
	fx.burst(holdout.p + Vector3.UP * 2.4, ALTAR_COLOR, 32, 6.)
	altars.erase(holdout)
	holdout = null
	in_zone = false
	altar_cleared.emit()


func harvest(p: Vector3, r: float):
	_collect_trees(p, p, r + TREE_RADIUS)


func _collect_trees(a: Vector3, b: Vector3, reach: float):
	for i in range(plants.size() - 1, -1, -1):
		var q = plants[i].p + Vector3.UP * 1.24
		var closest := a if a == b else Geometry3D.get_closest_point_to_segment(q, a, b)
		if closest.distance_squared_to(q) > reach * reach or not land.clear_line(closest, q):
			continue
		plants[i].mesh.hide()
		plants.remove_at(i)
		biocount += 1
		fx.burst(q, MINT, 22, 5.)
		fx.pulse(q, MINT, 3.)
		tree_harvested.emit()


# Sweep the crystal for shots and fast movement. A blast uses its center
# and radius, with the same terrain obstruction test as a direct hit.
func shatter_on_path(a: Vector3, b: Vector3, kit, padding := 0.):
	for i in range(veins.size() - 1, -1, -1):
		var v = veins[i]
		var core: Vector3 = v.p + Vector3.UP * v.height * .5
		var radius: float = v.height * .36 + padding
		var closest := a if a == b else Geometry3D.get_closest_point_to_segment(core, a, b)
		if closest.distance_squared_to(core) > radius * radius:
			continue
		if land.clear_line(a, closest) and land.clear_line(closest, core):
			break_vein(v, kit)


func break_vein(v, kit):
	if not veins.has(v):
		return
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
	if active == v:
		drill_stopped.emit()
		active = null
	for i in amount:
		var dir = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / float(amount))
		shards.append([at, dir * 5. + Vector3.UP * rng.randf_range(2., 5.), .0])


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


func tick(dt, hero, kit, t, previous: Vector3):
	var p = hero.position
	var suit = p + Vector3.UP * 1.22
	if holdout:
		_hold(dt, p)
	for altar in altars:
		altar.core.rotation.y = t * 1.7
		altar.core.position.y = 2.45 + .18 * sin(2.5 * t)
	update_shards(dt, suit)
	_collect_trees(previous + Vector3.UP * 1.22, suit, TREE_REACH)
	# A hard landing zeroes vertical velocity. Include the distance just covered.
	if (hero.velocity.length_squared() >= SHATTER_SPEED ** 2
			or (dt > 0. and previous.distance_squared_to(p) >= (SHATTER_SPEED * dt) ** 2)):
		# Sweep near the boots so skimming the top of a crystal still counts.
		var boots := Vector3.UP * .5
		shatter_on_path(previous + boots, p + boots, kit, .75)
	if (not found and pad.distance_to(p) <= SCANNER
			and land.clear_line(suit, pad + Vector3.UP * 9.)):
		found = true
		discovered.emit()
	if found:
		fx.beam(pad + Vector3.UP * 12.2, pad + Vector3.UP * 50., MINT, .13, .038)
	var flat := Vector3(p.x, 0., p.z)
	if flat.length() > land.RADIUS - 13.:
		for j in range(-8, 9):
			var edge = land.ground(flat.normalized().rotated(Vector3.UP, j * .017) * land.RADIUS)
			fx.beam(edge, edge + Vector3.UP * 2., Color("ff7951"), .067, .07)
	_mine(dt, p, suit, kit, t)


func _mine(dt, p, suit, kit, t):
	var candidate = null
	var best = MINE_RANGE
	for v in veins:
		# The ground ring marks the full mining zone, including during a dodge or jump.
		var dist = Vector2(v.p.x - p.x, v.p.z - p.z).length()
		if dist < 15.:
			for i in v.ring.size():
				fx.beam(v.ring[i - 1], v.ring[i], AMBER, .06, dt)
		if dist < best and land.clear_line(suit, v.p + Vector3.UP * 1.55):
			candidate = v
			best = dist
	if active != candidate:
		if active:
			active.mesh.position = active.p
			drill_stopped.emit()
		active = candidate
		if active:
			cue.emit("Drill", 2.15 / kit.drill_time())
	for v in veins:
		if v.progress > 0. and v != active:
			v.progress = maxf(0., v.progress - dt * DRILL_DECAY)
	if active:
		active.progress += dt / kit.drill_time()
		var progress = active.progress
		var q = active.p + Vector3.UP * 1.55
		active.mesh.position = active.p + Vector3(sin(52. * t), 0, cos(63. * t)) * progress * .12
		fx.beam(suit, q, AMBER, .042 + .062 * progress, .05)
		fx.circle(q, MINT, 1.4 - progress * 1.19)
		fx.burst(q, AMBER, 2, 2. + 3. * progress)
		if progress >= 1. - .000001:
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
	cam.position = land.camera_point(at + Vector3.UP, at + Vector3(4.7, 2.1 + lift * 2.3, 3.5))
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
	var focus = pad + Vector3.UP * (5.6 + .56 * h)
	var desired = pad + n.rotated(Vector3.UP, .59 + t * .19) * 19. + Vector3.UP * (6. + h * .13)
	cam.position = land.camera_point(focus, desired)
	cam.look_at(focus)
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

extends Node3D

signal killed(bug, blast)
signal impact(p: Vector3, amount: float, crit: bool, lethal: bool)
signal hit_ground(p: Vector3, radius: float)
signal shot_path(a: Vector3, b: Vector3)
signal explosion(center: Vector3, radius: float)
signal cue(kind: String)
signal shock(force: float)
const CYAN = Color("78faff")
const GOLD = Color("ff9f27")
const PINK = Color("ff44ab")
const MINT = Color("52ffbe")
enum { FISSION = 8, ECHO, NOVA, RELAY, SPLITTER }
const PROC = ["Fission", "Echo chamber", "Supernova", "Arc relay", "Splitter"]
const SAW = preload("res://art/Saw.res")
var kit
var stats
var pilot
var land
var swarm
var fx
var cd = []
var power_time = 0.
var recovery = 0.
var rockets = []
var delayed = []
var spin = 0.
var relay_hits = 0
var saws: MultiMesh


func _ready():
	saws = MultiMesh.new()
	saws.transform_format = MultiMesh.TRANSFORM_3D
	saws.mesh = SAW
	saws.instance_count = 32
	saws.visible_instance_count = 0
	$Blades.multimesh = saws


func reset(g):
	kit = g.kit
	stats = g.stats
	pilot = g.hero
	land = g.land
	swarm = g.swarm
	fx = g.fx
	cd = [0., .22, .13, .31, .22, .16, .2, 0.]
	rockets.clear()
	delayed.clear()
	power_time = 0.
	recovery = 0.
	spin = 0.
	relay_hits = 0
	saws.visible_instance_count = 0


func boost():
	if recovery > 0.:
		return
	stats.od_uses += 1
	recovery = 13.
	power_time = 3.8
	fx.pulse(pilot.position + Vector3.UP * .75, CYAN, 7.)
	fx.burst(pilot.position + Vector3.UP, CYAN, 26, 6.)
	cue.emit("Receipt")
	shock.emit(.1)


func schedule(wait, p, r, amount, tint, id):
	if delayed.size() < 256:
		delayed.append([wait, p, r, amount, tint, id])


func hit(b, amount, id, blast = false):
	if b.hp <= 0.:
		return
	# Secondary effects pay their listed fraction without a second crit roll.
	var chance = kit.critical(id) if id < 8 else 0.
	var factor = kit.critical_power(id) if id < 8 else 1.
	var tiers = floori(chance) + int(randf() < fposmod(chance, 1.))
	var damage = amount * (1. + (factor - 1.) * tiers)
	var effective = minf(damage, b.hp)
	b.hp -= damage
	stats.record(id, effective, damage, tiers > 0, b.hp <= 0.)
	b.flash = 1.
	var p = b.center()
	# Keep recoil horizontal even when the pilot fires from above a target.
	var away = b.p - pilot.position
	away.y = 0.
	var impulse := (16. if blast else 12.) + (3.5 if tiers > 0 else 0.)
	if b.kind == 2:
		impulse *= .35 if b == swarm.warden else .7
	if b != swarm.warden or swarm.slam <= 0.:
		b.drift = away.normalized() * maxf(impulse, b.drift.length())
	impact.emit(p, damage, tiers > 0, b.hp <= 0.)
	var blood = Color(swarm.BLOOD[b.kind])
	if b.hp > 0.:
		fx.burst(p, blood, 3, 2.7)
	else:
		_kill(b, id, blast, p, blood)
	# Only weapon hits start new forks. A shard can't recursively split itself.
	if id < FISSION:
		if kit.stacks(kit.RELAY) > 0:
			relay_hits += 1
			if relay_hits % 4 == 0:
				_fork(b, amount, RELAY, kit.effect(kit.RELAY))
		if b.hp <= 0. and kit.stacks(kit.SPLITTER) > 0:
			_fork(b, amount, SPLITTER, kit.effect(kit.SPLITTER))


func _fork(source, amount: float, effect: int, count: int):
	var origin = source.center()
	var seen = [source]
	for i in count:
		var target = swarm.target(origin, 8., land, seen)
		if not target:
			break
		seen.append(target)
		var point = target.center()
		if effect == RELAY:
			bolt(origin, point)
		else:
			fx.beam(origin, point, GOLD, .13, .18)
			fx.orb(point, GOLD, .35)
		shot_path.emit(origin, point)
		hit(target, amount * .75, effect)
		if effect == RELAY:
			origin = point


func _kill(b, id, blast, p, blood):
	fx.splatter(p, blood, b.size, land)
	fx.fragments(p, blood, b.size)
	fx.burst(p, blood, 17, 5.4 + b.size)
	kit.track_kill()
	killed.emit(b, blast)
	var chance_to_burst = kit.effect(kit.FISSION)
	if id != FISSION and chance_to_burst > 0. and randf() < chance_to_burst:
		var damage = b.peak * maxf(1., chance_to_burst)
		schedule(.13, p, 6. * (1. + kit.value(8)), damage, Color("a7ff34"), FISSION)
	var nova = kit.effect(kit.NOVA)
	if nova > 0. and kit.scored % 12 == 0:
		schedule(.19, p, 12., b.peak * nova, GOLD, NOVA)


func explode(p, r, damage, tint, id):
	fx.flash(p, tint, r)
	fx.pulse(p, tint, r)
	fx.burst(p, tint, 20, 9.)
	if p.distance_squared_to(pilot.position) < 500.:
		shock.emit(.065)
	hit_ground.emit(p, r)
	explosion.emit(p, r)
	cue.emit("Blast")
	for b in swarm.bugs:
		if (b.hp > 0. and b.center().distance_to(p) <= r + b.size * .5
				and land.clear_line(p, b.center())):
			hit(b, damage, id, true)
	var echo = kit.effect(kit.ECHO)
	if echo > 0. and id in kit.BLAST_WEAPONS:
		schedule(.35, p, r, damage * echo, tint, ECHO)


func bolt(a: Vector3, b: Vector3):
	var last = a
	var count = clampi(int(a.distance_to(b) * 1.6), 3, 19)
	for i in range(1, count + 1):
		var q = a.lerp(b, float(i) / count)
		if i < count:
			q += Vector3(randf() - .5, randf() - .5, randf() - .5) * 1.12
		fx.beam(last, q, Color("158bff"), .155, .16)
		fx.beam(last + Vector3.UP * .065, q + Vector3.UP * .065, Color("e1fbff"), .08, .13)
		last = q


# The camera is for navigation. Each weapon selects its own live target.
func fire(id: int):
	var from = pilot.position + Vector3.UP * 1.32
	var radius = kit.reach(id, power_time > 0.)
	var size = kit.size(id)
	var b = swarm.target(from, radius, land)
	if not b:
		return
	# Keep cooldowns in base seconds so Overdrive also speeds up a partial cooldown.
	cd[id] += 1. / kit.rate(id)
	var shots = kit.count(id)
	var count = floori(shots) + int(randf() < fposmod(shots, 1.))
	var p = b.center()
	var muzzle = pilot.muzzle(id, p)
	if not land.clear_line(muzzle, p):
		# A shoulder-mounted barrel can be inside the wall beside the suit.
		muzzle = from
	var raw = kit.damage(id)
	stats.salvos[id] += 1
	var seen = []
	var color = Color(kit.COLORS[id])
	cue.emit(["Slug", "Jet", "Arc", "Arc", "Sweep", "Slug", "Sweep", "Sweep"][id])
	match id:
		0:
			for i in count:
				var mark = b if i == 0 else swarm.target(from, radius, land, seen)
				if mark == null and b.hp > 0.:
					mark = b
				if not mark:
					break
				seen.append(mark)
				var origin = muzzle + Vector3.UP * i * .045
				fx.beam(origin, mark.center(), CYAN, size * .52, .104)
				shot_path.emit(origin, mark.center())
				fx.orb(muzzle, Color("bdffff"), .29)
				hit(mark, raw, id)
				# Scale glancing hits with size instead of unlocking a large splash hit.
				var splash = size / kit.AREA[id] - 1.
				if splash > 0.:
					for other in swarm.bugs:
						if (
							other != mark
							and other.hp > 0.
							and other.center().distance_to(from) <= radius
							and other.center().distance_to(mark.center()) < size * 3. + .3
							and land.clear_line(mark.center(), other.center())
						):
							hit(other, kit.DMG[id] * splash, id)
		1:
			for i in count:
				var mark = b if i == 0 else swarm.target(from, radius, land, seen)
				if not mark:
					mark = b
				seen.append(mark)
				var v = Vector3(randf_range(-13., 13.), randf_range(14., 22.), randf_range(-10., 10.))
				rockets.append([muzzle, v, mark, 0., mark.center(), raw, size, from, radius])
		2:
			for i in count:
				if not b:
					break
				p = b.center()
				bolt(muzzle, p)
				shot_path.emit(muzzle, p)
				seen.append(b)
				hit(b, raw, id)
				muzzle = p
				b = swarm.target(p, size, land, seen)
		3:
			var top = p + Vector3(3., 70., 1.)
			fx.beam(top, p, PINK, 1.24, .46)
			shot_path.emit(top, p)
			fx.beam(top, p + Vector3(0, 0, .48), Color("ffe0ec"), .61, .43)
			for i in 4:
				var d = Vector3.RIGHT.rotated(Vector3.UP, PI * .5 * i) * 1.94
				fx.beam(top + d, p + d, PINK, .064, .65)
			explode(p, size, raw, PINK, id)
		4:
			explode(from, radius, raw, MINT, id)
		5:
			for i in count:
				var mark = b if i == 0 else swarm.target(from, radius, land, seen)
				if not mark:
					mark = b
				seen.append(mark)
				var dir = (mark.center() - muzzle).normalized()
				var offset = muzzle - from
				var along = offset.dot(dir)
				var end = (
					muzzle
					+ (
						dir
						* (
							sqrt(maxf(0., along * along + radius * radius - offset.length_squared()))
							- along
						)
					)
				)
				end = muzzle.lerp(end, land.line_fraction(muzzle, end))
				var beam_length = muzzle.distance_to(end)
				fx.beam(muzzle, end, color, .33, .219)
				shot_path.emit(muzzle, end)
				fx.beam(muzzle, end + Vector3.UP * .12, Color("ffffef"), .135, .13)
				for other in swarm.bugs:
					var d = other.center() - muzzle
					if (
						other.hp > 0.
						and other.center().distance_to(from) <= radius
						and d.dot(dir) > 0.
						and d.dot(dir) <= beam_length + .001
						and d.cross(dir).length() < other.size + size
						and land.clear_line(muzzle, other.center())
					):
						hit(other, raw, id)
				hit_ground.emit(mark.center(), size + 1.)
			shock.emit(.11)
		6:
			var aim = Vector3(p.x - from.x, 0., p.z - from.z).normalized()
			if aim.is_zero_approx():
				aim = Vector3.FORWARD
			var cone = cos(minf(PI, size))
			var last = muzzle
			for i in 17:
				var arc = minf(size, PI)
				var dir = aim.rotated(Vector3.UP, lerpf(-arc, arc, i / 16.))
				var q = from + dir * radius
				q = from.lerp(q, land.line_fraction(from, q))
				fx.beam(last, q, MINT, .23, .18)
				if i % 4 == 0:
					fx.beam(muzzle, q, CYAN, .07, .15)
				last = q
			for other in swarm.bugs:
				var d = other.center() - from
				if d.length() > radius:
					continue
				d.y = 0.
				if other == b or (d.normalized().dot(aim) >= cone and land.clear_line(from, other.center())):
					hit(other, raw, id)
			var point = from + aim * radius * .55
			hit_ground.emit(from.lerp(point, land.line_fraction(from, point, .1)), radius * .57)


func orbit(dt):
	var p = pilot.position
	var hub = p + Vector3.UP * 1.26
	var radius = kit.reach(7, power_time > 0.)
	var size = kit.size(7)
	var speed = kit.rate(7, power_time > 0.)
	var n = mini(32, int(kit.count(7)))
	var prev = spin
	spin += dt * TAU * speed
	if floori(spin / TAU) > floori(prev / TAU):
		stats.salvos[7] += 1
	saws.visible_instance_count = n
	for i in n:
		var d = Vector3.RIGHT.rotated(Vector3.UP, spin + TAU * i / n)
		var at = land.ground(p + d * radius) + Vector3.UP * .94
		# Follow ramps but retract at walls and stay near the lip over a drop.
		var rise = radius * land.MAX_SLOPE
		at.y = clampf(at.y, hub.y - rise, hub.y + rise)
		at = hub.lerp(at, land.line_fraction(hub, at, .35))
		var tr = Basis(Vector3.UP, -spin * 6.) * Basis(Vector3.RIGHT, .18)
		saws.set_instance_transform(i, Transform3D(tr.scaled(Vector3.ONE * size), at))
		fx.beam(hub, at, GOLD, .033, .058)
		hit_ground.emit(at, size)
		for b in swarm.bugs:
			if b.hp <= 0. or b.saw_cooldown > 0.:
				continue
			# A crawler can cross the orbit before a second blade reaches it.
			# The connecting beam cuts too, with the same per-bug cooldown.
			var center = b.center()
			var on_beam = Geometry3D.get_closest_point_to_segment(center, hub, at)
			var blade_reach = size + .62 * b.size + radius * speed * dt
			if ((center.distance_squared_to(at) < blade_reach * blade_reach
					or center.distance_squared_to(on_beam) < (.62 * b.size + .14) ** 2)
					and land.clear_line(hub, center)):
				hit(b, kit.damage(7), 7)
				b.saw_cooldown = .31 / speed
				cue.emit("Sweep")


func tick(dt):
	recovery = maxf(0., recovery - dt)
	var boosted_seconds := minf(dt, power_time)
	stats.od_seconds += boosted_seconds
	power_time = maxf(0., power_time - dt)
	for id in kit.weapons:
		if id == 7:
			orbit(dt)
			continue
		# Carry frame overshoot between salvos so small rate gains take effect.
		# If there was no target, discard any debt instead of banking shots.
		if cd[id] > 0.:
			cd[id] -= dt + boosted_seconds * (kit.OVERDRIVE - 1.)
		if cd[id] <= 0.:
			fire(id)
			cd[id] = maxf(cd[id], 0.)
	for i in range(rockets.size() - 1, -1, -1):
		var m = rockets[i]
		m[3] += dt
		if m[2].hp > 0.:
			m[4] = m[7] + (m[2].center() - m[7]).limit_length(m[8])
		var d = m[4] - m[0]
		m[1] = m[1].lerp(d.normalized() * 52., clampf(dt * (.3 if m[3] < .18 else 17.), 0., 1.))
		var prev = m[0]
		var arrived = (d.length() < maxf(1., dt * 53.) and m[3] > .14) or m[3] > .9 + m[8] / 50.
		var next = m[4] if arrived else prev + m[1] * dt
		var fraction = land.line_fraction(prev, next, .08)
		m[0] = prev.lerp(next, fraction)
		fx.beam(prev, m[0], GOLD, .11, .145)
		shot_path.emit(prev, m[0])
		fx.orb(m[0], Color("fff4a8"), .43)
		if arrived or fraction < 1.:
			explode(m[0], m[6], m[5], GOLD, 1)
			rockets.remove_at(i)
	for i in range(delayed.size() - 1, -1, -1):
		var e = delayed[i]
		e[0] -= dt
		if e[0] <= 0.:
			delayed.remove_at(i)
			explode(e[1], e[2], e[3], e[4], e[5])

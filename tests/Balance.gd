extends SceneTree

# After importing the project, run from its root with
# godot --headless --script res://tests/Balance.gd -- qa-profile
const DT = 1. / 60.
var game
var failures = 0


func _initialize():
	if OS.get_cmdline_user_args().has("qa-profile"):
		call_deferred("run")
	else:
		quit(2)


func check(ok, message):
	if not ok:
		failures += 1
		printerr(message)


func horizontal(a, b):
	return Vector2(a.x - b.x, a.z - b.z).length()


func check_layouts():
	var field = game.field
	var height = game.hero.standing_height()
	var rolls = {}
	for i in 64:
		check(field.place(i * 7919, game.land, game.fx, height), "Populate the finished terrain")
		check(field.veins.size() == 12 and field.plants.size() == 16 and field.altars.size() == 2,
			"30 resource sites per shift")
		var nearby = 0
		var outer = 0
		var positions = []
		for vein in field.veins:
			rolls[vein.yield_ore] = true
			check(vein.yield_ore in range(5, 11), "Ore yield out of range")
			if horizontal(vein.p, field.START) < field.SCANNER:
				nearby += 1
			if horizontal(vein.p, Vector3.ZERO) > 139.:
				outer += 1
			check(horizontal(vein.p, Vector3.ZERO) + field.MINE_RANGE < game.land.RADIUS, "Ring inside map")
			for p in positions:
				check(horizontal(vein.p, p) >= field.VEIN_GAP, "Ore spacing")
			positions.append(vein.p)
		check(nearby == 1, "Single opening vein")
		check(outer >= field.VEIN_COUNT / 4, "Outer terrain contains its own ore")
		positions.append_array([field.START, field.pad])
		var altars = [field.START, field.pad]
		for altar in field.altars:
			for p in altars:
				check(horizontal(altar.p, p) >= field.ALTAR_GAP, "Altar spacing")
			for p in positions:
				check(horizontal(altar.p, p) >= field.TREE_GAP, "Clear altar footprint")
			altars.append(altar.p)
			positions.append(altar.p)
		for tree in field.plants:
			var bounds = tree.mesh.transform * tree.mesh.get_aabb()
			var ratio = (bounds.end.y - tree.p.y) / height
			check(ratio >= 3.39999 and ratio <= 4.10001, "Oxygen tree towers above the pilot")
			check(bounds.size.x >= 4. and bounds.size.z >= 4., "Broad crown, including the smallest trees")
			for p in positions:
				check(horizontal(tree.p, p) >= field.TREE_GAP, "Tree spacing")
			positions.append(tree.p)
	check(rolls.size() == 6, "Seeds cover every ore roll")


func check_rocket_path():
	var field = game.field
	var land = game.land
	var path = land.walking_route(field.START, field.pad)
	check(not path.is_empty() and path.back() == land.cell_at(field.pad), "Full walking route to rocket")
	var walked = 0.
	# Exercise the pilot's actual slope and collision rules on the chosen path.
	var hero = game.hero
	hero.place(field.START)
	for cell in path:
		var target = Vector3(cell.x + .5, 0., cell.y + .5) * land.STEP
		var delta = target - hero.position
		delta.y = 0.
		walked += delta.length()
		var frames = maxi(1, ceili(delta.length() / (hero.WALK / 30.)))
		var dt = delta.length() / (frames * hero.WALK)
		for frame in frames:
			hero.velocity = delta.normalized() * hero.WALK + Vector3.DOWN * hero.GRAVITY * dt
			hero._traverse(dt, land)
			if not hero.grounded:
				check(false, "Rocket route requires leaving the ground on seed %d" % game.seed_value)
				return
		if hero.position.distance_to(land.ground(target)) > .01:
			check(false, "Pilot blocked on seed %d at %s" % [game.seed_value, cell])
			return
	check(field.near_pad(hero.position), "Walk into extraction range without using jets")
	check(walked >= horizontal(field.pad, field.START) * 1.4 and walked >= 210. and walked <= 390.,
		"Reach extraction by a genuine detour")
	check(field.pad in land.pad_sites, "Rocket needs a full platform clearing")
	for i in 24:
		var rim = field.pad + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.) * 5.8
		check(absf(land.ground(rim).y - field.pad.y) <= .551, "Platform sits on level ground")
	for v in field.veins + field.altars + field.plants:
		check(not land.walking_route(field.START, v.p).is_empty(), "Every objective is accessible")


func check_landing():
	var field = game.field
	var land = game.land
	var hero = game.hero
	check(not field.ship.is_visible_in_tree(), "No aerial preview during descent")
	game.deploy()
	check(field.ship.is_visible_in_tree(), "Rock hides a fully rendered rocket during play")
	var tip = field.pad + Vector3.UP * field.ship.get_aabb().end.y
	for height in [0., 5.75]:
		hero.place(field.START + Vector3.UP * height)
		for i in 12:
			game.yaw = i * TAU / 12.
			for pitch in [-1.09, -.217, .4]:
				game.pitch = pitch
				game.view(0.)
				for offset in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
					check(not land.clear_line(game.cam.position, tip + offset * 3.2),
						"Rocket hidden around the whole camera orbit on seed %d" % game.seed_value)
	check(not land.clear_line(field.veins[0].p + Vector3.UP * 9., tip), "No giveaway at the first vein")
	# Sprint from the pod in 24 directions, independent of the pathfinder.
	var stopped = 0
	var clear = 0
	for i in 24:
		var heading = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.)
		hero.place(field.START)
		for frame in 174:
			hero.move(1. / 30., land, heading, true, false, false, 0., game.fx)
		var distance = (hero.position - field.START).dot(heading)
		stopped += int(distance < 72.)
		clear += int(distance > 76.)
	check(stopped >= 12 and clear >= 2, "Cliffs funnel movement and leave multiple exits")
	# Try carrying a slide jump and the starter jet over the first wall.
	var dir = (field.pad - field.START).slide(Vector3.UP).normalized()
	var face = 0.
	for m in range(30, ceili(horizontal(field.pad, field.START))):
		var at = field.START + dir * m
		if land.gradient_at(at.x, at.z).length() > land.MAX_SLOPE:
			face = m
			break
	check(face > 0., "The direct route hits a real cliff")
	hero.place(field.START)
	var jumped = false
	var jetted = false
	for frame in 480:
		var leap = not jumped and (hero.position - field.START).dot(dir) > face - 9.
		var jet = jumped and not jetted and hero.velocity.y <= 0.
		jumped = jumped or leap
		jetted = jetted or jet
		hero.move(1. / 30., land, dir, true, leap or jet, leap, 0., game.fx)
		if field.near_pad(hero.position):
			check(false, "Starter jet should not bypass the whole route")
			break


func check_rocket_discovery():
	# This layout has a walkable site within scan range behind the ridge.
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var land = game.land
	game.elapsed = 90.
	game.step(DT)
	check(not field.found, "Waiting at the pod reveals nothing")
	var far = Vector3.INF
	var behind = Vector3.INF
	for p in land.tree_sites:
		var visible = land.clear_line(p + Vector3.UP * 1.22, field.pad + Vector3.UP * 9.)
		if p.distance_to(field.pad) > 52. and visible:
			far = p
		if p.distance_to(field.pad) <= 52. and not visible:
			behind = p
	check(far.is_finite(), "Test a clear view outside scanner range")
	if far.is_finite():
		game.hero.place(far)
		field.tick(DT, game.hero, game.kit, 90., far)
		check(not field.found, "A distant glimpse does not mark the rocket")
	check(behind.is_finite(), "Test a nearby ridge between the pilot and ship")
	if behind.is_finite():
		game.hero.place(behind)
		field.tick(DT, game.hero, game.kit, 91., behind)
		check(not field.found, "Scanner cannot see through rock")
	game.hero.place(field.pad)
	field.tick(DT, game.hero, game.kit, 92., field.pad)
	check(field.found, "Discover the rocket in clear range")
	game.hero.place(field.START)
	field.tick(DT, game.hero, game.kit, 93., field.START)
	check(field.found, "Retain a discovered location")


func check_generation():
	var field = game.field
	var land = game.land
	game.start(false, 1437)
	var heights = land.heights.duplicate()
	var pad = field.pad
	var layout = (field.veins + field.plants + field.altars).map(func(v): return v.p)
	# Isolate an otherwise level candidate. Being on a non-solid tile alone isn't enough.
	land.pad_sites.assign([pad])
	var center = land.cell_at(pad)
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		land.trails.set_point_solid(center + offset, true)
	check(not field.choose_pad().is_finite(), "Reject a disconnected launch pad")
	check(not field.place(1437, land, game.fx, game.hero.standing_height()), "No incomplete map")
	check(not field.visible and field.veins.is_empty() and field.altars.is_empty(), "Failed plan stays hidden")
	check(not field.near_pad(pad), "Discard the old rocket when a plan fails")
	game.start(false, 178)
	check(land.heights != heights and field.pad != pad, "A different seed changes terrain and rocket")
	game.start(false, 1437)
	check(land.heights == heights and field.pad == pad, "A seed rebuilds the same terrain and pad")
	check((field.veins + field.plants + field.altars).map(func(v): return v.p) == layout,
		"A seed rebuilds the same resources")


func check_terrain():
	var land = game.land
	var field = game.field
	var hero = game.hero
	# Include the old straight run (2220) and visible rocket (178).
	for layout in [966518, 78900, 181456, 667740, 473425, 4001, 47485, 108671, 178, 2220, 1437]:
		game.start(false, layout)
		check(game.state == game.DROP and not game.generation_failed, "Only deploy into a valid map")
		check_landing()
		check_rocket_path()
		check(field.veins.size() == field.VEIN_COUNT and field.plants.size() == field.TREE_COUNT, "Full resource budget")
		var distance = horizontal(field.START, field.pad)
		check(distance >= field.MIN_PAD_DISTANCE and distance <= field.MAX_PAD_DISTANCE, "Distant rocket on a level site")
		check(land.ground(field.START) == field.START, "Flat landing")
		var eye = field.START + Vector3.UP * 3.
		check(land.clear_line(eye, field.veins[0].p + Vector3.UP * 2.), "First vein visible")
		var high = 0
		var stops = []
		for vein in field.veins:
			high += int(vein.p.y > 7.)
			stops.append(vein.p)
			for p in vein.ring:
				check(absf(p.y - vein.p.y) < 2., "Mining ring clear of cliffs")
		check(high > 0, "Ore on higher ground")
		var paths = field.route_sites(stops + [field.START, field.pad] + field.altars.map(func(v): return v.p))
		var on_route = field.plants.filter(func(tree): return paths.has(tree.p))
		check(on_route.size() >= field.TREE_COUNT / 2, "At least half the trees are on trails between objectives")
	# Walk the first long ridge on the preview map from its foot onto the cap.
	var ridge = land.mesas[0]
	var axis = Vector3(ridge.axis.x, 0., ridge.axis.y)
	var side = Vector3(-axis.z, 0., axis.x)
	var center = Vector3(ridge.center.x, 0., ridge.center.y)
	var end = axis * ridge.direction
	hero.place(land.ground(center + end * (ridge.extent.x - 4.) + side * 10.))
	var start_y = hero.position.y
	for i in 360:
		hero.move(DT, land, -end, false, false, false, 0., game.fx)
		check(hero.grounded, "Ramp walk without jumping")
	check(hero.position.y - start_y > 14., "Climbed to the upper shelf")
	var ramp = land.ground(center + end * (ridge.extent.x - 37.) + side * 10.)
	for sliding in [false, true]:
		hero.place(ramp)
		hero.velocity = end * hero.RUN
		for i in 17:
			hero.move(DT, land, end, true, false, sliding and i == 0, 0., game.fx)
		var speed = hero.horizontal_speed()
		check(speed > (hero.SLIDE_SPEED if sliding else hero.RUN), "Downhill acceleration")
		hero.move(DT, land, end, true, true, false, 0., game.fx)
		check(is_equal_approx(hero.horizontal_speed(), speed), "Carry downhill speed into a jump")
	hero.place(ramp)
	for i in 17:
		hero.move(DT, land, -end, true, false, i == 0, 0., game.fx)
	check(hero.horizontal_speed() < hero.SLIDE_SPEED, "No uphill slide boost")
	# The cliff at the center of the same ridge should block movement and rays.
	hero.place(land.ground(center + side * 32.))
	var from = hero.position + Vector3.UP * 2.
	var to = from - side * 64.
	check(not land.clear_line(from, to), "Cliff blocks targeting")
	check(land.clear_line(from, land.camera_point(from, to)), "Camera stops before the wall")
	for i in 120:
		hero.move(DT, land, -side, true, false, i == 0, 0., game.fx)
	check(hero.position.y < 5., "Sprinting and sliding cannot scale the cliff")


func check_momentum():
	game.start(false, 1437)
	game.deploy()
	var hero = game.hero
	var land = game.land
	var base_fov = game.cam.fov
	hero.velocity = Vector3.FORWARD * hero.RUN
	game.view(0.)
	var sprint_fov = game.cam.fov
	check(sprint_fov > base_fov, "Sprinting widens the view")
	for fps in [30, 60, 120]:
		var dt = 1. / fps
		hero.place(game.field.START)
		for i in int(.2 * fps):
			hero.move(dt, land, Vector3.FORWARD, true, false, i == 0, 0., game.fx)
		var speed = hero.horizontal_speed()
		check(speed > hero.RUN, "Slide faster than sprint")
		var launch = hero.velocity
		hero.move(dt, land, Vector3.RIGHT, false, true, false, 0., game.fx)
		check(not hero.grounded and hero.slide == 0., "Jump exits slide")
		check(hero.velocity.slide(Vector3.UP).is_equal_approx(launch), "Preserve launch vector")
		for i in int(.5 * fps):
			var steer = Vector3.ZERO if i < .2 * fps else Vector3.RIGHT
			hero.move(dt, land, steer, false, false, false, 0., game.fx)
			check(is_equal_approx(hero.horizontal_speed(), speed), "Air steering preserves speed")
		check(hero.velocity.x > 1. and hero.velocity.z < -1., "Steer in a bounded arc")
		game.view(0.)
		check(game.cam.fov > sprint_fov, "Slide FOV persists through the jump")
		hero.move(dt, land, Vector3.FORWARD, true, true, false, 0., game.fx)
		check(hero.jets == 0 and is_equal_approx(hero.horizontal_speed(), speed), "Jet keeps speed")
	hero.velocity = Vector3.DOWN * 36.
	game.view(0.)
	check(game.cam.fov == base_fov, "Falling alone does not widen the view")
	hero.velocity = Vector3.RIGHT * 100.
	game.view(DT)
	check(game.cam.fov > base_fov and game.cam.fov < base_fov + 11., "FOV eases in")
	game.view(0.)
	check(game.cam.fov == base_fov + 11., "Speed FOV is bounded")


func check_jumps():
	game.start(false, 1437)
	game.deploy()
	var hero = game.hero
	var k = game.kit
	for i in 6:
		k.grant(k.BOOTS)
		var card = k.card(k.JET_BOOTS)
		check(k.text(card).contains("+1 jet") == (i % 2 == 1), "Draft shows the next air jump")
		k.take(card)
		check(k.jet_count() == 1 + floori((i + 1) / 2.), "Every second Jet boots rank gives one jet")
	for fps in [30, 50, 60, 120]:
		var dt = 1. / fps
		for height in [.28, .69, 1.25]:
			hero.place(game.field.START + Vector3.UP * height)
			hero.grounded = false
			hero.coyote = 0.
			hero.velocity = Vector3.DOWN * 6.
			for i in ceili(.22 * fps):
				hero.move(dt, game.land, Vector3.ZERO, false, i == 0, false, 0., game.fx, k.jet_count())
			if height < 1.:
				check(hero.velocity.y > 0. and not hero.grounded, "Jump just before touchdown")
				check(hero.jets == 4 and hero.jump_buffer == 0., "Buffered jump spends no jets")
				hero.move(dt, game.land, Vector3.ZERO, false, true, false, 0., game.fx, k.jet_count())
				check(hero.jets == 3, "An available jet fires immediately")
			else:
				check(hero.grounded and hero.jump_buffer == 0., "Expired press cannot jump on landing")


func check_opening():
	for id in 8:
		seed(4268)
		game.starter = id
		game.start(false, 1437)
		game.deploy()
		check(game.swarm.mix == [14, 2, 0, 0, 0], "Opening pack includes two flyers")
		for b in game.swarm.bugs:
			check(horizontal(game.hero.position, b.p) > 8., "Leave room to move on deployment")
		var hits = ceili(game.swarm.HEALTH[0] / game.kit.damage(id))
		check(hits == (1 if id == 3 else 2), "Starter damage for " + game.kit.NAMES[id])
		for frame in 600:
			game._process(DT)
			if game.state != game.PLAY:
				break
		check(game.state == game.PICK and game.cards.size() == 3, "First draft for " + game.kit.NAMES[id])
		check(game.stats.xp_earned - game.xp == 20., "Cost of first draft")
		if id == 0:
			check(game.kills == 5 and game.stats.crystals == 5, "Needler opener")


func check_waves():
	var swarm = game.swarm
	var land = game.land
	var p = game.hero.position
	swarm.clear()
	check(is_equal_approx(swarm.SPEED[1], 11.2), "Type 1 flight speed")
	check(swarm.rate(60.) == 4. and swarm.rate(180.) == 9. and swarm.rate(300.) == 10., "Five-minute rate")
	check(swarm.due(60.) == 165 and swarm.due(180.) == 945 and swarm.due(300.) == 2133, "Integrated arrivals")
	for row in [[0., 12, 24., 1.], [60., 25, 42., 1.12], [120., 25, 67.2, 1.24], [300., 45, 186., 1.6]]:
		swarm.clear()
		swarm.t = row[0]
		swarm.scheduled = swarm.due(swarm.t)
		swarm.next_rush = swarm.t + 75.
		swarm.advance(0., land, p, game.ahead())
		check(swarm.bugs.size() == row[1], "Living floor at %s" % row[0])
		var b = swarm.add(p, 0, land)
		check(is_equal_approx(b.hp, row[2]) and b.hp == b.peak, "Spawn health at %s" % row[0])
		check(is_equal_approx(swarm.damage_scale(swarm.t), row[3]), "Damage at %s" % row[0])
		var prior = swarm.spawned
		for i in 30:
			swarm.advance(1. / 30., land, p, game.ahead())
		check(swarm.spawned - prior == swarm.due(row[0] + 1.) - swarm.due(row[0]), "No floor debt")
		swarm.bugs.clear()
		swarm.advance(DT, land, p, game.ahead())
		check(swarm.bugs.size() == row[1], "Replenish after a wipe")
	swarm.clear()
	swarm.ambush(land, p, game.ahead(), 100)
	var dirs = [0, 0, 0]
	for b in swarm.bugs:
		var d = (b.p - p).slide(Vector3.UP).normalized()
		check(d.dot(game.ahead()) > 0., "Approach from ahead or a flank")
		dirs[1 if d.x > .8 else (2 if d.x < -.8 else 0)] += 1
	check(dirs.min() > 10, "Both flanks and front populated")
	for center in [p, Vector3.RIGHT * land.RADIUS, Vector3.BACK * (land.RADIUS - 6.)]:
		swarm.clear()
		for wave in 4:
			swarm.bugs.clear()
			var deadline = 75. * (wave + 1)
			check(swarm.next_rush == deadline, "Next ring surge")
			swarm.t = deadline - .02
			swarm.scheduled = swarm.due(swarm.t)
			swarm.advance(.01, land, center, game.ahead())
			check(swarm.rushes == wave, "Surge waits for its deadline")
			var first = swarm.bugs.size()
			swarm.advance(.02, land, center, game.ahead())
			check(swarm.rushes == wave + 1 and swarm.gap_until > deadline, "Exactly one surge")
			var ring = swarm.bugs.slice(first, first + 22 + 4 * wave)
			check(ring.size() == 22 + 4 * wave, "Ring budget")
			var side = [0, 0]
			for b in ring:
				check(horizontal(b.p, Vector3.ZERO) <= land.RADIUS + .001, "Ring respects the perimeter")
				check(is_equal_approx(horizontal(b.p, center), 22.), "Ring is equidistant")
				check(not swarm._in_gap(b.p) and b.kind == swarm.CRAWLER, "Closing melee ring leaves a gap")
				side[int((b.p - center).cross(swarm.gap_dir).y > 0.)] += 1
			check(side.min() > 0, "Both sides close in")
			for i in 64:
				var at = swarm._approach(land, center, game.ahead(), true)
				check(horizontal(at, Vector3.ZERO) <= land.RADIUS and horizontal(at, center) >= 21.99,
					"Wrapping respects perimeter and leaves room to evade")
				check(not swarm._in_gap(at), "Reinforcements leave the lane clear")
	swarm.clear()
	var far = swarm.add(p + Vector3.BACK * 70., swarm.FLYER, land, true)
	far.hp -= 1.
	var wounds = far.hp
	swarm.tick(DT, land, p, game.ahead(), game.fx, Vector3.RIGHT * 8.)
	check(swarm.bugs.has(far) and far.p.x > p.x and horizontal(far.p, p) <= 32., "Wrap ahead of travel")
	check(far.hp == wounds and far.elite and is_equal_approx(far.p.y, land.ground(far.p).y + far.air),
		"Reposition a wounded elite without healing or losing altitude")
	swarm.clear()
	for i in swarm.LIMIT:
		swarm.add(p, swarm.CRAWLER, land)
	swarm.advance(75., land, p, game.ahead())
	var outer = swarm.bugs.filter(func(b): return horizontal(b.p, p) > 20.)
	check(outer.size() == 22 and swarm.spawned == swarm.LIMIT, "Full swarm reforms into a ring")


func check_ranged():
	game.start(false, 1437)
	game.deploy()
	var s = game.swarm
	var land = game.land
	var p = game.hero.position
	var terrain = land.heights.duplicate()
	land.heights.fill(0.)  # Isolate timing and aim from the random terrain.
	p.y = 0.
	for dodge in [false, true]:
		s.clear()
		game.invuln = 0.
		var hp = game.hp
		var bug = s.add(p + Vector3.FORWARD * 15., s.SPITTER, land)
		bug.wait = 0.
		var v = Vector3.RIGHT * 6.
		s.tick(DT, land, p, game.ahead(), game.fx, v)
		var aim = bug.locked
		check(bug.wind > 0. and aim.x > p.x + 6., "Lead a moving target through windup and flight")
		check(is_equal_approx(horizontal(bug.p, p), 15.), "Shooter stops in range")
		for frame in 32:
			var at = p + v * (frame + 1) * DT
			s.tick(DT, land, at, game.ahead(), game.fx, v)
			game.fx.tick(DT, land)
		check(bug.locked == aim and s.ranged.bolts.is_empty() and game.hp == hp, "Fixed, harmless tell")
		var pos = p + v * 32. * DT
		if dodge:
			v = -v
		for frame in 48:
			pos += v * DT
			s.tick(DT, land, pos, game.ahead(), game.fx, v)
			game.fx.tick(DT, land)
			if frame == 8:
				check(s.ranged.bolts.size() == 1 and game.hp == hp, "Projectile travels before impact")
		check((game.hp == hp) == dodge, "Spit connects on course and misses after a direction change")
	s.clear()
	var spitter = s.add(p + Vector3.FORWARD * 10., s.SPITTER, land)
	s.tick(DT, land, p, game.ahead(), game.fx)
	check(horizontal(spitter.p, p) > 10., "Spitter backs off at close range")
	spitter.p = p + Vector3.FORWARD * 20.
	s.tick(DT, land, p, game.ahead(), game.fx)
	check(horizontal(spitter.p, p) < 20., "Spitter approaches outside its range")
	for dodge in [false, true]:
		s.clear()
		game.invuln = 0.
		var hp = game.hp
		var bug = s.add(p + Vector3.FORWARD * 21., s.MORTAR, land)
		bug.wait = 0.
		s.tick(DT, land, p, game.ahead(), game.fx)
		var pos = p + (Vector3.RIGHT * 5. if dodge else Vector3.ZERO)
		for frame in 59:
			s.tick(DT, land, pos, game.ahead(), game.fx)
			game.fx.tick(DT, land)
		check(bug.locked == p and bug.wind > 0. and game.hp == hp, "Mortar warns on fixed ground for a second")
		s.tick(DT, land, pos, game.ahead(), game.fx)
		check(bug.wind <= 0. and (game.hp == hp) == dodge, "Only pilots still in the circle are hit")
	# Raise a wall halfway through the shot, then test a long frame in the open.
	s.clear()
	game.invuln = 0.
	var hp = game.hp
	var origin = p + Vector3.UP + Vector3.FORWARD * 15.
	var row = land.HALF + roundi((p.z - 7.) / land.STEP)
	for i in land.WIDTH:
		land.heights[row * land.WIDTH + i] = 5.
	var blocked = s.add(origin, s.SPITTER, land)
	blocked.wait = 0.
	s.tick(DT, land, p, game.ahead(), game.fx)
	check(blocked.wind == 0., "No telegraph through terrain")
	for wall in [true, false]:
		s.ranged.bolts.append(s.Ranged.Bolt.new(origin, p + Vector3.UP))
		s.ranged.tick(.8, land, p, Vector3.ZERO, game.fx)
		check(s.ranged.bolts.is_empty() and (game.hp == hp) == wall, "Sweep against terrain and pilot")
		land.heights.fill(0.)
	land.heights = terrain
	s.clear()


func check_elites():
	game.start(false, 1437)
	game.deploy()
	var s = game.swarm
	var p = game.hero.position
	s.clear()
	s.t = 89.99
	s.ambush(game.land, p, game.ahead(), s.LIMIT)
	check(s.bugs.all(func(b): return not b.elite), "No early elites")
	s.t = 90.
	var count = 0
	for i in 20:
		s.bugs.clear()
		s.ambush(game.land, p, game.ahead(), s.LIMIT)
		count += s.bugs.filter(func(b): return b.elite).size()
	var share = float(count) / (20 * s.LIMIT)
	check(share >= .05 and share <= .10, "Elite spawn share from 90 seconds")
	check(s.mix[s.SPITTER] > 0 and s.mix[s.MORTAR] > 0 and s.mix[s.CHARGER] > 0, "All five species spawn")
	s.bugs.clear()
	game.credit(6)
	var normal = s.add(p, s.SPITTER, game.land)
	var elite = s.add(p + Vector3.RIGHT * 2., s.SPITTER, game.land, true)
	check(is_equal_approx(elite.hp, normal.hp * 4.5), "Elite health multiplies the time curve")
	game.guns.hit(elite, 1., 8, true)
	check(elite.drift.is_zero_approx(), "Elite ignores blast recoil")
	game.guns.hit(elite, 9999., 8)
	game.guns.hit(elite, 9999., 8)
	game.guns.hit(normal, 9999., 8)
	check(game.field.crates.size() == 1 and game.crystals.size() == 2, "Elite drops exactly one crate plus XP")
	game.interact()
	check(game.state == game.ROLL and game.reward.source == game.Reward.ELITE, "Collect elite loot on demand")
	check(game.field.crates.is_empty() and game.bundles == 0 and game.progress == 6, "Elite roll preserves ore")
	game.time = 3.
	game.roll_tick()
	game.accept()
	game.interact()
	check(game.state == game.PLAY and not game.kit.items.is_empty(), "Claim once")
	game.field.drop_crate(p)
	game.start(false, 1437)
	check(game.field.crates.is_empty() and s.ranged.bolts.is_empty(), "Restart clears drops and hazards")


func check_dodging():
	game.start(false, 1437)
	game.deploy()
	var s = game.swarm
	s.clear()
	var hero = game.hero
	var p = hero.position
	var crawler = s.add(p + Vector3.RIGHT * 4., s.CRAWLER, game.land)
	var other = s.add(p + Vector3.LEFT * 4., s.CRAWLER, game.land)
	var charger = s.add(p + Vector3.LEFT * 12., s.CHARGER, game.land)
	game.guns.hit(crawler, 1., 8)
	game.guns.hit(other, 1., 8)
	game.guns.hit(charger, 1., 8, true)
	check(other.drift.x < 0. and charger.drift.is_zero_approx(), "Independent impulses and immune chargers")
	for frame in 20:
		s.tick(DT, game.land, p, game.ahead(), game.fx)
	var hp = crawler.hp
	game.guns.hit(crawler, 1., 8, true)
	check(crawler.drift.is_zero_approx() and crawler.hp == hp - 1., "Rapid hits damage without pinning")
	s.tick(DT, game.land, p, game.ahead(), game.fx)
	game.guns.hit(crawler, 1., 8, true)
	check(crawler.drift.length() > 15., "Full blast impulse returns after 350 ms")
	hp = game.hp
	hero.move(DT, game.land, Vector3.FORWARD, false, false, true, 0., game.fx)
	for frame in 12:
		game.hurt(10.)
		hero.move(DT, game.land, Vector3.FORWARD, false, false, false, 0., game.fx)
	check(game.hp == hp, "The first 200 ms evade damage")
	game.hurt(10.)
	check(game.hp == hp - 10. and hero.slide > 0., "Rest of slide remains fast and vulnerable")


func check_impacts():
	game.starter = 0
	game.start(false, 1437)
	game.deploy()
	game.swarm.clear()
	for key in ["Hit", "Kill", "Crit"]:
		var player = game.audio.get_node(key)
		check(player.stream.get_length() > .08, "Imported " + key + " cue")
	var p = game.hero.position
	var bug = game.swarm.add(p + Vector3.RIGHT * 4., 0, game.land)
	game.guns.hit(bug, 1., 8)
	check(bug.drift.x > bug.speed and game.hitstop == 0., "Ordinary hits recoil without freezing")
	var before = bug.p.x
	game.swarm.tick(DT, game.land, p, game.ahead(), game.fx)
	check(bug.p.x > before, "Knockback overcomes forward motion")
	game.clean = true
	game.kit.bonus[0] = {"crit": 11.}
	game.guns.hit(bug, 1., 0)
	game.guns.hit(bug, 1., 0)
	check(game.hitstop == game.CRIT_STOP and game.labels.size() == 1, "Crit stop survives hidden HUD")
	var air = game.air
	game.guns.cd[0] = 1.
	game._process(.02)
	check(game.air == air and game.elapsed == 0., "Hitstop freezes oxygen and gameplay")
	game._process(.02)
	check(is_equal_approx(game.elapsed, .04 - game.CRIT_STOP), "Only spend the frozen portion of a frame")
	var heavy = game.swarm.add(p + Vector3.LEFT * 6., 2, game.land)
	game.guns.hit(heavy, 1000., 0)
	check(game.hitstop == game.HEAVY_STOP, "Lethal charger crit gets one heavy stop")
	game.pause_match()
	game._process(.05)
	check(game.time > 0. and game.hitstop == 0., "Pause menu stays live")


func check_extraction():
	game.start(false, 1437)
	game.deploy()
	var swarm = game.swarm
	var hero = game.hero
	var pad = game.field.pad
	hero.place(game.land.ground(pad + Vector3.BACK * 5.))
	game.start_shipping()
	check(game.state == game.PLAY and swarm.warden == null, "Empty pack cannot trigger extraction")
	game.credit(6)
	game.start_shipping()
	check(game.state == game.DEPOSIT and swarm.warden == null, "Confirm before summoning")
	game.action("stay")
	check(game.state == game.PLAY and swarm.warden == null, "Cancelling keeps the arena clear")
	game.start_shipping()
	game.time = .3
	for i in swarm.LIMIT - swarm.bugs.size():
		swarm.add(game.field.START, 0, game.land)
	game.ship()
	var boss = swarm.warden
	check(game.state == game.PLAY and not game.won and game.delivered == 0, "Cargo stays at risk")
	check(swarm.guarding() and swarm.bugs.has(boss) and swarm.bugs.size() == swarm.LIMIT, "Full swarm still admits the Warden")
	check(hero.position.distance_to(boss.p) >= 10. and boss.peak > swarm.HEALTH[2], "Elite has a safe approach")
	game.start_shipping()
	check(game.state == game.PLAY and swarm.warden == boss, "No duplicate or early launch")
	swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
	swarm.advance(75., game.land, hero.position, game.ahead())
	check(swarm.bugs.size() == swarm.LIMIT and swarm.next_rush == 150., "Skip surges in a duel")
	check(swarm.bugs.all(func(b): return b == boss or horizontal(b.p, hero.position) > 69.),
		"No wraps into the duel")
	# The slam only hits when its warning completes. A jumping pilot clears it.
	boss.p = game.land.ground(hero.position + Vector3.FORWARD * 2.)
	for jump in [false, true]:
		var before = game.hp
		game.invuln = 0.
		boss.wait = 0.
		swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
		check(swarm.slam > 0. and game.hp == before, "Warden telegraphs before damage")
		var at = hero.position + (Vector3.UP * 2. if jump else Vector3.ZERO)
		for frame in 60:
			swarm.tick(DT, game.land, at, game.ahead(), game.fx)
			game.fx.tick(DT, game.land)
		var damage = 0. if jump else 24. * swarm.damage_scale(swarm.t - 5. * DT)
		check(absf(before - game.hp - damage) < .01, "Slam respects airborne evasion")
	boss.p = game.land.ground(hero.position + Vector3.FORWARD * 10.)
	boss.wait = 0.
	game.invuln = 0.
	var health = game.hp
	swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
	check(boss.wind > 0. and boss.rush.is_zero_approx(), "Charge warns before moving")
	for frame in 110:
		swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
		game.fx.tick(DT, game.land)
	var damage = swarm.CONTACT_DAMAGE[2] * swarm.damage_scale(swarm.t)
	check(absf(health - game.hp - damage) < .1, "An undodged charge connects")
	hero.place(game.field.START)
	swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
	check(swarm.bugs.has(boss), "Retreat cannot despawn the Warden")
	hero.place(pad)
	game.guns.hit(boss, 1000., 8)
	check(not swarm.guarding() and game.hitstop == game.HEAVY_STOP, "Defeat releases launch lock")
	game.start_shipping()
	check(not game.won and game.warden_reward_pending, "Launch cannot skip the Warden drop")
	game.credit(10)  # A vein also paid out on the lethal frame.
	game._process(.06)
	check(game.state == game.ROLL and game.reward.source == game.Reward.WARDEN, "Warden awards its own roll")
	check(game.reward.tier >= 3 and game.kit.ITEMS[game.reward.loot[0]][2] >= 3, "Epic or better")
	check(game.progress == 16 and game.bundles == 0, "Warden does not consume the ore bonus")
	game.time = 3.
	game.roll_tick()
	var granted = game.kit.items.duplicate()
	game.roll_tick()
	check(not granted.is_empty() and game.kit.items == granted, "Warden loot granted once")
	game.accept()
	game.resolve_rewards()
	check(game.state == game.ROLL and game.reward.source == game.Reward.ORE, "Queued ore bonus still rolls")
	check(game.progress == 6 and game.bundles == 1, "Keep leftover ore progress")
	game.time = 3.
	game.roll_tick()
	game.accept()
	game.start_shipping()
	check(game.state == game.LAUNCH and game.delivered == 16 and game.won, "Launch banks cargo once")
	game.start(false, 1437)
	check(swarm.warden == null and swarm.next_rush == 75. and game.hitstop == 0., "Fresh encounter on restart")


func check_harvest():
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	for count in 3:
		var before = game.air
		var p = field.plants[0].p + Vector3.UP
		field.harvest(p, 1.)
		field.harvest(p, 1.)
		check(is_equal_approx(game.air - before, 2. + .06 * count), "Tree payout and single use")
		check(game.toast.contains(game.kit.tree_label()), "Show fractional oxygen")
		game.kit.grant(game.kit.BIOFILTER)
	var vein = field.veins[0]
	vein.yield_ore = 6
	game.hero.place(vein.p)
	drill_frames(30)
	check(is_equal_approx(vein.progress, .5), "One second drill")
	game.hero.place(vein.p + Vector3.RIGHT * 4.7)
	drill_frames(60)
	check(field.active == null and is_equal_approx(vein.progress, .42), "Gradual drill decay")
	check(vein.mesh.position == vein.p, "Inactive crystal stops shaking")
	var other = field.veins[1]
	game.hero.place(other.p)
	drill_frames(6)
	check(is_equal_approx(other.progress, .1), "Separate drill progress on each vein")
	game.hero.place(vein.p + Vector3.UP * 5.)
	drill_frames(35)
	check(field.active == vein and vein.progress > .99, "Airborne mining resumes prior work")
	drill_frames(1)
	check(field.shards.size() == 6 and field.active == null, "Break once on completion")
	drill_frames(75)
	check(other.progress == 0., "Abandoned progress decays fully")
	game.resolve_rewards()
	check(game.ore == 6 and field.veins.size() == field.VEIN_COUNT - 1, "Leaving and jumping preserve the ore roll")
	check(game.state == game.PLAY and game.progress == 6, "Partial vein banks progress")
	game.credit(7)
	game.resolve_rewards()
	check(game.state == game.ROLL and game.bundles == 1, "Two veins trigger one bonus")
	check(game.ore == 13 and game.progress == 3, "Keep cargo and carry surplus progress")


func drill_frames(count):
	for i in count:
		game.field.tick(DT, game.hero, game.kit, i * DT, game.hero.position)
		game.fx.tick(DT, game.land)


func check_moving_harvest():
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var hero = game.hero
	for mode in ["walk", "sprint", "slide"]:
		var vein = field.veins[0]
		var start = game.land.ground(vein.p + Vector3.BACK * 5.)
		hero.place(start)
		hero.velocity = Vector3.FORWARD * hero.stride(mode != "walk", 0.)
		var before = game.ore
		for i in 90:
			var prev = hero.position
			hero.move(DT, game.land, Vector3.FORWARD, mode != "walk", false,
				mode == "slide" and i == 0, 0., game.fx)
			field.tick(DT, hero, game.kit, i * DT, prev)
			game.fx.tick(DT, game.land)
			if not vein.mesh.visible:
				if mode == "slide":
					check(hero.slide > 0. and i < 20, "Direct slide shatters before drilling")
				break
		if mode == "sprint":
			check(vein.mesh.visible and vein.progress > .5, "Sprint leaves partial progress")
		else:
			field.update_shards(1.2, hero.position)
			check(game.ore - before == vein.yield_ore, "Single payout during " + mode)
	var target = field.veins[0]
	hero.place(target.p)
	hero.slide = .4
	hero.velocity = Vector3.RIGHT * (field.SHATTER_SPEED - 1.)
	drill_frames(1)
	check(field.active == target, "Slow contact only drills")
	hero.slide = 0.
	hero.position = target.p + Vector3.UP * 2.
	hero.velocity = Vector3.RIGHT * field.SHATTER_SPEED
	hero.grounded = false
	drill_frames(1)
	check(not target.mesh.visible, "Airborne impact at exactly 18 m/s shatters ore")
	target = field.veins[0]
	hero.place(target.p)
	hero.velocity = Vector3.RIGHT * field.SHATTER_SPEED
	drill_frames(1)
	check(not target.mesh.visible, "Fast movement needs no active slide")
	target = field.veins[0]
	hero.place(target.p)
	field.tick(DT, hero, game.kit, 0., target.p + Vector3.UP * .4)
	check(not target.mesh.visible, "A fast landing still counts after vertical speed is reset")


func check_shots():
	game.starter = 0
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var target = field.veins[0]
	var core = target.p + Vector3.UP * target.height * .5
	var behind_ridge = Vector3.INF
	for p in game.land.ore_sites:
		var point = p + Vector3.UP
		if point.distance_to(core) < 100. and not game.land.clear_line(point, core):
			behind_ridge = point
			break
	check(behind_ridge.is_finite(), "Find a shot blocked by this seed's terrain")
	if not behind_ridge.is_finite():
		return
	game.guns.shot_path.emit(behind_ridge, core)
	game.guns.shot_path.emit(core + Vector3.RIGHT * 6., core + Vector3.RIGHT * 2.)
	game.swarm.clear()
	game.guns.explode(behind_ridge, 100., 1., Color.WHITE, 1)
	game.guns.explode(core + Vector3.RIGHT * 6., 3., 1., Color.WHITE, 1)
	game.guns.hit_ground.emit(core, 3.)
	check(target.mesh.visible, "Terrain, short shots and non-explosive ground hits respect the vein")
	# Collect any other deposits in the wide blast before counting this one.
	field.update_shards(1.2, game.hero.position)
	game.hero.place(game.land.ground(target.p + Vector3.BACK * 4.))
	drill_frames(1)
	check(field.active == target, "Drilling before the first shot")
	var bug = game.swarm.add(target.p + Vector3.FORWARD * 4., 0, game.land)
	game.guns.fire(0)
	game.guns.fire(0)
	check(bug.hp <= 0. and not target.mesh.visible, "Shots cross the ore and still hit the bug")
	check(field.shards.size() == target.yield_ore and field.active == null, "No double payout")
	var second = field.veins[0]
	var center = second.p + Vector3.UP * 1.5 + Vector3.RIGHT * 3.
	for i in 2:
		game.guns.explode(center, 4., 1., Color.WHITE, 1)
	check(not second.mesh.visible and field.shards.size() == target.yield_ore + second.yield_ore,
		"Explosion shatters a nearby vein once")


func check_altar():
	game.start(false, 1437)
	game.deploy()
	game.swarm.clear()
	game.credit(6)
	var field = game.field
	var altar = field.altars[0]
	game.hero.place(altar.p)
	check(field.nearby_altar(game.hero.position) == altar and not field.holdout, "Altars are opt-in")
	game.interact()
	game.interact()
	check(field.holdout == altar and game.swarm.altars == 1, "Only one activation")
	check(game.swarm.bugs.size() == 8 and game.swarm.scheduled == 0, "Holdout preserves the wave clock")
	var hp = game.hp
	game.swarm._damage(10.)
	check(is_equal_approx(hp - game.hp, 11.), "One altar adds 10 percent damage")
	for i in 8:
		game.guns.hit(game.swarm.bugs[i], 500., 8)
	game.resolve_rewards()
	check(game.state == game.PLAY and field.hold_left == 18., "Kills cannot skip the holdout")
	game.hero.place(field.altars[1].p)
	game.interact()
	field.tick(20., game.hero, game.kit, 20., game.hero.position)
	check(field.holdout == altar and not field.in_zone and field.hold_left == 18., "Leave the circle to pause")
	game.hero.place(altar.p)
	for i in 3:
		field.tick(5.99, game.hero, game.kit, 26. + i * 6., altar.p)
		game.resolve_rewards()
		check(game.state == game.PLAY and field.in_zone, "Holdout requires the full 18 seconds")
	check(game.swarm.spawned == 24 and game.swarm.scheduled == 0, "Two extra holdout waves")
	field.tick(.03, game.hero, game.kit, 38., altar.p)
	game.resolve_rewards()
	check(game.state == game.ROLL and game.reward.source == game.Reward.ALTAR, "Holdout bonus")
	check(game.reward.tier >= 2 and game.kit.ITEMS[game.reward.loot[0]][2] >= 2, "Rare or better")
	check(not altar.node.get_node("Beacon").visible and field.altars.size() == field.ALTAR_COUNT - 1, "One use per altar")
	check(game.progress == 6 and game.bundles == 0 and game.ore == 6, "Altar preserves ore progress")
	game.time = 3.
	game.roll_tick()
	game.accept()
	game.resolve_rewards()
	check(game.state == game.PLAY and not field.holdout and not game.kit.items.is_empty(), "One reward")
	game.interact()
	check(not field.holdout and game.swarm.altars == 1, "Cleared altars stay inactive")
	game.hero.place(field.altars[0].p)
	game.interact()
	hp = game.hp
	game.invuln = 0.
	game.swarm._damage(10.)
	check(is_equal_approx(hp - game.hp, 12.), "Altar risk stacks additively")
	game.start(false, 1437)
	check(not field.holdout and field.altars.size() == field.ALTAR_COUNT and game.swarm.altars == 0, "Reset holdouts and danger")


func check_finite_ore():
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var sites = field.veins.duplicate()
	var reward = 0
	for v in sites:
		reward += v.yield_ore
		field.break_vein(v, game.kit)
		field.break_vein(v, game.kit)
	field.update_shards(1.2, game.hero.position)
	check(game.ore == reward and field.veins.is_empty(), "Each site pays once")
	field.tick(360., game.hero, game.kit, 360., game.hero.position)
	for v in sites:
		game.hero.place(v.p)
		game.guns.explosion.emit(v.p + Vector3.UP, 6.)
		drill_frames(1)
		check(not v.mesh.visible and field.active == null, "A mined site stays empty")
	check(field.veins.is_empty() and field.shards.is_empty() and game.ore == reward, "No return harvest")
	var rolls = floori(float(reward) / game.kit.BONUS_COST)
	for i in rolls:
		game.resolve_rewards()
		game.time = 3.
		game.roll_tick()
		game.accept()
	check(game.bundles == rolls and game.ore == reward, "Finite ore pays all earned bonuses")
	game.start(false, 1437)
	check(field.veins.size() == field.VEIN_COUNT and game.ore == 0, "New shift restores sites")


func check_oxygen():
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var k = game.kit
	var hero = game.hero
	check(game.air == 300. and k.tree_oxygen() == 2., "Five minutes plus two seconds per tree")
	game.hp = 70.
	var damage = k.damage(game.starter)
	# Pass beside a tree. Neither endpoint is close enough on its own.
	var tree = field.plants[0].p
	hero.place(tree + Vector3(1., 0., 3.95))
	field.tick(DT, hero, k, 0., tree + Vector3(-1., 0., 3.95))
	check(game.air == 302. and field.biocount == 1, "Swept pickup banks air above starting supply")
	for v in field.plants.duplicate():
		field.harvest(v.p + Vector3.UP, 1.)
	check(game.air == 332. and game.stats.air_gained == 32., "All 16 trees extend the run once")
	check(game.hp == 70. and game.xp == 0. and game.ore == 0 and k.damage(game.starter) == damage,
		"Oxygen gives no direct healing, XP, ore or weapon damage")
	game.breathe(game.air - .25)
	k.take(k.card(12))
	k.grant(k.BOUNTY)
	k.grant(k.BATTERY)
	game.breathe(.5)
	var expected = 70. + k.regen() * .25 - game.oxygen_drain() * .25
	check(game.air == 0. and is_equal_approx(game.hp, expected), "Split the last breath from hypoxia")
	game.swarm.clear()
	var bug = game.swarm.add(hero.position + Vector3.RIGHT, 0, game.land)
	game.guns.hit(bug, 100., 0, true)
	check(game.kills == 1 and is_equal_approx(game.hp, expected), "Kills work but healing needs air")
	game.breathe(8.)
	var prior = game.hp
	var drain = game.oxygen_drain()
	game.oxygen()
	game.breathe(1.)
	check(is_equal_approx(game.hp, prior + k.regen()) and game.oxygen_drain() == 0., "Tree resumes regen")
	bug = game.swarm.add(hero.position + Vector3.RIGHT, 0, game.land)
	game.guns.hit(bug, 100., 0, true)
	check(game.hp > prior + k.regen() and game.stats.from_battery > 0., "Kill healing resumes")
	game.breathe(1.)
	check(is_equal_approx(game.oxygen_drain(), drain), "Late tree cannot reset accumulated hypoxia")
	game.start(false, 1437)
	check(game.air == 300. and game.deficit == 0. and field.biocount == 0, "New shift restores oxygen")


func check_mining_bonuses():
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var kit = game.kit
	kit.grant(kit.BONUS)
	kit.grant(kit.PERK)
	for amount in [5, 10, 10]:
		var vein = field.veins[0]
		vein.yield_ore = amount
		field.break_vein(vein, kit)
		field.update_shards(1.2, game.hero.position)
	check(game.ore == 26, "4% bonus on 25 ore makes one extra shard")
	check(is_equal_approx(game.progress, 27.04), "Progress perk only affects bonus credit")
	var next_vein = field.veins[0]
	next_vein.yield_ore = 5
	field.break_vein(next_vein, kit)
	field.update_shards(1.2, game.hero.position)
	check(is_equal_approx(field.ore_remainder, .2), "Keep partial ore for the next vein")
	game.resolve_rewards()
	check(game.bundles == 1 and is_equal_approx(game.progress, 22.24), "Surplus bonuses stay queued")
	game.start(false, 1437)
	game.deploy()
	check(game.ore == 0 and game.progress == 0. and field.ore_remainder == 0., "Clear shift balances")
	game.credit(10)
	game.resolve_rewards()
	check(game.state == game.ROLL and game.progress == 0., "A ten can still pay immediately")


func check_stacks():
	var k = game.Kit.new(6)
	for i in 3:
		k.take({"id": 6, "key": "damage", "gain": k.STEP.damage})
		k.take({"id": 6, "key": "speed", "gain": k.STEP.speed})
		for item in [k.AMMO, k.LUBE, k.TURBINE, k.CELLS, k.FRACTURE, k.BIOFILTER, k.DUPLEX, k.DRILL]:
			k.grant(item)
	check(is_equal_approx(k.drill_time(), 1. / 1.09), "Drill speed stacks from the new base time")
	check(is_equal_approx(k.damage(6), k.DMG[6] * 2.14), "Weapon, global and melee damage add")
	check(is_equal_approx(k.speed(6), 1.24), "Weapon, global and energy rate add")
	check(is_equal_approx(k.critical_power(6), k.BASE_CRIT_POWER * 3.25), "Linear crit damage")
	check(k.count(0) == 4 and k.count(6) == 1, "One extra shot per ballistic stack")
	check(is_equal_approx(k.rate(6, true), k.rate(6) * 1.6), "Overdrive multiplies upgraded rate")
	check(is_equal_approx(k.reach(6, true), k.reach(6) * 1.6), "Overdrive multiplies reach")
	check(k.tree_label() == "+2.18s O2", "Three filters add 9%")
	check(k.item_text(k.PROFIT).begins_with("+0.001%"), "Show small gains")
	k.take(k.card(11))
	k.grant(k.PLATING)
	check(is_equal_approx(k.maximum(), k.BASE_HP * 1.05), "Armor and padding use base HP")
	k.take(k.card(9))
	k.grant(k.BOOTS)
	for sprint in [false, true]:
		var base = game.hero.stride(sprint, 0.)
		check(is_equal_approx(game.hero.stride(sprint, k.boots()), base * 1.035), "Movement scales")


func check_overdrive():
	game.starter = 0
	game.start(false, 1437)
	game.deploy()
	game.swarm.clear()
	var target = game.swarm.add(game.hero.position + Vector3.RIGHT * 14., 0, game.land)
	var guns = game.guns
	guns.tick(DT)
	check(target.hp == target.peak, "Needler cannot reach before boost")
	guns.cd[0] = .15
	guns.boost()
	for i in 6:
		guns.tick(DT)
	check(target.hp < target.peak, "Overdrive extends reach and accelerates an existing cooldown")
	guns.power_time = .01
	guns.cd[0] = .2
	guns.tick(.05)
	check(is_equal_approx(guns.cd[0], .144), "Only the boosted portion of a frame gets extra rate")


func check_item_drops():
	var rares = {}
	for starter in 8:
		var k = game.Kit.new(starter, 3507 + starter)
		var tiers = {}
		for i in 100:
			rares[k.spin(2).loot[0]] = true
			var drop = k.warden_drop()
			var id = drop.loot[0]
			tiers[drop.tier] = true
			check(drop.tier >= 3 and k.ITEMS[id][2] == drop.tier, "Guaranteed Warden rarity")
			check(id != k.DUPLEX or k.has(starter, k.BALLISTIC), "Spare magazine fits loadout")
			check(id != k.ECHO or starter in k.BLAST_WEAPONS, "Echo fits loadout")
		check(tiers.has(3) and tiers.has(4), "Epic and legendary Warden drops")
	var kit = game.kit
	check(rares.size() == 3 and rares.has_all([kit.RELAY, kit.SPLITTER, kit.FISSION]),
		"Every rare changes how the weapon hits groups")


func check_rare_effects():
	game.starter = 0
	for item in [game.kit.RELAY, game.kit.SPLITTER, game.kit.FISSION, game.kit.NOVA]:
		game.start(false, 1437)
		game.deploy()
		game.swarm.clear()
		var k = game.kit
		var guns = game.guns
		var p = game.hero.position + Vector3.FORWARD * 4.
		var source = game.swarm.add(p, 0, game.land)
		for i in 4:
			game.swarm.add(p + Vector3.RIGHT * (i + 1), 0, game.land)
		k.grant(item)
		if item == k.RELAY:
			for i in 3:
				guns.hit(source, 1., 0)
			check(game.stats.hits[guns.RELAY] == 0, "Arc relay waits for hit four")
			guns.hit(source, 1., 0)
			check(game.stats.hits[guns.RELAY] == 2, "Arc relay chains twice")
		elif item == k.SPLITTER:
			guns.hit(source, 64., 0)
			check(game.stats.kills[guns.SPLITTER] == 2 and game.kills == 3, "Two nonrecursive shards")
		else:
			if item == k.NOVA:
				k.scored = 11
			else:
				for i in 3:
					k.grant(k.FISSION)
			guns.hit(source, 64., 0)
			guns.cd[0] = 1.
			guns.tick(.2)
			var id = guns.NOVA if item == k.NOVA else guns.FISSION
			check(game.stats.kills[id] == 4 and guns.delayed.is_empty(), "Blast clears the group once")


func run():
	game = load("res://scenes/Game.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.start(false, 1437)
	check_layouts()
	check_generation()
	check_terrain()
	check_rocket_discovery()
	check_momentum()
	check_jumps()
	check_opening()
	check_waves()
	check_ranged()
	check_elites()
	check_dodging()
	check_impacts()
	check_extraction()
	check_harvest()
	check_moving_harvest()
	check_shots()
	check_altar()
	check_finite_ore()
	check_oxygen()
	check_mining_bonuses()
	check_stacks()
	check_overdrive()
	check_item_drops()
	check_rare_effects()
	game.free()
	print("Balance checks finished with %d failures." % failures)
	quit(int(failures > 0))

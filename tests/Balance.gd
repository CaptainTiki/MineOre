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
		field.place(i * 7919, game.land, game.fx, height)
		check(field.veins.size() == 10 and field.plants.size() == 24, "Resource count")
		var nearby = 0
		var positions = []
		for vein in field.veins:
			rolls[vein.yield_ore] = true
			check(vein.yield_ore in range(5, 11), "Ore yield out of range")
			if horizontal(vein.p, field.START) < field.SCANNER:
				nearby += 1
			for p in positions:
				check(horizontal(vein.p, p) >= 52., "Ore spacing")
			positions.append(vein.p)
		check(nearby == 1, "Single opening vein")
		positions.append_array([field.START, field.pad])
		for tree in field.plants:
			var bounds = tree.mesh.transform * tree.mesh.get_aabb()
			var ratio = (bounds.end.y - tree.p.y) / height
			check(ratio >= 1.49999 and ratio <= 2.00001, "Crown height")
			for p in positions:
				check(horizontal(tree.p, p) >= 22., "Tree spacing")
			positions.append(tree.p)
	check(rolls.size() == 6, "Seeds cover every ore roll")


func check_terrain():
	var land = game.land
	var field = game.field
	var hero = game.hero
	# These layouts include narrow rocket clearings and a disconnected sector.
	for layout in [966518, 78900, 181456, 667740, 473425, 1437]:
		game.start(false, layout)
		check(field.veins.size() == 10 and field.plants.size() == 24, "Full resource budget")
		var distance = horizontal(field.START, field.pad)
		check(distance >= 112. and distance <= 136., "Distant rocket on a level site")
		check(land.ground(field.START) == field.START, "Flat landing")
		var eye = field.START + Vector3.UP * 3.
		check(land.clear_line(eye, field.veins[0].p + Vector3.UP * 2.), "First vein visible")
		var high = 0
		for vein in field.veins:
			high += int(vein.p.y > 7.)
			for p in vein.ring:
				check(absf(p.y - vein.p.y) < 2., "Mining ring clear of cliffs")
		check(high > 0, "Ore on higher ground")
	# Walk the near ramp on the preview map from its foot onto the cap.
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


func check_opening():
	for id in 8:
		seed(4268)
		game.starter = id
		game.start(false, 1437)
		game.deploy()
		check(game.swarm.mix == [14, 2, 0], "Opening pack includes two flyers")
		for b in game.swarm.bugs:
			check(horizontal(game.hero.position, b.p) > 8., "Leave room to move on deployment")
		var hits = ceili(game.swarm.HEALTH[0] / game.kit.damage(id))
		check(hits == 2, "Starter damage for " + game.kit.NAMES[id])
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
	swarm.clear()
	check(is_equal_approx(swarm.SPEED[1], 11.2), "Type 1 flight speed")
	var count = 0
	for wave in [[30., 8], [75., 12], [135., 16], [210., 22], [300., 30],
			[390., 40], [480., 54], [600., 64]]:
		swarm.bugs.clear()
		check(swarm.next_rush == wave[0], "Next surge time")
		swarm.advance(wave[0] - swarm.t - .01, game.land, game.hero.position, game.ahead())
		check(swarm.spawned == swarm.scheduled + count, "Surge waits for its deadline")
		swarm.advance(.02, game.land, game.hero.position, game.ahead())
		count += wave[1]
		check(swarm.spawned == swarm.scheduled + count, "Surge budget across a frame boundary")
		if wave[0] == 75.:
			check(swarm.mix[1] > 0 and swarm.mix[2] > 0, "All three types by the second surge")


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
	swarm.advance(30., game.land, hero.position, game.ahead())
	check(swarm.bugs.size() == 1 and swarm.next_rush == 75., "No surge over the duel")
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
		check(game.hp == before - (0. if jump else 24.), "Slam respects airborne evasion")
	boss.p = game.land.ground(hero.position + Vector3.FORWARD * 10.)
	boss.wait = 0.
	game.invuln = 0.
	var health = game.hp
	swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
	check(boss.wind > 0. and boss.rush.is_zero_approx(), "Charge warns before moving")
	for frame in 110:
		swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
		game.fx.tick(DT, game.land)
	check(game.hp == health - swarm.CONTACT_DAMAGE[2], "An undodged charge connects")
	hero.place(game.field.START)
	swarm.tick(DT, game.land, hero.position, game.ahead(), game.fx)
	check(swarm.bugs.has(boss), "Retreat cannot despawn the Warden")
	hero.place(pad)
	game.guns.hit(boss, 1000., 8)
	check(not swarm.guarding() and game.hitstop == game.HEAVY_STOP, "Defeat releases launch lock")
	game.start_shipping()
	check(game.state == game.LAUNCH and game.delivered == 6 and game.won, "Launch banks cargo once")
	game.start(false, 1437)
	check(swarm.warden == null and swarm.next_rush == 30. and game.hitstop == 0., "Fresh encounter on restart")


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
	check(game.ore == 6 and field.veins.size() == 9, "Leaving and jumping preserve the ore roll")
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
	hero.velocity = Vector3.RIGHT * hero.SLIDE_SPEED
	hero.grounded = false
	drill_frames(1)
	check(target.mesh.visible, "Air dash cannot shatter ore")


func check_shots():
	game.starter = 0
	game.start(false, 1437)
	game.deploy()
	var field = game.field
	var target = field.veins[0]
	var core = target.p + Vector3.UP * target.height * .5
	var behind_ridge = Vector3(core.x, core.y, -60.)
	check(not game.land.clear_line(behind_ridge, core), "Ridge between gun and first vein")
	game.guns.shot_path.emit(behind_ridge, core)
	game.guns.shot_path.emit(core + Vector3.RIGHT * 6., core + Vector3.RIGHT * 2.)
	game.swarm.clear()
	game.guns.explode(target.p + Vector3.UP, 5., 1., Color.WHITE, 1)
	check(target.mesh.visible, "Blocked shots, misses and splash leave the vein intact")
	game.hero.place(game.land.ground(target.p + Vector3.BACK * 4.))
	drill_frames(1)
	check(field.active == target, "Drilling before the first shot")
	var bug = game.swarm.add(target.p + Vector3.FORWARD * 4., 0, game.land)
	game.guns.fire(0)
	game.guns.fire(0)
	check(bug.hp <= 0. and not target.mesh.visible, "Shots cross the ore and still hit the bug")
	check(field.shards.size() == target.yield_ore and field.active == null, "No double payout")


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
	check(is_equal_approx(k.damage(6), k.DMG[6] * 1.24), "Weapon, global and melee damage add")
	check(is_equal_approx(k.speed(6), 1.24), "Weapon, global and energy rate add")
	check(is_equal_approx(k.critical_power(6), k.BASE_CRIT_POWER * 1.15), "Linear crit damage")
	check(is_equal_approx(k.count(0), 1.12), "Partial extra projectile chance")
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


func run():
	game = load("res://scenes/Game.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.start(false, 1437)
	check_layouts()
	check_terrain()
	check_momentum()
	check_opening()
	check_waves()
	check_impacts()
	check_extraction()
	check_harvest()
	check_moving_harvest()
	check_shots()
	check_mining_bonuses()
	check_stacks()
	game.free()
	print("Balance checks finished with %d failures." % failures)
	quit(int(failures > 0))

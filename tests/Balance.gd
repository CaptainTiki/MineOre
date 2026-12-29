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
	# The cliff at the center of the same ridge should block movement and rays.
	hero.place(land.ground(center + side * 32.))
	var from = hero.position + Vector3.UP * 2.
	var to = from - side * 64.
	check(not land.clear_line(from, to), "Cliff blocks targeting")
	check(land.clear_line(from, land.camera_point(from, to)), "Camera stops before the wall")
	for i in 120:
		hero.move(DT, land, -side, true, false, i == 0, 0., game.fx)
	check(hero.position.y < 5., "Sprinting and sliding cannot scale the cliff")


func check_opening():
	for id in 8:
		seed(4268)
		game.starter = id
		game.start(false, 1437)
		game.deploy()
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
	for frame in 120:
		field.tick(DT, game.hero, game.kit, frame * DT)
	check(is_equal_approx(field.progress, .4), "Five second drill")
	game.hero.place(vein.p + Vector3.RIGHT * 4.7)
	field.tick(DT, game.hero, game.kit, 2.)
	check(field.active == null and field.progress == 0., "Leaving resets the drill")
	game.hero.place(vein.p + Vector3.UP * 5.)
	for frame in 380:
		field.tick(DT, game.hero, game.kit, 2. + frame * DT)
		game.fx.tick(DT, game.land)
	game.resolve_rewards()
	check(game.ore == 6 and field.veins.size() == 9, "Leaving and jumping preserve the ore roll")
	check(game.state == game.PLAY and game.progress == 6, "Partial vein banks progress")
	game.credit(7)
	game.resolve_rewards()
	check(game.state == game.ROLL and game.bundles == 1, "Two veins trigger one bonus")
	check(game.ore == 13 and game.progress == 3, "Keep cargo and carry surplus progress")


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
		for item in [k.AMMO, k.LUBE, k.TURBINE, k.CELLS, k.FRACTURE, k.BIOFILTER, k.DUPLEX]:
			k.grant(item)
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
	check_opening()
	check_harvest()
	check_mining_bonuses()
	check_stacks()
	game.free()
	print("Balance checks finished with %d failures." % failures)
	quit(int(failures > 0))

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
	for i in 64:
		field.place(i * 7919, game.land, game.fx, height)
		check(field.veins.size() == 10 and field.plants.size() == 24, "Resource count")
		var nearby = 0
		var positions = []
		for vein in field.veins:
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
		check(game.air - before == 2. + 10. * count, "Tree payout and single use")
		game.kit.grant(game.kit.BIOFILTER)
	var vein = field.veins[0]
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
	check(game.ore == 10 and field.veins.size() == 9, "Mining and jumping")
	check(game.state == game.ROLL and game.bundles == 1, "Guaranteed first bonus")


func run():
	game = load("res://scenes/Game.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.start(false, 1437)
	check_layouts()
	check_opening()
	check_harvest()
	game.free()
	print("Balance checks finished with %d failures." % failures)
	quit(int(failures > 0))

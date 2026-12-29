extends Node3D
const Kit = preload("res://systems/Loadout.gd")
const Stats = preload("res://systems/RunStats.gd")
const AIR = 300.
const LOW_AIR = 30.
const FIRST_LEVEL_XP = 5 * preload("res://systems/Swarm.gd").XP[0]
const CRIT_STOP = .033
const HEAVY_STOP = .05
const LANDING = 3.5
const PREVIEW_SEED = 1437
const MAP_ATTEMPTS = 8
const PROFILE = "user://shift.cfg"
enum { TITLE, DROP, PLAY, PICK, ROLL, DEPOSIT, PAUSE, REPORT, LAUNCH, RECOVER, RESULT }
enum Reward { ORE, WARDEN, ALTAR, ELITE }
var state = TITLE
var report_from = PLAY
var resume_from = PLAY
var kit = Kit.new()
var stats = Stats.new()
var elapsed = 0.
var time = 0.
var air = AIR
var deficit = 0.
var hp = 120.
var invuln = 0.
var pain = 0.
var shake = 0.
var hitstop := 0.
var stop_cooldown := 0.
var pitch = -.217
var camera_distance = 0.
var yaw = 0.
var leap = false
var crouch = false
var level = 1
var xp = 0.
var needed = FIRST_LEVEL_XP
var kills = 0
var ore = 0
var progress = 0.
var bundles = 0
var best = 0
var best_kills = 0
var delivered = 0
var starter = 0
var crystals = []
var labels = []
var cards = []
var reward = {}
var stops = 0
var awarded = false
var warden_reward_pending := false
var altar_reward_pending := false
var toast = ""
var toast_time = 0.
var muted = false
var shake_on = true
var clean = false
var sensitivity = .0028
var duck = 0.
var seed_value = 0
var generation_failed := false
var dev = false
var won = false
var result = ""
var closing = false
var qa = false
var next_draft = 0.
var ready_hint = false
@onready var land = $Terrain
@onready var hero = $Pilot
@onready var cam = $Camera
@onready var fx = $Effects
@onready var swarm = $Swarm
@onready var guns = $Arsenal
@onready var field = $Field
@onready var hud = $Overlay/Hud
@onready var report = $Overlay/Report
@onready var music = $Music
@onready var fanfare = $LevelUp
@onready var audio = $Audio


func _ready():
	qa = OS.get_cmdline_user_args().has("qa-profile")
	if not qa:
		var cfg = ConfigFile.new()
		if cfg.load(PROFILE) == OK:
			best = int(cfg.get_value("records", "ore", 0))
			best_kills = int(cfg.get_value("records", "kills", 0))
	guns.killed.connect(on_kill)
	guns.impact.connect(mark_hit)
	guns.hit_ground.connect(field.harvest)
	guns.shot_path.connect(func(a, b): field.shatter_on_path(a, b, kit))
	guns.explosion.connect(func(p, radius): field.shatter_on_path(p, p, kit, radius))
	guns.shock.connect(kick)
	guns.cue.connect(audio.cue)
	swarm.contact.connect(hurt)
	swarm.surge.connect(surge)
	swarm.ground_slam.connect(_slam_feedback)
	swarm.cue.connect(audio.cue)
	field.reinforcements.connect(_reinforce)
	field.altar_cleared.connect(func(): altar_reward_pending = true)
	field.ore_collected.connect(credit)
	field.tree_harvested.connect(oxygen)
	field.cue.connect(audio.cue)
	field.drill_stopped.connect(audio.stop_drill)
	field.discovered.connect(found)
	hud.game = self
	report.game = self
	music.stream.loop = true
	get_tree().auto_accept_quit = false
	if DisplayServer.get_name() != "headless":
		music.play()
	home()


func save_records():
	if qa or dev:
		return
	best = maxi(best, delivered)
	best_kills = maxi(best_kills, kills)
	var cfg = ConfigFile.new()
	cfg.set_value("records", "ore", best)
	cfg.set_value("records", "kills", best_kills)
	cfg.save(PROFILE)


func close_game():
	if closing:
		return
	closing = true
	music.stop()
	fanfare.stop()
	audio.mute(true)
	await get_tree().create_timer(.16).timeout
	get_tree().quit()


func _exit_tree():
	music.stop()
	fanfare.stop()


func enter(next: int):
	state = next
	if state != PLAY:
		hitstop = 0.
	time = 0.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if state == PLAY else Input.MOUSE_MODE_VISIBLE
	audio.pause_drill(state != PLAY)
	hud.buttons.clear()
	hud.queue_redraw()
	report.visible = state == REPORT
	if report.visible:
		report.queue_redraw()


func home():
	clean = false
	dev = false
	field.clear()
	audio.stop_drill()
	fanfare.stop()
	fx.clear()
	swarm.clear()
	guns.reset(self)
	land.build(0, PREVIEW_SEED)
	hero.show()
	hero.body.get_node("LifePack").show()
	hero.place(field.START)
	hero.fit({starter: 1})
	enter(TITLE)
	lobby()


func tall():
	var dims = get_viewport().get_visible_rect().size
	return dims.y > dims.x


func lobby():
	hero.rotation.y = 2.64 + sin(time * .37) * .1
	hero.body.position.y = sin(time * 1.45) * .016
	cam.fov = 59.
	cam.rotation = Vector3(.055, .58, 0)
	cam.position = (
		hero.position
		+ cam.basis.z * (4.32 if tall() else 3.73)
		+ Vector3.UP * 1.27
		- cam.basis.x * (0. if tall() else 1.52)
	)


func generate_shift(requested_seed: int) -> bool:
	# Finish the ground and its walkable grid before choosing any sites.
	# If the connected area is too small, discard that whole layout.
	for attempt in MAP_ATTEMPTS:
		seed_value = requested_seed + attempt
		land.build(0, seed_value)
		if field.place(seed_value, land, fx, hero.standing_height()):
			return true
	return false


func start(lab := false, custom_seed := -1):
	var requested_seed = custom_seed if custom_seed >= 0 else randi_range(10, 999999)
	generation_failed = not generate_shift(requested_seed)
	if generation_failed:
		push_error("No safe MineOre layout for seed %d" % requested_seed)
		home()
		return
	dev = lab
	kit = Kit.new(starter, seed_value + 2171)
	stats = Stats.new()
	clean = false
	elapsed = 0.
	hp = kit.maximum()
	air = AIR
	deficit = 0.
	invuln = 0.
	pain = 0.
	shake = 0.
	stop_cooldown = 0.
	yaw = 0.
	pitch = -.217
	crouch = false
	leap = false
	level = 1
	xp = 0.
	needed = FIRST_LEVEL_XP
	next_draft = 0.
	ore = 0
	progress = 0.
	delivered = 0
	bundles = 0
	warden_reward_pending = false
	altar_reward_pending = false
	kills = 0
	ready_hint = false
	toast_time = 0.
	won = false
	result = ""
	crystals.clear()
	labels.clear()
	reward = {}
	cards = []
	duck = 0.
	fanfare.stop()
	audio.stop_drill()
	swarm.clear()
	guns.reset(self)
	fx.clear()
	hero.place(field.START)
	hero.body.get_node("LifePack").show()
	hero.hide()
	hero.fit(kit.weapons)
	enter(DROP)
	field.fall(0., hero, cam)
	audio.cue("Jet", .97)


func deploy():
	field.pod.hide()
	hero.show()
	swarm.opening(land, hero.position)
	fx.clear()
	swarm.render(cam)
	enter(PLAY)
	view(0.)
	pop(
		"LAB MODE    /    ESC for test keys" if dev else "Mine gold crystals. Find the freight rocket.",
		4.
	)


func ahead():
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


func view(dt):
	var base_fov := 76. if tall() else 67.
	var widen := clampf((hero.horizontal_speed() - hero.WALK) * .5, 0., 11.)
	if guns.power_time > 0.:
		widen = maxf(widen, 6.)
	cam.fov = lerpf(cam.fov, base_fov + widen, 1. - exp(-dt * 9.) if dt > 0. else 1.)
	cam.rotation = Vector3(
		pitch, yaw, clampf(-hero.velocity.dot(ahead().cross(Vector3.UP)) * .0019, -.04, .04)
	)
	var anchor = hero.position + Vector3.UP * 2.57
	var offset = cam.basis.z * (7.1 if tall() else 6.45)
	if shake > 0.:
		shake = maxf(0., shake - dt * .86)
		offset += Vector3(randf_range(-.28, .28), randf_range(-.28, .28), 0.) * shake
	# Retract immediately at a cliff and ease back out once it clears.
	var safe = land.camera_point(anchor, anchor + offset)
	var distance = anchor.distance_to(safe)
	camera_distance = minf(distance, camera_distance + 16. * dt) if dt > 0. else distance
	cam.position = anchor.move_toward(safe, camera_distance)


func kick(force):
	if shake_on:
		shake = maxf(shake, force)


func pop(s, duration = 2.1):
	toast = s
	toast_time = duration


func found():
	pop("FREIGHT ROCKET    /    Location saved", 3.)
	audio.cue("Receipt")


func surge(n):
	pop("RING    /    %d closing in. Follow the arrow." % n, 3.)
	audio.cue("Hurt", .65)


func _reinforce(count: int):
	swarm.ambush(land, hero.position, ahead(), count)


func _slam_feedback():
	audio.cue("Blast", .68)
	kick(.11)


func credit(n):
	ore += n
	progress = snappedf(progress + kit.bonus_progress(n), .000001)


func oxygen():
	# Bank every second, even at the start. A late pickup pauses hypoxia
	# without erasing the time already spent out of air.
	var seconds = kit.tree_oxygen()
	air += seconds
	stats.air_gained += seconds
	audio.cue("Pickup", 1.12)
	pop("BIOMASS    /    " + kit.tree_label(), 1.45)


func heal(amount):
	if amount > 0. and air <= 0.:
		return
	var before = hp
	hp = minf(kit.maximum(), hp + amount)
	stats.restored += maxf(0., hp - before)
	stats.received += maxf(0., before - maxf(0., hp))


func oxygen_drain():
	return (.85 + pow(deficit / 39., 1.36)) if air <= 0. else 0.


func breathe(dt):
	var supplied = minf(air, dt)
	if supplied > 0.:
		heal(kit.regen() * supplied)
	air -= supplied
	if air < .000001:
		air = 0.
	stats.air_spent += supplied
	if supplied > 0. and air <= 0.:
		pop("O2 EMPTY    /    Healing paused. Find a tree or extract.", 3.)
	var shortage = dt - supplied
	if shortage > 0.:
		deficit += shortage
		heal(-oxygen_drain() * shortage)


func hurt(n):
	if invuln > 0. or hero.dodging() or hp <= 0.:
		return
	hp -= n
	stats.received += minf(n, hp + n)
	invuln = .65
	pain = .41
	kick(.19)
	audio.cue("Hurt")


func on_kill(b, explosive):
	kills += 1
	if b.kind == swarm.CHARGER:
		_hitstop(HEAVY_STOP)
		kick(.14)
	if b == swarm.warden:
		warden_reward_pending = true
		pop("WARDEN DOWN    /    Bonus drop", 3.)
		fx.pulse(b.center(), Color("ffc751"), 7.)
		audio.cue("Receipt", .85)
	elif b.elite:
		field.drop_crate(b.p)
		audio.cue("Receipt", 1.25)
	if not hero.grounded:
		stats.air_kills += 1
	if explosive:
		stats.blasts += 1
		var was = hp
		heal(kit.BASE_HP * kit.effect(kit.BATTERY))
		stats.from_battery += hp - was
	heal(kit.BASE_HP * kit.effect(kit.BOUNTY))
	crystals.append([b.center(), swarm.XP[b.kind], 0.])
	if crystals.size() > 490:
		crystals.pop_front()


func _hitstop(duration: float):
	# A volley gets one stop. The heaviest impact wins without stacking time.
	if hitstop > 0. or stop_cooldown <= 0. or duration == HEAVY_STOP:
		hitstop = maxf(hitstop, duration)
		stop_cooldown = .18


func mark_hit(p, n, crit, lethal):
	audio.impact(crit, lethal)
	if crit:
		_hitstop(CRIT_STOP)
		kick(.055)
	if clean:
		return
	if labels.size() > 45:
		labels.pop_front()
	var amount = String.num(n, 2) if n < 1. else str(roundi(n))
	labels.append([p + Vector3.UP * .52, amount, .61, crit])


func collect(dt):
	var p = hero.position + Vector3.UP
	var r = kit.pickup()
	for i in range(crystals.size() - 1, -1, -1):
		var c = crystals[i]
		c[2] += dt
		var d = c[0].distance_to(p)
		if d < r:
			c[0] = c[0].move_toward(p, (16. + minf(1., c[2]) * 24.) * dt)
		else:
			c[0].y = land.floor_at(c[0].x, c[0].z) + .59 + .14 * sin(elapsed * 5. + i)
		if d < 1.1 or c[2] > 95.:
			if d < 1.1:
				stats.xp_earned += c[1]
				stats.crystals += 1
				xp += c[1]
				audio.cue("Pickup", 1.16)
			crystals.remove_at(i)
		else:
			fx.orb(c[0], Color("67ddff"), .3)
	for i in range(labels.size() - 1, -1, -1):
		labels[i][2] -= dt
		labels[i][0].y += dt * 1.63
		if labels[i][2] <= 0.:
			labels.remove_at(i)


func resolve_rewards():
	if state != PLAY:
		return
	if warden_reward_pending:
		# Let the finishing hit land, then reveal the guaranteed drop first.
		if hitstop <= 0.:
			warden_reward_pending = false
			begin_roll(-1, Reward.WARDEN)
	elif altar_reward_pending:
		altar_reward_pending = false
		begin_roll(maxi(2, kit.rarity()), Reward.ALTAR)
	elif progress >= kit.BONUS_COST:
		if not field.shards.is_empty():
			return
		progress -= kit.BONUS_COST
		begin_roll()
	elif xp >= needed and elapsed >= next_draft:
		xp -= needed
		level += 1
		needed = 15. + level * 6. + floorf(pow(level, 1.25) * 1.18)
		cards = kit.draft()
		enter(PICK)
		play_sting()


func play_sting():
	if not muted and DisplayServer.get_name() != "headless":
		duck = 1.5
		music.volume_db = -16.
		fanfare.play()


func take(index):
	if state != PICK or time < .36 or index < 0 or index >= 3:
		return
	var c = cards[index]
	var before = kit.maximum()
	var jets_before = kit.jet_count()
	kit.take(c)
	hero.jets += kit.jet_count() - jets_before
	hp += kit.maximum() - before
	if c.new:
		hero.fit(kit.weapons)
	next_draft = elapsed + 2.7
	var message = kit.NAMES[c.id].to_upper() + "    /    RANK %d" % kit.rank(c.id)
	if kit.jet_count() > jets_before:
		message += "    /    +1 AIR JUMP"
	fx.flash(hero.position, Color("ffca53"), 3.)
	fx.burst(hero.position + Vector3.UP, Color("ffe891"), 22, 4.)
	pop(message)
	invuln = maxf(.59, invuln)
	enter(PLAY)


func begin_roll(tier := -1, source := Reward.ORE):
	reward = kit.warden_drop() if source == Reward.WARDEN else kit.spin(tier)
	reward.source = source
	stops = 0
	awarded = false
	if source == Reward.ORE:
		bundles += 1
	enter(ROLL)


func stop_time(index):
	return .28 + index * .16 + (.23 if index == 4 and reward.tier >= 3 else 0.)


func roll_tick():
	while stops < 5 and time >= stop_time(stops):
		audio.cue("Latch", .82 + stops * .14)
		stops += 1
	if stops == 5 and not awarded:
		awarded = true
		var max_before = kit.maximum()
		for id in reward.loot:
			kit.grant(id)
		hp += kit.maximum() - max_before
		if reward.tier >= 3:
			play_sting()
		else:
			audio.cue("Receipt", .9 + reward.tier * .14)


func accept():
	if not awarded or time < stop_time(4) + .27:
		return
	invuln = maxf(invuln, .59)
	fx.pulse(hero.position + Vector3.UP, Color(kit.TINT[reward.tier]), 4.)
	pop(kit.ITEMS[reward.loot[0]][0].to_upper() + "    /    EQUIPPED")
	enter(PLAY)


func interact():
	if state != PLAY or warden_reward_pending or altar_reward_pending:
		return
	if field.claim_crate(hero.position):
		begin_roll(-1, Reward.ELITE)
	elif field.near_pad(hero.position):
		start_shipping()
	elif not swarm.guarding() and field.use_altar(hero.position):
		swarm.altars += 1
		_reinforce(8)
		pop("Hold the ring for a rare or better drop.", 2.)
		audio.cue("Drop", 1.2)


func start_shipping():
	if state != PLAY or warden_reward_pending or not field.near_pad(hero.position):
		return
	if swarm.guarding():
		pop("LAUNCH LOCKED    /    Defeat the Freight Warden")
		return
	if ore < 1:
		pop("EMPTY PACK    /    Mine at least one vein.")
		return
	if progress >= kit.BONUS_COST or not field.shards.is_empty() or altar_reward_pending:
		return
	if swarm.warden == null:
		enter(DEPOSIT)
	else:
		_launch()


func ship():
	if state != DEPOSIT or time < .2 or ore <= 0 or not field.near_pad(hero.position):
		return
	swarm.summon_warden(land, field.pad, hero.position, ahead(), fx)
	swarm.render(cam)
	enter(PLAY)
	toast_time = 0.
	audio.cue("Drop", .78)
	kick(.16)


func _launch():
	delivered = ore
	won = true
	result = "CARGO DELIVERED"
	prepare_scene()
	enter(LAUNCH)
	audio.cue("Jet", .74)
	field.launch(0., hero, cam)
	save_records()


func prepare_scene():
	labels.clear()
	fx.clear()
	audio.stop_drill()
	for m in swarm.groups:
		m.visible_instance_count = 0
	guns.saws.visible_instance_count = 0
	hero.fit({})
	hero.place(land.ground(hero.position))


func die():
	won = false
	result = "HYPOXIA" if air <= 0. else "SUIT BREACHED"
	hp = 0.
	prepare_scene()
	enter(RECOVER)
	audio.cue("Jet", 1.37)
	field.recover(0., hero, cam)
	save_records()


func step(dt):
	elapsed += dt
	invuln -= dt
	pain = maxf(pain - dt, 0.)
	toast_time -= dt
	var move = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var keys = Vector2(
		int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))
	)
	move = (move + keys).limit_length()
	var dir = Vector3(move.x, 0., move.y).rotated(Vector3.UP, yaw)
	var previous = hero.position
	var sliding = hero.slide > 0.
	hero.move(dt, land, dir, Input.is_key_pressed(KEY_SHIFT), leap, crouch, kit.boots(), fx, kit.jet_count())
	stats.distance += previous.distance_to(hero.position)
	if hero.slide > 0. and not sliding:
		stats.slide_count += 1
	leap = false
	crouch = false
	var velocity = (hero.position - previous) / dt if dt > 0. else Vector3.ZERO
	swarm.tick(dt, land, hero.position, ahead(), fx, velocity)
	if hp <= 0.:
		die()
		return
	guns.tick(dt)
	field.tick(dt, hero, kit, elapsed, previous)
	collect(dt)
	breathe(dt)
	fx.tick(dt, land)
	swarm.render(cam)
	view(dt)
	if hp <= 0.:
		die()
		return
	if not ready_hint and elapsed > 48. and not field.found:
		pop("Survey complete    /    Rocket bearing online", 3.)
		ready_hint = true
	resolve_rewards()


func _process(dt):
	if closing:
		return
	dt = minf(dt, .06667)
	audio.tick(dt)
	if duck > 0. and not muted:
		duck = maxf(0., duck - dt)
		music.volume_db = lerpf(-5., -16., smoothstep(0., .63, duck))
	# Only suspend simulation. Menus, input and audio keep running, and a
	# partially frozen frame spends its remaining time on gameplay.
	if state == PLAY:
		stop_cooldown = maxf(0., stop_cooldown - dt)
		var frozen := minf(dt, hitstop)
		hitstop -= frozen
		dt -= frozen
		if warden_reward_pending and hitstop <= 0.:
			resolve_rewards()
			return
		if dt <= 0.:
			return
	time += dt
	match state:
		TITLE:
			lobby()
		DROP:
			field.fall(time, hero, cam)
			fx.tick(dt, land)
			if time >= LANDING:
				deploy()
		PLAY:
			step(dt)
		ROLL:
			roll_tick()
		RECOVER:
			field.recover(time, hero, cam)
			fx.tick(dt, land)
			if time >= 4.51:
				enter(RESULT)
		LAUNCH:
			field.launch(time, hero, cam)
			fx.tick(dt, land)
			if time >= 4.1:
				enter(RESULT)
	hud.queue_redraw()


var menu_timer = 0.
var report_timer = 0.


func pause_match():
	resume_from = state
	menu_timer = time
	enter(PAUSE)


func toggle_report():
	if state == REPORT:
		enter(report_from)
		time = report_timer
	elif state in [PLAY, PICK, ROLL, DEPOSIT, PAUSE, RESULT]:
		report_from = state
		report_timer = time
		enter(REPORT)


func action(id):
	match id:
		"play":
			start(false)
		"lab":
			start(true)
		"home":
			home()
		"quit":
			close_game()
		"next":
			starter = (starter + 1) % 8
			hero.fit({starter: 1})
		"previous":
			starter = posmod(starter - 1, 8)
			hero.fit({starter: 1})
		"retry":
			start(dev)
		"stats":
			toggle_report()
		"resume":
			enter(resume_from)
			time = menu_timer
		"1", "2", "3":
			take(int(id) - 1)
		"spin":
			accept()
		"ship":
			ship()
		"stay":
			enter(PLAY)
		"skip":
			skip_scene()


func skip_scene():
	if state == DROP:
		deploy()
	elif state in [LAUNCH, RECOVER]:
		enter(RESULT)


func _input(e):
	if not is_node_ready() or closing:
		return
	if e is InputEventMouseMotion and state == PLAY:
		yaw -= e.screen_relative.x * sensitivity
		pitch = clampf(pitch - e.screen_relative.y * sensitivity, -1.09, .4)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if state == PLAY:
			guns.boost()
		elif state == REPORT:
			toggle_report()
		else:
			action(hud.action(e.position))
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k = e.keycode
	if k == KEY_TAB:
		toggle_report()
		return
	if k == KEY_F11:
		var w = get_window()
		w.mode = Window.MODE_FULLSCREEN if w.mode == Window.MODE_WINDOWED else Window.MODE_WINDOWED
	if k == KEY_F2:
		var w = get_window()
		w.mode = Window.MODE_WINDOWED
		w.size = Vector2i(1280, 720) if tall() else Vector2i(540, 960)
		w.move_to_center()
	if k == KEY_M:
		muted = not muted
		audio.mute(muted)
		if muted:
			fanfare.stop()
		music.volume_db = -80. if muted else -5.
	if k == KEY_H:
		shake_on = not shake_on
	match state:
		TITLE:
			match k:
				KEY_SPACE, KEY_ENTER:
					start()
				KEY_LEFT, KEY_A:
					action("previous")
				KEY_RIGHT, KEY_D:
					action("next")
				KEY_C:
					start(true)
				KEY_ESCAPE:
					close_game()
		DROP, LAUNCH, RECOVER:
			if k in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
				skip_scene()
		PLAY:
			match k:
				KEY_SPACE:
					leap = true
				KEY_CTRL:
					crouch = true
				KEY_Q:
					guns.boost()
				KEY_E:
					interact()
				KEY_ESCAPE, KEY_P:
					pause_match()
				KEY_F1:
					clean = not clean
			if dev:
				match k:
					KEY_F3:
						swarm.t += 60.
						elapsed += 60.
						swarm.scheduled = swarm.due(swarm.t)
						for second in 60:
							breathe(1.)
							if hp <= 0.:
								die()
								break
					KEY_F4:
						credit(kit.BONUS_COST)
					KEY_F5:
						xp += needed
						next_draft = 0.
					KEY_F6:
						begin_roll(4)
					KEY_F7:
						hero.place(field.pad + Vector3.BACK * 5.)
					KEY_F8:
						die()
		PICK:
			if k in [KEY_1, KEY_2, KEY_3]:
				take(k - KEY_1)
			elif k == KEY_ESCAPE:
				pause_match()
		ROLL:
			if k in [KEY_ENTER, KEY_SPACE, KEY_E]:
				accept()
			elif k == KEY_ESCAPE:
				pause_match()
		DEPOSIT:
			if k in [KEY_E, KEY_ENTER]:
				ship()
			elif k == KEY_ESCAPE:
				enter(PLAY)
		PAUSE:
			if k in [KEY_P, KEY_ENTER, KEY_ESCAPE]:
				action("resume")
			if k in [KEY_MINUS, KEY_EQUAL]:
				sensitivity = clampf(sensitivity + (.0004 if k == KEY_EQUAL else -.0004), .0008, .01)
		REPORT:
			if k == KEY_ESCAPE:
				toggle_report()
		RESULT:
			if k in [KEY_ENTER, KEY_R]:
				start(dev)
			elif k == KEY_ESCAPE:
				home()


func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		close_game()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == PLAY:
		pause_match()

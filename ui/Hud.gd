extends "res://ui/Canvas.gd"


func _draw():
	if not game or not layout():
		return
	match game.state:
		game.TITLE:
			front()
		game.DROP, game.LAUNCH, game.RECOVER:
			cinema()
		game.PLAY:
			if not game.clean:
				flight()
		game.PICK:
			draft()
		game.ROLL:
			terminal()
		game.PAUSE:
			pause_page()
		game.DEPOSIT:
			deposit()
		game.RESULT:
			summary()


func front():
	var x = (w - 525.) * .5 if tall else maxf(65., w * .075)
	var y = h * .08 if tall else h * .116
	if not tall:
		for i in 90:
			var step = w * .009
			box(i * step, 0, step + .6, h, Color(INK, .91 * (1. - smoothstep(10., 89., i))))
	else:
		box(0, 0, w, h * .32, Color(INK, .62))
		box(0, h * .563, w, h * .437, Color(INK, .65))
	emblem(x + 4, y, GOLD)
	word("MINEORE INDUSTRIES   /   FIRST SHIFT", x + 65, y - 1, 16, GOLD, TYPE)
	word("MINEORE", x - 4, y + 115, 147, PAPER, TITLE)
	word("PROBLEMS", x - 4, y + 218, 147, GOLD, TITLE)
	var subtitle = "%d minutes of oxygen. Make it their problem." % (game.AIR / 60.)
	if game.generation_failed:
		subtitle = "No safe landing. Deploy again for a new map."
	word(subtitle, x + 2, y + 264, 21, PAPER)
	var a = h * .583 if tall else y + 309.
	var span = 492.
	backing(x, a, span, 139)
	word("ISSUED WEAPON      %02d / 08" % (game.starter + 1), x + 20, a + 28, 15, SUB, TYPE)
	icon(game.starter, x + 15, a + 38, 118)
	word(game.kit.NAMES[game.starter].to_upper(), x + 149, a + 72, 40, PAPER, TITLE)
	word(
		game.kit.TAGS[game.starter] + "   /   " + game.kit.AIM[game.starter],
		x + 149,
		a + 98,
		15,
		Color(game.kit.COLORS[game.starter]),
		TYPE
	)
	word(game.kit.DESC[game.starter], x + 149, a + 121, 15, SUB)
	for i in 2:
		var id = ["previous", "next"][i]
		var r = Rect2(x + 385 + 53 * i, a, 52, 44)
		buttons[id] = r
		draw_rect(r, GOLD if r.has_point(pointer) else Color("26324a"))
		word(
			"<" if i == 0 else ">",
			r.position.x + 26,
			a + 30,
			23,
			INK if r.has_point(pointer) else PAPER,
			TYPE,
			1
		)
	button("play", x, a + 151, span, 64, "Deploy", "ENTER", true)
	button("lab", x, a + 225, span, 51, "Test range", "C")
	word(
		"A / D   WEAPON     M   SOUND " + ("OFF" if game.muted else "ON") + "     ESC   QUIT",
		x,
		a + 314,
		16,
		SUB,
		TYPE
	)
	if tall:
		word("BEST DELIVERY    %d ORE" % game.best, x, h - 55, 19, GOLD, TYPE)
	else:
		backing(w - 329, h - 90, 298, 58)
		word("BEST DELIVERY", w - 308, h - 57, 16, SUB, TYPE)
		word("%d ORE" % game.best, w - 51, h - 52, 26, GOLD, TITLE, 2)


func cinema():
	var t = game.time
	var title = "GLASS PRAIRIE"
	var subtitle = "MINEORE    /    SURFACE DEPLOYMENT"
	if game.state == game.RECOVER:
		subtitle = "AUTOMATED LOSS PREVENTION"
		title = "LOCATING ASSETS" if t < 1.5 else ("RELEASING STRAPS" if t < 2.43 else "BACKPACK SECURED")
	if game.state == game.LAUNCH:
		subtitle = "MANIFEST   /   %d ORE" % game.delivered
		title = "TRANSFER COMPLETE" if t < 1.3 else "CARGO IN TRANSIT"
	box(0, 0, w, 53, INK)
	box(0, h - 114, w, 114, INK)
	mid(subtitle, h - 79, 16, GOLD, TYPE)
	mid(title, h - 22, 54, PAPER, TITLE)
	buttons["skip"] = Rect2(w - 213, 0, 213, 53)
	var hint = GOLD if buttons["skip"].has_point(pointer) else SUB
	word("SPACE    SKIP", w - 32, 33, 16, hint, TYPE, 2)
	emblem(28, 37, GOLD, .73)
	word("MINEORE", 78, 35, 17, GOLD, TYPE)


func blip(offset):
	var right = game.ahead().cross(Vector3.UP)
	return Vector2(offset.dot(right), -offset.dot(game.ahead()))


func radar(x, y):
	var g = game
	var r = 92. if not tall else 84.
	var p = Vector2(x, y)
	draw_circle(p, r + 5, Color(INK, .88))
	draw_arc(p, r, 0, TAU, 72, SUB, 1.45, true)
	draw_arc(p, r * .5, 0, TAU, 56, LINE, 1., true)
	for i in 12:
		var d = Vector2.from_angle(i * TAU / 12.)
		draw_line(p + d * (r - 6), p + d * r, SUB, 1.8)
	var pos = g.hero.position
	var factor = r / g.field.SCANNER
	for group in [g.crystals, g.field.plants, g.field.veins, g.swarm.bugs]:
		if group.is_empty():
			continue
		var type = 0
		if is_same(group, g.field.plants):
			type = 1
		if is_same(group, g.field.veins):
			type = 2
		if is_same(group, g.swarm.bugs):
			type = 3
		for e in group:
			if type == 3 and e.hp <= 0.:
				continue
			var q = blip((e[0] if type == 0 else e.p) - pos) * factor
			if q.length() > r - 3:
				continue
			var b = p + q
			match type:
				0:
					draw_circle(b, 1.6, BLUE)
				1:
					paint_cross(b, 6.5 if g.air <= g.LOW_AIR else 4.6, ICE)
				2:
					glyph(0, b, 6., GOLD)
				3:
					if e == g.swarm.warden:
						draw_circle(b, 10., INK)
						draw_arc(b, 9., 0., TAU, 24, PAPER, 2., true)
						glyph(0, b, 7., GOLD)
					elif e.kind == g.swarm.CHARGER:
						draw_rect(Rect2(b - Vector2(4, 4), Vector2(8, 8)), RED)
					elif e.kind == g.swarm.SPITTER:
						draw_line(b + Vector2(-4, 3), b + Vector2(4, -3), RED, 3.)
					elif e.kind == g.swarm.MORTAR:
						draw_arc(b, 4., 0., TAU, 14, RED, 2., true)
					else:
						draw_circle(b, 3.2 if e.kind == g.swarm.FLYER else 2.55, Color("ff6e5f"))
					if e.elite:
						draw_arc(b, 6., 0., TAU, 16, PAPER, 1.6, true)
					if e.wind > 0. and e.kind == g.swarm.SPITTER:
						draw_line(b, p + (blip(e.locked - pos) * factor).limit_length(r), PAPER, 1.6)
					if e.wind > 0. and e.kind == g.swarm.MORTAR:
						var target = p + blip(e.locked - pos) * factor
						draw_arc(target, g.swarm.ranged.BLAST_RADIUS * factor, 0., TAU, 20, PAPER, 2.)
	for chest in g.field.crates:
		var q = blip(chest.position - pos) * factor
		if q.length() < r - 6:
			draw_rect(Rect2(p + q - Vector2(5, 4), Vector2(10, 8)), INK)
			draw_rect(Rect2(p + q - Vector2(5, 4), Vector2(10, 8)), GOLD, false, 2.)
	for altar in g.field.altars:
		var offset = blip(altar.p - pos) * factor
		if altar == g.field.holdout:
			offset = offset.limit_length(r - 9.)
			draw_arc(p + offset, 9., 0., TAU, 18, PAPER, 2.)
		if offset.length() <= r - 7:
			var center = p + offset
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -7), center + Vector2(7, 5), center + Vector2(-7, 5)
			]), g.field.ALTAR_COLOR)
			draw_circle(center, 2., INK)
	if g.field.found:
		var pad = p + (blip(g.field.pad - pos) * factor).limit_length(r - 9.)
		draw_circle(pad, 10, ICE)
		word("R", pad.x, pad.y + 6, 16, INK, BOLD, 1)
	draw_colored_polygon(
		PackedVector2Array(
			[p + Vector2(0, -11), p + Vector2(-7, 7), p + Vector2(0, 4), p + Vector2(7, 7)]
		),
		PAPER
	)
	if g.swarm.t < g.swarm.gap_until:
		var goal = g.swarm.ring_center + g.swarm.gap_dir * g.swarm.RING_RADIUS
		var dir = blip(goal - pos).normalized()
		if (goal - pos).dot(g.swarm.gap_dir) > 0.:
			var point = p + dir * (r - 10.)
			var side = dir.orthogonal() * 10.
			var arrow = PackedVector2Array([point - dir * 13. - side, point, point - dir * 13. + side])
			draw_polyline(arrow, INK, 9., true)
			draw_polyline(arrow, PAPER, 5., true)


func world_mark(at, name_text, c, offset = 0.):
	if game.cam.is_position_behind(at) or not game.land.clear_line(game.cam.position, at):
		return
	var p = screen(at)
	var sw = name_text.length() * 9 + 16
	var margin = maxf(68., sw * .5 + 4.)
	if p.x < margin or p.x > w - margin or p.y < 88 or p.y > h - 150:
		return
	backing(p.x - sw * .5, p.y - 20 + offset, sw, 27)
	word(name_text, p.x, p.y + offset, 15, c, TYPE, 1)


func warden_bar(y):
	var swarm = game.swarm
	var boss = swarm.warden
	var x = w * .5 - 178.
	var hint = "DEFEAT THE WARDEN TO LAUNCH"
	var ink = GOLD
	if not swarm.in_duel(game.hero.position):
		hint = "RETURN TO THE ROCKET"
	elif swarm.slam > 0.:
		hint = "SLAM    /    JUMP NOW" if swarm.slam < .5 else "SLAM CHARGING"
		ink = PAPER
	elif boss.wind > 0.:
		hint = "CHARGE    /    DODGE SIDEWAYS"
		ink = PAPER
	backing(x - 14, y, 384, 80)
	word("FREIGHT WARDEN", x, y + 24, 23, PAPER, TITLE)
	word("%d / %d" % [ceili(boss.hp), ceili(boss.peak)], x + 356, y + 23, 16, GOLD, TYPE, 2)
	bar(x, y + 34, 356, 9, boss.hp / boss.peak, GOLD)
	mid(hint, y + 66, 16, ink, TYPE)


func flight():
	var g = game
	var k = g.kit
	if g.pain > 0.:
		for i in 14:
			var alpha = g.pain * .5 * (1. - i / 14.)
			for q in [i * 4, w - i * 4 - 4]:
				box(q, 0, 4, h, Color(RED, alpha))
	for tag in g.labels:
		if g.cam.is_position_behind(tag[0]):
			continue
		var p = screen(tag[0])
		var sz = 32 if tag[3] else 20
		word(tag[1], p.x + 1, p.y + 2, sz, INK, TITLE, 1)
		word(tag[1], p.x, p.y, sz, GOLD if tag[3] else PAPER, TITLE, 1)
	var guarding = g.swarm.guarding()
	if guarding:
		var boss = g.swarm.warden
		world_mark(boss.p + Vector3.UP * 3.9, "WARDEN", GOLD)
	for v in g.field.veins:
		var r = g.hero.position.distance_to(v.p)
		if r < 27. and v != g.field.active:
			var label = ("MESA ORE" if v.mesa else "ORE") + "  %dm" % ceili(r)
			if v.progress > 0.:
				label += "  %d%%" % clampi(roundi(v.progress * 100.), 1, 99)
			world_mark(v.p + Vector3.UP * (v.height + .6), label, GOLD)
	var reveal = g.field.SCANNER if g.air <= g.LOW_AIR else 20.
	var nearby_loot = g.field.nearby_crate(g.hero.position)
	if not nearby_loot:
		var closest = null
		var nearest := 24.
		for chest in g.field.crates:
			var distance = g.hero.position.distance_to(chest.position)
			if distance < nearest and not g.cam.is_position_behind(chest.position):
				var marker = chest.position + Vector3.UP * 1.6
				if g.land.clear_line(g.cam.position, marker):
					closest = marker
					nearest = distance
		if closest != null:
			world_mark(closest, "LOOT  %dm" % ceili(nearest), GOLD)
	for altar in g.field.altars:
		var distance = g.hero.position.distance_to(altar.p)
		if distance < 35.:
			world_mark(altar.p + Vector3.UP * 4.2, "ALTAR  %dm" % ceili(distance), g.field.ALTAR_COLOR)
	for v in g.field.plants:
		var distance = g.hero.position.distance_to(v.p)
		if distance < reveal:
			# Let the label come down the trunk when the crown is above the camera.
			var label_height = minf(v.height + .4, 3.5 + distance * .32)
			world_mark(v.p + Vector3.UP * label_height, k.tree_label(), ICE)
	if g.field.found:
		var d = g.field.pad - g.hero.position
		if d.length() > g.field.DEPOSIT_RANGE:
			var at = g.field.pad + Vector3.UP * 9.
			var where = screen(at) if not g.cam.is_position_behind(at) else Vector2(-100, -100)
			if where.x < 110 or where.x > w - 110 or where.y < 120 or where.y > h - 180:
				var side = blip(d).x > 0.
				where = Vector2(w - 101 if side else 101, h * .45)
				var s = "ROCKET %dm" % ceili(d.length())
				backing(where.x - 85, where.y - 21, 170, 30)
				word(s + "  >" if side else "<  " + s, where.x, where.y, 17, ICE, TYPE, 1)
			else:
				world_mark(at, "ROCKET  %dm" % ceili(d.length()), ICE)
	radar(w - 128, 124)
	backing(26, 26, 271, 100)
	var air_color = RED if g.air <= g.LOW_AIR else BLUE
	box(26, 26, 5, 100, air_color)
	word(timer(g.air), 45, 82, 56, PAPER, TITLE)
	if g.air <= 0.:
		word("O2 EMPTY", 176, 63, 17, RED, TYPE)
		word("-%.1f HP/s" % g.oxygen_drain(), 176, 88, 17, PAPER, TYPE)
	else:
		word("LOW O2" if g.air <= g.LOW_AIR else "O2", 176, 63, 17, air_color, TYPE)
		word("T+ " + timer(floor(g.elapsed)), 176, 88, 17, SUB, TYPE)
	bar(46, 102, 230, 6, g.air / g.AIR, air_color)
	backing(26, 134, 271, 78)
	glyph(0, Vector2(53, 162), 11, GOLD)
	word("%d ORE" % g.ore, 74, 173, 32, GOLD, TITLE)
	if g.field.veins.is_empty() and g.field.shards.is_empty():
		word("ALL MINED", 277, 170, 16, GOLD, TYPE, 2)
	else:
		var credit = String.num(g.progress, 2).trim_suffix(".0")
		word("%s / %d" % [credit, k.BONUS_COST], 277, 170, 16, SUB, TYPE, 2)
	bar(46, 189, 230, 7, g.progress / k.BONUS_COST, GOLD)
	if g.swarm.altars:
		backing(26, 220, 271, 33)
		word("ENEMY DAMAGE  +%d%%" % roundi(g.swarm.altars * g.swarm.ALTAR_PENALTY * 100.),
			45, 242, 17, g.field.ALTAR_COLOR, TYPE)
	elif g.dev:
		word("TEST RANGE", 45, 240, 17, GOLD, TYPE)
	if not tall:
		backing(26, h - 163, 271, 42)
		word("[TAB]  SHIFT REPORT", 45, h - 136, 16, SUB, TYPE)
	var top = 246 if tall else 45
	if tall and (g.swarm.altars or g.dev):
		top += 38
	var width = 355.
	var left = (w - width) * .5
	backing(left - 14, top - 20, width + 28, 58)
	word("LV %02d" % g.level, left, top + 9, 27, GOLD, TITLE)
	word("%d KILLS" % g.kills, left + width, top + 6, 17, PAPER, TYPE, 2)
	bar(left, top + 21, width, 7, g.xp / g.needed, Color("5ce2ff"))
	var notice_y = top + 54
	if guarding:
		warden_bar(notice_y)
		notice_y += 90
	if g.field.holdout:
		var hint = "HOLD THE RING" if g.field.in_zone else "RETURN TO ALTAR"
		var remaining = g.field.hold_left
		backing(left - 14, notice_y, width + 28, 46)
		mid("%s    /    %.1f s" % [hint, remaining], notice_y + 22, 17, PAPER, TYPE)
		bar(left, notice_y + 31, width, 6, 1. - remaining / g.field.HOLD_TIME, g.field.ALTAR_COLOR)
		notice_y += 51
	if g.toast_time > 0.:
		var sw = minf(w - 28, g.toast.length() * 10. + 46)
		backing(w * .5 - sw * .5, notice_y, sw, 36)
		mid(g.toast, notice_y + 24, 17, PAPER, TYPE)
	var until_rush = g.swarm.next_rush - g.swarm.t
	if until_rush < 10. and not g.swarm.in_duel(g.hero.position):
		mid("SWARM   /   %d s" % ceili(until_rush), notice_y + 67, 29, RED, TITLE)
	if nearby_loot:
		backing(w * .5 - 157, h * .63, 314, 52)
		mid("[E]   OPEN ELITE CRATE", h * .63 + 34, 23, GOLD)
	elif g.field.active:
		var mining_y = h * .72 if tall else h - 185.
		var progress = g.field.active.progress
		backing(w * .5 - 150, mining_y, 300, 62)
		mid("MINING   /   %d%%" % mini(99, roundi(100 * progress)), mining_y + 25, 17, GOLD, TYPE)
		bar(w * .5 - 128, mining_y + 39, 256, 7, progress, GOLD)
	elif g.field.near_pad(g.hero.position) and not guarding and not g.warden_reward_pending:
		backing(w * .5 - 208, h * .63, 416, 56)
		var prompt = "[E]   START EXTRACTION" if g.ore else "EMPTY PACK    /    FIND ORE"
		if g.swarm.warden != null:
			prompt = "[E]   LAUNCH WITH %d ORE" % g.ore
		mid(prompt, h * .63 + 36, 24, ICE)
	elif not g.field.holdout and not guarding and g.field.nearby_altar(g.hero.position):
		backing(w * .5 - 254, h * .63, 508, 74)
		mid("[E]   HOLD FOR %d s    /    RARE+ LOOT" % g.field.HOLD_TIME,
			h * .63 + 30, 23, g.field.ALTAR_COLOR)
		mid("+%d%% enemy damage for the rest of the shift" % roundi(g.swarm.ALTAR_PENALTY * 100.),
			h * .63 + 56, 17, PAPER)
	elif g.elapsed < 13 and not guarding:
		backing(w * .5 - 279, h - 194, 558, 48)
		mid("Cross gold rings to drill. Pass near trees for O2.", h - 163, 17, PAPER)
	var y = h - 101.
	backing(26, y, 271, 74)
	word("+  %d / %d HP" % [ceili(g.hp), ceili(k.maximum())], 45, y + 33, 22)
	var jets = k.jet_count() if g.hero.grounded else g.hero.jets
	word("JET %d/%d" % [jets, k.jet_count()], 278, y + 32, 15, BLUE, TYPE, 2)
	bar(45, y + 48, 231, 9, g.hp / k.maximum(), ICE if g.hp > k.maximum() * .24 else RED)
	backing(w - 298, y, 272, 74)
	var active = g.guns.power_time
	var wait = g.guns.recovery
	var text = (
		"OVERDRIVE"
		if wait <= 0.
		else ("%.1fx   %.1fs" % [k.OVERDRIVE, active] if active > 0. else "CHARGE   %ds" % ceili(wait))
	)
	word(text, w - 277, y + 34, 24, GOLD, TITLE)
	word("Q", w - 49, y + 33, 17, SUB, TYPE, 2)
	bar(w - 277, y + 48, 231, 8, active / 3.8 if active > 0. else 1. - wait / 13., GOLD)
	if not tall:
		for row in 2:
			var group = k.weapons if row == 0 else k.mods
			for i in 3:
				var xx = w * .5 - 270 + i * 182
				var yy = y + row * 39
				backing(xx, yy, 177, 35)
				if i >= group.size():
					word("-", xx + 86, yy + 23, 16, SUB, TYPE, 1)
					continue
				var id = group.keys()[i]
				box(xx, yy, 3, 35, Color(k.COLORS[id]))
				word(k.NAMES[id], xx + 12, yy + 23, 16, PAPER)
				word(str(group[id]), xx + 161, yy + 23, 16, Color(k.COLORS[id]), TYPE, 2)


func level_burst(t: float, anchor: Vector2, header_y: float):
	var hero = screen(game.hero.position + Vector3.UP * 1.2)
	var power = 1. - smoothstep(.12, .73, t)
	var rise = smoothstep(.095, .40, t)
	var origin = hero.lerp(anchor, rise)
	var radiance = clampf(t * 7., 0., 1.)
	var span = minf(w, h)
	if power > 0.:
		for j in 3:
			var v = clampf((t - .045 * j) / .58, 0., 1.)
			if v > 0. and v < 1.:
				draw_arc(
					hero,
					span * (.05 + .57 * (1. - pow(1. - v, 3.))),
					0.,
					TAU,
					84,
					Color(BLUE if j == 1 else GOLD, (1. - v) * .86),
					3. + power * 5.,
					true
				)
		for j in 34:
			var angle = TAU * j / 34. + t * .21
			var dir = Vector2.from_angle(angle)
			var r = span * (.13 + .46 * radiance + .19 * sin(j * 2.65))
			var off = dir.orthogonal() * (1. + 12. * absf(cos(j * 1.3)))
			var points = PackedVector2Array(
				[origin + dir * 24., origin + dir * r - off, origin + dir * r + off]
			)
			draw_colored_polygon(points, Color(GOLD, (.09 if j % 3 else .29) * power))
	if t < 2.05:
		for j in 82:
			var angle = j * 2.39996
			var travel = minf(1., t * (1.8 + .52 * cos(j * 1.4)))
			var r = span * (.22 + .52 * absf(sin(j * .73))) * (1. - pow(1. - travel, 3.))
			var p = hero + Vector2.from_angle(angle) * r
			p.y += (t * t * 126. - t * 184.) - 42.
			var dir = Vector2.from_angle(angle + t * 4.)
			var k = 1.6 + 2.5 * absf(sin(j * .932))
			var color = [PAPER, GOLD, BLUE, GOLD][j % 4]
			draw_line(
				p - dir * k, p + dir * k, Color(color, 1. - smoothstep(.71, 2.05, t)), k * .98, true
			)
			if j % 5 == 0:
				draw_line(
					p - dir.orthogonal() * k * 2.,
					p + dir.orthogonal() * k * 2.,
					Color(PAPER, power),
					2.,
					true
				)
	var y = lerpf(h * .49, header_y, rise)
	var big = 106 + roundi((1. - rise) * (52. if tall else 93.))
	var color = GOLD.lerp(PAPER, power * .68)
	var half = TITLE.get_string_size("LEVEL UP", HORIZONTAL_ALIGNMENT_LEFT, -1, big).x * .5
	if not tall or t > .3:
		for k in [-1, 1]:
			var x = w * .5 + k * (half + 54. - power * 27.)
			for j in 3:
				var q = Vector2(x + k * j * 20., y - big * .35)
				var a = Vector2(-k * 15., 19.)
				draw_polyline(
					PackedVector2Array([q + a, q, q + Vector2(a.x, -a.y)]),
					Color(GOLD, .94 - j * .21),
					7.,
					true
				)
	mid("LEVEL UP", y + 8., big, INK, TITLE)
	mid("LEVEL UP", y, big, color, TITLE)
	if rise > .2:
		var txt = "LV %02d    >    LV %02d" % [game.level - 1, game.level]
		mid(txt, y - 96., 21, Color(PAPER, rise), TYPE)


func draft():
	var g = game
	var k = g.kit
	var t = g.time
	var top = h * .5 - (397 if tall else 146)
	box(0, 0, w, h, Color(INK, .24 + .6 * smoothstep(.03, .43, t)))
	level_burst(t, Vector2(w * .5, top - 110), top - 54)
	var cw = 622. if tall else 374.
	var ch = 236. if tall else 388.
	for i in 3:
		var c = g.cards[i]
		var id = c.id
		var delay = .177 + i * .047
		if t < delay:
			continue
		var u = clampf((t - delay) / .21, 0., 1.)
		var x = (w - cw) * .5 if tall else w * .5 - cw * .5 + (i - 1) * (cw + 17)
		var y = top + i * (ch + 15) if tall else top
		if g.shake_on:
			y += 80. * pow(1. - u, 3) - 8. * sin(u * PI)
		var r = Rect2(x, y, cw, ch)
		buttons[str(i + 1)] = r
		var accent = Color(k.COLORS[id]) if c.new else Color(k.TINT[c.tier])
		var over = r.has_point(pointer)
		draw_rect(r, Color("242b44") if over else PANEL)
		draw_rect(r, accent if over else LINE, false, 3.)
		box(x, y, cw, 6, accent)
		box(x + 22, y + 22, 36, 36, accent)
		word(i + 1, x + 40, y + 49, 22, INK, BOLD, 1)
		var group = "WEAPON" if id < 8 else "GEAR"
		word(
			("NEW" if c.new else k.TIER[c.tier]) + "   /   " + group,
			x + cw - 21,
			y + 47,
			16,
			accent,
			TYPE,
			2
		)
		if tall:
			icon(id, x + cw - 176, y + 69, 146)
		else:
			icon(id, x + cw * .5 - 81, y + 64, 162)
		var ty = y + (102 if tall else 229)
		word(k.NAMES[id].to_upper(), x + 22, ty, 39, PAPER, TITLE)
		var info = k.TAGS[id] + "   /   " + k.AIM[id] if id < 8 else "Suit module"
		word(info, x + 23, ty + 29, 15, SUB, TYPE)
		word(k.DESC[id] if c.new and id < 8 else k.text(c), x + 22, ty + 69, 17 if c.new else 21, accent)
		word(
			"INSTALL" if c.new else "RANK %d   >   %d" % [k.rank(id), k.rank(id) + 1],
			x + 22,
			y + ch - 22,
			16,
			accent,
			TYPE
		)
	if t > .35:
		mid(
			"WEAPONS %d/3     GEAR %d/3     [TAB] STATS" % [k.weapons.size(), k.mods.size()],
			top + (789 if tall else 432),
			18,
			PAPER,
			TYPE
		)


func terminal():
	var g = game
	var k = g.kit
	var item = g.reward
	var t = g.time
	var done = g.awarded
	var age = maxf(0., t - g.stop_time(4))
	var jackpot = item.tier == 4
	var tint = Color(k.TINT[item.tier]) if done else GOLD
	var yy = h * .5 - (325. if jackpot and done else 272.)
	var span = 626. if tall else 760.
	var x = (w - span) * .5
	box(0, 0, w, h, Color(INK, .83))
	if done:
		for i in 72 if jackpot else 24:
			var d = Vector2.from_angle(i * 2.4)
			var q = Vector2(w * .5, yy + 219) + d * (175 + age * (100. + absf(sin(i * 3.2)) * 370.))
			q.y += age * age * 135.
			draw_line(q, q + d * 21., tint, 5.)
	var caption = "MINEORE     /     PRODUCTIVITY BONUS   %02d" % g.bundles
	if item.source == g.Reward.WARDEN:
		caption = "FREIGHT WARDEN    /    BONUS DROP"
	elif item.source == g.Reward.ALTAR:
		caption = "ALTAR    /    HOLDOUT CLEARED"
	elif item.source == g.Reward.ELITE:
		caption = "ELITE    /    SUPPLY CRATE"
	mid(caption, yy, 17, GOLD, TYPE)
	mid(
		("JACKPOT!" if jackpot and item.source != g.Reward.WARDEN else k.TIER[item.tier]) if done else "PROCESSING",
		yy + 85, 86, tint, TITLE
	)
	box(x, yy + 122, span, 189, Color("202a44"))
	box(x, yy + 122, span, 5, tint)
	var rw = (span - 44.) / 5.
	for i in 5:
		var a = x + 22 + rw * i
		var p = Vector2(a + rw * .5, yy + 206.)
		var delta = t - g.stop_time(i)
		var locked = delta >= 0.
		box(a + 4, yy + 144, rw - 8, 125, INK)
		var symbol = item.reels[i] if locked else (int(t * 15) + i) % 6
		var c = [GOLD, RED, BLUE, Color("dd8aff"), ICE, Color("ff85cc")][symbol]
		if not locked:
			for j in 3:
				var q = p + Vector2(0, fposmod(t * 830. + j * 38. + i * 25., 110.) - 55.)
				glyph((symbol + j) % 6, q, 15., Color(c, .62))
		else:
			glyph(symbol, p, 36. + 16. * maxf(0., 1. - delta * 7.), c)
			draw_rect(Rect2(a + 4, yy + 144, rw - 8, 125), tint if done else LINE, false, 2.)
	box(x + span * .18, yy + 288, span * .64, 14, INK)
	if not done:
		return
	var list = item.loot
	var drop = 1. - pow(1. - minf(1., age * 4.5), 3.)
	var y = yy + 319. - 32. * (1. - drop) + sin(drop * PI) * 9.
	if jackpot:
		for i in list.size():
			var row = y + i * 43
			if age < i * .061:
				continue
			var loot = k.ITEMS[list[i]]
			box(x + 12, row, span - 24, 40, Color("152035"))
			word(loot[0], x + 26, row + 26, 17, Color(k.TINT[loot[2]]))
			word(k.item_text(list[i]), x + span - 25, row + 25, 15, PAPER, BOLD, 2)
		y += 234
	else:
		var entry = k.ITEMS[list[0]]
		box(x + 21, y, span - 42, 118, PANEL)
		mid(entry[0].to_upper(), y + 52, 46, tint, TITLE)
		mid(k.item_text(list[0]), y + 89, 19, PAPER)
		y += 139
	if age >= .27:
		var label = ["Back to work", "Claim Warden loot", "Claim altar loot", "Claim elite loot"][item.source]
		button("spin", w * .5 - 188, y, 376, 56, label, "SPACE", true)
		mid("ORE RETAINED     /     %d IN PACK" % g.ore, y + 89, 16, SUB, TYPE)


func pause_page():
	var g = game
	box(0, 0, w, h, Color(INK, .9))
	var x = w * .5 - 312
	var y = h * .5 - 323
	header("MINEORE     /     " + ("TEST RANGE" if g.dev else "FIELD MANUAL"), "SHIFT PAUSED", y + 8)
	var rows = [
		["WASD  /  MOUSE", "Move and look. Guns fire automatically."],
		["SHIFT  /  CTRL", "Sprint or slide. Dodge for the first 0.2s."],
		["SPACE  /  SPACE", "Jump and jet jump"],
		["LMB  /  Q", "Overdrive grants %.1fx fire rate and reach" % g.kit.OVERDRIVE],
		["E", "Open elite crates, use altars or extract"],
		["F1  /  F2  /  F11", "HUD, portrait and fullscreen"],
		["M  /  H", "Sound and screen shake"],
		["-  /  =", "Mouse sensitivity  %d%%" % roundi(g.sensitivity / .0028 * 100)]
	]
	if g.dev:
		rows.append_array(
			[
				["F3  /  F4  /  F5", "+60 s, ore bonus, level-up"],
				["F6  /  F7  /  F8", "Jackpot, pad teleport, death"]
			]
		)
	else:
		rows.append_array(
			[
				["GOLD DIAMOND", "Drill, shoot, blast or hit ore at %d+ m/s." % g.field.SHATTER_SPEED],
				["ORE VEINS", "%d sites, %d–%d ore each. Mine each site once." % [
					g.field.VEIN_COUNT, g.field.MIN_ORE, g.field.MAX_ORE]],
				["CYAN CROSS", "Pass within %dm of a tree for %s." % [g.field.TREE_REACH, g.kit.tree_label()]],
				["TRIANGLE", "Hold for %ds. Rare+ loot, +10%% enemy damage." % g.field.HOLD_TIME],
				["ROCKET", "Clear sight within %dm saves its location." % g.field.SCANNER],
				["EMPTY TANK", "HP drains and healing stops until refilled."]
			]
		)
	for i in rows.size():
		var at = y + 133 + i * (39 if g.dev else 27)
		word(rows[i][0], x, at, 16, BLUE, TYPE)
		word(rows[i][1], x + 211, at, 18, PAPER)
	button("resume", x, y + 518, 624, 54, "Resume", "ESC", true)
	button("stats", x, y + 582, 303, 54, "Shift report", "TAB")
	button("home", x + 318, y + 582, 306, 54, "Abandon run")


func deposit():
	box(0, 0, w, h, Color(INK, .86))
	var y = h * .5 - 180
	header("OUTBOUND FREIGHT   /   %d ORE IN PACK" % game.ore, "EXTRACT?", y)
	mid("Defeat the Freight Warden, then return here to launch.", y + 139, 22)
	mid("Guaranteed epic or legendary drop", y + 179, 18, GOLD, TYPE)
	button("ship", w * .5 - 229, y + 226, 458, 61, "Challenge the Warden", "E", true)
	var stay = "Stay on site" if game.field.veins.is_empty() else "Keep mining"
	button("stay", w * .5 - 229, y + 298, 458, 57, stay, "ESC")


func summary():
	var g = game
	box(0, 0, w, h, Color(INK, .83))
	var y = h * .5 - 324
	var x = w * .5 - 290
	var caption = "CARGO DELIVERED" if g.won else "EMPLOYEE LOST"
	header("MINEORE    /    " + ("TEST RANGE" if g.dev else "END OF SHIFT"), caption, y + 16)
	mid(
		(
			"Thank you for choosing to remain on site."
			if g.won
			else "Your backpack has been safely recovered."
		),
		y + 143,
		22,
		SUB
	)
	var rows = [
		["Ore collected", g.ore],
		["Ore delivered", g.delivered],
		["Bonuses", g.bundles],
		["Bugs eliminated", g.kills],
		["Level", g.level],
		["Time on site", timer(floor(g.elapsed))],
		["Departure", "FREIGHT ONLY" if g.won else g.result]
	]
	for i in rows.size():
		word(rows[i][0], x, y + 201 + i * 41, 21)
		word(rows[i][1], x + 580, y + 201 + i * 41, 21, GOLD, TYPE, 2)
		box(x, y + 213 + i * 41, 580, 1, LINE)
	button("retry", x, y + 496, 580, 60, "One more shift", "R", true)
	button("stats", x, y + 569, 274, 51, "Shift report", "TAB")
	button("home", x + 290, y + 569, 290, 51, "Title screen", "ESC")

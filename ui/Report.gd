extends "res://ui/Canvas.gd"


# One page only. All values refer to the paused frame.
func _draw():
	if not game or not layout():
		return
	var g = game
	var k = g.kit
	var x = w * .5 - (322 if tall else 586)
	var span = 644. if tall else 1172.
	var top = h * .5 - (553. if tall else 351.)
	var st = g.stats
	box(0, 0, w, h, Color(INK, .93))
	emblem(x, top + 21, GOLD)
	word(
		"MINEORE    /    %s    /    SEED %06d" % [
			"FINAL" if g.report_from == g.RESULT else "PAUSED", g.seed_value],
		x + 60,
		top + 19,
		16,
		GOLD,
		TYPE
	)
	word("SHIFT REPORT", x, top + 82, 64, PAPER, TITLE)
	word("LV %02d   /   %d KILLS" % [g.level, g.kills], x + span, top + 55, 20, BLUE, TYPE, 2)
	word("%d ORE    %s O2" % [g.ore, timer(g.air)], x + span, top + 82, 18, GOLD, TYPE, 2)
	var y = top + 121
	word("WEAPONS", x, y, 16, SUB, TYPE)
	word("DAMAGE     RATE/S     REACH    CRIT", x + (638 if tall else 648), y, 16, SUB, TYPE, 2)
	for i in 3:
		var at = y + 13 + i * 75
		var sw = span if tall else 663
		box(x, at, sw, 68, PANEL)
		if i >= k.weapons.size():
			word("OPEN SLOT", x + 20, at + 41, 16, LINE, TYPE)
			continue
		var id = k.weapons.keys()[i]
		var over = g.guns.power_time > 0.
		icon(id, x + 7, at + 7, 75)
		word(
			k.NAMES[id].to_upper() + "   R" + str(k.rank(id)),
			x + 92,
			at + 29,
			25,
			Color(k.COLORS[id]),
			TITLE
		)
		word(k.TAGS[id] + " / " + k.AIM[id], x + 93, at + 52, 14, SUB, TYPE)
		var values = [
			String.num(k.damage(id), 1),
			String.num(k.rate(id, over), 2),
			String.num(k.reach(id, over), 1) + "m",
			"%.2f%%" % (100 * k.critical(id))
		]
		for j in 4:
			word(values[j], x + 367 + j * 87, at + 40, 17, PAPER, TYPE, 1)
	var a = x if tall else x + 702
	var sy = y + 259 if tall else y
	var right = x + span
	word("GEAR", a, sy, 16, SUB, TYPE)
	for i in 3:
		var at = sy + 13 + 47 * i
		if i >= k.mods.size():
			word("OPEN SLOT", a, at + 29, 16, LINE, TYPE)
			continue
		var id = k.mods.keys()[i]
		var val = k.value(id)
		var unit = ["range & size", "move & jump", "fire rate", "max HP", "base HP/s", "XP radius"][id - 8]
		var detail = k.percent(val) + " " + unit
		if id == k.JET_BOOTS:
			detail += " / %d jet%s" % [k.jet_count(), "s" if k.jet_count() != 1 else ""]
		icon(id, a, at + 2, 49)
		word(k.NAMES[id] + "  R" + str(k.rank(id)), a + 56, at + 30, 18, Color(k.COLORS[id]))
		word(detail, right, at + 30, 17, PAPER, TYPE, 2)
	var recovery = "REGEN  %.2f/s" % k.regen() if g.air > 0. else "O2 DRAIN  -%.2f HP/s" % g.oxygen_drain()
	word(
		"HP  %d / %d     %s" % [ceili(g.hp), ceili(k.maximum()), recovery],
		a,
		sy + 190,
		17,
		ICE,
		TYPE
	)
	word(
		"RUN  %.1f m/s    XP  %d / %d" % [g.hero.stride(true, k.boots()), int(g.xp), ceili(g.needed)],
		a,
		sy + 223,
		17,
		ICE,
		TYPE
	)
	var row = sy + 267
	box(x, row - 19, span, 1, LINE)
	word("PASSIVES  /  %d ORE ROLLS" % g.bundles, x, row + 9, 16, SUB, TYPE)
	var supply = "%d VEINS LEFT  /  %d TREES +%ss O2" % [
		g.field.veins.size(), g.field.biocount, String.num(st.air_gained, 2).trim_suffix(".0")]
	word(supply, x + 642, row + 9, 16, GOLD, TYPE, 2)
	if k.items.is_empty():
		word(
			"Mine %d more ore to earn a passive." % k.ore_to_bonus(g.progress),
			x,
			row + 54,
			19,
			PAPER
		)
	var idx = 0
	for id in k.items:
		var v = k.ITEMS[id]
		var col = idx % 3
		var px = x + col * (650. / 3.)
		var py = row + 49 + int(idx / 3) * 26
		word(v[0], px, py, 16, Color(k.TINT[v[2]]))
		word("x%d" % k.items[id], px + 198, py, 15, PAPER, TYPE, 2)
		idx += 1
	var dy = row + 246 if tall else row
	word("DAMAGE DEALT", a, dy + 9, 16, SUB, TYPE)
	word("%d TOTAL" % roundi(st.total), right, dy + 9, 16, GOLD, TYPE, 2)
	var list = st.ranking()
	var foot = top + (1085 if tall else 676)
	var spacing = minf(32., (foot - dy - 66.) / maxi(1, list.size() - 1))
	for i in list.size():
		var id = list[i]
		var name_text = k.NAMES[id] if id < 8 else g.guns.PROC[id - 8]
		var py = dy + 43 + i * spacing
		word(name_text, a, py, 18, PAPER)
		word("%d    %5.1f%%" % [roundi(st.damage[id]), st.share(id) * 100], right, py, 17, BLUE, TYPE, 2)
	word(
		"AVG DPS  %d    /    CRITS  %d" % [roundi(st.total / maxf(.001, g.elapsed)), st.total_crits],
		x,
		foot,
		16,
		SUB,
		TYPE
	)
	word("TAB    BACK", right, foot, 17, GOLD, TYPE, 2)
	if not tall:
		word(
			(
				"PICKUP %.1fm    /    DRILL %.2fs    /    DAMAGE +%.1f%%"
				% [k.pickup(), k.drill_time(), (k.power() - 1.) * 100.]
			),
			w * .5,
			foot,
			16,
			SUB,
			TYPE,
			1
		)

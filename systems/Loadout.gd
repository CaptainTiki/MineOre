extends RefCounted

# Ranks count choices. Each repeat adds only the stat printed on its card.
enum { BALLISTIC = 1, MELEE = 2, ENERGY = 4, EXPLOSIVE = 8 }
const NAMES = [
	"Needler",
	"Hellfire",
	"Fork lightning",
	"Sun lance",
	"Aftershock",
	"Mass driver",
	"Plasma cutter",
	"Excavator",
	"Widefield",
	"Jet boots",
	"Reactor",
	"Carapace",
	"Spore graft",
	"Vacuum"
]
const FAMILY = [
	BALLISTIC, EXPLOSIVE, ENERGY, ENERGY, MELEE | EXPLOSIVE, BALLISTIC | ENERGY, MELEE | ENERGY, MELEE
]
const TAGS = [
	"Ballistic",
	"Explosive",
	"Energy",
	"Energy",
	"Melee + Explosive",
	"Ballistic + Energy",
	"Melee + Energy",
	"Melee"
]
const AIM = ["Nearest", "Nearest", "Nearest", "Nearest", "Self", "Nearest", "Nearest", "Orbit"]
const DESC = [
	"Fires darts at nearby targets.",
	"Fires two homing rockets.",
	"Chains through four bugs.",
	"Calls down an orbital beam.",
	"Slams the ground around you.",
	"Pierces bugs in a line.",
	"Sweeps an arc at the closest bug.",
	"Spins two saws on cutting beams.",
	"Extends range and blast radius.",
	"Run faster and jump higher.",
	"Speeds up every weapon.",
	"Raises your maximum HP.",
	"Regenerates health every second.",
	"Pulls XP from farther away."
]
const COLORS = [
	"91faff",
	"ff964d",
	"66bcff",
	"ff78cd",
	"82ffb7",
	"ffd363",
	"63ffd7",
	"ff853a",
	"ffcc65",
	"63e3fd",
	"ffe074",
	"cfa0ff",
	"9fff82",
	"8deeff"
]
const TIER = ["COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY"]
const TINT = ["dfe9fb", "7cf4ad", "5abaff", "ee86ff", "ffc74e"]
const MULT = [1., 1.1, 1.25, 1.5, 2.]
# Two ordinary hits against an opening crawler. Coverage and cadence
# distinguish the starters before damage, crits and extra projectiles stack.
const DMG = [16., 17., 17., 25., 21., 23., 19., 18.]
const REACH = [11., 18., 12., 24., 6.4, 23., 7.6, 4.3]
const AREA = [.13, 4.53, 5.55, 5.9, 6.4, .67, 1.21, 1.12]
const DELAY = [.315, 1.32, .83, 1.13, .83, .49, .57, 1.15]
const COUNT = [1, 2, 4, 1, 1, 1, 1, 2]
const GEAR_KEYS = ["field", "boots", "speed", "armor", "regen", "pickup"]
const STEP = {
	"damage": .32,
	"speed": .18,
	"range": .17,
	"crit": .045,
	"power": .36,
	"size": .16,
	"count": 1.,
	"field": .15,
	"boots": 1.2,
	"armor": 35.,
	"regen": .9,
	"pickup": 4.
}
const LABEL = {
	"damage": "Damage",
	"speed": "Fire rate",
	"range": "Range",
	"crit": "Crit chance",
	"power": "Crit damage",
	"size": "Size",
	"count": "Projectiles",
	"field": "Range and size",
	"boots": "Move speed",
	"armor": "Max health",
	"regen": "HP regen",
	"pickup": "XP radius"
}
# Item indices stay separate from equipment and never use a slot.
enum {
	AMMO,
	BOOTS,
	DRILL,
	PLATING,
	SHAFT,
	CELLS,
	LUBE,
	BLAST,
	BONUS,
	PROFIT,
	FISSION,
	BATTERY,
	ECHO,
	DUPLEX,
	TURBINE,
	PERK,
	BOUNTY,
	EYE,
	NOVA,
	FRACTURE,
	BIOFILTER
}
const ITEMS = [
	["Company ammo", "+10% damage to every weapon.", 0],
	["Steel toes", "+0.8 m/s walk and sprint speed.", 0],
	["Diamond drill", "+25% mining speed.", 0],
	["Padding", "+20 maximum HP.", 0],
	["Long barrel", "+25% ballistic range.", 0],
	["Capacitor bank", "+20% energy fire rate.", 1],
	["Bearing grease", "+25% melee damage.", 1],
	["Blast permit", "+25% explosive radius.", 1],
	["Double shift", "+2 ore from each new vein.", 1],
	["Productivity", "+0.02% damage for each new kill.", 2],
	["Fission", "Kills can trigger chain explosions.", 2],
	["Blood battery", "Blast kills restore 1.5 HP.", 2],
	["Echo chamber", "Explosions burst a second time.", 3],
	["Spare magazine", "+1 shot per ballistic volley.", 3],
	["Turbocharger", "+25% firing speed for every gun.", 2],
	["Employee rate", "Earn a bonus for one less ore.", 2],
	["Siphon", "Every kill restores 0.5 HP.", 3],
	["Eagle eye", "+15 points of critical chance.", 1],
	["Supernova", "Every 12 kills trigger a nova.", 4],
	["Severance", "Double damage on critical hits.", 4],
	["Biofilter", "+10 seconds of O2 from each tree.", 2]
]
const TYPES = [[0, 1, 2, 3, 4], [5, 6, 7, 8, 17], [9, 10, 11, 14, 15, BIOFILTER], [12, 13, 16], [18, 19]]
var weapons = {0: 1}
var mods = {}
var bonus = {}
var items = {}
var earned_boost = 0.
var scored = 0
var rng = RandomNumberGenerator.new()


func _init(start := 0, roll_seed := 1437):
	rng.seed = roll_seed
	weapons = {start: 1}


func rank(id):
	return weapons.get(id, 0) if id < 8 else mods.get(id, 0)


func stat(id, key):
	return bonus.get(id, {}).get(key, 0.)


func stacks(id):
	return items.get(id, 0)


func has(id, tag):
	return (FAMILY[id] & tag) != 0


func value(id):
	return stat(id, GEAR_KEYS[id - 8])


func maximum():
	return 120. + value(11) + stacks(PLATING) * 20.


func boots():
	return value(9) + stacks(BOOTS) * .8


func regen():
	return value(12)


func pickup():
	return 12. + value(13)


func power():
	return 1. + .10 * stacks(AMMO) + earned_boost


func damage(id):
	return (
		DMG[id]
		* (1. + stat(id, "damage"))
		* power()
		* (1. + .25 * stacks(LUBE) if has(id, MELEE) else 1.)
	)


func critical(id):
	return .095 + stat(id, "crit") + .15 * stacks(EYE)


func critical_power(id):
	return (1.85 + stat(id, "power")) * pow(2., stacks(FRACTURE))


func reach(id, boosted = false):
	var mul = 1. + value(8) + stat(id, "range") + (.25 if boosted else 0.)
	if has(id, BALLISTIC):
		mul += .25 * stacks(SHAFT)
	if id == 4:
		mul += stat(id, "size") + .25 * stacks(BLAST)
	return REACH[id] * mul


func size(id):
	return (
		AREA[id]
		* (1. + value(8) + stat(id, "size") + (.25 * stacks(BLAST) if has(id, EXPLOSIVE) else 0.))
	)


func speed(id, boosted = false):
	var factor = (1. + stat(id, "speed")) * (1. + value(10) + .25 * stacks(TURBINE))
	if has(id, ENERGY):
		factor *= 1. + .2 * stacks(CELLS)
	return factor * (2.41 if boosted else 1.)


func rate(id, boosted = false):
	return speed(id, boosted) / DELAY[id]


func count(id):
	return COUNT[id] + stat(id, "count") + (stacks(DUPLEX) if has(id, BALLISTIC) else 0.)


func threshold():
	return maxi(3, 10 - stacks(PERK))


func ore_yield():
	return 2 * stacks(BONUS)


func drill_time():
	return 5. / (1. + .25 * stacks(DRILL))


func tree_oxygen():
	return 2. + 10. * stacks(BIOFILTER)


func track_kill():
	scored += 1
	earned_boost += .0002 * stacks(PROFIT)


func pick(list):
	return list[rng.randi_range(0, list.size() - 1)]


func rarity():
	var r = rng.randf()
	return 4 if r < .025 else (3 if r < .10 else (2 if r < .26 else (1 if r < .52 else 0)))


func card(id):
	var fresh = rank(id) == 0
	var key = ""
	var tier = 0 if fresh else rarity()
	if id >= 8:
		key = GEAR_KEYS[id - 8]
	elif not fresh:
		var opts = ["damage", "speed", "crit", "power", "size"]
		if id not in [4, 7]:
			opts.append("range")
		if id in [0, 1, 2, 5] and rng.randf() < .16:
			opts = ["count"]
		key = pick(opts)
	var gain = 0. if key == "" else STEP[key] * MULT[tier]
	return {"id": id, "new": fresh, "key": key, "tier": tier, "gain": gain}


func draft():
	var available = []
	for id in 14:
		var owned = weapons if id < 8 else mods
		if rank(id) > 0 or owned.size() < 3:
			available.append(id)
	var cards = []
	# Give the player an early route into a second weapon.
	if weapons.size() == 1:
		var extra = pick(available.filter(func(i): return i < 8 and rank(i) == 0))
		cards.append(card(extra))
		available.erase(extra)
	var owned_ids = weapons.keys() + mods.keys()
	if rng.randf() < .78:
		var id = pick(owned_ids)
		cards.append(card(id))
		available.erase(id)
	while cards.size() < 3:
		var id = pick(available)
		available.erase(id)
		cards.append(card(id))
	return cards


func text(card_data):
	var k = card_data.key
	if k == "":
		return "New weapon"
	var n = card_data.gain
	var name_text = LABEL[k]
	if k == "count":
		name_text = {2: "Arc targets"}.get(card_data.id, "Projectiles")
	var amount = String.num(n, 2).trim_suffix(".0")
	match k:
		"boots":
			amount += " m/s"
		"regen":
			amount += " HP/s"
		"pickup":
			amount += " m"
		"armor", "count":
			pass
		_:
			amount = String.num(n * 100., 2).trim_suffix(".0") + "%"
	return "+%s  %s" % [amount, name_text]


func take(c):
	var id = c.id
	var group = weapons if id < 8 else mods
	if not group.has(id) and group.size() >= 3:
		return
	group[id] = rank(id) + 1
	if c.key != "":
		if not bonus.has(id):
			bonus[id] = {}
		bonus[id][c.key] = stat(id, c.key) + c.gain


func grant(item):
	items[item] = stacks(item) + 1


# Each ordered row has an exact match count. The final outcome is drawn once,
# before animation. Presentation never rerolls it or touches the spawn clock.
func spin(force_tier := -1):
	var tier = rarity() if force_tier < 0 else force_tier
	var a = rng.randi_range(0, 5)
	var b = (a + 1) % 6
	var c = (a + 2) % 6
	var reels = (
		[[a, a, b, c, (a + 3) % 6], [a, a, b, b, c], [a, a, a, b, c], [a, a, a, a, b], [a, a, a, a, a]][tier]
		. duplicate()
	)
	if tier < 3:
		for i in range(4, 0, -1):
			var j = rng.randi_range(0, i)
			var t = reels[i]
			reels[i] = reels[j]
			reels[j] = t
	var loot = []
	var remaining_perks = threshold() - 3
	for i in 5 if tier == 4 else 1:
		var quality = tier if i == 0 else mini(3, rarity())
		var pool = TYPES[quality].duplicate()
		if remaining_perks <= 0:
			pool.erase(PERK)
		var item = pick(pool)
		if item == PERK:
			remaining_perks -= 1
		loot.append(item)
	return {"tier": tier, "reels": reels, "loot": loot}

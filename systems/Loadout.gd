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
	"Every two ranks add an air jump.",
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
const BASE_HP = 120.
const BASE_PICKUP = 12.
const BASE_CRIT = .095
const BASE_CRIT_POWER = 1.85
const BASE_TREE_OXYGEN = 2.
const BASE_DRILL_TIME = 1.
const BONUS_COST = 10
const OVERDRIVE = 1.6
const JET_BOOTS = 9
const JET_INTERVAL = 2
const WARDEN_LEGENDARY_CHANCE = .25
const BLAST_WEAPONS = [1, 3, 4]  # Sun lance is energy but also detonates on impact.
const GEAR_KEYS = ["field", "boots", "speed", "armor", "regen", "pickup"]
# Fractions of the unmodified stat. Rarity scales only the new increment.
const STEP = {
	"damage": .20,
	"speed": .025,
	"range": .03,
	"crit": .04,
	"power": .03,
	"size": .025,
	"count": .04,
	"field": .02,
	"boots": .02,
	"armor": .03,
	"regen": .0005,
	"pickup": .03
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
	"boots": "Move speed and jump",
	"armor": "Max health",
	"regen": "Base HP per second",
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
	BIOFILTER,
	RELAY,
	SPLITTER
}
# Name, effect text, rarity, gain per stack. The HUD uses the same value as gameplay.
const ITEMS = [
	["Company ammo", "All weapon damage", 0, .15],
	["Steel toes", "Move speed and jump", 0, .015],
	["Diamond drill", "Mining speed", 0, .03],
	["Padding", "Maximum HP", 0, .02],
	["Long barrel", "Ballistic range", 0, .025],
	["Capacitor bank", "Energy fire rate", 1, .025],
	["Bearing grease", "Melee damage", 1, .03],
	["Blast permit", "Explosive radius", 1, .025],
	["Double shift", "Ore yield, fractions carry over", 1, .04],
	["Productivity", "Damage per new kill", 1, .00001],
	["Fission", "Chance on kill to blast for the target's max HP", 2, .25],
	["Blood battery", "Base HP per blast kill", 1, .0005],
	["Echo chamber", "Repeat blast damage after 0.35s", 3, 1.],
	["Spare magazine", "Ballistic shot per volley", 3, 1],
	["Turbocharger", "All weapon fire rates", 1, .03],
	["Employee rate", "Bonus progress per ore", 1, .04],
	["Siphon", "Base HP per kill", 3, .005],
	["Eagle eye", "Base critical chance", 1, .04],
	["Supernova", "of target max HP in a blast every 12 kills", 4, 2.],
	["Severance", "Critical damage", 4, .75],
	["Biofilter", "O2 per tree", 1, .03],
	["Arc relay", "Chain targets every fourth weapon hit", 2, 2],
	["Splitter", "Seeking shards on weapon kills", 2, 2]
]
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


func effect(id):
	return stacks(id) * ITEMS[id][3]


static func percent(fraction: float) -> String:
	return "+" + String.num(fraction * 100., 4).trim_suffix(".0") + "%"


func item_text(id):
	if id in [DUPLEX, RELAY, SPLITTER]:
		return "+%d  %s" % [ITEMS[id][3], ITEMS[id][1]]
	return percent(ITEMS[id][3]) + "  " + ITEMS[id][1]


func has(id, tag):
	return (FAMILY[id] & tag) != 0


func value(id):
	return stat(id, GEAR_KEYS[id - 8])


func maximum():
	return BASE_HP * (1. + value(11) + effect(PLATING))


func boots():
	return value(JET_BOOTS) + effect(BOOTS)


func jet_count() -> int:
	return 1 + floori(float(rank(JET_BOOTS)) / JET_INTERVAL)


func regen():
	return BASE_HP * value(12)


func pickup():
	return BASE_PICKUP * (1. + value(13))


func power():
	return 1. + effect(AMMO) + earned_boost


func damage(id):
	var melee = effect(LUBE) if has(id, MELEE) else 0.
	return DMG[id] * (power() + stat(id, "damage") + melee)


func critical(id):
	return BASE_CRIT * (1. + stat(id, "crit") + effect(EYE))


func critical_power(id):
	return BASE_CRIT_POWER * (1. + stat(id, "power") + effect(FRACTURE))


func reach(id, boosted = false):
	var mul = 1. + value(8) + stat(id, "range")
	if has(id, BALLISTIC):
		mul += effect(SHAFT)
	if id == 4:
		mul += stat(id, "size") + effect(BLAST)
	return REACH[id] * mul * (OVERDRIVE if boosted else 1.)


func size(id):
	var blast = effect(BLAST) if has(id, EXPLOSIVE) else 0.
	return AREA[id] * (1. + value(8) + stat(id, "size") + blast)


func speed(id, boosted = false):
	var energy = effect(CELLS) if has(id, ENERGY) else 0.
	var gain = stat(id, "speed") + value(10) + effect(TURBINE) + energy
	return (1. + gain) * (OVERDRIVE if boosted else 1.)


func rate(id, boosted = false):
	return speed(id, boosted) / DELAY[id]


func count(id):
	var extra = effect(DUPLEX) if has(id, BALLISTIC) else 0.
	return COUNT[id] * (1. + stat(id, "count")) + extra


func bonus_progress(ore):
	return ore * (1. + effect(PERK))


func ore_to_bonus(progress):
	return maxi(0, ceili((BONUS_COST - progress) / bonus_progress(1) - .000001))


func drill_time():
	return BASE_DRILL_TIME / (1. + effect(DRILL))


func tree_oxygen():
	return BASE_TREE_OXYGEN * (1. + effect(BIOFILTER))


func tree_label():
	return "+" + String.num(tree_oxygen(), 2).trim_suffix(".0") + "s O2"


func track_kill():
	scored += 1
	earned_boost += effect(PROFIT)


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
	if card_data.id == JET_BOOTS:
		var earns_jet = (rank(JET_BOOTS) + 1) % JET_INTERVAL == 0
		var hint = "+1 jet" if earns_jet else "Jet at R%d" % (jet_count() * JET_INTERVAL)
		return percent(card_data.gain) + " move & jump / " + hint
	var name_text = LABEL[k]
	if k == "count":
		name_text = {2: "Arc targets"}.get(card_data.id, "Projectiles")
	return percent(card_data.gain) + "  " + name_text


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


func _passive(tier: int):
	var options = []
	for id in ITEMS.size():
		if ITEMS[id][2] != tier:
			continue
		# An epic should work with the weapons already equipped.
		if id == DUPLEX and not weapons.keys().any(func(w): return has(w, BALLISTIC)):
			continue
		if id == ECHO and not weapons.keys().any(func(w): return w in BLAST_WEAPONS):
			continue
		options.append(id)
	return pick(options)


func warden_drop():
	return spin(4 if rng.randf() < WARDEN_LEGENDARY_CHANCE else 3)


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
	for i in 5 if tier == 4 else 1:
		var quality = tier if i == 0 else mini(3, rarity())
		loot.append(_passive(quality))
	return {"tier": tier, "reels": reels, "loot": loot}

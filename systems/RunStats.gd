extends RefCounted

# One ledger per run. Weapon IDs are followed by the triggered damage sources in Arsenal.
# No draws from the combat RNG and no dependence on damage labels or HUD visibility.
const SOURCES = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
var damage := PackedFloat64Array()
var hits := PackedInt64Array()
var criticals := PackedInt64Array()
var kills := PackedInt64Array()
var peak := PackedFloat64Array()
var salvos := PackedInt64Array()
var total := 0.0
var received := 0.0
var restored := 0.0
var max_hit := 0.0
var total_hits := 0
var total_crits := 0
var crystals := 0
var xp_earned := 0.0
var air_spent := 0.0
var air_gained := 0.0
var slide_count := 0
var air_kills := 0
var blasts := 0
var from_battery := 0.0
var od_uses := 0
var od_seconds := 0.0
var distance := 0.0


func _init():
	damage.resize(16)
	peak.resize(16)
	hits.resize(16)
	criticals.resize(16)
	kills.resize(16)
	salvos.resize(16)


func record(source: int, effective: float, raw: float, crit: bool, lethal: bool):
	total += effective
	total_hits += 1
	total_crits += int(crit)
	max_hit = maxf(max_hit, raw)
	damage[source] += effective
	hits[source] += 1
	criticals[source] += int(crit)
	kills[source] += int(lethal)
	peak[source] = maxf(peak[source], raw)


func share(id: int) -> float:
	return damage[id] / total if total > 0.0 else 0.0


func ranking() -> Array:
	var ids = SOURCES.filter(func(id): return damage[id] > 0.)
	ids.sort_custom(func(a, b): return damage[a] > damage[b])
	return ids

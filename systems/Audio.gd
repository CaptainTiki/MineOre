extends Node

var muted = false
var timers = {}
var pitch_rng = RandomNumberGenerator.new()
const IMPACT_DELAY = {"Hit": .065, "Kill": .095, "Crit": .085}


func tick(dt):
	for key in timers:
		timers[key] -= dt


func cue(key: String, pitch := 1.):
	if muted or DisplayServer.get_name() == "headless":
		return
	if timers.get(key, 0.) > 0.:
		return
	timers[key] = IMPACT_DELAY.get(key, .15 if key in ["Blast", "Arc", "Jet", "Sweep"] else .045)
	var p = get_node(key)
	p.pitch_scale = pitch
	p.play()


func impact(crit: bool, lethal: bool):
	# A lethal crit layers the crack over the kill. Multi-hits share each cue's cooldown.
	if lethal:
		cue("Kill", pitch_rng.randf_range(.89, 1.08))
	if crit:
		cue("Crit", pitch_rng.randf_range(.94, 1.1))
	elif not lethal:
		cue("Hit", pitch_rng.randf_range(.91, 1.12))


func mute(enabled):
	muted = enabled
	if muted:
		for p in get_children():
			p.stop()


func pause_drill(freeze):
	$Drill.stream_paused = freeze


func stop_drill():
	$Drill.stop()
	$Drill.stream_paused = false

extends Node

var muted = false
var timers = {}


func tick(dt):
	for key in timers:
		timers[key] -= dt


func cue(key: String, pitch := 1.):
	if muted or DisplayServer.get_name() == "headless":
		return
	if timers.get(key, 0.) > 0.:
		return
	timers[key] = .15 if key in ["Blast", "Arc", "Jet", "Sweep"] else .045
	var p = get_node(key)
	p.pitch_scale = pitch
	p.play()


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

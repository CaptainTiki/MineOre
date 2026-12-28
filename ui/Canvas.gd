extends Control
const BOLD = preload("res://ui/SpaceGrotesk_700Bold.ttf")
const TYPE = preload("res://ui/DMMono_400Regular.ttf")
const TITLE = preload("res://ui/BarlowCondensed_700Bold_Italic.ttf")
const PAPER = Color("fff9ec")
const SUB = Color("ced8ec")
const INK = Color("0a0c1c")
const PANEL = Color("101329")
const GOLD = Color("ffc751")
const BLUE = Color("69f1ff")
const RED = Color("ff7056")
var game
var zoom = 1.
var tall = false
var w = 1440.
var h = 810.
var buttons = {}
var pointer = Vector2.ZERO


func action(p: Vector2):
	for id in buttons:
		if buttons[id].has_point(p / zoom):
			return id
	return ""


func box(x, y, width, height, c):
	draw_rect(Rect2(x, y, width, height), c)


func word(msg, x, y, sz, c = PAPER, font = BOLD, align = 0):
	var text = str(msg)
	var left = x
	if align:
		left -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * align * .5
	draw_string(font, Vector2(round(left), round(y)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)


func mid(msg, y, sz, c = PAPER, font = BOLD):
	word(msg, w * .5, y, sz, c, font, 1)


func backing(x, y, width, height):
	box(x, y, width, height, Color(INK, .84))


func button(id, x, y, width, height, label, k = "", bright = false):
	var rect = Rect2(x, y, width, height)
	buttons[id] = rect
	var hover = rect.has_point(pointer)
	var fg = INK if bright or hover else PAPER
	var bg = PAPER if hover else (GOLD if bright else Color(PANEL, .88))
	draw_rect(rect, bg)
	word(label, x + 21, y + height * .5 + 7, 21, fg)
	if k != "":
		word(k, x + width - 19, y + height * .5 + 6, 16, fg, TYPE, 2)


func emblem(x, y, c, size_factor = 1.):
	for i in 3:
		var p = Vector2(x + i * 13. * size_factor, y)
		draw_colored_polygon(
			PackedVector2Array(
				[
					p,
					p + Vector2(8, -21) * size_factor,
					p + Vector2(17, -21) * size_factor,
					p + Vector2(9, 0) * size_factor
				]
			),
			c
		)


func timer(s):
	var n = ceili(maxf(0., s))
	return "%02d:%02d" % [int(n / 60.), n % 60]


func screen(p: Vector3):
	return game.cam.unproject_position(p) / zoom


func bar(x, y, length, height, percent, col):
	box(x, y, length, height, Color("393950"))
	box(x, y, length * clampf(percent, 0., 1.), height, col)


const RIGS = [
	preload("res://ui/rigs/Rig0.png"),
	preload("res://ui/rigs/Rig1.png"),
	preload("res://ui/rigs/Rig2.png"),
	preload("res://ui/rigs/Rig3.png"),
	preload("res://ui/rigs/Rig4.png"),
	preload("res://ui/rigs/Rig5.png"),
	preload("res://ui/rigs/Rig6.png"),
	preload("res://ui/rigs/Rig7.png")
]
const ICE = Color("7fffd0")
const LINE = Color("3d4e67")


func layout():
	tall = size.y > size.x
	zoom = minf(size.x / 720., size.y / 1220.) if tall else minf(size.x / 1280., size.y / 810.)
	if zoom <= 0.:
		return false
	w = size.x / zoom
	h = size.y / zoom
	pointer = get_local_mouse_position() / zoom
	draw_set_transform(Vector2.ZERO, 0., Vector2.ONE * zoom)
	buttons.clear()
	return true


func icon(id, x, y, width):
	if id < 8:
		draw_texture_rect(RIGS[id], Rect2(x, y, width, width * .722), false)
	else:
		var m = Vector2(x + width * .5, y + width * .36)
		draw_circle(m, width * .29, Color(game.kit.COLORS[id], .17))
		glyph(id - 8, m, width * .18, Color(game.kit.COLORS[id]))


func glyph(i, p, r, c):
	var pts = PackedVector2Array()
	match i:
		0:
			for j in 4:
				pts.append(p + Vector2.from_angle(j * PI * .5) * r)
			draw_colored_polygon(pts, c)
			draw_circle(p, r * .36, PANEL)
		1:
			for j in 2:
				var a = p + Vector2(0, r * (j - .5) * .9)
				draw_polyline(
					PackedVector2Array(
						[a + Vector2(-.76, .35) * r, a + Vector2(0, -.43) * r, a + Vector2(.76, .35) * r]
					),
					c,
					r * .32,
					true
				)
		2:
			for q in [
				Vector2(0, -1),
				Vector2(-.79, .22),
				Vector2(-.08, .22),
				Vector2(-.26, 1),
				Vector2(.8, -.25),
				Vector2(.02, -.25)
			]:
				pts.append(p + q * r)
			draw_colored_polygon(pts, c)
		3:
			for j in 6:
				pts.append(p + Vector2.from_angle(j * TAU / 6. - PI * .5) * r)
			draw_colored_polygon(pts, c)
			draw_circle(p, r * .53, PANEL)
		4:
			paint_cross(p, r, c)
		5:
			for j in 2:
				draw_arc(p, r * (1. - .56 * j), 0, TAU, 32, c, .18 * r, true)


func paint_cross(p, r, c):
	for v in [Vector2.RIGHT, Vector2.UP]:
		draw_line(p - v * r, p + v * r, c, r * .58)


func header(tag, title, y):
	mid(tag, y, 18, GOLD, TYPE)
	mid(title, y + 77, 75, PAPER, TITLE)

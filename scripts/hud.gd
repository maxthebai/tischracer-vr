class_name Hud extends Control
## Anzeigetafel hinter der Strecke.
const W := 1400
const H := 430
var v := {}
var flash := ""
var flash_t := 0.0
var flash_col := Color.WHITE
var lights := -1          # -1 aus, 0..5 rote Lampen
var order := []

func _init() -> void:
	size = Vector2(W, H)

func say(t: String, secs := 2.0, col := Color.WHITE) -> void:
	flash = t
	flash_t = secs
	flash_col = col

func _t(p: Vector2, t: String, sz: int, col := UI.TXT, f: Font = null, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(f if f else UI.semi, p, t, al, w, sz, col)

func _draw() -> void:
	if v.is_empty():
		return
	draw_style_box(UI.box(Color(.035, .045, .052, .93), UI.LINE, 2), Rect2(0, 0, W, H))
	draw_rect(Rect2(0, 0, W, 6), UI.RED)
	_t(Vector2(28, 50), v.title, 36, UI.TXT, UI.ital)
	_t(Vector2(28, 82), v.sub, 21, UI.DIM)
	for k in 2:
		var x := 606.0 + k * 34
		draw_colored_polygon([Vector2(x + 50, 6), Vector2(x + 74, 6), Vector2(x + 18, 98), Vector2(x - 6, 98)], UI.RED.darkened(.45 * (1 - k)))
	var xs := [716, 852, 996, 1134, 1270]
	for i in 5:
		_t(Vector2(xs[i], 40), ["RUNDE", "AKTUELL", "LETZTE", "BESTZEIT", "REKORD"][i], 18, UI.DIM)
		_t(Vector2(xs[i], 80), [v.lap, v.cur, v.last, v.best, v.rec][i], 31, Color(1, .8, .2) if i == 4 else UI.TXT, UI.bold)
	draw_line(Vector2(0, 100), Vector2(W, 100), UI.LINE, 2)
	# Tempo
	var w: bool = v.get("wear", false)
	_t(Vector2(520, 262 if w else 300), str(v.kmh), 150 if w else 190, UI.TXT, UI.ital, HORIZONTAL_ALIGNMENT_CENTER, 360)
	_t(Vector2(520, 294 if w else 344), "WINDSCHATTEN" if v.get("draft", false) else v.gear + "  ·  KM/H", 22, Color(.45, .85, 1) if v.get("draft", false) else UI.DIM, null, HORIZONTAL_ALIGNMENT_CENTER, 360)
	var y0 := 306.0 if w else 366.0
	_bar(540, y0, 320, v.gas, Color(.15, .8, .3), 10)
	_bar(540, y0 + 14, 320, v.brk, UI.RED, 10)
	if w:
		for k in 2:
			var val: float = [v.fuel, v.tyre][k]
			var y := 356.0 + k * 34
			_t(Vector2(524, y + 18), ["SPRIT", str(v.comp).to_upper()][k], 19, UI.DIM, UI.bold)
			_bar(616, y, 244, val, Color(.95, .15, .1) if val < .22 else (Color(1, .75, .1) if val < .45 else [Color(.2, .65, 1), Color(.2, .85, .45)][k]), 22)
			_t(Vector2(868, y + 19), "%d" % roundi(val * 100), 20, UI.TXT, UI.bold)
	# Sektoren
	for i in 3:
		var y := 124 + i * 92
		var d: float = v.sd[i]
		var has: bool = v.s[i] > 0
		var col := UI.PANEL if not has or d == 0.0 else (Color(.05, .28, .12) if d < 0 else Color(.34, .05, .05))
		draw_rect(Rect2(960, y, 412, 78), col)
		draw_rect(Rect2(960, y, 6, 78), UI.LINE if not has else (Color(.2, .9, .4) if d <= 0 else UI.RED))
		_t(Vector2(982, y + 51), "S%d" % (i + 1), 26, UI.DIM)
		_t(Vector2(1048, y + 54), Store.fmt(v.s[i]) if has else "–", 38, UI.TXT, UI.bold)
		if has and d != 0.0:
			_t(Vector2(1200, y + 52), "%+.3f" % d, 31, Color(.4, 1, .55) if d < 0 else Color(1, .45, .42), UI.bold, HORIZONTAL_ALIGNMENT_RIGHT, 158)
	# Reihenfolge
	for i in order.size():
		var y := 122 + i * 49
		var o: Dictionary = order[i]
		draw_rect(Rect2(24, y, 470, 43), Color(.26, .05, .05) if o.me else UI.PANEL)
		draw_rect(Rect2(24, y, 8, 43), o.col)
		_t(Vector2(44, y + 32), str(i + 1), 27, UI.TXT, UI.ital)
		_t(Vector2(84, y + 31), o.name, 24)
		_t(Vector2(300, y + 31), o.gap, 23, UI.DIM, UI.bold, HORIZONTAL_ALIGNMENT_RIGHT, 182)
	if lights >= 0:
		draw_rect(Rect2(0, 102, W, H - 102), Color(.02, .025, .03, .94))
		for i in 5:
			draw_circle(Vector2(W * .5 + (i - 2) * 190, 265), 78, Color(.12, .12, .13))
			draw_circle(Vector2(W * .5 + (i - 2) * 190, 265), 66, Color(1, .05, .03) if i < lights else Color(.20, .03, .03), true, -1, true)
	elif flash_t > 0:
		draw_rect(Rect2(504, 102, 446, H - 104), Color(.035, .045, .052))
		var parts := flash.split("  ", false)
		for i in parts.size():
			var fs := 104
			while fs > 40 and UI.ital.get_string_size(parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 424:
				fs -= 4
			_t(Vector2(508, 296 + (i - (parts.size() - 1) * .5) * 110), parts[i], fs, flash_col, UI.ital, HORIZONTAL_ALIGNMENT_CENTER, 438)

func _bar(x: float, y: float, w: float, k: float, c: Color, h: float) -> void:
	draw_rect(Rect2(x, y, w, h), UI.PANEL)
	draw_rect(Rect2(x, y, w * clampf(k, 0, 1), h), c)

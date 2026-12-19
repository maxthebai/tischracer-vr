class_name UI extends Control
## Menütafel (wird als SubViewport im Raum gezeigt).

signal action(id: String)

const W := 1360
const H := 900
const BG := Color(0.043, 0.055, 0.063, 0.97)
const PANEL := Color(0.085, 0.102, 0.115)
const LINE := Color(0.22, 0.25, 0.27)
const RED := Color(0.86, 0.07, 0.06)
const TXT := Color(0.94, 0.95, 0.95)
const DIM := Color(0.60, 0.64, 0.66)
const COLORS := [["Rot", Color(.80, .05, .05), Color(.95, .95, .95)], ["Gelb", Color(.98, .76, .03), Color(.06, .06, .07)], ["Blau", Color(.06, .25, .75), Color(.95, .95, .95)], ["Grün", Color(.35, .80, .05), Color(.06, .06, .07)], ["Schwarz", Color(.07, .07, .08), Color(.85, .06, .05)], ["Weiß", Color(.93, .93, .93), Color(.05, .35, .75)], ["Orange", Color(.98, .40, .03), Color(.05, .10, .25)], ["Türkis", Color(.02, .66, .66), Color(.95, .95, .95)]]
const AI := ["Anfänger", "Normal", "Profi", "Legende"]
const LAPS := [3, 5, 10, 20]
const STEER := ["Linker Stick", "Lenkrad (beide Hände)", "Rechte Hand neigen"]
const ASSIST := ["Aus", "Leicht", "Stark"]

static var bold: Font = load("res://fonts/TitilliumWeb-Bold.ttf")
static var ital: Font = load("res://fonts/TitilliumWeb-BoldItalic.ttf")
static var semi: Font = load("res://fonts/TitilliumWeb-SemiBold.ttf")

var page := ""
var body: Control
var result_rows := []
var result_title := ""
var info := ""
var infos := {}

func _init() -> void:
	size = Vector2(W, H)
	for id in Track.IDS:
		var d := Track.read(id)
		infos[id] = {name = d.name, maker = d.maker, w = d.w, h = d.h, len = d.length, o = Track.pts(d.o), i = Track.pts(d.i)}

static func label(t: String, sz: int, col := TXT, f: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f if f else semi)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func box(c: Color, border := Color.TRANSPARENT, bw := 0, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(5)
	s.set_content_margin_all(pad)
	return s

func button(t: String, id: String, primary := false, sz := 28) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", ital if primary else semi)
	b.add_theme_font_size_override("font_size", sz)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(st, TXT)
	b.add_theme_stylebox_override("normal", box(RED if primary else PANEL, RED.lightened(.2) if primary else LINE, 2, 10))
	b.add_theme_stylebox_override("hover", box(RED.lightened(.14) if primary else Color(.16, .19, .21), Color(.9, .92, .93), 2, 10))
	b.add_theme_stylebox_override("pressed", box(RED.darkened(.2), RED, 2, 10))
	b.pressed.connect(func(): action.emit(id))
	return b

func _draw() -> void:
	draw_style_box(box(BG, LINE, 2), Rect2(0, 0, W, H))
	draw_rect(Rect2(0, 0, W, 7), RED)
	for k in 2:
		var x := W - 330.0 + k * 62
		draw_colored_polygon([Vector2(x + 62, 7), Vector2(x + 106 + k * 26, 7), Vector2(x + 44 + k * 26, 96), Vector2(x, 96)], RED.darkened(.5 if k == 0 else .0))
	draw_line(Vector2(0, 96), Vector2(W, 96), LINE, 2)

func show_page(p: String) -> void:
	page = p
	if body:
		body.queue_free()
	body = Control.new()
	body.size = size
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	var t := label("TISCHRACER", 50, TXT, ital)
	t.position = Vector2(34, 10)
	body.add_child(t)
	var t2 := label("MR", 50, RED.lightened(.1), ital)
	t2.position = Vector2(326, 10)
	body.add_child(t2)
	match p:
		"main": _main()
		"opts": _opts()
		"place": _place()
		"pause": _pause()
		"result": _result()
		"help": _help()
	queue_redraw()

func _add(c: Control, x: float, y: float, w := 0.0, h := 0.0) -> Control:
	body.add_child(c)
	c.position = Vector2(x, y)
	if w > 0:
		c.custom_minimum_size = Vector2(w, h)
		c.size = Vector2(w, h)
	return c

func _main() -> void:
	var cur: String = Store.cfg("track", "heckenhoim")
	_add(label("STRECKE WÄHLEN", 22, DIM), 34, 108)
	for i in Track.IDS.size():
		var id: String = Track.IDS[i]
		var b := button("", "track:" + id)
		if id == cur:
			b.add_theme_stylebox_override("normal", box(Color(.20, .06, .06), RED, 3, 10))
			b.add_theme_stylebox_override("hover", box(Color(.26, .07, .07), RED, 3, 10))
		_add(b, 34 + (i % 2) * 330, 144 + (i / 2) * 146, 318, 134)
		var nf: Dictionary = infos[id]
		var m := Outline.new(nf.o, nf.i, Vector2(nf.w, nf.h), 2.4)
		m.position = Vector2(10, 18)
		m.size = Vector2(136, 98)
		b.add_child(m)
		var l := label(nf.name, 23, TXT, ital)
		l.position = Vector2(152, 14)
		l.size = Vector2(160, 60)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.add_theme_constant_override("line_spacing", -8)
		b.add_child(l)
		var l2 := label("%s × %s m · %s m" % [str(nf.w).replace(".", ","), str(nf.h).replace(".", ","), ("%.1f" % nf.len).replace(".", ",")], 15, DIM)
		l2.position = Vector2(152, 94)
		b.add_child(l2)
	var x := 712.0
	_add(label("RENNEN", 22, DIM), x, 108)
	var race: bool = Store.cfg("race", true)
	var rows := [["Modus", "Rennen" if race else "Training", "race"], ["Fahrzeug", Store.cfg("cls", "GT3"), "cls"], ["Farbe", COLORS[int(Store.cfg("color", 0))][0], "color"], ["Richtung", "Rückwärts (RW)" if Store.cfg("rev", false) else "Vorwärts (FW)", "rev"]]
	if race:
		rows += [["Runden", str(LAPS[int(Store.cfg("laps", 1))]), "laps"], ["Gegner", str(int(Store.cfg("ai", 3))), "ai"], ["KI-Stärke", AI[int(Store.cfg("level", 1))], "level"]]
	else:
		rows += [["Geist", "An" if Store.cfg("ghost", true) else "Aus", "ghost"]]
	_rows(rows, x, 144, 614, 64)
	var rec := Store.record(Store.key(cur, Store.cfg("rev", false), Store.cfg("cls", "GT3")))
	_add(label("DEINE BESTZEIT", 18, DIM), x, 612)
	_add(label(Store.fmt(rec) + (" s" if rec > 0 else ""), 40, Color(1, .80, .2), ital), x, 630)
	_add(button("STARTEN", "start", true, 44), x + 290, 606, 324, 92)
	_add(button("Tisch / Position", "go:place"), 34, 780, 318, 78)
	_add(button("Steuerung & Optionen", "go:opts"), 364, 780, 318, 78)
	_add(button("Hilfe", "go:help"), x, 780, 301, 78)
	_add(button("Beenden", "quit"), x + 313, 780, 301, 78)
	if info != "":
		_add(label(info, 21, Color(1, .80, .2)), x, 722, 614, 40)

func _rows(rows: Array, x: float, y: float, w: float, step: float) -> void:
	for r in rows:
		_add(label(r[0], 25, DIM), x, y + 9)
		_add(_arrow("‹", "prev:" + r[2]), x + 190, y, 58, step - 10)
		var pc := Panel.new()
		pc.add_theme_stylebox_override("panel", box(PANEL, LINE, 2))
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_add(pc, x + 256, y, w - 256 - 66, step - 10)
		var l := label(str(r[1]), 26, TXT, bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		pc.add_child(l)
		_add(_arrow("›", "next:" + r[2]), x + w - 58, y, 58, step - 10)
		y += step

func _arrow(t: String, id: String) -> Button:
	var b := button(t, id, false, 28)
	for st in ["normal", "hover", "pressed"]:
		var s: StyleBoxFlat = b.get_theme_stylebox(st)
		s.content_margin_top = -6
		s.content_margin_bottom = 0
	return b

func _head(t: String) -> void:
	_add(label(t, 40, TXT, ital), 34, 108)

func _opts() -> void:
	_head("STEUERUNG & OPTIONEN")
	var on := func(k, d): return "An" if Store.cfg(k, d) else "Aus"
	_rows([["Lenkung", STEER[int(Store.cfg("steer", 0))], "steer"], ["Fahrhilfe", ASSIST[int(Store.cfg("assist", 1))], "assist"], ["Banden", on.call("barriers", true), "barriers"], ["Ideallinie", on.call("line", false), "line"], ["Vibration", on.call("haptic", true), "haptic"], ["Motorsound", "%d %%" % int(Store.cfg("vol", 70)), "vol"]], 34, 180, 1000, 78)
	_add(label("Ohne Banden darfst du über Gras und Kies, wirst dort aber deutlich langsamer.", 22, DIM), 34, 664)
	_add(button("‹  Zurück", "back", true), 34, 780, 318, 78)

func _place() -> void:
	_head("STRECKE AUF DEN TISCH STELLEN")
	var t := label("1.  Rechten Controller in der Mitte auf den Tisch legen und  A  drücken – die Strecke rastet dort ein.\n2.  Grifftaste halten: Strecke mit der Hand verschieben und drehen.\n3.  Beide Grifftasten halten: größer oder kleiner ziehen.\n4.  Rechter Stick: links/rechts drehen, hoch/runter Größe.", 25)
	_add(t, 34, 172)
	_add(label("GRÖSSE", 22, DIM), 34, 372)
	for i in 4:
		_add(button([["Kleiner Tisch\n1,0 m breit", "size:1.0"], ["Esstisch\n1,5 m breit", "size:1.5"], ["Großer Tisch\n2,0 m breit", "size:2.0"], ["Original 1:50\nauf dem Boden", "size:0"]][i][0], ["size:1.0", "size:1.5", "size:2.0", "size:0"][i], false, 25), 34 + i * 324, 406, 312, 104)
	_add(button("Tisch automatisch suchen", "findtable"), 34, 536, 636, 78)
	_add(button("Vor mich stellen", "infront"), 682, 536, 636, 78)
	_add(label(info, 22, Color(1, .80, .2)), 34, 640, 1290, 100)
	_add(button("FERTIG", "placed", true, 36), 34, 780, 318, 78)

func _pause() -> void:
	_head("PAUSE")
	var i := 0
	for r in [["Weiterfahren", "resume"], ["Neu starten", "restart"], ["Auto zurücksetzen", "reset"], ["Steuerung & Optionen", "go:opts"], ["Tisch / Position", "go:place"], ["Hauptmenü", "menu"]]:
		_add(button(r[0], r[1], i == 0, 32), 34, 190 + i * 94, 640, 82)
		i += 1
	_legend(740, 190)

func _legend(x: float, y: float) -> void:
	var l := label("Gas\nBremse / Rückwärts\nLenken\nAuto zurücksetzen\nPause / Menü", 27, DIM)
	_add(l, x, y)
	var st := int(Store.cfg("steer", 0))
	_add(label("Rechter Trigger\nLinker Trigger\n%s\nA\nB oder Y" % STEER[st], 27, TXT, bold), x + 270, y)

func _help() -> void:
	_head("HILFE")
	_legend(34, 180)
	_add(label("• Der Trigger ist stufenlos: halb gedrückt ist halbes Gas.\n• Vor der Kurve bremsen. Zu schnell eingelenkt rutscht das Heck, dann gegenlenken.\n• Bei „Lenkrad“ hältst du beide Controller wie ein Lenkrad und drehst sie.\n• Eine Runde zählt nur, wenn du alle Streckenteile in der richtigen Richtung fährst.\n• Im Training fährt deine beste Runde als blauer Geist mit.", 25), 34, 420)
	_add(label("Inoffizielles Fanprojekt, inspiriert von NanoRacer, Carrera Hybrid, DR!FT und Roll-Rennstrecke. Keine Verbindung zu den Marken.", 19, DIM), 34, 700)
	_add(button("‹  Zurück", "back", true), 34, 780, 318, 78)

func _result() -> void:
	_head(result_title)
	var y := 186.0
	var xs := [40, 130, 560, 820, 1080]
	for c in 5:
		_add(label(["Pl.", "Fahrer", "Gesamt", "Beste Runde", "Runden"][c], 22, Color(1, .80, .2)), xs[c], y)
	y += 44
	for r in result_rows:
		if r.me:
			var pc := Panel.new()
			pc.add_theme_stylebox_override("panel", box(Color(.24, .05, .05), RED, 2))
			pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_add(pc, 28, y - 4, W - 56, 60)
		for c in 5:
			_add(label(str(r.v[c]), 32, TXT, ital if c == 0 else bold), xs[c], y)
		y += 68
	_add(button("NOCHMAL", "restart", true, 36), 34, 780, 318, 78)
	_add(button("Hauptmenü", "menu"), 364, 780, 318, 78)

class Outline extends Control:
	var o: PackedVector2Array
	var i: PackedVector2Array
	var sz: Vector2
	var lw: float
	func _init(a: PackedVector2Array, b: PackedVector2Array, s: Vector2, w: float) -> void:
		o = a
		i = b
		sz = s
		lw = w
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var f := minf(size.x / sz.x, size.y / sz.y)
		for e in [o, i]:
			var q := PackedVector2Array()
			for k in range(0, e.size(), 3):
				q.append(e[k] * f + size * .5)
			q.append(q[0])
			draw_polyline(q, Color(.82, .86, .87), lw, true)

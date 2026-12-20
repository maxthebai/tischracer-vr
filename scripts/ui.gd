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
const AI := ["Anfänger", "Normal", "Mittelschwer", "Profi", "Legende", "Automatisch", "Eigene Stärke"]
const FORCE := [15, 47, 61, 75, 96]     # feste Stufen in Prozent
const AUTO := 5
const OWN := 6
const CLS := {"Formel 1": "Formel", "LMP2": "Prototyp", "GT3": "GT"}      # Anzeigename je Klasse

const LAPS := [3, 5, 10, 20]
const STEER := ["Linker Stick", "Lenkrad (beide Hände)", "Rechte Hand neigen"]
const WEAR := ["Aus", "Normal", "Schnell"]
const FIGHT := ["Fair", "Normal", "Aggressiv"]
const PACE := ["60 %", "80 %", "100 %"]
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
var tab := 0
var own_page := 0
var build := {}
var upd: Updater

func _init() -> void:
	size = Vector2(W, H)
	for id in Track.IDS:
		var d := Track.read(id)
		infos[id] = {name = d.name, maker = d.maker, w = d.w, h = d.h, len = d.length, o = Track.pts(d.o), i = Track.pts(d.i)}

## Stärke der Gegner in Prozent
static func force() -> float:
	var l := level()
	return float(FORCE[l]) if l < AUTO else float(_lv("force_auto" if l == AUTO else "force", 50))

## Einstellung der gewählten Strecke. Noch nie geändert: die alte gemeinsame Einstellung als Startpunkt.
static func _lv(k: String, def: Variant) -> Variant:
	return Store.cfg("by_track", {}).get(Track.valid(Store.cfg("track", "")), {}).get(k, Store.cfg(k, def))

static func level() -> int:
	return clampi(int(_lv("level", AUTO)), 0, AI.size() - 1)

static func set_level(k: String, v: Variant) -> void:
	var all: Dictionary = Store.cfg("by_track", {})
	var id := Track.valid(Store.cfg("track", ""))
	var mine: Dictionary = all.get(id, {})
	for q in [["level", AUTO], ["force_auto", 50], ["force", 50]]:     # ab jetzt unabhängig von den anderen
		mine[q[0]] = _lv(q[0], q[1])
	mine[k] = v
	all[id] = mine
	Store.put("by_track", all)

static func cls_name(c: String) -> String:
	return CLS.get(c, c)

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
		"build": _build()
		"keys": _keys()
		"update": _update()
		"tune": _tune()
		"intro": _intro()
	queue_redraw()

func _add(c: Control, x: float, y: float, w := 0.0, h := 0.0) -> Control:
	body.add_child(c)
	c.position = Vector2(x, y)
	if w > 0:
		c.custom_minimum_size = Vector2(w, h)
		c.size = Vector2(w, h)
	return c

func _own_info(id: String) -> Dictionary:
	var o: Dictionary = Store.data.own[id]
	if not infos.has(id) or infos[id].seq != o.seq or infos[id].name != o.name:
		var t := Track.new()
		t.setup_custom(o.seq, false, false, o.get("line", []))
		infos[id] = {seq = o.seq, name = o.name, w = snappedf(t.size.x, .1), h = snappedf(t.size.y, .1), len = t.length, o = t.outer, i = t.inner}
		t.free()
	return infos[id]

func _tab(t: String, k: int, x: float, w: float) -> void:
	var b := button(t, "tab:%d" % k, false, 21)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, box(Color(.24, .05, .05) if tab == k else PANEL, RED if tab == k else LINE, 2, 2))
	_add(b, x, 102, w, 38)

func _update() -> void:
	_head("APP-UPDATE")
	_add(label("Installiert: Version " + upd.current, 26, DIM), 34, 172)
	var st := upd.state
	var big := {"idle": "", "checking": "Suche nach Updates …", "none": "Du hast die neueste Version.", "found": "Version %s ist da!" % upd.version, "building": "Version %s wird auf GitHub noch gebaut." % upd.version, "loading": "Version %s wird geladen …" % upd.version, "ready": "Geladen. Jetzt im Installer bestätigen.", "error": upd.message}
	_add(label(big.get(st, ""), 40, Color(.35, 1, .5) if st in ["none", "ready"] else (Color(1, .45, .4) if st == "error" else TXT), bold), 34, 214)
	if st == "loading":
		var p := upd.progress()
		var a := ColorRect.new()
		a.color = PANEL
		_add(a, 34, 300, 1290, 46)
		var b := ColorRect.new()
		b.color = RED
		_add(b, 34, 300, maxf(2, 1290 * p), 46)
		_add(label("%d %%  ·  %d von %d MB" % [int(p * 100), int(p * upd.total / 1e6), int(upd.total / 1e6)], 26), 34, 356)
	elif st == "ready":
		var l := label("Falls die Quest fragt: „Installieren aus dieser Quelle“ für TischRacer MR erlauben und danach hier nochmal auf „Installieren“ tippen. Deine Bestzeiten und Strecken bleiben erhalten. Nach der Installation startest du die App einfach neu.", 25)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		_add(l, 34, 300, 1290, 160)
	elif st == "building":
		_add(label("Das dauert meist 5 bis 10 Minuten. Such danach einfach nochmal.", 25), 34, 300)
	elif st == "found":
		_add(label("NEU IN DIESER VERSION", 22, DIM), 34, 290)
		var l := label(upd.notes.left(1100), 22)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.clip_text = true
		_add(l, 34, 322, 1290, 420)
	_add(button("‹  Zurück", "back"), 34, 780, 318, 78)
	if st == "found":
		_add(button("LADEN & INSTALLIEREN", "update:load", true, 34), 780, 780, 546, 78)
	elif st == "loading":
		_add(button("Abbrechen", "update:cancel"), 1008, 780, 318, 78)
	elif st == "ready":
		_add(button("INSTALLIEREN", "update:install", true, 34), 908, 780, 418, 78)
	elif st != "checking":
		_add(button("Nochmal suchen", "update:check"), 1008, 780, 318, 78)

func _main() -> void:
	if upd:
		var has := upd.state in ["found", "ready", "loading"]
		_add(button(("UPDATE %s  ›" % upd.version) if has else "Version " + upd.current, "go:update", has, 24 if has else 18), 430, 26, 280 if has else 170, 50)
	var cur: String = Track.valid(Store.cfg("track", ""))
	var own: Array = Store.data.get("own", {}).keys()
	_tab("STRECKEN", 0, 34, 318)
	_tab("EIGENBAU (%d)" % own.size(), 1, 364, 318)
	var ids: Array = Track.IDS
	if tab == 1:
		own_page = clampi(own_page, 0, maxi(0, (own.size() - 1) / 7))
		ids = ["+"] + own.slice(own_page * 7, own_page * 7 + 7)
	for i in ids.size():
		var id: String = ids[i]
		var px := 34 + (i % 2) * 330
		var py := 148 + (i / 2) * 146
		if id == "+":
			var nb := button("＋  Neue Strecke\nbauen" if own.size() < 70 else "Voll", "build:", true, 28)
			_add(nb, px, py, 318, 134)
			continue
		var b := button("", "track:" + id)
		if id == cur:
			b.add_theme_stylebox_override("normal", box(Color(.20, .06, .06), RED, 3, 10))
			b.add_theme_stylebox_override("hover", box(Color(.26, .07, .07), RED, 3, 10))
		_add(b, px, py, 318, 134)
		var nf: Dictionary = infos[id] if tab == 0 else _own_info(id)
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
		l2.position = Vector2(152, 94 if tab == 0 else 74)
		b.add_child(l2)
		if tab == 1:
			var eb := _arrow("Bearbeiten", "build:" + id)
			eb.add_theme_font_size_override("font_size", 16)
			_add(eb, px + 204, py + 99, 108, 29)
	if tab == 1 and own.size() > 7:
		_add(button("Weitere Strecken  ›", "ownpage", false, 20), 34, 736, 648, 36)
	elif tab == 1 and own.is_empty():
		_add(label("Baue deine eigene Strecke mit\nBrücken, Steilkurven, Schikanen\nund Boxengasse.", 21, DIM), 370, 160)
	var x := 712.0
	_add(label("RENNEN", 22, DIM), x, 106)
	var race: bool = Store.cfg("race", true)
	var rows := [["Modus", "Rennen" if race else "Training", "race"], ["Fahrzeug", cls_name(Store.cfg("cls", "GT3")), "cls"], ["Farbe", COLORS[int(Store.cfg("color", 0))][0], "color"], ["Richtung", "Rückwärts (RW)" if Store.cfg("rev", false) else "Vorwärts (FW)", "rev"]]
	if race:
		rows += [["Runden", str(LAPS[int(Store.cfg("laps", 1))]), "laps"], ["Gegner", str(int(Store.cfg("ai", 3))), "ai"], ["KI-Stärke hier", AI[level()] + (" · %d %%" % roundi(force()) if level() == AUTO else ""), "level"]]
		if level() == OWN:
			rows += [["", "", "force"]]
	else:
		rows += [["Geist", "An" if Store.cfg("ghost", true) else "Aus", "ghost"]]
	rows += [["Reifen", Store.cfg("tyre", "Mittel"), "tyre"], ["Sprit & Reifen", WEAR[int(Store.cfg("wear", 1))], "wear"]]
	_rows(rows, x, 140, 614, 52 if rows.size() < 10 else 47)
	var rec := Store.record(Store.key(cur, Store.cfg("rev", false), Store.cfg("cls", "GT3")))
	_add(label("DEINE BESTZEIT", 18, DIM), x, 618)
	_add(label(Store.fmt(rec) + (" s" if rec > 0 else ""), 40, Color(1, .80, .2), ital), x, 636)
	_add(button("STARTEN", "start", true, 44), x + 290, 616, 324, 92)
	_add(button("Tisch / Position", "go:place", false, 26), 34, 780, 250, 78)
	_add(button("Steuerung & Optionen", "go:opts", false, 26), 296, 780, 320, 78)
	_add(button("Auto tunen" + ("  ●" if _tuned() else ""), "go:tune", false, 26), 628, 780, 260, 78)
	_add(button("Hilfe", "go:help", false, 26), 900, 780, 200, 78)
	_add(button("Beenden", "quit", false, 26), 1112, 780, 214, 78)
	if info != "":
		_add(label(info, 21, Color(1, .80, .2)), x, 722, 614, 40)

func _rows(rows: Array, x: float, y: float, w: float, step: float) -> void:
	for r in rows:
		if r[2] == "force":
			_add(label("Stärke", 25, DIM), x, y + 6)
			_add(Slide.new(self, "force", 0, 100, 1, force(), true), x + 190, y, 330, step - 8)
			_add(label("%d %%" % roundi(force()), 26, TXT, bold), x + 538, y + 4).name = "v_force"
			y += step
			continue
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
	_rows([["Lenkung", STEER[int(Store.cfg("steer", 0))], "steer"], ["Fahrhilfe", ASSIST[int(Store.cfg("assist", 1))], "assist"], ["Banden", on.call("barriers", true), "barriers"], ["Ideallinie", on.call("line", false), "line"], ["Vibration", on.call("haptic", true), "haptic"], ["Tempo", PACE[int(Store.cfg("pace", 2))], "pace"], ["Gegner fahren", FIGHT[int(Store.cfg("fight", 1))], "fight"], ["Motorsound", "%d %%" % int(Store.cfg("vol", 70)), "vol"]], 34, 172, 1000, 63)
	_add(label("Ohne Banden darfst du über Gras und Kies, wirst dort aber deutlich langsamer.", 22, DIM), 34, 690)
	_add(button("‹  Zurück", "back", true), 34, 780, 318, 78)

func _place() -> void:
	_head("STRECKE AUFSTELLEN")
	_add(label("1  FLÄCHE FINDEN", 22, DIM), 34, 170)
	_add(button("Tisch suchen", "findtable"), 34, 202, 312, 84)
	_add(button("Auf den Boden", "floor"), 358, 202, 312, 84)
	_add(button("3-Punkt-Messung", "measure", true), 682, 202, 312, 84)
	_add(button("Vor mich stellen", "infront"), 1006, 202, 320, 84)
	_add(label("Am genauesten ist die 3-Punkt-Messung. Schnell geht auch: Controller auf die Fläche legen und A drücken.", 20, DIM), 34, 292)
	_add(label("2  FEIN AUSRICHTEN", 22, DIM), 34, 336)
	for i in 4:
		_add(button(["Höhe −5 mm", "−1 mm", "+1 mm", "Höhe +5 mm"][i], ["nudge:-5", "nudge:-1", "nudge:1", "nudge:5"][i], false, 24), 34 + i * 162, 368, 150, 74)
	_add(button("Waagerecht", "flat", false, 24), 682, 368, 312, 74)
	var lk: bool = get_meta("lock", true)
	_add(button("Höhe fixiert: " + ("An" if lk else "Aus"), "lock", false, 24), 1006, 368, 320, 74)
	_add(label("3  GRÖSSE", 22, DIM), 34, 462)
	for i in 4:
		_add(button([["Kleiner Tisch\n1,0 m breit", "size:1.0"], ["Esstisch\n1,5 m breit", "size:1.5"], ["Großer Tisch\n2,0 m breit", "size:2.0"], ["Original 1:50\nauf dem Boden", "size:0"]][i][0], ["size:1.0", "size:1.5", "size:2.0", "size:0"][i], false, 24), 34 + i * 324, 494, 312, 92)
	_add(label("Grifftaste: verschieben und drehen. Beide Grifftasten: Größe. Rechter Stick: drehen und Größe. Linker Stick: Höhe.", 20, DIM), 34, 594)
	var l := label(info, 23, Color(1, .80, .2))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	_add(l, 34, 640, 1290, 100)
	_add(button("FERTIG", "placed", true, 36), 34, 780, 318, 78)

const PARTS := ["G", "L", "R", "l", "r", "X", "V", "v", "H", "h", "K", "k", "C", "U", "D", "B", "N", "g", "P", "Q", "W"]

func _build() -> void:
	var t := label("STRECKENBAU", 34, TXT, ital)
	_add(t, 34, 102)
	_add(button(str(build.name) + "  ✎", "bld:name", false, 22), 300, 106, 330, 42)
	var st := "%d Teile · %s m Strecke · %s × %s m" % [build.seq.length(), ("%.2f" % build.len).replace(".", ","), ("%.2f" % build.size.x).replace(".", ","), ("%.2f" % build.size.y).replace(".", ",")]
	_add(label(st, 23, DIM), 654, 108)
	for i in PARTS.size():
		var id: String = PARTS[i]
		var b := button("", "add:" + id)
		_add(b, 34 + (i % 11) * 118, 160 + (i / 11) * 150, 110, 138)
		var ic := PartIcon.new("UGD" if id == "X" else id)
		ic.position = Vector2(6, 6)
		ic.size = Vector2(98, 88)
		b.add_child(ic)
		var l := label("Brücke" if id == "X" else Pieces.DEF[id].n, 13, TXT, bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, 104)
		l.size = Vector2(110, 26)
		b.add_child(l)
	# Teilefolge
	var n: int = build.seq.length()
	var w := minf(44.0, 1290.0 / n)
	for i in n:
		var pc := Panel.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_theme_stylebox_override("panel", box(Color(.1, .45, .6) if i == build.sel else PANEL, Color(.6, .95, 1) if i == build.sel else LINE, 1))
		_add(pc, 34 + i * w, 466, w - 3, 44)
		var ic := PartIcon.new(build.seq[i])
		ic.position = Vector2(2, 3)
		ic.size = Vector2(w - 7, 38)
		pc.add_child(ic)
	_add(button("‹  Teil", "bld:left"), 34, 524, 150, 62)
	_add(button("Teil  ›", "bld:right"), 194, 524, 150, 62)
	_add(button("Ans Ende", "bld:end", false, 24), 354, 524, 160, 62)
	_add(button("Teil entfernen", "bld:del"), 524, 524, 250, 62)
	_add(button("Rückgängig", "bld:undo"), 784, 524, 200, 62)
	_add(button("Vorlage", "bld:tpl"), 994, 524, 160, 62)
	_add(button("Leeren", "bld:new"), 1164, 524, 162, 62)
	var ok: bool = build.closed and build.bad == 0
	var msg := "Strecke geschlossen, bereit zum Fahren!" if ok else ("Rote Teile überschneiden sich." if build.bad > 0 else "Noch offen: %s m bis zum Start.%s" % [("%.2f" % build.gap).replace(".", ","), " Du bist auf der Brücke." if build.level > 0 else ""])
	_add(label(msg, 27, Color(.35, 1, .5) if ok else (Color(1, .45, .4) if build.bad > 0 else Color(1, .8, .2)), bold), 34, 602)
	var l := label(info if info != "" else "Neue Teile kommen hinter das blaue Teil. Anwählen: auf ein Teil zeigen und Trigger, oder rechter Stick. A wiederholt das letzte Teil.", 20, DIM if info == "" else Color(1, .8, .2))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	_add(l, 34, 646, 1290, 60)
	_add(button("Automatisch schließen", "bld:close", not build.closed, 27), 34, 700, 400, 66)
	_add(button("Tisch / Position", "go:place", false, 26), 446, 700, 280, 66)
	if build.old:
		_add(button("Wirklich löschen?" if build.del else "Strecke löschen", "bld:erase", build.del, 26), 738, 700, 290, 66)
	if Pit.flips(build.seq[build.sel]):
		var left: bool = build.seq[build.sel] == build.seq[build.sel].to_lower()
		_add(button(("Box: " if Pit.is_pit(build.seq[build.sel]) else "Zuerst: ") + ("links" if left else "rechts"), "bld:flip", false, 26), 1040, 700, 286, 66)
	_add(button("SPEICHERN", "bld:save", ok, 32), 34, 784, 400, 78)
	_add(button("SPEICHERN & FAHREN", "bld:drive", ok, 32), 446, 784, 582, 78)
	_add(button("Abbrechen", "bld:cancel"), 1040, 784, 286, 78)

func _keys() -> void:
	_head("NAME DER STRECKE")
	var pc := Panel.new()
	pc.add_theme_stylebox_override("panel", box(PANEL, RED, 3))
	_add(pc, 34, 180, 1290, 90)
	_add(label(str(build.name) + "|", 48, TXT, bold), 60, 188)
	var rows := ["1234567890", "QWERTZUIOPÜ", "ASDFGHJKLÖÄ", "YXCVBNM-"]
	for y in rows.size():
		for x in rows[y].length():
			_add(button(rows[y][x], "key:" + rows[y][x], false, 34), 34 + x * 118 + (y % 2) * 20, 296 + y * 96, 108, 86)
	_add(button("⌫", "key:del", false, 34), 34 + 8 * 118 + 20, 584, 160, 86)
	_add(button("Leerzeichen", "key:space"), 34, 690, 800, 74)
	_add(button("FERTIG", "key:ok", true, 36), 1006, 780, 320, 78)

class PartIcon extends Control:
	var id: String
	func _init(i: String) -> void:
		id = i
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var b := Pieces.build(id)
		var c: PackedVector2Array = b.c
		c.append(b.end)
		var l := PackedVector2Array()
		var r := PackedVector2Array()
		var lo := Vector2(INF, INF)
		var hi := -lo
		for i in c.size():
			var k := mini(i, b.l.size() - 1)
			var t := (c[mini(i + 1, c.size() - 1)] - c[maxi(i - 1, 0)]).normalized()
			var s := Vector2(-t.y, t.x)
			l.append(c[i] - s * b.l[k])
			r.append(c[i] + s * b.r[k])
			for q in [l[i], r[i]]:
				lo = lo.min(q)
				hi = hi.max(q)
		# alle Bilder um 90° drehen, damit "vorwärts" nach oben zeigt
		var d := hi - lo
		var f := minf(size.x / maxf(d.y, .4), size.y / maxf(d.x, .34))
		var ctr := (lo + hi) * .5
		var map := func(q: Vector2) -> Vector2: return Vector2((q.y - ctr.y) * f, -(q.x - ctr.x) * f) + size * .5
		var road := PackedVector2Array()
		for q in l:
			road.append(map.call(q))
		var rr := r.duplicate()
		rr.reverse()
		for q in rr:
			road.append(map.call(q))
		var col := Color(.36, .38, .40)
		if id in ["U", "D", "UGD"]:
			col = Color(.30, .42, .62)
		elif id in ["K", "k"]:
			col = Color(.60, .34, .16)
		elif Pit.is_pit(id):
			col = Color(.16, .42, .56)
		elif id in ["C", "c"]:
			col = Color(.62, .16, .14)
		elif id in ["V", "v"]:
			col = Color(.22, .46, .34)
		elif id == "B":
			col = Color(.44, .36, .50)
		draw_colored_polygon(road, col)
		for e in [l, r]:
			var q := PackedVector2Array()
			for v in e:
				q.append(map.call(v))
			draw_polyline(q, Color(.93, .93, .93) if id != "S" else Color(1, .3, .25), 2.0, true)
		var m: Vector2 = size * .5
		if id in ["U", "D", "UGD", "B"] and size.x > 60:
			for k in (2 if id == "UGD" else 1):
				var y := m.y + (0 if id != "UGD" else (-18 + 36 * k))
				var up := -8.0 if id == "U" or id == "B" or id == "UGD" and k == 1 else 8.0
				draw_polyline(PackedVector2Array([Vector2(m.x - 12, y - up * .5), Vector2(m.x, y + up * .5), Vector2(m.x + 12, y - up * .5)]), Color.WHITE, 3.0, true)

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
	_legend(34, 164)
	var hl := label("• Der Trigger ist stufenlos: halb gedrückt ist halbes Gas.\n• Vor der Kurve bremsen. Zu schnell eingelenkt rutscht das Heck, dann gegenlenken.\n• Bei „Lenkrad“ hältst du beide Controller wie ein Lenkrad und drehst sie.\n• Sprit und Reifen: Durch die Einfahrt in die Boxengasse, in einer freien blauen Box anhalten, bis „Fertig“ erscheint. Weiche Reifen sind schneller, halten aber kürzer.\n• In der Schikane sind die rot-weißen Curbs der kürzere Weg, aber rutschig.\n• Dicht hinter einem Gegner hast du Windschatten und bist auf der Geraden schneller.\n• Eine Runde zählt nur, wenn du alle Streckenteile in der richtigen Richtung fährst.\n• Im Training fährt deine beste Runde als blauer Geist mit.", 22)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hl.add_theme_constant_override("line_spacing", -3)
	_add(hl, 34, 380, 1290, 320)
	_add(label("Unabhängiges, kostenloses Hobbyprojekt. Strecken, Autos, Grafik und Töne sind eigens für dieses Spiel entstanden.", 19, DIM), 34, 706)
	_add(button("Einführung starten", "intro:start"), 1008, 780, 318, 78)
	_add(button("‹  Zurück", "back", true), 34, 780, 318, 78)

func _tuned() -> bool:
	return tune_of(Store.cfg("cls", "GT3")).any(func(v): return int(v) != 0)

static func tune_of(c: String) -> Array:
	var t: Array = Store.cfg("tune", {}).get(c, [])
	return t if t.size() == Car.TUNE.size() else [0, 0, 0, 0, 0]

func _tune() -> void:
	var cls: String = Store.cfg("cls", "GT3")
	_head("AUTO TUNEN · " + cls_name(cls).to_upper())
	var t := tune_of(cls)
	_add(label("Jeder Vorteil kostet etwas. Die Einstellung gilt nur für diese Klasse und nur für dein Auto.", 22, DIM), 34, 160)
	for i in Car.TUNE.size():
		var d: Dictionary = Car.TUNE[i]
		var y := 206.0 + i * 92
		_add(label(d.n, 28, TXT, bold), 34, y + 12)
		_add(Slide.new(self, "tune%d" % i, -3, 3, 1, float(t[i]), false), 200, y, 560, 52)
		_add(label(d.a, 18, DIM), 200, y + 52)
		var r := label(d.b, 18, DIM)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_add(r, 460, y + 52, 300, 24)
	_add(label("SO FÄHRT DEIN AUTO", 22, DIM), 830, 206)
	var base: Array = Car.PHYS[cls] + [1.0]
	var now := Car.tuned(Car.PHYS[cls], t)
	var k := 0
	for q in [["Endtempo", 0, 1.10], ["Beschleunigung", 1, 1.22], ["Bremsen", 2, 1.18], ["Kurvenhalt", 3, 1.08], ["Wendigkeit", 4, 1.18], ["Sparsamkeit", 6, 1.24]]:
		var f: float = now[q[1]] / base[q[1]]
		if q[1] == 6:
			f = 1.0 / f
		var y := 246.0 + k * 66
		_add(label(q[0], 24), 830, y)
		var b := Panel.new()
		b.add_theme_stylebox_override("panel", box(PANEL, LINE, 1))
		_add(b, 1030, y + 6, 210, 24)
		var v := clampf((f - 1.0) / (float(q[2]) - 1.0), -1, 1) * 103.0
		var c := ColorRect.new()
		c.color = Color(.25, .85, .45) if v >= 0 else Color(1, .45, .2)
		if absf(v) > 1.0:
			_add(c, 1135 + minf(v, 0.0), y + 8, absf(v), 20)
		var z := ColorRect.new()
		z.color = TXT
		_add(z, 1134, y + 4, 2, 28)
		_add(label("%+d %%" % roundi((f - 1.0) * 100), 22, DIM if absf(v) < 1 else TXT, bold), 1252, y + 1)
		k += 1
	k = 0
	for p in [["Ausgewogen", "bal"], ["Enge Strecke", "turn"], ["Schnelle Strecke", "fast"], ["Langes Rennen", "long"]]:
		_add(button(p[0], "preset:" + p[1], false, 24), 34 + k * 324, 684, 312, 66)
		k += 1
	_add(button("‹  Zurück", "back", true), 34, 780, 318, 78)

func _intro() -> void:
	_head("WILLKOMMEN!")
	var l := label("Deine Strecke steht. In einer kurzen Einführung lernst du in einer Runde Gas geben, bremsen und lenken. Das dauert etwa eine Minute.", 32)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	_add(l, 34, 190, 1290, 140)
	_legend(34, 360)
	_add(button("EINFÜHRUNG STARTEN", "intro:start", true, 38), 34, 640, 640, 104)
	_add(button("Überspringen", "intro:skip", false, 30), 700, 640, 320, 104)

## Schieberegler, der auch mit dem Zeigestrahl gut zu treffen ist
class Slide extends Control:
	var ui: UI
	var key: String
	var lo: float
	var hi: float
	var st: float
	var val: float
	var live: bool
	var drag := false
	func _init(u: UI, k: String, a: float, b: float, step: float, v: float, lv: bool) -> void:
		ui = u
		key = k
		lo = a
		hi = b
		st = step
		val = v
		live = lv
	func _move(x: float) -> void:
		var v := clampf(snappedf(lerpf(lo, hi, (x - 26.0) / (size.x - 52.0)), st), lo, hi)
		if v != val:
			val = v
			queue_redraw()
			var l := ui.body.get_node_or_null("v_" + key)
			if live and l:
				l.text = "%d %%" % roundi(v)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			drag = e.pressed
			if e.pressed:
				_move(e.position.x)
			else:
				ui.action.emit("set:%s:%s" % [key, str(val)])
			accept_event()
		elif e is InputEventMouseMotion and drag:
			_move(e.position.x)
			accept_event()
	func _draw() -> void:
		var y := size.y * .5
		var f := (val - lo) / (hi - lo)
		var x := lerpf(26.0, size.x - 26.0, f)
		draw_style_box(UI.box(UI.PANEL, UI.LINE, 2), Rect2(0, 0, size.x, size.y))
		draw_line(Vector2(26, y), Vector2(size.x - 26, y), UI.LINE, 6)
		if lo < 0.0:
			for k in int((hi - lo) / st) + 1:
				var tx := lerpf(26.0, size.x - 26.0, float(k) / ((hi - lo) / st))
				draw_line(Vector2(tx, y - 11), Vector2(tx, y + 11), UI.DIM if k * 2 != int((hi - lo) / st) else UI.TXT, 3)
			draw_line(Vector2(size.x * .5, y), Vector2(x, y), UI.RED, 8)
		else:
			draw_line(Vector2(26, y), Vector2(x, y), UI.RED, 8)
		draw_circle(Vector2(x, y), minf(20.0, size.y * .42), UI.TXT, true, -1, true)
		draw_circle(Vector2(x, y), minf(13.0, size.y * .28), UI.RED, true, -1, true)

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
	if info != "":
		_add(label(info, 24, Color(1, .80, .2)), 34, 726)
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

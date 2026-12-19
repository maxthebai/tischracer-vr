class_name Pit
## Boxengassen: Form (für Baukasten und Originalstrecken) und Aufbau mit Garagen.

const LANE := .065       # halbe Breite der Gasse
# parts: Länge in Geraden, gap: Trennstreifen, taper: Ein-/Ausfahrt, bay: Versatz in die eigene Box
const SIZES := {
	"P": {n = "Box klein", parts = 2, gap = .025, taper = .34, bay = 0.0, slots = 2, pitch = .125},
	"Q": {n = "Box mittel", parts = 3, gap = .075, taper = .44, bay = .115, slots = 3, pitch = .170},
	"W": {n = "Box groß", parts = 5, gap = .200, taper = .64, bay = .115, slots = 5, pitch = .170},
}

static func flips(ch: String) -> bool:
	return is_pit(ch) or ch.to_upper() == "C"

static func is_pit(ch: String) -> bool:
	return SIZES.has(ch.to_upper())

## x in Metern ab Beginn: [Mitte der Gasse, Innenkante, Außenkante], gemessen ab Streckenmitte
static func profile(size: String, x: float, length: float, e: float) -> Vector3:
	var s: Dictionary = SIZES[size]
	var u: float = smoothstep(0.0, s.taper, x) * smoothstep(length, length - s.taper, x)
	var lat := lerpf(e - LANE, e + s.gap + LANE, u)
	var row: float = (s.slots - 1) * .5 * s.pitch + .085
	# außen trichterförmig: öffnet schneller, als die Gasse ausschert
	var v: float = smoothstep(0.0, s.taper * .72, x) * smoothstep(length, length - s.taper * .72, x)
	var go: float = maxf(e, lerpf(e - LANE, e + s.gap + LANE, v) + LANE) + s.bay * smoothstep(row + .12, row, absf(x - length * .5)) * u
	return Vector3(lat, lat - LANE, go)

## Beschreibung einer Gasse auf der Strecke.
static func lane(t: Track, i0: int, count: int, sg: float, size: String, edge: Callable) -> Dictionary:
	var s: Dictionary = SIZES[size]
	var length := 0.0
	var xs := [0.0]
	for k in count - 1:
		length += t.c[(i0 + k) % t.n].distance_to(t.c[(i0 + k + 1) % t.n])
		xs.append(length)
	var lat := PackedFloat32Array()
	var gi := PackedFloat32Array()
	var go := PackedFloat32Array()
	var ed := PackedFloat32Array()
	for k in count:
		var e: float = edge.call((i0 + k) % t.n)
		var p := profile(size, xs[k], length, e)
		lat.append(p.x)
		gi.append(p.y)
		go.append(p.z)
		ed.append(e)
	var slots := []
	for k in s.slots:
		var x: float = length * .5 + (k - (s.slots - 1) * .5) * s.pitch
		var q := 0
		while q < count - 2 and xs[q + 1] < x:
			q += 1
		slots.append(q + (x - xs[q]) / maxf(.001, xs[q + 1] - xs[q]))
	var merge := count - 1     # hier endet der Trennstreifen
	while merge > 1 and gi[merge] <= ed[merge] + .020:
		merge -= 1
	return {size = size, i0 = i0, len = count, sg = sg, i = (i0 + count / 2) % t.n, lat = lat, gi = gi, go = go, ed = ed, slots = slots, bay = s.bay, through = s.bay > 0.0, lane = true, hw = .060, pitch = s.pitch, merge = merge}

static func rel(l: Dictionary, i: int, n: int) -> int:
	return posmod(i - int(l.i0), n)

# ---------------------------------------------------------------- Aufbau

static func _cube(st: SurfaceTool, m: Transform3D, p: Vector3, s: Vector3, col: Color) -> void:
	# m: x entlang der Strecke, y hoch, z nach außen
	var h := s * .5
	st.set_color(col)
	for ax in 3:
		for sn: float in [-1.0, 1.0]:
			var nn := Vector3.ZERO
			nn[ax] = sn
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3]
			var o := p + nn * h[ax]
			st.set_normal((m.basis * nn).normalized())
			for q in [o - u - v, o + u - v, o + u + v, o - u - v, o + u + v, o - u + v]:
				st.add_vertex(m * q)

static func _cone(st: SurfaceTool, m: Transform3D, p: Vector3, r: float, h: float, col: Color, r2 := 0.0) -> void:
	st.set_color(col)
	for k in 9:
		var a := TAU * k / 9.0
		var b := TAU * (k + 1) / 9.0
		var u := Vector3(cos(a), 0, sin(a))
		var v := Vector3(cos(b), 0, sin(b))
		st.set_normal((m.basis * (u + v + Vector3.UP * .6)).normalized())
		var q := [p + u * r, p + v * r, p + v * r2 + Vector3.UP * h, p + u * r2 + Vector3.UP * h]
		for w in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(m * q[w])
		if r2 > 0.0:
			st.set_normal(m.basis.y)
			for w in [q[3], q[2], p + Vector3.UP * h]:
				st.add_vertex(m * w)

static func _man(st: SurfaceTool, m: Transform3D, p: Vector3, col: Color) -> void:
	_cube(st, m, p + Vector3(0, .0065, 0), Vector3(.0065, .013, .0055), Color(.10, .10, .13))
	_cube(st, m, p + Vector3(0, .0185, 0), Vector3(.0095, .012, .0065), col)
	_cone(st, m, p + Vector3(0, .0250, 0), .0040, .0075, Color(.95, .95, .95), .0030)

static func _text(parent: Node3D, t: String, pos: Vector3, basis: Basis, px: float, col := Color.WHITE) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://fonts/TitilliumWeb-BoldItalic.ttf")
	l.font_size = 64
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col
	l.render_priority = 2
	parent.add_child(l)
	l.transform = Transform3D(basis, pos)

static func decorate(t: Track, l: Dictionary, parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var de := SurfaceTool.new()
	de.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := t.n
	var y0: float = t.h[l.i] if t.custom else 0.0
	var frame := func(x: float) -> Transform3D:
		var a := clampi(floori(x), 0, int(l.len) - 1)
		var i: int = (int(l.i0) + a) % n
		var tg := t.tangent(i)
		var p: Vector2 = t.c[i] + tg * (x - a) * t.ds
		var o: Vector2 = t.side(i) * float(l.sg)
		return Transform3D(Basis(Vector3(tg.x, 0, tg.y), Vector3.UP, Vector3(o.x, 0, o.y)), Vector3(p.x, y0, p.y))
	var rect := func(m: Transform3D, a: float, b: float, u: float, v: float, col: Color):
		de.set_color(col)
		for q in [[a, u], [b, u], [b, v], [a, u], [b, v], [a, v]]:
			de.add_vertex(m * Vector3(q[0], .0016, q[1]))
	# Schrift liest man vom Spieler aus (unten im Bild)
	var floor_text := func(s: String, m: Transform3D, z: float, px: float, col: Color):
		var x := m.basis.x
		if x.x < 0.0:
			x = -x
		_text(parent, s, m * Vector3(0, .0024, z), Basis(x, Vector3.UP.cross(x), Vector3.UP), px, col)
	var num: int = l.slots.size()
	for k in num:
		var m: Transform3D = frame.call(l.slots[k])
		var a := clampi(floori(l.slots[k]), 0, int(l.len) - 1)
		var bz: float = l.lat[a] + l.bay
		var gz: float = l.go[a] + .010
		var w: float = float(l.pitch) * .5 - .006
		var hb := .047 if l.lane else .036
		rect.call(m, -w, w, bz - hb, bz + hb, Color(.05, .20, .48, .50))
		for e in [[-w, -w + .0035, bz - hb, bz + hb], [w - .0035, w, bz - hb, bz + hb], [-w, w, bz + hb - .0035, bz + hb]]:
			rect.call(m, e[0], e[1], e[2], e[3], Color(1, .82, .1, .95))
		rect.call(m, .020, .024, bz - .016, bz + .016, Color(1, 1, 1, .8))   # Haltelinie
		floor_text.call(str(k + 1), m.translated_local(Vector3(-.026, 0, 0)), bz, .00050, Color(1, 1, 1, .95))
		if not l.lane:
			continue
		# Garage: Rückwand, Trennwände, schmales Dach, damit man das Auto sieht
		var W: float = l.pitch
		var main := Color(.86, .88, .90)
		_cube(st, m, Vector3(0, .016, gz + .030), Vector3(W, .032, .005), main)
		_cube(st, m, Vector3(0, .0008, gz + .010), Vector3(W, .0016, .040), Color(.30, .31, .33))
		for e: float in ([-.5, .5] if k == num - 1 else [-.5]):
			_cube(st, m, Vector3(e * W, .016, gz + .012), Vector3(.005, .032, .038), main)
		_cube(st, m, Vector3(0, .0335, gz + .016), Vector3(W + .005, .004, .034), Color(.16, .17, .19))
		_cube(st, m, Vector3(0, .0320, gz - .0020), Vector3(W + .005, .010, .004), Color(.80, .05, .05))
		var front := Basis(m.basis.x, Vector3.UP, m.basis.x.cross(Vector3.UP))
		if front.z.dot(m.basis.z) > 0.0:
			front = Basis(-m.basis.x, Vector3.UP, (-m.basis.x).cross(Vector3.UP))
		_text(parent, "BOX %d" % (k + 1), m * Vector3(0, .0320, gz - .0045), front, .00014)
		var roof_x := m.basis.x if m.basis.x.x >= 0.0 else -m.basis.x
		_text(parent, str(k + 1), m * Vector3(0, .0362, gz + .016), Basis(roof_x, Vector3.UP.cross(roof_x), Vector3.UP), .00036)
		var team: Color = [Color(.95, .75, .05), Color(.10, .30, .85), Color(.30, .75, .10), Color(.92, .92, .92), Color(.95, .42, .05)][k % 5]
		_man(st, m, Vector3(-W * .30, .0016, gz + .006), team)
		_man(st, m, Vector3(W * .22, .0016, gz + .010), team)
		for q in 3:
			_cone(st, m, Vector3(W * .36, .0016 + q * .0050, gz + .016), .0068, .0046, Color(.07, .07, .08), .0068)
		_cube(st, m, Vector3(-W * .08, .0080, gz + .020), Vector3(.018, .014, .010), Color(.75, .08, .07))   # Werkzeugwagen
	if l.lane:
		# Gasse: Ränder, Mittelstriche, Beschriftung, Schilder
		var mark := -1
		for k in int(l.len) - 1:
			var i: int = (int(l.i0) + k) % n
			var j := (i + 1) % n
			var strip := func(za: float, zb: float, w: float, col: Color):
				var p := [t.c[i] + t.side(i) * float(l.sg) * (za - w), t.c[j] + t.side(j) * float(l.sg) * (zb - w), t.c[j] + t.side(j) * float(l.sg) * (zb + w), t.c[i] + t.side(i) * float(l.sg) * (za + w)]
				de.set_color(col)
				for q in [0, 1, 2, 0, 2, 3]:
					de.add_vertex(Vector3(p[q].x, y0 + .0015, p[q].y))
			var open: bool = l.gi[k] < l.ed[k] + .02
			if open and l.go[k] > l.ed[k] + .004 and k % 3 != 0:      # gestrichelt: hier darf man wechseln
				strip.call(l.ed[k] - .004, l.ed[k + 1] - .004, .0016, Color(1, 1, 1, .9))
			if not open:
				if mark < 0:
					mark = k
				strip.call(l.gi[k] + .004, l.gi[k + 1] + .004, .0014, Color(1, 1, 1, .85))
				if l.through:
					if k % 4 < 2:
						strip.call(l.lat[k] + Pit.LANE - .004, l.lat[k + 1] + Pit.LANE - .004, .0014, Color(1, .82, .1, .9))
		if mark > 0:
			var tx := minf(maxf(0.0, mark - .02 / t.ds), l.slots[0] - (float(l.pitch) * .5 + .055) / t.ds)
			var m1: Transform3D = frame.call(tx)
			floor_text.call("PIT", m1, l.lat[clampi(int(tx) + (2 if l.through else 0), 0, l.len - 1)], .00075 if l.through else .00060, Color(1, 1, 1, .95))
			var k2: int = int(l.len) - mark
			# Tempo-Schild am Beginn, Ampel an der Ausfahrt
			var s1: Transform3D = frame.call(float(mark + 3))
			var z1: float = l.ed[mark + 3] + maxf(.010, (l.gi[mark + 3] - l.ed[mark + 3]) * .5)
			_cube(st, s1, Vector3(0, .022, z1), Vector3(.0022, .044, .0022), Color(.6, .6, .62))
			_cube(st, s1, Vector3(-.0012, .046, z1), Vector3(.002, .020, .020), Color(.85, .05, .05))
			_cube(st, s1, Vector3(-.0022, .046, z1), Vector3(.002, .014, .014), Color(.95, .95, .95))
			var s2: Transform3D = frame.call(float(k2 - 3))
			var z2: float = l.ed[k2 - 3] + maxf(.010, (l.gi[k2 - 3] - l.ed[k2 - 3]) * .5)
			_cube(st, s2, Vector3(0, .020, z2), Vector3(.0025, .040, .0025), Color(.2, .2, .22))
			_cube(st, s2, Vector3(0, .042, z2), Vector3(.007, .018, .008), Color(.06, .06, .07))
			_cube(st, s2, Vector3(-.0036, .0385, z2), Vector3(.0012, .006, .006), Color(.1, .95, .25))
			_cube(st, s2, Vector3(-.0036, .0465, z2), Vector3(.0012, .006, .006), Color(.30, .03, .03))
		# Trennstreifen: Kommandostand und Bäume, wenn Platz ist
		var mid: int = int(l.len) / 2
		var gapw: float = l.gi[mid] - l.ed[mid]
		if gapw > .05:
			var zc: float = l.ed[mid] + gapw * .5
			for e: float in ([-.16, .0, .16] if gapw < .12 else [-.34, -.17, .0, .17, .34]):
				var mm: Transform3D = frame.call(mid + e / t.ds)
				_cube(st, mm, Vector3(0, .012, zc), Vector3(.050, .018, .016), Color(.15, .16, .18))
				_cube(st, mm, Vector3(0, .0215, zc), Vector3(.046, .002, .020), Color(.85, .87, .9))
				_cube(st, mm, Vector3(0, .042, zc), Vector3(.054, .0025, .028), Color(.80, .05, .05))
				for q: float in [-.024, .024]:
					_cube(st, mm, Vector3(q, .030, zc), Vector3(.0018, .024, .0018), Color(.5, .5, .52))
				_man(st, mm, Vector3(-.010, .004, zc + .014), Color(.80, .05, .05))
				_man(st, mm, Vector3(.012, .004, zc + .014), Color(.92, .92, .92))
			if gapw > .12:
				for e in 9:
					var x := mid + (e - 4) * .20 / t.ds + (.06 / t.ds if e % 2 else 0.0)
					if x < 3 or x > int(l.len) - 4:
						continue
					var q := int(x)
					if l.gi[q] - l.ed[q] < .14:
						continue
					var mt: Transform3D = frame.call(x)
					var z: float = l.ed[q] + .032
					_cube(st, mt, Vector3(0, .009, z), Vector3(.004, .012, .004), Color(.35, .22, .12))
					_cone(st, mt, Vector3(0, .013, z), .015, .020, Color(.10, .36, .14))
					_cone(st, mt, Vector3(0, .024, z), .011, .020, Color(.13, .44, .17))
	var a := MeshInstance3D.new()
	a.mesh = st.commit()
	a.material_override = Track._barrier_material()
	parent.add_child(a)
	var b := MeshInstance3D.new()
	b.mesh = de.commit()
	b.material_override = Track._decal()
	parent.add_child(b)

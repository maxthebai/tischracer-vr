class_name Track extends Node3D
## Eine Strecke in Brett-Koordinaten (Meter, x rechts, z zum Spieler).

const IDS := ["tannengrund", "hafenring", "duenenlauf", "frostbogen", "vulkania", "albtraum", "viadukt", "steilwand"]
const CELL := 0.1

var id := ""
var title := ""
var maker := ""
var size := Vector2(3, 2)
var length := 0.0
var reverse := false
var c := PackedVector2Array()      # Mittellinie, Index 0 = Start/Ziel
var line := PackedVector2Array()   # Ideallinie
var outer := PackedVector2Array()
var inner := PackedVector2Array()
var n := 0
var kappa := PackedFloat32Array()  # Krümmung der Ideallinie
var ds := 0.02
var line_ds := 0.02
var _seg_a := PackedVector2Array()
var _seg_b := PackedVector2Array()
var _seg_i := PackedInt32Array()   # Index der Mittellinie (-1 = gilt überall)
var _seg_k := PackedByteArray()    # 1 = Geländer, immer aktiv
var _grid := {}
var barriers_node: MeshInstance3D
var rails_node: MeshInstance3D
var line_node: MeshInstance3D
var pit_node: Node3D

# nur Baukasten-Strecken
var custom := false
var closed := true
var seq := ""
var h := PackedFloat32Array()      # Höhe der Mittellinie
var bank := PackedFloat32Array()   # Überhöhung, >0 = Rechtskurve
var wl := PackedFloat32Array()     # Breite nach links / rechts
var wr := PackedFloat32Array()
var part := PackedInt32Array()
var center := Vector2.ZERO
var gripf := PackedFloat32Array()

var _room := PackedVector2Array()  # erlaubter Versatz zur Ideallinie (min, max)
var _llat := PackedFloat32Array()  # Lage der Ideallinie neben der Mittellinie

# Box: i0..i1 Bereich, i Halteplatz, off seitlicher Versatz je Index
var pit := {}
var lanes: Array = []
var _kerb := PackedInt32Array()

## Unbekannte IDs (z. B. aus alten Spielständen) landen auf der ersten Strecke.
static func valid(track_id: String) -> String:
	return track_id if track_id in IDS or Store.data.get("own", {}).has(track_id) else IDS[0]

static func read(track_id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tracks/%s.json" % track_id))

static func pts(a: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	r.resize(a.size() / 2)
	for i in r.size():
		r[i] = Vector2(a[i * 2], a[i * 2 + 1])
	return r

static func _flip(p: PackedVector2Array) -> PackedVector2Array:
	# Gegenrichtung, Index 0 bleibt auf der Startlinie
	var r := PackedVector2Array()
	for i in p.size():
		r.append(p[(p.size() - i) % p.size()])
	return r

func setup(track_id: String, rev: bool, with_visuals := true) -> void:
	if track_id.begins_with("own"):
		var o: Dictionary = Store.data.get("own", {}).get(track_id, {"name": "Eigenbau", "seq": Pieces.TEMPLATES["Oval"]})
		id = track_id
		title = o.name
		setup_custom(o.seq, rev, with_visuals, o.get("line", []))
		return
	id = track_id
	reverse = rev
	var d := read(track_id)
	title = d.name
	if d.has("seq"):      # feste Strecke aus Baukastenteilen
		setup_custom(d.seq, rev, with_visuals, d.get("line", []))
		maker = d.maker
		return
	maker = d.maker
	size = Vector2(d.w, d.h)
	length = d.length
	c = pts(d.c)
	line = pts(d.line)
	outer = pts(d.o)
	inner = pts(d.i)
	if rev:
		c = _flip(c)
		line = _flip(line)
	n = c.size()
	_measure()
	if d.has("wl"):
		wl = PackedFloat32Array(d.wl)
		wr = PackedFloat32Array(d.wr)
		if rev:
			var tmp := _flipf(wl)
			wl = _flipf(wr)
			wr = tmp
	if d.has("pitlane"):   # vorberechnet (tools/bake_pit.gd): Beginn, Länge, Seite, Größe
		var q: Array = d.pitlane
		_set_lane((n - int(q[0]) - int(q[1]) + 1 + n) % n if rev else int(q[0]), int(q[1]), -q[2] if rev else q[2], q[3])
	elif d.has("pit"):
		_side_pit((n - int(d.pit[0])) % n if rev else int(d.pit[0]), -d.pit[1] if rev else d.pit[1])
	else:
		_find_pit()
	for e in [outer, inner]:
		var gap := _openings(e)
		for i in e.size():
			if not gap.has(i):
				_add_seg(e[i], e[(i + 1) % e.size()], -1, 0)
	if pit.get("lane", false):
		var w := _lane_wall()
		for i in w.size() - 1:
			_add_seg(w[i], w[i + 1], -1, 0)
		for k in island(pit).size():
			_add_seg(island(pit)[k], island(pit)[(k + 1) % island(pit).size()], -1, 0)
	_rooms()
	if with_visuals:
		_build()

## Strecke aus Baukastenteilen. Offene Folgen sind nur zum Ansehen (Baumodus).
func setup_custom(s: String, rev: bool, with_visuals := true, saved_line := [], marked := {}) -> void:
	custom = true
	seq = s
	maker = "Eigenbau"
	reverse = rev
	var b := Pieces.build(s)
	closed = b.closed
	c = b.c
	h = b.h
	bank = b.bank
	wl = b.l
	wr = b.r
	part = b.part
	n = c.size()
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in n:
		lo = lo.min(c[i] - Vector2.ONE * maxf(wl[i], wr[i]))
		hi = hi.max(c[i] + Vector2.ONE * maxf(wl[i], wr[i]))
	size = (hi - lo).max(Vector2(.3, .3))
	center = (hi + lo) * .5
	if closed and marked.is_empty():
		for i in n:
			c[i] -= center
	if closed and rev:
		c = _flip(c)
		h = _flipf(h)
		bank = _flipf(bank)
		for i in n:
			bank[i] = -bank[i]
		var t := _flipf(wl)
		wl = _flipf(wr)
		wr = t
		var pr := PackedInt32Array()
		for i in n:
			pr.append(part[(n - i) % n])
		part = pr
	length = 0.0
	for i in (n if closed else n - 1):
		length += c[i].distance_to(c[(i + 1) % n])
	ds = length / n
	gripf.resize(n)
	for i in n:
		gripf[i] = 1.0 + 1.1 * absf(tan(bank[i]))
	_find_kerbs()
	if closed and marked.is_empty():
		if saved_line.size() == n:
			line = PackedVector2Array()
			var of: Array = _flipf(PackedFloat32Array(saved_line)) if rev else saved_line
			for i in n:
				line.append(c[i] + side(i) * (-of[i] if rev else of[i]))
		else:
			_optimise_line()
		_measure()
		_find_pit()
		_edges()
		_rooms()
	if with_visuals:
		_build_custom(marked)

static func _flipf(a: PackedFloat32Array) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	for i in a.size():
		r.append(a[(a.size() - i) % a.size()])
	return r

func _measure() -> void:
	ds = length / n
	var ll := 0.0
	for i in n:
		ll += line[i].distance_to(line[(i + 1) % n])
	line_ds = ll / n
	_curvature()

## Wie weit darf man links/rechts von der Ideallinie fahren?
func _rooms() -> void:
	_room.resize(n)
	_llat.resize(n)
	_llat.fill(INF)
	if wl.size() != n:
		return
	var m := 0
	for i in n:
		m = nearest(line[i], m if i > 0 else 0, 30 if i > 0 else n / 2)
		var s := side(m)
		var lat := (line[i] - c[m]).dot(s)
		_llat[m] = lat
		var lo := -minf(wl[m], .20) + .030
		var hi := minf(road_r(m), .23) - .030
		if custom:
			lo = -minf(road_l(m), .23) + .030
			if kerb_at(m) != 0:        # Bots bleiben neben den Curbs
				lo = maxf(lo, -Pieces.HW + .042)
				hi = minf(hi, Pieces.HW - .042)
		_room[i] = Vector2(minf(0.0, lo - lat), maxf(0.0, hi - lat))
	var last := 0.0
	for k in 2:
		for i in n:
			if _llat[i] == INF:
				_llat[i] = last
			last = _llat[i]
	# glätten, damit niemand an Ecken springt
	var r2 := _room.duplicate()
	for i in n:
		var a := _room[i]
		for k in range(-5, 6):
			var q := _room[(i + k + n) % n]
			a = Vector2(maxf(a.x, q.x), minf(a.y, q.y))
		r2[i] = a
	# in engen Kehren Abstand zur inneren Bande halten
	for i in n:
		var kp := 0.0
		for k in range(-9, 8):
			var q := kappa[(i + k + n) % n]
			if absf(q) > absf(kp):
				kp = q
		var push := .020 * smoothstep(2.2, 5.5, absf(kp))
		if kp > 0.0:
			r2[i] = Vector2(minf(r2[i].x, -push), minf(r2[i].y, -push))
		else:
			r2[i] = Vector2(maxf(r2[i].x, push), maxf(r2[i].y, push))
	_room = r2

## Fahrbahnbreite ohne Boxengasse
func road_l(i: int) -> float:
	return minf(wl[i], Pieces.HW) if custom and seq[part[i]] in ["p", "q", "w"] else wl[i]

func road_r(i: int) -> float:
	return minf(wr[i], Pieces.HW) if custom and seq[part[i]] in ["P", "Q", "W"] else wr[i]

## Curb in der Schikane: -1 links, 1 rechts, 0 keiner
func kerb_at(i: int) -> int:
	return _kerb[i] if custom and _kerb.size() == n else 0

func on_kerb(p: Vector2, i: int) -> bool:
	var k := kerb_at(i)
	return k != 0 and (p - c[i]).dot(side(i)) * k > Pieces.HW - Pieces.KERB

func _find_kerbs() -> void:
	_kerb.resize(n)
	_kerb.fill(0)
	for i in n:
		if seq[part[i]] in ["C", "c"]:
			var a := tangent((i + n - 2) % n).angle_to(tangent((i + 2) % n)) / (4 * ds)
			if absf(a) > 1.5:
				_kerb[i] = int(signf(a))

func line_room(i: int) -> Vector2:
	return _room[i]

func line_lat(i: int) -> float:
	return _llat[i]

func side(i: int) -> Vector2:
	var t := tangent(i)
	return Vector2(-t.y, t.x)

## Ideallinie als Versatz zur Mittellinie (für den Spielstand)
func line_offsets() -> Array:
	var o := []
	for i in n:
		o.append(snappedf((line[i] - c[i]).dot(side(i)), .0001))
	return o

func _optimise_line() -> void:
	var off := PackedFloat32Array()
	off.resize(n)
	for step_: int in [6, 3]:
		var ix := PackedInt32Array()
		for i in range(0, n - step_ / 2, step_):
			ix.append(i)
		var m := ix.size()
		var nr := PackedVector2Array()
		var p := PackedVector2Array()
		var o := PackedFloat32Array()
		for i in ix:
			nr.append(side(i))
			o.append(off[i])
			p.append(c[i] + side(i) * off[i])
		for it in (260 if step_ == 6 else 90):
			for k in m:
				var bend := p[(k + m - 2) % m] - 4.0 * p[(k + m - 1) % m] + 6.0 * p[k] - 4.0 * p[(k + 1) % m] + p[(k + 2) % m]
				var ins := .050 if kerb_at(ix[k]) != 0 else .038
				o[k] = clampf(o[k] - .11 * bend.dot(nr[k]), -road_l(ix[k]) + ins, road_r(ix[k]) - ins)
				p[k] = c[ix[k]] + nr[k] * o[k]
		for k in m:
			var a := ix[k]
			var e := ix[(k + 1) % m]
			var span := posmod(e - a, n)
			for j in span:
				off[(a + j) % n] = lerpf(o[k], o[(k + 1) % m], float(j) / span)
	for pass_ in 2:
		var t := off.duplicate()
		for i in n:
			t[i] = (off[(i + n - 2) % n] + off[(i + n - 1) % n] + off[i] + off[(i + 1) % n] + off[(i + 2) % n]) / 5.0
		off = t
	line = PackedVector2Array()
	for i in n:
		line.append(c[i] + side(i) * off[i])

func rail_at(i: int) -> bool:
	return h[i] > .016 or absf(bank[i]) > .06

func _edges() -> void:
	outer = PackedVector2Array()
	inner = PackedVector2Array()
	for i in n:
		outer.append(c[i] - side(i) * wl[i])
		inner.append(c[i] + side(i) * wr[i])
	for i in n:
		var k := 1 if rail_at(i) else 0
		_add_seg(outer[i], outer[(i + 1) % n], i, k)
		_add_seg(inner[i], inner[(i + 1) % n], i, k)
	for l in lanes:
		var isl := island(l)
		for k in isl.size():
			_add_seg(isl[k], isl[(k + 1) % isl.size()], l.i, 1)

## Trennstreifen zwischen Strecke und Boxengasse
func island(l: Dictionary) -> PackedVector2Array:
	var f := PackedVector2Array()
	var g := PackedVector2Array()
	for k in int(l.len):
		if l.gi[k] > l.ed[k] + .020:
			var i: int = (int(l.i0) + k) % n
			f.append(c[i] + side(i) * float(l.sg) * (l.ed[k] + .003))
			g.append(c[i] + side(i) * float(l.sg) * (l.gi[k] - .003))
	g.reverse()
	f.append_array(g)
	return f

## Originalstrecken: Wo ist die Bande für Ein- und Ausfahrt offen?
func _openings(e: PackedVector2Array) -> Dictionary:
	var out := {}
	if not pit.get("lane", false):
		return out
	for i in e.size():
		var m := (e[i] + e[(i + 1) % e.size()]) * .5
		for k in int(pit.len):
			var q: int = (int(pit.i0) + k) % n
			if c[q].distance_squared_to(m) < .12 and pit.go[k] > pit.ed[k] + .006 and pit.gi[k] < pit.ed[k] + .022:
				var d := m - c[q]
				if absf(d.dot(tangent(q))) < .016 and absf(d.dot(side(q)) * float(pit.sg) - pit.ed[k]) < .03:
					out[i] = true
					break
	return out

func _lane_wall() -> PackedVector2Array:
	var w := PackedVector2Array()
	for k in int(pit.len):
		if pit.go[k] > pit.ed[k] + .002:
			var i: int = (int(pit.i0) + k) % n
			w.append(c[i] + side(i) * float(pit.sg) * pit.go[k])
	return w

func _curvature() -> void:
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in n:
		var a := line[(i - 2 + n) % n]
		var b := line[i]
		var d := line[(i + 2) % n]
		raw[i] = (b - a).angle_to(d - b) / maxf(0.001, (a.distance_to(b) + b.distance_to(d)) * 0.5)
	kappa.resize(n)
	for i in n:
		var s := 0.0
		for k in range(-3, 4):
			s += raw[(i + k + n) % n]
		kappa[i] = s / 7.0

func _add_seg(a: Vector2, b: Vector2, ci: int, kind: int) -> void:
	var idx := _seg_a.size()
	_seg_a.append(a)
	_seg_b.append(b)
	_seg_i.append(ci)
	_seg_k.append(kind)
	var lo := a.min(b) - Vector2(0.035, 0.035)
	var hi := a.max(b) + Vector2(0.035, 0.035)
	for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for gy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var key := Vector2i(gx, gy)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(idx)

## Kreis gegen Banden: liefert [Verschiebung, Normale] oder leer.
func hit(p: Vector2, r: float, at := 0, all := true) -> Array:
	var best := r
	var nor := Vector2.ZERO
	for i: int in _grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		if _seg_i[i] >= 0:
			if not all and _seg_k[i] == 0:
				continue
			var gap := absi(_seg_i[i] - at)
			if mini(gap, n - gap) > 26:
				continue   # andere Ebene oder anderer Streckenteil
		elif not all:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, _seg_a[i], _seg_b[i])
		var d := p.distance_to(q)
		if d < best and d > 0.00001:
			best = d
			nor = (p - q) / d
	if best < r:
		return [nor * (r - best), nor]
	return []

func on_asphalt(p: Vector2, i := -1) -> bool:
	if custom:
		if i < 0:
			i = nearest_all(p)
		var lat := (p - c[i]).dot(side(i))
		return lat > -wl[i] and lat < wr[i] and p.distance_to(c[i]) < maxf(wl[i], wr[i]) + .1
	if i >= 0 and in_lane(p, i):
		return true
	return Geometry2D.is_point_in_polygon(p, outer) and not Geometry2D.is_point_in_polygon(p, inner)

## [Höhe, Gradient] der Fahrbahn unter p
func ground(p: Vector2, i: int) -> Array:
	if not custom:
		return [0.0, Vector2.ZERO]
	var j := (i + 1) % n
	var k := (i + n - 1) % n
	var t := tangent(i)
	var s := Vector2(-t.y, t.x)
	var d := p - c[i]
	var slope := (h[j] - h[k]) / maxf(.01, c[j].distance_to(c[k]))
	var al := clampf(d.dot(t), -ds, ds)
	var o := j if al > 0 else k
	var f := absf(al) / ds
	var tb := lerpf(tan(bank[i]), tan(bank[o]), f)
	var lat := clampf(d.dot(s), -Pieces.HW, Pieces.HW)
	return [lerpf(h[i], h[o], f) + absf(tb) * Pieces.HW - lat * tb, t * slope - s * tb]

func nearest(p: Vector2, hint: int, window: int) -> int:
	var best := hint
	var bd := INF
	for k in range(-window, window + 1):
		var i := (hint + k + n * 2) % n
		var d := c[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best

func nearest_all(p: Vector2) -> int:
	return nearest(p, 0, n / 2)

func tangent(i: int) -> Vector2:
	if custom and not closed:
		return (c[mini(i + 1, n - 1)] - c[maxi(i - 1, 0)]).normalized()
	if custom:
		return (c[(i + 1) % n] - c[(i - 1 + n) % n]).normalized()
	return (c[(i + 2) % n] - c[(i - 2 + n) % n]).normalized()

## Startplatz (Position, Winkel)
func grid_slot(slot: int) -> Array:
	var i := (n - int((0.085 + slot * 0.085) / ds)) % n
	var t := tangent(i)
	var side := Vector2(-t.y, t.x) * (0.055 if slot % 2 else -0.055)
	return [c[i] + side, t.angle(), i]

## Geschwindigkeitsprofil der Ideallinie für ein Fahrzeug
func speed_profile(vmax: float, grip: float, brake: float, accel: float) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(n)
	for i in n:
		v[i] = minf(vmax, sqrt(grip * (gripf[i] if custom else 1.0) / maxf(absf(kappa[i]), 0.01)))
	for pass_ in 2:
		for k in range(n - 1, -1, -1):
			v[k] = minf(v[k], sqrt(v[(k + 1) % n] ** 2 + 2.0 * brake * line_ds))
	for pass_ in 2:
		for k in n:
			var j := (k + 1) % n
			var a := accel * (1.0 - (v[k] / vmax) ** 2)
			v[j] = minf(v[j], sqrt(v[k] ** 2 + 2.0 * maxf(a, 0.02) * line_ds))
	return v

# ---------------------------------------------------------------- Boxengasse

func _find_lanes() -> void:
	lanes = []
	var i := 0
	var done := {}
	while i < n:
		var ch := seq[part[i]]
		if Pit.is_pit(ch) and not done.has(part[i]):
			done[part[i]] = true
			var m := 0
			while m < n and part[(i + m) % n] == part[i]:
				m += 1
			if i == 0:   # Teil liegt über der Nahtstelle
				var b := 0
				while b < n - m and part[(n - 1 - b) % n] == part[0]:
					b += 1
				if b > 0:
					lanes.append(_lane_at((n - b) % n, m + b, ch))
					i += m
					continue
			lanes.append(_lane_at(i, m, ch))
			i += m
		else:
			i += 1

func _lane_at(i: int, m: int, ch: String) -> Dictionary:
	var sg := 1.0 if ch == ch.to_upper() else -1.0
	if reverse:
		sg = -sg
	return Pit.lane(self, i, m, sg, ch.to_upper(), func(_q): return Pieces.HW)

func _set_lane(i0: int, count: int, sg: float, size_id: String) -> void:
	var e := PackedFloat32Array()
	for k in count:
		e.append(_width((i0 + k) % n, sg))
	for pass_ in 3:
		var f := e.duplicate()
		for k in count:
			f[k] = (e[maxi(0, k - 1)] + e[k] + e[mini(count - 1, k + 1)]) / 3.0
		e = f
	pit = Pit.lane(self, i0, count, sg, size_id, func(q): return e[posmod(q - i0, n)])
	lanes = [pit]

func _find_pit() -> void:
	pit = {}
	if custom:
		_find_lanes()
		if not lanes.is_empty():
			pit = lanes[0]
			return
	# sonst: Haltefläche am Rand des geradesten Stücks kurz nach (oder vor) dem Start
	var L := int(.24 / ds)
	var best := -INF
	for o in range(int(-2.2 / ds), int(2.6 / ds)):
		if o > int(-1.0 / ds) and o < int(.42 / ds):
			continue
		var i := (o + n * 3) % n
		var bend := 0.0
		var ok := true
		for k in range(-int(.62 / ds), int(.62 / ds), 3):   # auch An- und Abfahrt möglichst gerade
			var q := (i + k + n) % n
			bend += absf(tangent(q).angle_to(tangent((q + 3) % n))) * (1.0 if absi(k) < L else .45)
		for k in range(-L, L + 1, 3):
			var q := (i + k + n) % n
			if custom and (rail_at(q) or absf(h[q]) > .004 or minf(wl[q], wr[q]) < .12):
				ok = false
		if not ok:
			continue
		var roofed := 0.0
		if custom:
			for q in range(0, n, 4):
				if h[q] > .05 and c[q].distance_to(c[i]) < .42:
					roofed = 1.2   # nicht unter eine Brücke legen, wenn es anders geht
		for sg: float in [-1.0, 1.0]:
			var w := _width(i, sg)
			for k: int in [-L, -L / 2, L / 2, L]:
				w = minf(w, _width((i + k + n) % n, sg))
			var ll := 0.0
			for k in range(-L, L + 1, 4):
				var q := (i + k + n) % n
				ll += (line[q] - c[q]).dot(side(q)) * sg
			ll /= (L * 2 / 4 + 1)
			var score := -bend * 2.5 + minf(w, .16) * 5.0 - maxf(0, ll + .03) * 4.0 - absf(o * ds) * .04 - roofed
			if score > best:
				best = score
				_side_pit(i, sg * (w - .042))

func _side_pit(i: int, lat: float) -> void:
	var R := int(.62 / ds)
	var la := PackedFloat32Array()
	var go := PackedFloat32Array()
	for k in range(-R, R + 1):
		la.append(absf(lat) * smoothstep(1.0, .45, absf(k) / float(R)))
		go.append(_width((i + k + n) % n, signf(lat)))
	var sp := .128 / ds
	pit = {size = "", i = i, i0 = (i - R + n) % n, len = R * 2 + 1, sg = signf(lat), lat = la, gi = la, go = go, ed = go, slots = [R - sp, float(R), R + sp], bay = 0.0, through = false, lane = false, hw = .040, pitch = .128}

func _width(i: int, sg: float) -> float:
	if wl.size() == n:
		return wr[i] if sg > 0 else wl[i]
	var s := side(i) * sg
	var w := .06
	while w < .3 and on_asphalt(c[i] + s * w):
		w += .006
	return w

## Steht p in der Box?
func in_pit(p: Vector2, i: int, tol := 1.0) -> bool:
	if pit.is_empty():
		return false
	var k := Pit.rel(pit, i, n)
	if k >= int(pit.len):
		return false
	var a := (p - c[i]).dot(side(i)) * float(pit.sg)
	if absf(a - pit.lat[k] - pit.bay) > pit.hw * tol:
		return false
	for s: float in pit.slots:
		if absf(k - s) * ds < (.075 if pit.through else float(pit.pitch) * .55) * tol:
			return true
	return false

## Fährt p in der abgetrennten Gasse (Tempolimit)?
func in_lane(p: Vector2, i: int) -> bool:
	if not pit.get("lane", false):
		return false
	var k := Pit.rel(pit, i, n)
	if k >= int(pit.len):
		return false
	var a := (p - c[i]).dot(side(i)) * float(pit.sg)
	return a > pit.ed[k] + .012 and a < pit.go[k]

## So weit darf ein Auto von der Mittellinie entfernt sein, ohne als verirrt zu gelten.
func reach(i: int) -> float:
	var k := Pit.rel(pit, i, n) if not pit.is_empty() else n
	return .30 if k >= n or k >= int(pit.len) else maxf(.30, pit.go[k] + .08)

func pit_point(x: float, shift := 0.0) -> Vector2:
	var a := clampi(floori(x), 0, int(pit.len) - 2)
	var fr := x - a
	var i: int = (int(pit.i0) + a) % n
	var j := (i + 1) % n
	var lat: float = (lerpf(pit.lat[a], pit.lat[a + 1], fr) + shift) * float(pit.sg)
	return c[i].lerp(c[j], fr) + side(i).slerp(side(j), fr) * lat

func _build_pit() -> void:
	if pit.is_empty():
		return
	pit_node = Node3D.new()
	add_child(pit_node)
	for l in (lanes if not lanes.is_empty() else [pit]):
		Pit.decorate(self, l, pit_node)

## Fahrbahn der Gasse (beide Streckenarten)
func _lane_surface(l: Dictionary, tint := Color.WHITE) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := (h[l.i] if custom else 0.0) + (.0001 if custom else .0009)
	st.set_color(tint)
	st.set_normal(Vector3.UP)
	for k in int(l.len) - 1:
		if l.go[k] < l.ed[k] + .001 and l.go[k + 1] < l.ed[k + 1] + .001:
			continue
		var i: int = (int(l.i0) + k) % n
		var j := (i + 1) % n
		var a := side(i) * float(l.sg)
		var b := side(j) * float(l.sg)
		var lo := -.0002 if custom else -.012
		var v := [c[i] + a * (l.gi[k] if l.gi[k] > l.ed[k] + .020 else l.ed[k] + lo), c[j] + b * (l.gi[k + 1] if l.gi[k + 1] > l.ed[k + 1] + .020 else l.ed[k + 1] + lo), c[j] + b * l.go[k + 1], c[i] + a * l.go[k]]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_uv(v[q] / .5)
			st.add_vertex(_v3(v[q], y))
	var m := road_material()
	m.albedo_color = Color(1.28, 1.28, 1.30)
	_mesh(st, m)

static func road_material() -> StandardMaterial3D:
	var rm := StandardMaterial3D.new()
	rm.albedo_texture = load("res://tracks/asphalt.png")
	rm.vertex_color_use_as_albedo = true
	rm.roughness = .85
	rm.metallic_specular = .25
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return rm

static func _decal() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# ---------------------------------------------------------------- Aufbau

func _build() -> void:
	var tex: Texture2D = load("res://tracks/%s.png" % id)
	var top := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	top.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	top.material_override = m
	add_child(top)
	var mat := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x + 0.012, 0.006, size.y + 0.012)
	mat.mesh = bm
	mat.position.y = -0.0035
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.03, 0.03, 0.035)
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.material_override = mm
	add_child(mat)
	_build_barriers()
	_build_line()
	_build_pit()

static func _barrier_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _mesh(st: SurfaceTool, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)
	return mi

func _build_barriers() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_barrier(st, outer, 1.0)
	_barrier(st, inner, -1.0)
	if pit.get("lane", false):
		var w := _lane_wall()
		var nor := PackedVector2Array()
		var y := PackedFloat32Array()
		for i in w.size():
			var t := (w[mini(i + 1, w.size() - 1)] - w[maxi(i - 1, 0)]).normalized()
			nor.append(Vector2(-t.y, t.x) * float(pit.sg))
			y.append(0.0)
		_wall(st, w, nor, y, func(i): return i < w.size() - 1)
		_island(st, island(pit), 0.0)
		_lane_surface(pit)
	barriers_node = _mesh(st, _barrier_material())

func _barrier(st: SurfaceTool, e: PackedVector2Array, dir: float) -> void:
	var cnt := e.size()
	var area := 0.0
	for i in cnt:
		area += e[i].cross(e[(i + 1) % cnt])
	var out := signf(area) * dir   # Richtung weg vom Asphalt
	var nor := PackedVector2Array()
	var y := PackedFloat32Array()
	for i in cnt:
		var t := (e[(i + 1) % cnt] - e[(i - 1 + cnt) % cnt]).normalized()
		nor.append(Vector2(t.y, -t.x) * out)
		y.append(0.0)
	var gap := _openings(e)
	_wall(st, e, nor, y, func(i): return not gap.has(i))

func _wall(st: SurfaceTool, e: PackedVector2Array, nor: PackedVector2Array, y: PackedFloat32Array, want: Callable) -> void:
	var cnt := e.size()
	var total := 0.0
	for i in cnt:
		total += e[i].distance_to(e[(i + 1) % cnt])
	var block := total / (2.0 * maxf(1.0, roundf(total / 0.09)))
	var curved := PackedByteArray()
	for i in cnt:
		var a := e[(i - 6 + cnt) % cnt]
		var b := e[(i + 6) % cnt]
		curved.append(1 if absf((e[i] - a).angle_to(b - e[i])) > 0.28 else 0)
	var prof := [[0.0, 0.0], [0.001, 0.008], [0.003, 0.0105], [0.006, 0.0105], [0.008, 0.008], [0.009, 0.0]]
	var s := 0.0
	for i in cnt:
		var j := (i + 1) % cnt
		var blk := int(s / block)
		s += e[i].distance_to(e[j])
		if not want.call(i):
			continue
		var near := curved[i] == 1 or curved[(i + 12) % cnt] == 1 or curved[(i - 12 + cnt) % cnt] == 1
		var col: Color
		if near:
			col = Color(0.80, 0.02, 0.02) if blk % 2 else Color(0.90, 0.92, 0.92)
		else:
			col = Color(0.05, 0.05, 0.055) if blk % 2 else Color(0.62, 0.64, 0.66)
		for k in prof.size() - 1:
			var p0: Array = prof[k]
			var p1: Array = prof[k + 1]
			var v := [_v3(e[i] + nor[i] * p0[0], y[i] + p0[1]), _v3(e[j] + nor[j] * p0[0], y[j] + p0[1]), _v3(e[j] + nor[j] * p1[0], y[j] + p1[1]), _v3(e[i] + nor[i] * p1[0], y[i] + p1[1])]
			var fn := Vector3(nor[i].x * -(p1[1] - p0[1]), p1[0] - p0[0], nor[i].y * -(p1[1] - p0[1])).normalized()
			st.set_color(col)
			st.set_normal(fn)
			for q in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[q])

# ---------------------------------------------------------------- Baukasten-Optik

## Höhe am Rand (lat von links negativ bis rechts positiv)
func _hy(i: int, lat: float) -> float:
	var tb := tan(bank[i])
	return h[i] + absf(tb) * Pieces.HW - clampf(lat, -Pieces.HW, Pieces.HW) * tb

func _open(i: int, sd: float) -> bool:
	for l in lanes:
		if l.sg == sd:
			var k := Pit.rel(l, i, n)
			if k < int(l.len) and l.go[k] > l.ed[k] + .006 and l.gi[k] < l.ed[k] + .022:
				return true
	return false

func _build_custom(marked: Dictionary) -> void:
	if lanes.is_empty():
		_find_lanes()
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deco := SurfaceTool.new()
	deco.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := n if closed else n - 1
	var e := Pieces.build(seq) if not closed else {}
	for i in range(0, n):
		var j := (i + 1) % n
		var cj := c[j]
		var sj := side(j)
		var hj := j
		if i >= last:      # offenes Ende bis zur Kante
			cj = e.end
			sj = Vector2(-sin(e.ang), cos(e.ang))
			hj = i
		var si := side(i)
		var ch := seq[part[i]]
		var bad: bool = marked.has(part[i])
		var tint := Color(1, .38, .34) if bad and marked[part[i]] == "bad" else (Color(.62, .95, 1.0) if bad else Color.WHITE)
		# Querschnitt: links -> rechts
		var li := road_l(i)
		var lj := road_l(hj)
		var ri := road_r(i)
		var rj := road_r(hj)
		var kb := kerb_at(i)
		if kb != 0 or kerb_at(hj) != 0:      # breiter rot-weißer Curb, überfahrbar
			var kd := kb if kb != 0 else kerb_at(hj)
			var k0 := Pieces.HW - Pieces.KERB if kb != 0 else Pieces.HW - .019
			var k1 := Pieces.HW - Pieces.KERB if kerb_at(hj) != 0 else Pieces.HW - .019
			solid.set_color(Color(.86, .06, .05) if (i / 2) % 2 else Color(.95, .95, .95))
			solid.set_normal(Vector3.UP)
			var kv := [c[i] + si * kd * k0, cj + sj * kd * k1, cj + sj * kd * (Pieces.HW - .018), c[i] + si * kd * (Pieces.HW - .018)]
			var kh := [.0006, .0006, .0030, .0030]
			for q in [0, 1, 2, 0, 2, 3]:
				solid.add_vertex(_v3(kv[q], h[i] + kh[q]))
		var xs_i := [-li, -li + .019, 0.0, ri - .019, ri]
		var xs_j := [-lj, -lj + .019, 0.0, rj - .019, rj]
		for k in 4:
			var v := [c[i] + si * xs_i[k], cj + sj * xs_j[k], cj + sj * xs_j[k + 1], c[i] + si * xs_i[k + 1]]
			var ys := [_hy(i, xs_i[k]), _hy(hj, xs_j[k]), _hy(hj, xs_j[k + 1]), _hy(i, xs_i[k + 1])]
			if (k == 0 and not _open(i, -1.0)) or (k == 3 and not _open(i, 1.0)):
				var turn := ch in ["L", "R", "l", "r", "H", "h", "K", "k"]
				var col := (Color(.80, .05, .05) if turn else Color(.06, .20, .62)) if (i / 2) % 2 else Color(.93, .94, .94)
				solid.set_color(col * tint)
				solid.set_normal(Vector3.UP)
				for q in [0, 1, 2, 0, 2, 3]:
					solid.add_vertex(_v3(v[q], ys[q] + .0002))
			else:
				road.set_color(tint)
				road.set_normal(Vector3.UP)
				for q in [0, 1, 2, 0, 2, 3]:
					road.set_uv(v[q] / .5)
					road.add_vertex(_v3(v[q], ys[q]))
		# Seitenwände und Unterseite
		var th := .0035
		for sd: float in [-1.0, 1.0]:
			var wi := wl[i] if sd < 0 else wr[i]
			var wj := wl[hj] if sd < 0 else wr[hj]
			var a := c[i] + si * sd * wi
			var b := cj + sj * sd * wj
			var y0 := _hy(i, sd * wi)
			var y1 := _hy(hj, sd * wj)
			var low := absf(bank[i]) > .03
			solid.set_color(Color(.12, .12, .13))
			solid.set_normal(Vector3(si.x * sd, 0, si.y * sd))
			var u := [_v3(a, y0), _v3(b, y1), _v3(b, (h[hj] if low else y1) - th), _v3(a, (h[i] if low else y0) - th)]
			for q in [0, 1, 2, 0, 2, 3]:
				solid.add_vertex(u[q])
		if h[i] > .01:
			solid.set_color(Color(.16, .16, .17))
			solid.set_normal(Vector3.DOWN)
			var u := [_v3(c[i] - si * wl[i], _hy(i, -wl[i]) - th), _v3(cj - sj * wl[hj], _hy(hj, -wl[hj]) - th), _v3(cj + sj * wr[hj], _hy(hj, wr[hj]) - th), _v3(c[i] + si * wr[i], _hy(i, wr[i]) - th)]
			for q in [0, 1, 2, 0, 2, 3]:
				solid.add_vertex(u[q])
		if i == 0 or part[i] != part[i - 1]:
			_strip(deco, i, -.0012, .0012, -road_l(i) + .002, road_r(i) - .002, Color(0, 0, 0, .55))
			if h[i] > .03:
				for sd: float in [-1.0, 1.0]:
					_pillar(solid, i, c[i] + si * sd * (HWP), h[i] - th)
	# Start/Ziel
	var lo := -wl[0] + .019
	var sz := (wl[0] + wr[0] - .038) / 14.0
	for a in 2:
		for b in 14:
			_strip(deco, 0, a * sz * .9, (a + 1) * sz * .9, lo + b * sz, lo + (b + 1) * sz, Color(.95, .95, .95) if (a + b) % 2 else Color(.03, .03, .03))
	for i in n:          # breite Kurve: gestrichelte Trennung zwischen Innen- und Außenlinie
		if seq[part[i]] in ["V", "v"] and i < last and (i / 3) % 2 == 0:
			var out := -1.0 if seq[part[i]] == "V" else 1.0
			if maxf(wl[i], wr[i]) > Pieces.HW + .05:
				_strip(deco, i, 0.0, ds * 1.2, out * .058 - .0018, out * .058 + .0018, Color(1, .85, .2, .9))
	if closed and marked.is_empty():
		for k in 6:
			var g := grid_slot(k)
			var t := Vector2.from_angle(g[1])
			var sv := Vector2(-t.y, t.x)
			var y := _hy(g[2], 0) + .0009
			deco.set_color(Color(.93, .93, .93, .9))
			for r in [[.052, .056, -.026, .026], [.034, .056, -.026, -.022], [.034, .056, .022, .026]]:
				for q in [[0, 2], [1, 2], [1, 3], [0, 2], [1, 3], [0, 3]]:
					deco.add_vertex(_v3(g[0] + t * r[q[0]] + sv * r[q[1]], y))
		# Gummispur auf der Ideallinie
		for i in n:
			var j := (i + 1) % n
			var oi := (line[i] - c[i]).dot(side(i))
			var oj := (line[j] - c[j]).dot(side(j))
			for k in 4:
				var x0 := -.05 + k * .025
				var al0 := [.0, .30, .42, .30, .0]
				var v := [[line[i] + side(i) * x0, i, oi + x0, al0[k]], [line[j] + side(j) * x0, j, oj + x0, al0[k]], [line[j] + side(j) * (x0 + .025), j, oj + x0 + .025, al0[k + 1]], [line[i] + side(i) * (x0 + .025), i, oi + x0 + .025, al0[k + 1]]]
				for q in [0, 1, 2, 0, 2, 3]:
					deco.set_color(Color(.01, .01, .012, v[q][3]))
					deco.add_vertex(_v3(v[q][0], _hy(v[q][1], v[q][2]) + .0005))
	_mesh(road, road_material())
	for l in lanes:
		var pk: int = part[l.i]
		_lane_surface(l, (Color(1, .38, .34) if marked[pk] == "bad" else Color(.62, .95, 1.0)) if marked.has(pk) else Color.WHITE)
	_mesh(solid, _barrier_material())
	_mesh(deco, _decal())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	if closed and marked.is_empty():
		for sd: float in [-1.0, 1.0]:
			var nor := PackedVector2Array()
			var y := PackedFloat32Array()
			for i in n:
				nor.append(side(i) * sd)
				y.append(_hy(i, sd * (wl[i] if sd < 0 else wr[i])))
			var ed := outer if sd < 0 else inner
			_wall(st, ed, nor, y, func(i): return not rail_at(i))
			_wall(rails, ed, nor, y, func(i): return rail_at(i))
		_build_line()
	for l in lanes:
		_island(rails, island(l), h[l.i])
	if not lanes.is_empty() or closed and marked.is_empty():
		if pit.is_empty() and not lanes.is_empty():
			pit = lanes[0]
		_build_pit()
	barriers_node = _mesh(st, _barrier_material())
	rails_node = _mesh(rails, _barrier_material())
	if line_node == null:
		line_node = MeshInstance3D.new()
		add_child(line_node)

const HWP := .132

func _strip(st: SurfaceTool, i: int, a: float, b: float, u: float, v: float, col: Color) -> void:
	var t := tangent(i)
	var s := Vector2(-t.y, t.x)
	st.set_color(col)
	for q in [[a, u], [b, u], [b, v], [a, u], [b, v], [a, v]]:
		st.add_vertex(_v3(c[i] + t * q[0] + s * q[1], _hy(i, q[1]) + .0008))

func _pillar(st: SurfaceTool, i: int, p: Vector2, top: float) -> void:
	# Stütze weglassen, wenn unten eine Fahrbahn liegt
	for j in range(0, n, 2):
		if h[j] < h[i] - .05 and c[j].distance_to(p) < maxf(wl[j], wr[j]) + .02:
			return
	var r := .009
	for k in 4:
		var a := Vector2.from_angle(PI / 4 + k * PI / 2) * r
		var b := Vector2.from_angle(PI / 4 + (k + 1) * PI / 2) * r
		st.set_color(Color(.75, .07, .06))
		st.set_normal(_v3((a + b).normalized(), 0))
		var v := [_v3(p + a, top), _v3(p + b, top), _v3(p + b * 1.5, 0), _v3(p + a * 1.5, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[q])

func _island(st: SurfaceTool, f: PackedVector2Array, y: float) -> void:
	var m := f.size()
	if m < 6:
		return
	for k in m:      # kleine Mauer rundum
		var a := f[k]
		var b := f[(k + 1) % m]
		st.set_color(Color(.92, .92, .92) if (k / 2) % 2 else Color(.85, .55, .02))
		st.set_normal(Vector3.UP)
		for q in [_v3(a, y), _v3(b, y), _v3(b, y + .008), _v3(a, y), _v3(b, y + .008), _v3(a, y + .008)]:
			st.add_vertex(q)
	for k in m / 2 - 1:
		st.set_color(Color(.13, .44, .20) if (k / 5) % 2 else Color(.16, .50, .24))
		st.set_normal(Vector3.UP)
		for q in [f[k], f[k + 1], f[m - 2 - k], f[k], f[m - 2 - k], f[m - 1 - k]]:
			st.add_vertex(_v3(q, y + .0045))

static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

func _build_line() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := speed_profile(1.7, 2.6, 2.6, 1.5)
	for i in n:
		if i % 3 == 2:
			continue
		var j := (i + 1) % n
		var t := (line[j] - line[i]).normalized()
		var s := Vector2(-t.y, t.x) * 0.0035
		var slow := clampf((v[i] - v[(i + 4) % n]) * 9.0, -1.0, 1.0)
		var col := Color(0.1, 0.85, 0.35).lerp(Color(1.0, 0.1, 0.05), clampf(slow, 0.0, 1.0))
		st.set_color(Color(col, 0.75))
		for p in [line[i] - s, line[j] - s, line[j] + s, line[i] - s, line[j] + s, line[i] + s]:
			st.add_vertex(_v3(p, 0.0012 + (_hy(i, (p - c[i]).dot(side(i))) if custom else 0.0)))
	line_node = MeshInstance3D.new()
	line_node.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	line_node.material_override = m
	line_node.visible = false
	add_child(line_node)

class_name Pieces
## Baukasten: 25 cm breite Fahrbahn, Gerade 43,3 cm, Standardkurve 60° R 37,5 cm,
## weite Kurve 30° R 112,5 cm, dazu Brücken, Steilkurven, Schikane, breite Kurve und Boxengassen.

const HW := 0.125
const G := 0.4330127
const DS := 0.0217
const LIFT := 0.085          # Brückenhöhe

# len bzw. r+deg (rechts positiv)
const DEF := {
	"S": {n = "Start/Ziel", len = G}, "G": {n = "Gerade", len = G}, "g": {n = "Halbe Gerade", len = G / 2},
	"L": {n = "Kurve links", r = .375, deg = -60.0}, "R": {n = "Kurve rechts", r = .375, deg = 60.0},
	"l": {n = "Weite links", r = 1.125, deg = -30.0}, "r": {n = "Weite rechts", r = 1.125, deg = 30.0},
	"H": {n = "Haarnadel links", r = .1875, deg = -120.0}, "h": {n = "Haarnadel rechts", r = .1875, deg = 120.0},
	"K": {n = "Steilkurve links", r = .375, deg = -60.0}, "k": {n = "Steilkurve rechts", r = .375, deg = 60.0},
	"C": {n = "Schikane", len = G * 2, wave = .062}, "c": {n = "Schikane", len = G * 2, wave = -.062},
	"V": {n = "Breite rechts", r = .375, deg = 120.0}, "v": {n = "Breite links", r = .375, deg = -120.0},
	"N": {n = "Engstelle", len = G}, "B": {n = "Bodenwelle", len = G},
	"U": {n = "Auffahrt", len = G}, "D": {n = "Abfahrt", len = G}, "P": {n = "Box klein", len = G * 2}, "Q": {n = "Box mittel", len = G * 3}, "W": {n = "Box groß", len = G * 5},
	"p": {n = "Box klein", len = G * 2}, "q": {n = "Box mittel", len = G * 3}, "w": {n = "Box groß", len = G * 5},   # links der Strecke
}
const TEMPLATES := {
	"Oval": "SPLLLGGGGLLLG",
	"Kompakt": "SGLLGLRLLRLLGLG",
	"Achter mit Brücke": "SGLLLLUGDRRRRG",
	"Berg und Tal": "SPBKKKGNUGDLLLG",
}

const VOUT := .11            # so viel breiter ist die breite Kurve außen
const KERB := .048           # Breite der Curbs in der Schikane

## Seitlicher Verlauf der Schikane (0..1 -> -1..1), vorn und hinten gerade
static func wave(t: float) -> float:
	return sin(TAU * t) * sin(PI * t) ** 2 / .65

static func path_len(id: String) -> float:
	var d: Dictionary = DEF[id]
	return d.len if d.has("len") else d.r * deg_to_rad(absf(d.deg))

## Endpose eines Teils, relativ zur Startpose
static func advance(p: Vector2, a: float, id: String, t := 1.0) -> Array:
	var d: Dictionary = DEF[id]
	if d.has("wave"):
		var e := .002
		var sl: float = (wave(minf(1.0, t + e)) - wave(maxf(0.0, t - e))) * d.wave / ((minf(1.0, t + e) - maxf(0.0, t - e)) * d.len)
		return [p + Vector2(d.len * t, wave(t) * d.wave).rotated(a), a + (atan(sl) if t < 1.0 else 0.0)]
	if d.has("len"):
		return [p + Vector2.from_angle(a) * d.len * t, a]
	var da := deg_to_rad(d.deg) * t
	var sg := signf(d.deg)
	var c: Vector2 = p + Vector2(-sin(a), cos(a)) * sg * d.r
	return [c + Vector2(sin(a + da), -cos(a + da)) * sg * d.r, a + da]

static func level_after(seq: String) -> int:
	var l := 0
	for ch in seq:
		l += 1 if ch == "U" else (-1 if ch == "D" else 0)
	return l

## Alle Stützpunkte einer Teilefolge.
static func build(seq: String) -> Dictionary:
	var c := PackedVector2Array()
	var h := PackedFloat32Array()
	var bank := PackedFloat32Array()
	var l := PackedFloat32Array()
	var r := PackedFloat32Array()
	var part := PackedInt32Array()
	var p := Vector2.ZERO
	var a := 0.0
	var lev := 0
	for k in seq.length():
		var id := seq[k]
		var m := maxi(3, roundi(path_len(id) / DS))
		for j in m:
			var t := float(j) / m
			var q := advance(p, a, id, t)
			c.append(q[0])
			part.append(k)
			var y := lev * LIFT
			if id == "U":
				y = LIFT * (lev + smoothstep(0, 1, t))
			elif id == "D":
				y = LIFT * (lev - smoothstep(0, 1, t))
			elif id == "B":
				y += .012 * .5 * (1.0 - cos(TAU * t))
			h.append(y)
			bank.append(deg_to_rad(22.0) * (1.0 if id == "k" else -1.0) if id in ["K", "k"] else 0.0)
			var w := HW
			if id == "N":
				w = HW - .045 * smoothstep(0, .3, t) * smoothstep(1, .7, t)
			var out := w
			if Pit.is_pit(id):
				out = Pit.profile(id.to_upper(), t * path_len(id), path_len(id), HW).z
			if id in ["V", "v"]:
				out = HW + VOUT * smoothstep(0, .34, t) * smoothstep(1, .66, t)
			l.append(out if id in ["p", "q", "w", "V"] else w)
			r.append(out if id in ["P", "Q", "W", "v"] else w)
		var e := advance(p, a, id)
		p = e[0]
		a = e[1]
		lev += 1 if id == "U" else (-1 if id == "D" else 0)
	var closed: bool = seq.length() > 3 and p.length() < .05 and absf(wrapf(a, -PI, PI)) < .02 and lev == 0
	if closed:   # kleines Restspiel wie bei biegsamen Schienen verteilen
		for i in c.size():
			c[i] -= p * (float(i) / c.size())
	# Überhöhung weich ein- und ausleiten
	var n := c.size()
	if n > 0:
		for pass_ in 2:
			var b2 := bank.duplicate()
			for i in n:
				var s := 0.0
				for o in range(-5, 6):
					s += bank[posmod(i + o, n)] if closed else bank[clampi(i + o, 0, n - 1)]
				b2[i] = s / 11.0
			bank = b2
	return {c = c, h = h, bank = bank, l = l, r = r, part = part, end = p, ang = a, level = lev, closed = closed}

## Teile, die sich auf gleicher Höhe überschneiden.
static func overlaps(b: Dictionary) -> Dictionary:
	# Fahrbahn als Kreise; breite Boxenteile bekommen seitlich weitere, kleinere Kreise
	var bad := {}
	var c: PackedVector2Array = b.c
	var n := c.size()
	var at := []          # [Punkt, Radius, Index, gehört zur Boxengasse]
	var cells := {}
	for i in range(0, n, 3):
		var t: Vector2 = (c[mini(i + 1, n - 1)] - c[maxi(i - 1, 0)]).normalized()
		var s := Vector2(-t.y, t.x)
		at.append([c[i], (minf(b.l[i], HW) + minf(b.r[i], HW)) * .5, i, false])
		for e: Array in [[b.l[i], -1.0], [b.r[i], 1.0]]:
			var x: float = e[0] - .04
			while x > HW:
				at.append([c[i] + s * x * e[1], .04, i, true])
				x -= .07
	for q in at.size():
		var key := Vector2i(floori(at[q][0].x / .26), floori(at[q][0].y / .26))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(q)
	for q in at.size():
		var A: Array = at[q]
		var k0 := Vector2i(floori(A[0].x / .26), floori(A[0].y / .26))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for r: int in cells.get(k0 + Vector2i(dx, dy), []):
					if r <= q:
						continue
					var B: Array = at[r]
					var i: int = A[2]
					var j: int = B[2]
					var gap := absi(j - i)
					if b.closed:
						gap = mini(gap, n - gap)
					if gap * DS < .42 or absf(b.h[i] - b.h[j]) > .052 or A[3] and B[3] and b.part[i] == b.part[j]:
						continue
					if A[0].distance_to(B[0]) < A[1] + B[1] - .012:
						bad[b.part[i]] = true
						bad[b.part[j]] = true
	return bad

const _CLOSE := ["G", "g", "L", "R", "l", "r"]

static func _chains(depth: int) -> Array:
	var out := [["", Vector2.ZERO, 0.0]]
	var from := 0
	for d in depth:
		var to := out.size()
		for i in range(from, to):
			for id in _CLOSE:
				var e := advance(out[i][1], out[i][2], id)
				out.append([out[i][0] + id, e[0], e[1]])
		from = to
	return out

static var _cache := {}

## Sucht Teile, die eine offene Strecke schließen ("" = nichts gefunden).
static func close(seq: String) -> String:
	var tail := ""
	for i in level_after(seq):
		tail += "D"
	var b := build(seq + tail)
	if b.closed:
		return tail if overlaps(b).is_empty() else ""
	for depth in [4, 5]:
		var r := _meet(seq, tail, b, depth)
		if r != "":
			return r
	return ""

## Vorwärts und rückwärts je bis zu `depth` Teile: Treffen in der Mitte
static func _meet(seq: String, tail: String, b: Dictionary, depth: int) -> String:
	if not _cache.has(depth):
		_cache[depth] = _chains(depth)
	var map := {}
	for f in _cache[depth]:
		var pos: Vector2 = b.end + f[1].rotated(b.ang)
		var key := _key(pos, b.ang + f[2])
		if not map.has(key):
			map[key] = []
		map[key].append([f[0], pos])
	var cands := []
	for t in _cache[depth]:
		# Pose X mit X∘t = Ursprung
		var a := -float(t[2])
		var x: Vector2 = -(t[1] as Vector2).rotated(a)
		var k0 := _key(x, a)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for f in map.get(Vector3i(k0.x + dx, k0.y + dy, k0.z), []):
					if x.distance_to(f[1]) < .03:
						var s: String = f[0] + t[0]
						cands.append([s.length() + x.distance_to(f[1]) * 20.0 + s.count("g") * .4, s])
	cands.sort_custom(func(u, v): return u[0] < v[0])
	var seen := {}
	var tries := 0
	for cd in cands:
		if seen.has(cd[1]):
			continue
		seen[cd[1]] = true
		tries += 1
		if tries > 160:
			break
		var nb := build(seq + tail + cd[1])
		if nb.closed and overlaps(nb).is_empty():
			return tail + cd[1]
	return ""

static func _key(p: Vector2, a: float) -> Vector3i:
	return Vector3i(floori(p.x / .04), floori(p.y / .04), posmod(roundi(rad_to_deg(a) / 30.0), 12))

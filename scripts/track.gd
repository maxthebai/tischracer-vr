class_name Track extends Node3D
## Eine Strecke in Brett-Koordinaten (Meter, x rechts, z zum Spieler).

const IDS := ["heckenhoim", "strandvoort", "carlo", "downunder", "hymat", "cerbelona", "eifelcombo", "twin"]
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
var _grid := {}
var barriers_node: MeshInstance3D
var line_node: MeshInstance3D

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
	id = track_id
	reverse = rev
	var d := read(track_id)
	title = d.name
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
	ds = length / n
	var ll := 0.0
	for i in n:
		ll += line[i].distance_to(line[(i + 1) % n])
	line_ds = ll / n
	_curvature()
	for e in [outer, inner]:
		for i in e.size():
			_add_seg(e[i], e[(i + 1) % e.size()])
	if with_visuals:
		_build()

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

func _add_seg(a: Vector2, b: Vector2) -> void:
	var idx := _seg_a.size()
	_seg_a.append(a)
	_seg_b.append(b)
	var lo := a.min(b) - Vector2(0.035, 0.035)
	var hi := a.max(b) + Vector2(0.035, 0.035)
	for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for gy in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var key := Vector2i(gx, gy)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(idx)

## Kreis gegen Banden: liefert [Verschiebung, Normale] oder leer.
func hit(p: Vector2, r: float) -> Array:
	var best := r
	var nor := Vector2.ZERO
	for i: int in _grid.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		var q := Geometry2D.get_closest_point_to_segment(p, _seg_a[i], _seg_b[i])
		var d := p.distance_to(q)
		if d < best and d > 0.00001:
			best = d
			nor = (p - q) / d
	if best < r:
		return [nor * (r - best), nor]
	return []

func on_asphalt(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, outer) and not Geometry2D.is_point_in_polygon(p, inner)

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
		v[i] = minf(vmax, sqrt(grip / maxf(absf(kappa[i]), 0.01)))
	for pass_ in 2:
		for k in range(n - 1, -1, -1):
			v[k] = minf(v[k], sqrt(v[(k + 1) % n] ** 2 + 2.0 * brake * line_ds))
	for pass_ in 2:
		for k in n:
			var j := (k + 1) % n
			var a := accel * (1.0 - (v[k] / vmax) ** 2)
			v[j] = minf(v[j], sqrt(v[k] ** 2 + 2.0 * maxf(a, 0.02) * line_ds))
	return v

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

func _build_barriers() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_barrier(st, outer, 1.0)
	_barrier(st, inner, -1.0)
	barriers_node = MeshInstance3D.new()
	barriers_node.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	barriers_node.material_override = m
	add_child(barriers_node)

func _barrier(st: SurfaceTool, e: PackedVector2Array, dir: float) -> void:
	var cnt := e.size()
	var area := 0.0
	for i in cnt:
		area += e[i].cross(e[(i + 1) % cnt])
	var out := signf(area) * dir   # Richtung weg vom Asphalt
	var total := 0.0
	for i in cnt:
		total += e[i].distance_to(e[(i + 1) % cnt])
	var block := total / (2.0 * roundf(total / 0.09))
	var nor := PackedVector2Array()
	for i in cnt:
		var t := (e[(i + 1) % cnt] - e[(i - 1 + cnt) % cnt]).normalized()
		nor.append(Vector2(t.y, -t.x) * out)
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
		var near := curved[i] == 1 or curved[(i + 12) % cnt] == 1 or curved[(i - 12 + cnt) % cnt] == 1
		var col: Color
		if near:
			col = Color(0.80, 0.02, 0.02) if blk % 2 else Color(0.90, 0.92, 0.92)
		else:
			col = Color(0.05, 0.05, 0.055) if blk % 2 else Color(0.62, 0.64, 0.66)
		for k in prof.size() - 1:
			var p0: Array = prof[k]
			var p1: Array = prof[k + 1]
			var v := [_v3(e[i] + nor[i] * p0[0], p0[1]), _v3(e[j] + nor[j] * p0[0], p0[1]), _v3(e[j] + nor[j] * p1[0], p1[1]), _v3(e[i] + nor[i] * p1[0], p1[1])]
			var nn2 := nor[i]
			var fn := Vector3(nn2.x * -(p1[1] - p0[1]), p1[0] - p0[0], nn2.y * -(p1[1] - p0[1])).normalized()
			st.set_color(col)
			st.set_normal(fn)
			for q in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[q])
		s += e[i].distance_to(e[j])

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
			st.add_vertex(_v3(p, 0.0012))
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

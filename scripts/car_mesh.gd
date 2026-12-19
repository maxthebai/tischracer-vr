class_name CarMesh
## Eigene, prozedural gebaute 1:50-Modelle (Fantasiefahrzeuge). Vorne = +X.

const GLASS := Color(0.03, 0.04, 0.06)
const DARK := Color(0.035, 0.035, 0.04)
const N := 34

# len, halbe Breite, Schulterhöhe vorn/mitte/hinten, Dach, Kabine (hinten..vorn als Anteil), Dachbreite
const SPEC := {
	"GT3": {l = .092, w = .0205, f = .0125, m = .0155, r = .0170, roof = .0255, cab = [.20, .36, .52, .70], cw = .74, wing = [.0285, .95], wh = .0068, wx = [-.0265, .0275], round = .5},
	"Stock Car": {l = .098, w = .0200, f = .0150, m = .0170, r = .0180, roof = .0275, cab = [.16, .32, .54, .70], cw = .80, wing = [.0205, .92], wh = .0068, wx = [-.0270, .0285], round = .3},
	"LMP2": {l = .098, w = .0205, f = .0110, m = .0105, r = .0135, roof = .0235, cab = [.22, .44, .56, .74], cw = .46, wing = [.0255, .98], wh = .0070, wx = [-.0290, .0300], round = .8},
	"Formel 1": {l = .104, w = .0075, f = .0080, m = .0120, r = .0105, roof = .0200, cab = [.10, .40, .47, .50], cw = .55, wing = [.0200, 1.5], wh = .0074, wx = [-.0330, .0320], round = .9},
	"Rallye": {l = .082, w = .0190, f = .0155, m = .0175, r = .0195, roof = .0300, cab = [.03, .12, .56, .74], cw = .80, wing = [.0315, .80], wh = .0070, wx = [-.0245, .0255], round = .3},
	"Klassiker": {l = .084, w = .0170, f = .0140, m = .0150, r = .0140, roof = .0250, cab = [.16, .36, .52, .66], cw = .74, wing = [], wh = .0068, wx = [-.0235, .0255], round = 1.2},
}

static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var nn := Vector3.ZERO
			nn[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = h[(ax + 1) % 3]
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = h[(ax + 2) % 3] * sg
			var o := c + nn * h[ax]
			var p := [o - u - v, o - u + v, o + u + v, o + u - v]
			st.set_color(col)
			st.set_normal(nn)
			for q in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[q])

static func _wheel(st: SurfaceTool, c: Vector3, r: float, w: float, side: float, rim: Color) -> void:
	var seg := 18
	for i in seg:
		var a := TAU * i / seg
		var b := TAU * (i + 1) / seg
		var da := Vector3(cos(a), sin(a), 0)
		var db := Vector3(cos(b), sin(b), 0)
		var z := Vector3(0, 0, w * 0.5)
		st.set_color(Color(0.05, 0.05, 0.055))
		for q in [[da, -1], [db, -1], [db, 1], [da, -1], [db, 1], [da, 1]]:
			st.set_normal(q[0])
			st.add_vertex(c + q[0] * r + z * q[1])
		st.set_normal(Vector3(0, 0, side))
		var o := c + z * side
		st.set_color(Color(0.05, 0.05, 0.055))
		for q in [o + da * r, o + db * r, o]:
			st.add_vertex(q)
		st.set_color(rim if i % 3 else DARK)
		var e := Vector3(0, 0, side * 0.0002)
		for q in [o + da * r * .68 + e, o + db * r * .68 + e, o + e]:
			st.add_vertex(q)

static func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic_specular = 0.7
	m.roughness = 0.32
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _pl(x: float, xs: Array, ys: Array) -> float:
	for i in xs.size() - 1:
		if x <= xs[i + 1]:
			return lerpf(ys[i], ys[i + 1], smoothstep(0.0, 1.0, clampf((x - xs[i]) / (xs[i + 1] - xs[i]), 0, 1)))
	return ys[-1]

## Liefert Node mit Kindern "FL","FR" (lenkbare Räder)
static func build(cls: String, base: Color, accent: Color) -> Node3D:
	var s: Dictionary = SPEC[cls]
	var f1 := cls == "Formel 1"
	var root := Node3D.new()
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	body.set_smooth_group(0)
	var rings := []
	var L: float = s.l
	for i in N + 1:
		var t := float(i) / N
		var x := (t - 0.5) * L
		var w: float = s.w * _pl(t, [0, .05, .2, .5, .78, .94, 1], [.78, .95, 1, .965, 1, .9, .70])
		if f1:
			w = s.w * _pl(t, [0, .08, .25, .45, .62, 1], [.5, .9, 2.0, 2.1, 1.0, .45])
		var sh := _pl(t, [0, .08, .30, .60, .80, .95, 1], [s.r * .82, s.r, (s.r + s.m) * .5, s.m, s.f * 1.05, s.f * .82, s.f * .55])
		var cb: Array = s.cab
		var rf: float = sh + (s.roof - sh) * _pl(t, [0, cb[0], cb[1], cb[2], cb[3], 1], [0, 0, 1, 1, 0, 0])
		var zb := 0.0032 + 0.0015 * _pl(t, [0, .1, .9, 1], [1, 0, 0, .4])
		var cw: float = w * s.cw * (1.0 if not f1 else .35)
		var tw := cw * .80
		var rnd: float = s.round
		rings.append({x = x, t = t, sh = sh, rf = rf, p = [
			Vector3(x, zb, -w * .94), Vector3(x, zb + (sh - zb) * .30, -w), Vector3(x, zb + (sh - zb) * .72, -w * .985), Vector3(x, sh - .0006 * rnd, -w * .90), Vector3(x, sh + .0004, -cw),
			Vector3(x, maxf(sh + .0006, rf - .0012), -tw), Vector3(x, maxf(sh + .0008, rf), -tw * .62), Vector3(x, maxf(sh + .0009, rf + .0003), 0)]})
	for i in N:
		var a: Dictionary = rings[i]
		var b: Dictionary = rings[i + 1]
		var tm: float = (a.t + b.t) * .5
		var cab_h: float = maxf(a.rf - a.sh, b.rf - b.sh)
		var slope: float = absf(a.rf - b.rf) / (L / N)
		for side in [1.0, -1.0]:
			for k in 7:
				var col := base
				var grp := 0
				var cabin: bool = cab_h > .0016 and not f1
				if k == 0:
					col = DARK if cls != "Klassiker" else base.darkened(.2)
					grp = 2
				elif k == 4 and cabin:
					col = GLASS
					if absf(tm - (s.cab[1] + s.cab[2]) * .5) < .018:
						col = base
					grp = 1
				elif k >= 5 and cabin and slope > .16:
					col = GLASS
					grp = 1
				elif k >= 6 or (k == 5 and cabin == false and not f1 and cls != "GT3"):
					col = accent
				elif k == 2 and cls in ["Rallye", "GT3"] and tm < .62:
					col = accent
					grp = 3
				elif f1 and k in [1, 2] and tm < .55:
					col = accent
				if cls == "LMP2" and k == 3 and tm > .25:
					col = accent
					grp = 4
				var m := Vector3(1, 1, side)
				var q := [a.p[k] * m, b.p[k] * m, b.p[k + 1] * m, a.p[k + 1] * m]
				body.set_color(col)
				body.set_smooth_group(grp)
				var order := [0, 1, 2, 0, 2, 3] if side > 0 else [0, 2, 1, 0, 3, 2]
				for o in order:
					body.add_vertex(q[o])
	body.set_smooth_group(-1)
	for end in [0, N]:   # Front- und Heckabschluss
		var r: Dictionary = rings[end]
		for side in [1.0, -1.0]:
			var m := Vector3(1, 1, side)
			for k in range(0, 7):
				body.set_color(DARK if end == 0 else base)
				body.add_vertex(Vector3(r.x, .004, 0))
				body.add_vertex((r.p[k] if side * (end - 1) > 0 else r.p[k + 1]) * m)
				body.add_vertex((r.p[k + 1] if side * (end - 1) > 0 else r.p[k]) * m)
	body.generate_normals()
	var mesh := body.commit()
	# Anbauteile
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hl := L * .5
	if s.wing.size() > 0:
		var ww: float = s.w * 2 * s.wing[1] * (1.45 if f1 else 1.0)
		var wy: float = s.wing[0]
		_box(st, Vector3(-hl + .004, wy, 0), Vector3(.0085, .0012, ww), accent if not f1 else base)
		for z in [-1.0, 1.0]:
			_box(st, Vector3(-hl + .004, wy - .0015, z * ww * .5), Vector3(.011, .0055, .0008), DARK)
			if cls != "Stock Car":
				_box(st, Vector3(-hl + .0065, (wy + s.r) * .5, z * ww * .22), Vector3(.0022, maxf(.001, wy - s.r), .0009), DARK)
	if f1:
		_box(st, Vector3(hl - .003, .0042, 0), Vector3(.009, .0010, .038), accent)
		for z in [-1.0, 1.0]:
			_box(st, Vector3(hl - .003, .0062, z * .019), Vector3(.011, .005, .0008), base)
			_box(st, Vector3(.0030, .0168, z * .0040), Vector3(.0150, .0010, .0010), DARK)
		_box(st, Vector3(.0105, .0150, 0), Vector3(.0010, .0042, .0010), DARK)
		_box(st, Vector3(-.0015, .0155, 0), Vector3(.0055, .0048, .0046), Color(.95, .8, .1))
		for wxx in s.wx:
			_box(st, Vector3(wxx, .0075, 0), Vector3(.0012, .0008, .032), DARK)
			_box(st, Vector3(wxx - .003, .0060, 0), Vector3(.0010, .0008, .032), DARK)
	else:
		if cls != "Klassiker":
			_box(st, Vector3(hl - .003, .0032, 0), Vector3(.008, .0009, s.w * 1.72), DARK)
		for z in [-1.0, 1.0]:
			_box(st, Vector3((s.cab[3] - .56) * L, s.m + .0022, z * (s.w * .93)), Vector3(.0026, .0026, .0062), base) if cls != "Klassiker" and cls != "LMP2" else null
			var lx := hl - .0055
			_box(st, Vector3(lx, s.f * .74, z * s.w * .62), Vector3(.0052, .0022 if cls != "Klassiker" else .0042, .0052), Color(1, 1, .92))
			_box(st, Vector3(-hl + .0004, s.r * .74, z * s.w * .55), Vector3(.0014, .0018, .0075), Color(.95, .05, .05))
		if cls == "Rallye":
			for z in [-.0075, -.0025, .0025, .0075]:
				_box(st, Vector3(hl * .55, s.f + .0050, z), Vector3(.0030, .0040, .0040), Color(1, 1, .8))
		if cls == "LMP2":
			_box(st, Vector3(-hl * .45, .0200, 0), Vector3(.030, .0075, .0008), base)
	var rim := Color(.80, .82, .85) if cls != "GT3" else Color(.16, .16, .18)
	var tz: float = s.w - .0030 if not f1 else .0165
	for z in [-1.0, 1.0]:
		_wheel(st, Vector3(s.wx[0], s.wh, z * tz), s.wh, .0078 if not f1 else .0085, z, rim)
		if not f1:   # dunkle Radhäuser
			for wxx in s.wx:
				_arch(st, Vector3(wxx, s.wh, z * (s.w + .0002)), s.wh * 1.18, z)
	mesh = st.commit(mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mtl := _material()
	mi.material_override = mtl
	root.add_child(mi)
	for z in [-1.0, 1.0]:
		var ws := SurfaceTool.new()
		ws.begin(Mesh.PRIMITIVE_TRIANGLES)
		_wheel(ws, Vector3.ZERO, s.wh, .0074, z, rim)
		var wm := MeshInstance3D.new()
		wm.name = "FL" if z < 0 else "FR"
		wm.mesh = ws.commit()
		wm.material_override = mtl
		wm.position = Vector3(s.wx[1], s.wh, z * (tz + .0004))
		root.add_child(wm)
	var sh := MeshInstance3D.new()   # weicher Schatten
	var q := PlaneMesh.new()
	q.size = Vector2(L * 1.22, .058)
	sh.mesh = q
	sh.position.y = .0009
	sh.material_override = shadow_material()
	root.add_child(sh)
	return root

static func _arch(st: SurfaceTool, c: Vector3, r: float, side: float) -> void:
	st.set_color(DARK)
	st.set_normal(Vector3(0, 0, side))
	for i in 14:
		var a := PI * i / 14.0 - .25
		var b := PI * (i + 1) / 14.0 - .25 if i < 13 else PI + .25
		st.add_vertex(c)
		st.add_vertex(c + Vector3(cos(a), sin(a), 0) * r)
		st.add_vertex(c + Vector3(cos(b), sin(b), 0) * r)

static var _shadow: StandardMaterial3D
static func shadow_material() -> StandardMaterial3D:
	if _shadow:
		return _shadow
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 64:
			var dx := maxf(0, absf((x - 31.5) / 32.0) - .62) / .38
			var dy := maxf(0, absf((y - 15.5) / 16.0) - .45) / .55
			img.set_pixel(x, y, Color(0, 0, 0, .62 * smoothstep(1.0, 0.0, sqrt(dx * dx + dy * dy))))
	_shadow = StandardMaterial3D.new()
	_shadow.albedo_texture = ImageTexture.create_from_image(img)
	_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shadow

static func ghostify(root: Node3D) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.45, .85, 1.0, .33)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for ch in root.get_children():
		if ch is MeshInstance3D:
			ch.material_override = m
	root.get_child(root.get_child_count() - 1).visible = false

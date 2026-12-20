class_name Car extends RefCounted
## Fahrdynamik eines 1:50-Autos in der Ebene: Grip begrenzt, driftfähig.

const L := 0.054
const R := 0.0205
const CLASSES := ["GT3", "Stock Car", "LMP2", "Formel 1", "Rallye", "Klassiker"]
# vmax m/s, Beschleunigung, Bremse, Seitenhalt, Lenkwinkel, Heckfreude
const PHYS := {
	"GT3": [1.50, 1.15, 2.1, 1.95, .62, .32],
	"Stock Car": [1.50, 1.05, 1.8, 1.70, .60, .42],
	"LMP2": [1.65, 1.30, 2.4, 2.25, .60, .24],
	"Formel 1": [1.80, 1.50, 2.8, 2.60, .60, .20],
	"Rallye": [1.35, 1.25, 1.9, 1.65, .70, .70],
	"Klassiker": [1.20, .85, 1.5, 1.50, .66, .62],
}

var track: Track
var cls := "GT3"
var name := "Du"
var color := Color.RED
var accent := Color.WHITE
var is_player := false
var node: Node3D
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var heading := 0.0
var yaw := 0.0
var steer := 0.0
var in_throttle := 0.0
var in_brake := 0.0
var in_steer := 0.0
var slip := 0.0
var on_track := true
var impact := 0.0        # Aufprall in diesem Schritt (Ton/Haptik)
var scrape := 0.0
var barriers := true

var idx := 0             # nächster Punkt der Mittellinie
var lap := 0             # abgeschlossene Runden
var cp := 0              # nächster Kontrollpunkt (1..CP)
const CP := 12
var lap_time := 0.0
var last_lap := 0.0
var best_lap := 0.0
var sectors := [0.0, 0.0, 0.0]
var finished := false
var total_time := 0.0
var offset := 0.0        # KI: seitlicher Versatz
var skill := 1.0
var profile := PackedFloat32Array()
var stuck := 0.0

var p: PackedFloat32Array

var y := 0.0             # Höhe der Räder über dem Brett
var vy := 0.0
var air := false
var grad := Vector2.ZERO
# Strategie
const TYRES := {"Weich": [1.07, 1.7], "Mittel": [1.0, 1.0], "Hart": [.94, .58]}   # Grip, Verschleiß
var wear_on := false
var fuel := 1.0
var tyre := 1.0
var compound := "Mittel"
var use_per_m := 0.0     # Verbrauch je Meter (Tankfüllung = 1)
var boost := 1.0         # Tempo-Einstellung
var in_box := false      # wird gerade abgefertigt
var stops := 0
var pit_mode := 0        # KI: 0 fährt, 1 will rein oder steht, 2 fährt raus
var box_slot := 0
var kerb := false        # fährt über den Curb der Schikane

# Tuning: fünf Regler von -3 bis +3, jeder Vorteil kostet etwas
const TUNE := [
	{n = "Getriebe", a = "Beschleunigung", b = "Endtempo"},
	{n = "Flügel", a = "Wenig Abtrieb", b = "Viel Abtrieb"},
	{n = "Bremsen", a = "Sanft und stabil", b = "Hart und nervös"},
	{n = "Lenkung", a = "Ruhig", b = "Direkt"},
	{n = "Motor", a = "Sparsam", b = "Volle Leistung"},
]
var thirst := 1.0        # Verbrauch durch Motoreinstellung

static func tuned(base: Array, t: Array) -> Array:
	var q := base.duplicate()
	if t.size() < 5:
		return q + [1.0]
	var g: float = clampf(t[0], -3, 3)
	var w: float = clampf(t[1], -3, 3)
	var b: float = clampf(t[2], -3, 3)
	var l: float = clampf(t[3], -3, 3)
	var m: float = clampf(t[4], -3, 3)
	q[0] *= 1.0 + .024 * g - .013 * w + .003 * m
	q[1] *= 1.0 - .034 * g + .018 * m
	q[2] *= 1.0 + .045 * b + .010 * w
	q[3] *= 1.0 + .014 * w - .009 * b - .008 * m
	q[4] *= 1.0 + .060 * l
	q[5] = clampf(q[5] + .035 * b + .030 * l, .05, .95)
	return q + [1.0 + .070 * m]

func tune(t: Array) -> void:
	var q := tuned(PHYS[cls], t)
	thirst = q.pop_back()
	p = PackedFloat32Array(q)
	profile = track.speed_profile(p[0], p[3] * .86, p[2] * .72, p[1] * .95)

func init(t: Track, c: String) -> void:
	track = t
	cls = c
	p = PackedFloat32Array(PHYS[c])
	profile = t.speed_profile(p[0], p[3] * .86, p[2] * .72, p[1] * .95)

func place(slot: int) -> void:
	var g := track.grid_slot(slot)
	set_at(g[0], g[1], g[2])
	lap = 0
	cp = 0
	lap_time = 0
	total_time = 0
	finished = false
	fuel = 1.0
	tyre = 1.0
	stops = 0
	pit_mode = 0
	rail = false
	draft = 0.0
	offset = 0.0
	want_off = 0.0
	in_box = false

func set_at(at: Vector2, h: float, i: int) -> void:
	pos = at
	heading = h
	idx = i
	vel = Vector2.ZERO
	yaw = 0
	steer = 0
	stuck = 0
	slip = 0
	y = track.ground(pos, idx)[0]
	vy = 0.0
	air = false

func speed() -> float:
	return vel.length()

func kmh() -> float:
	return speed() * 3.6 * 50.0

## Streckenfortschritt in Metern für die Rangfolge
func progress() -> float:
	var i := idx
	if cp == 0 and i > track.n / 2:
		i -= track.n   # noch vor der Startlinie
	elif cp >= CP and i < track.n / 4:
		i = track.n - 1
	return lap * track.length + i * track.ds

func step(dt: float) -> void:
	if rail:
		_rail_step(dt)
		_strategy(dt)
		return
	var f := Vector2.from_angle(heading)
	var r := Vector2(-f.y, f.x)
	var vf := vel.dot(f)
	var vr := vel.dot(r)
	var surf := 1.0
	if not barriers:
		on_track = track.on_asphalt(pos, idx)
		surf = 1.0 if on_track else 0.55
	steer = move_toward(steer, in_steer, dt * (9.0 if absf(in_steer) >= absf(steer) else 13.0))
	var g0 := track.ground(pos, idx)
	grad = g0[1]
	var acc := 0.0
	var vmax: float = p[0] * boost * (1.0 + .07 * draft) * (1.0 if surf == 1.0 else .42)
	if wear_on and fuel <= 0.0:
		vmax *= .38
	if track.in_lane(pos, idx):
		vmax = minf(vmax, .46)   # Tempolimit in der Boxengasse
		if vf > .50:
			acc -= 2.2
	if in_box:
		vmax = minf(vmax, .46)
	if in_throttle > 0.01:
		if vf < -0.03:
			acc = p[2] * in_throttle
		else:
			acc = p[1] * (1.0 + .12 * draft) * in_throttle * (1.0 - clampf(vf / (vmax * maxf(in_throttle, .25)), 0, 3) ** 2)
	if in_brake > 0.01:
		if vf > 0.03:
			acc -= p[2] * in_brake * surf
		else:
			acc = -p[1] * .7 * in_brake * (1.0 - clampf(-vf / (p[0] * .32), 0, 1))
	acc -= grad.dot(f) * 1.5
	acc -= vf * .22 + signf(vf) * minf(.10, absf(vf) / dt)
	if surf < 1.0:
		acc -= vf * 1.4
	vf += acc * dt
	# Gieren: Vorderachse kann nur begrenzt führen
	var grip: float = p[3] * surf * TYRES[compound][0] * (track.gripf[idx] if track.custom else 1.0)
	kerb = track.custom and not air and track.on_kerb(pos, idx)
	if kerb:                 # Curbs sind rutschig und rütteln
		grip *= .70
		yaw += sin(total_time * 95.0) * .10 * clampf(absf(vf), 0, 1)
	if wear_on:
		grip *= .64 + .36 * smoothstep(0.0, .55, tyre)
	if air:
		grip *= .06
	var want := vf * tan(steer * p[4]) / L
	var lim := grip * (1.06 + p[5] * .25 * in_throttle + .22 * in_brake * p[5]) / maxf(absf(vf), .15)
	want = clampf(want, -lim, lim)
	want += clampf(vr * 5.0, -3.5, 3.5) * clampf(absf(vf) * 2.5, 0, 1) * (1.0 - .55 * p[5])  # Rückstellmoment
	yaw = lerpf(yaw, want, 1.0 - exp(-18.0 * dt))
	heading = wrapf(heading + yaw * dt, -PI, PI)
	# Seitenhalt: bremst die Quergeschwindigkeit, sonst Drift
	var world := f * vf + r * vr
	f = Vector2.from_angle(heading)
	r = Vector2(-f.y, f.x)
	vf = world.dot(f)
	vr = world.dot(r)
	var g := grip * (1.0 - .28 * p[5] * in_throttle * clampf(absf(vr) * 6.0, 0, 1))
	vr = move_toward(vr, 0.0, g * dt)
	slip = absf(vr)
	vel = f * vf + r * vr
	pos += vel * dt
	_strategy(dt)
	if barriers or track.custom:
		_walls(f)
	if not barriers:
		var h := track.size * .5 - Vector2(.02, .02)
		var q := pos.clamp(-h, h)
		if q != pos:
			vel = Vector2.ZERO
			pos = q

func _strategy(dt: float) -> void:
	# Höhe: auf der Bahn bleiben oder springen
	if track.custom:
		var gy: float = track.ground(pos, idx)[0]
		var climb := vel.dot(grad)
		vy -= 9.81 * dt
		var ny := y + vy * dt
		if ny <= gy:
			if air and vy < -.25:
				impact = maxf(impact, minf(.3, -vy * .3))
			air = false
			y = gy
			vy = climb
		else:
			y = ny
			air = ny > gy + .0012
	if not wear_on:
		in_box = false
		return
	if rail:
		return
	var v := vel.length()
	fuel = maxf(0.0, fuel - v * dt * use_per_m * thirst * (.35 + .75 * in_throttle))
	tyre = maxf(0.0, tyre - v * dt * use_per_m * .92 * TYRES[compound][1] * (.75 + slip * 2.2))
	var was := in_box
	if track.in_pit(pos, idx, 1.0) and not finished:
		if v < .06:
			in_box = true
			fuel = minf(1.0, fuel + dt / 2.8)
			tyre = minf(1.0, tyre + dt / 2.4)
		elif v > .12:
			in_box = false
		if not was and in_box:
			stops += 1
			if cp == 1 or cp > 2:
				pass
	else:
		in_box = false
	if track.pit.get("lane", false) and track.in_lane(pos, idx):
		tyre = minf(1.0, tyre + dt * .10)   # Reifenreinigung beim Durchfahren

func _walls(f: Vector2) -> void:
	for s: float in [.026, -.026, 0.0]:
		var h := track.hit(pos + f * s, R, idx, barriers)
		if h.is_empty():
			continue
		var nn: Vector2 = h[1]
		pos += h[0]
		var vn := vel.dot(nn)
		if vn < 0:
			impact = maxf(impact, -vn)
			vel -= nn * vn * 1.28
			var t := vel - nn * vel.dot(nn)
			vel -= t * clampf(.10 + -vn * .25, 0, .5)
			var arm := f.rotated(PI / 2).dot(nn) * signf(s)
			if s != 0.0:
				yaw += arm * clampf(-vn, 0, .6) * 9.0
				heading += arm * .012
		scrape = maxf(scrape, speed())

static func collide(a: Car, b: Car) -> void:
	if a.rail and b.rail:
		return
	if a.pos.distance_squared_to(b.pos) > .0121 or absf(a.y - b.y) > .03:
		return
	var fa := Vector2.from_angle(a.heading)
	var fb := Vector2.from_angle(b.heading)
	for sa: float in [.026, 0.0, -.026]:
		for sb: float in [.026, 0.0, -.026]:
			var d := (a.pos + fa * sa) - (b.pos + fb * sb)
			var l := d.length()
			if l < R * 2.0 and l > .00001:
				var nn := d / l
				var push := nn * (R * 2.0 - l) * .5
				if a.rail:       # Autos in der Box lassen sich nicht wegschieben
					push *= 2.0
				elif b.rail:
					push *= 2.0
				if not a.rail:
					a.pos += push
				if not b.rail:
					b.pos -= push
				var vn := (a.vel - b.vel).dot(nn)
				if vn < 0:
					var j := nn * vn * .62
					if not a.rail:
						a.vel -= j
					if not b.rail:
						b.vel += j
					a.impact = maxf(a.impact, -vn * .6)
					b.impact = maxf(b.impact, -vn * .6)
					a.yaw += fa.rotated(PI / 2).dot(nn) * signf(sa) * -vn * 4.0
					b.yaw -= fb.rotated(PI / 2).dot(nn) * signf(sb) * -vn * 4.0

## Liefert true, wenn eine Runde beendet wurde.
func track_progress(dt: float) -> bool:
	var prev := idx
	idx = track.nearest(pos, idx, 14)
	if track.c[idx].distance_to(pos) > track.reach(idx) and speed() < 5:
		idx = track.nearest_all(pos)
	lap_time += dt
	total_time += dt
	var n := track.n
	var done := false
	var d := posmod(idx - prev + n / 2, n) - n / 2
	if d > 0 and d < 40:
		if prev > n * 3 / 4 and idx < n / 4:
			if cp >= CP:
				sectors[2] = lap_time - sectors[0] - sectors[1]
				last_lap = lap_time
				if best_lap == 0.0 or last_lap < best_lap:
					best_lap = last_lap
				lap += 1
				done = true
			if cp >= CP or cp == 0:
				cp = 1
				lap_time = 0.0
		elif cp > 0 and cp < CP and idx >= n * cp / CP and idx < n * (cp + 2) / CP:
			cp += 1
			if cp == CP / 3 + 1:
				sectors[0] = lap_time
			elif cp == 2 * CP / 3 + 1:
				sectors[1] = lap_time - sectors[0]
	return done

# ---------------------------------------------------------------- Gegner-KI

# Charakter: Angriffslust, Lieblingslinie (seitlich), Kurventempo, Geradentempo, Fehlerquote
const TRAITS := [
	[.75, .000, 1.015, .990, .6],    # Kurvenkönig: stark in der Kurve
	[.55, -.018, 1.000, 1.000, .3],  # Boxenfuchs: macht kaum Fehler
	[.85, .026, 1.010, .985, 1.4],   # Driftdachs: fährt weite Bögen, rutscht auch mal raus
	[1.10, -.008, .985, 1.030, 1.1], # Vollgas-Vera: schnell auf der Geraden, bremst spät
	[1.25, .012, 1.000, 1.000, .9],  # Schikanen-Siggi: macht die Tür zu
]
const OFFS := [-.105, -.07, -.035, 0.0, .035, .07, .105]
var aggro := .7
var bias := 0.0
var t_corner := 1.0
var t_top := 1.0
var t_err := .5
var seed_t := 0.0
var think := 0.0
var want_off := 0.0
var err_t := 0.0
var err_dir := 0.0
var li := 0              # Index auf der Ideallinie
var loff := 0.0          # seitlicher Abstand zur Ideallinie
var draft := 0.0         # Windschatten 0..1
var attacking := false

func ai_setup(k: int, fight := 1) -> void:
	var t: Array = TRAITS[k % TRAITS.size()]
	aggro = t[0] * [.45, 1.0, 1.35][fight]
	bias = t[1]
	t_corner = t[2]
	t_top = t[3]
	t_err = t[4] * [.6, 1.0, 1.2][fight]
	box_home = k
	seed_t = k * 7.3 + randf() * 5.0

## Einmal je Bild für alle: Lage zur Ideallinie und Windschatten.
static func sense(cars: Array) -> void:
	for c: Car in cars:
		c.li = c._line_index()
		var n := c.track.n
		var t := (c.track.line[(c.li + 1) % n] - c.track.line[c.li]).normalized()
		c.loff = (c.pos - c.track.line[c.li]).dot(Vector2(-t.y, t.x))
	for c: Car in cars:
		var d := 0.0
		for o: Car in cars:
			if o == c or o.rail or absf(o.y - c.y) > .03:
				continue
			var gap := c.gap_to(o)
			if gap > .08 and gap < .60 and absf(o.loff - c.loff) < .055 and o.speed() > .5:
				d = maxf(d, 1.0 - (gap - .08) / .52)
		c.draft = move_toward(c.draft, d, .02)

## Abstand zu einem anderen Auto entlang der Strecke (positiv = vor mir)
func gap_to(o: Car) -> float:
	var n := track.n
	return float(posmod(o.li - li + n / 2, n) - n / 2) * track.line_ds

func _plan_line(cars: Array) -> void:
	var n := track.n
	var ki := (li + int(.45 / track.line_ds)) % n
	var bend := track.kappa[ki]
	var v := speed()
	var best := INF
	var pick := want_off
	attacking = false
	var near := []
	for o: Car in cars:
		if o == self or absf(o.y - y) > .03:
			continue
		var g := gap_to(o)
		if g > -.45 and g < .65:
			near.append([o, g])
			if g > .05 and g < .40 and not o.rail:
				attacking = true
	for k in OFFS.size():
		var off: float = OFFS[k]
		var lim := track.line_room(ki)
		var here := track.line_room(li)
		off = clampf(off, maxf(lim.x, here.x), minf(lim.y, here.y))
		var cost := absf(off - bias) * (6.0 if not attacking else 3.2) + absf(off - want_off) * 2.0
		for q in near:
			var o: Car = q[0]
			var g: float = q[1]
			var dl := absf(off - o.loff)
			if g > .07:          # vor mir: Lücke suchen
				var close := 1.0 - g / .65
				var faster := clampf((v - o.speed()) * 2.5 + .55, .15, 1.6)
				if o.rail:       # steht in der Box: klar daran vorbei
					if dl < .066:
						cost += 4.0 * close
				elif dl < .056:
					cost += (1.0 - dl / .056 * .5) * close * close * 3.2 * faster * (.5 + aggro * .6)
			elif g > -.09:       # nebeneinander: Platz lassen, harte Typen weniger
				var room := lerpf(.058, .045, clampf(aggro - .4, 0, 1))
				if dl < room:
					cost += 3.5 * (1.0 - dl / room * .6)
				if signf(off - o.loff) != signf(loff - o.loff) and absf(loff - o.loff) > .02:
					cost += 5.0   # nicht durch den anderen hindurch
			else:                # hinter mir: Tür zumachen
				var threat := clampf((o.speed() - v) * 2.0 + .55, 0, 1) * (1.0 - absf(g) / .45)
				cost += minf(dl, .09) * threat * maxf(0.0, aggro - .45) * 9.0
		if attacking and absf(bend) > 1.2:   # innen angreifen
			cost -= signf(bend) * off * 2.4 * aggro
		if cost < best:
			best = cost
			pick = off
	want_off = pick

func drive_ai(cars: Array, dt: float) -> void:
	if rail:
		return
	var v := speed()
	var n := track.n
	var f := Vector2.from_angle(heading)
	# liegt ein Auto fest oder zappelt an einer Stelle: zurück auf die Bahn setzen
	idle = idle + dt if v < .06 else 0.0
	crawl += dt
	if crawl > 4.0:
		crawl = 0.0
		if absf(progress() - crawl_at) < .35:
			idle = 9.0
		crawl_at = progress()
	if idle > 1.6:
		idle = 0.0
		for k in 14:
			var q := (idx + k * 4) % n
			if cars.all(func(o): return o == self or o.pos.distance_to(track.c[q]) > .10):
				idx = q
				break
		reset_on_track()
		return
	li = _line_index()
	seed_t += dt
	think -= dt
	if think <= 0.0:
		think = .09
		_plan_line(cars)
	# kleine Fahrfehler: verbremst oder zu weit nach außen
	err_t -= dt
	if err_t < -1.0 and randf() < dt * .045 * t_err:
		err_t = randf_range(.35, .8)
		err_dir = [-1.0, 1.0].pick_random()
	var erring := err_t > 0.0
	var goal := want_off + (err_dir * .05 if erring else 0.0)
	var room := track.line_room(li)
	goal = clampf(goal, room.x, room.y)
	offset = move_toward(offset, goal, dt * (.20 + .14 * aggro))
	var look := int((.09 + v * .13) / track.ds)
	var i := (li + look) % n
	var t := (track.line[(i + 1) % n] - track.line[i]).normalized()
	var rm := track.line_room(i)
	var target := track.line[i] + Vector2(-t.y, t.x) * clampf(offset, rm.x, rm.y)
	var to := target - pos
	in_steer = clampf(atan2(2.0 * L * sin(f.angle_to(to)), maxf(to.length(), .05)) / p[4] * 1.25, -1, 1)
	# Tempo: Tagesform, Charakter, engere oder weitere Linie, Windschatten
	var at := (li + int(.05 * v / track.ds) + 1) % n
	var kp := track.kappa[at]
	var form := 1.0 + .030 * sin(seed_t * .37) + .022 * sin(seed_t * .91 + 1.7)
	var straight := clampf(1.0 - absf(kp) / 2.0, 0, 1)
	var vt := profile[at] * skill * boost * _tyre_pace() * form * lerpf(t_corner, t_top, straight)
	vt *= sqrt(clampf(1.0 - kp * offset, .80, 1.12)) * (1.0 + .07 * draft * straight)
	if attacking:
		vt *= 1.0 + .055 * aggro
	if erring:
		vt *= 1.10
	vt *= lerpf(sqrt(TYRES[compound][0]), 1.0, straight) if wear_on else 1.0
	var behind := false
	for o: Car in cars:      # nicht stumpf auffahren, aber Druck machen
		if o == self or absf(o.y - y) > .03:
			continue
		var g := gap_to(o)
		if g > .04 and g < .32 and not o.rail:
			behind = true
		if g > .04 and g < .155 and absf(o.loff - loff) < .040:
			vt = minf(vt, o.speed() + (.04 + .12 * aggro) * clampf((g - .07) / .06, -.5, 1.0))
	held = held + dt if behind else maxf(0.0, held - dt * 2.0)
	if wear_on:
		vt = minf(vt, _pit_plan(cars))
		if rail:
			return
	in_throttle = clampf((vt - v) * 9.0 + .25, 0, 1) if vt > v - .04 else 0.0
	in_brake = clampf((v - vt - .03) * 7.0, 0, 1)
	if v < .05 and in_throttle > .3:
		stuck += dt
	else:
		stuck = maxf(0, stuck - dt * .5)
	if stuck > .5:           # kurz zurücksetzen, sonst hilft gleich der Griff von oben
		in_throttle = 0
		in_brake = 1
		in_steer = -in_steer
		if stuck > .9:
			stuck = 0

func _tyre_pace() -> float:
	return sqrt(.64 + .36 * smoothstep(0.0, .55, tyre)) * (1.0 if fuel > 0.0 else .4) if wear_on else 1.0

## Wie viele Runden noch reicht der Tank / halten die Reifen?
func laps_left() -> float:
	var per := track.length * use_per_m
	return minf(fuel / maxf(.0001, per * .86), maxf(0.0, tyre - .18) / maxf(.0001, per * .80 * TYRES[compound][1]))

var laps_goal := 99

# KI-Boxenstrategie: jedes Rennen neu gewürfelt
const FAVS := ["Mittel", "Hart", "Weich", "Weich", "Hart"]      # Lieblingsreifen je Charakter
var pit_lap := 99.0      # so viele Runden nach dem letzten Stopp geht es in die Box
var pit_open := 99.0     # ab hier lohnt sich ein Stopp, z. B. um einen Vordermann zu überholen
var stint0 := 0.0        # gefahrene Runden beim letzten Stopp
var next_tyre := "Mittel"
var held := 0.0          # wie lange hängt er schon hinter jemandem fest
var skip_lap := -9       # diese Runde bewusst draußen geblieben

func laps_done() -> float:
	return progress() / track.length

## So weit kommt er mit vollem Tank und frischen Reifen
func stint_len(tyre_name: String) -> float:
	var per := track.length * use_per_m
	return minf(1.0 / maxf(.0001, per * .86), .82 / maxf(.0001, per * .80 * TYRES[tyre_name][1]))

func stops_needed(left: float, tyre_name: String) -> int:
	var full := stint_len(tyre_name)
	return 0 if left <= full - .2 else ceili((left - full + .2) / maxf(.3, full - 1.2))

func _pick_tyre(left: float, fav: String) -> String:
	var best := 99
	for t in TYRES:
		best = mini(best, stops_needed(left, t))
	var ok := []
	for t in TYRES:     # höchstens ein Stopp mehr als nötig, und der Satz muss für zwei Runden reichen
		if stops_needed(left, t) <= best + (1 if randf() < .35 else 0) and (stint_len(t) > 2.2 or left < stint_len(t) - .2):
			ok.append(t)
	if ok.is_empty():
		return "Hart"
	return fav if fav in ok and randf() < .55 else ok.pick_random()

## Legt fest, wann der nächste Stopp kommt. u (0..1): früh oder spät im möglichen Fenster.
func plan_stop(u: float) -> void:
	var left := laps_goal - maxf(0.0, laps_done())
	stint0 = maxf(0.0, laps_done())
	held = 0.0
	var n := stops_needed(left, compound)
	if n == 0 or laps_goal > 90:
		pit_lap = 99.0
		pit_open = 99.0
		return
	var full := stint_len(compound)
	pit_open = maxf(.8, left - (full - .2) - (n - 1) * maxf(.3, full - 1.2))
	pit_lap = lerpf(pit_open, maxf(pit_open, full - 1.2), u)
	next_tyre = _pick_tyre(left - pit_lap, FAVS.pick_random())
	box_home = randi() % maxi(1, track.pit.slots.size())

func race_plan(k: int, u: float) -> void:
	compound = _pick_tyre(laps_goal, FAVS[k % FAVS.size()])
	plan_stop(u)

## Genug für den Rest des Rennens? Dann nicht länger warten als nötig.
func _served() -> bool:
	if fuel >= 1.0 and tyre >= 1.0:
		return true
	if laps_goal > 90:
		return false
	var left := laps_goal - laps_done() + .6
	var per := track.length * use_per_m
	return fuel >= left * per * .86 and tyre >= .20 + left * per * .80 * TYRES[compound][1]

func _wants_stop(cars: Array) -> bool:
	if finished or cp == 0:
		return false
	var rest := laps_left()
	if rest >= laps_goal - laps_done() + .1:
		return false
	if rest < 1.25:
		return true
	var d := laps_done() - stint0
	var busy := 0
	var rivals := 0
	for o: Car in cars:
		if o != self and o.pit_mode > 0:
			busy += 1
		elif o != self and o.wear_on and o.laps_left() < rest + .3:
			rivals += 1
	var room: int = track.pit.slots.size()
	if rest < 2.35 and d > .6 and rivals >= room and busy < room:
		return true      # nächste Runde wollen zu viele gleichzeitig rein
	if d < pit_open or skip_lap == lap:
		return false
	if busy >= 2 and rest > 2.3:      # volle Box: lieber noch eine Runde
		skip_lap = lap
		return false
	return d >= pit_lap or held > 6.0 and busy == 0
var idle := 0.0
var crawl := 0.0
var crawl_at := 0.0

# In der Box fährt die KI auf einer festen Spur: kein Verfehlen, kein Rangieren.
var rail := false
var rs := 0.0            # Weg seit Boxeneinfahrt in Indexschritten
var rv := 0.0
var r_lat0 := 0.0
var r_rs0 := 0.0
var r_wait := 0.0
var r_cars: Array = []

func _slot_rs(k: int) -> float:
	return track.pit.slots[maxi(k, 0)]

## Sucht einen freien Platz (-1: keiner erreichbar).
func _choose_slot(cars: Array) -> int:
	var pit := track.pit
	var cnt: int = pit.slots.size()
	var used := {}
	for o: Car in cars:
		if o == self:
			continue
		if o.pit_mode > 0:
			used[o.box_slot] = true
		elif o.speed() < .25:
			for k in cnt:
				if o.pos.distance_to(track.pit_point(pit.slots[k], pit.bay)) < .10:
					used[k] = true
	if pit.through:          # eigene Box, sonst die nächste freie
		for k in cnt:
			var q := (box_home + k) % cnt
			if not used.has(q):
				return q
		return _queue_slot(cars)
	var free := cnt - 1      # hintereinander: von vorn belegen
	for k in used:
		free = mini(free, k - 1)
	return free if free >= 0 or pit.through else _queue_slot(cars)

## Alles belegt, aber der Tank reicht nicht mehr: hinter einem anderen Auto anstehen.
func _queue_slot(cars: Array) -> int:
	if laps_left() >= 1.25:
		return -1
	var cnt: int = track.pit.slots.size()
	var users := []
	users.resize(cnt)
	users.fill(0)
	for o: Car in cars:
		if o != self and o.pit_mode > 0 and o.box_slot >= 0:
			users[o.box_slot] += 1
	if not track.pit.through:
		return 0 if users[0] <= 2 else -1
	for k in cnt:
		if users[k] == 1:
			return k
	return -1

## Entscheidet über Stopps und liefert das erlaubte Tempo bis zur Einfahrt.
func _pit_plan(cars: Array) -> float:
	if track.pit.is_empty():
		return 99.0
	var n := track.n
	var pit := track.pit
	var entry := posmod(int(pit.i0) - idx, n)
	if pit_mode == 0:
		if pit.lane and n - entry < int(pit.len) and track.in_lane(pos, idx) and pit.gi[n - entry] > pit.ed[n - entry] - .02 and n - entry < int(pit.len) / 2:
			# in die Einfahrt geschoben worden: durch die Gasse rollen statt quer zurück
			rail = true
			through = true
			pit_mode = 2
			box_slot = -1
			rs = n - entry
			r_rs0 = rs
			r_lat0 = (pos - track.c[idx]).dot(track.side(idx))
			rv = minf(speed(), .6)
			r_wait = 9.0
			m_wait = 0.0
			r_block = 0.0
			return 99.0
		if entry > int(1.3 / track.ds) or entry < int(.30 / track.ds):
			return 99.0
		if not _wants_stop(cars):
			return 99.0
		var slot := _choose_slot(cars)
		if slot < 0:
			return 99.0
		box_slot = slot
		pit_mode = 1
		return 99.0
	var rel := posmod(idx - int(pit.i0), n)
	if rel < int(_slot_rs(box_slot)) - int(.12 / track.ds):
		rail = true
		rs = rel
		r_rs0 = rs
		r_lat0 = (pos - track.c[idx]).dot(track.side(idx))
		rv = speed()
		r_wait = 0.0
		m_wait = 0.0
		through = false
		r_block = 0.0
		return 99.0
	if entry > int(1.6 / track.ds):
		pit_mode = 0
		return 99.0
	return sqrt(.80 * .80 + 2.0 * p[2] * .35 * entry * track.ds)

func _rail_point(x: float) -> Vector2:
	var pit := track.pit
	x = clampf(x, 0.0, int(pit.len) - 1.001)
	var i: int = (int(pit.i0) + floori(x)) % track.n
	var d: float = (x - _slot_rs(box_slot)) * track.ds
	var bump: float = 0.0 if through else pit.bay * (smoothstep(-.27, -.03, d) if d < 0.0 else smoothstep(.29, .05, d))
	var here: float = (pit.lat[floori(x)] + bump) * pit.sg
	var want := lerpf(r_lat0, here, smoothstep(0.0, 1.0, (x - r_rs0) * track.ds / .30))
	if pit_mode == 2:
		want = lerpf(want, track.line_lat(i), smoothstep(_slot_rs(box_slot) + .30 / track.ds, float(pit.len) - 1.0, x) if not pit.lane else smoothstep(float(pit.len) - 1.0 - .20 / track.ds, float(pit.len) - 1.0, x))
	return track.pit_point(x, want * float(pit.sg) - lerpf(pit.lat[floori(x)], pit.lat[floori(x) + 1], x - floori(x)))

func _rail_step(dt: float) -> void:
	var f := Vector2.from_angle(heading)
	var goal := .78
	var stop := _slot_rs(box_slot)
	if track.in_lane(pos, idx) or pit_mode == 1 and (stop - rs) * track.ds < .30:
		goal = .46
	if pit_mode == 1:
		var d := (stop - rs) * track.ds
		goal = minf(goal, sqrt(2.0 * 1.0 * maxf(0.0, d)))
		if d < .004:
			goal = 0.0
			rv = 0.0
			in_box = true
			fuel = minf(1.0, fuel + dt / 2.8)
			tyre = minf(1.0, tyre + dt / 2.4)
			if compound != next_tyre:
				compound = next_tyre
				tyre = minf(tyre, .25)
			if _served():
				stops += 1
				plan_stop(randf())
				pit_mode = 2
				in_box = false
				r_wait = 0.0
	elif r_wait < 2.2:       # beim Losfahren kurz auf den Verkehr achten
		r_wait += dt
		for o: Car in r_cars:
			if o != self and absf(rs - stop) < 3.0:
				var g := gap_to(o)
				if not track.pit.lane and not o.rail and o.speed() > .3 and g < -.02 and g > -.55:
					goal = 0.0
				elif track.pit.through and o.speed() > .1 and g < .06 and g > -.32 and track.in_lane(o.pos, o.idx):
					goal = 0.0
	if pit_mode == 2 and track.pit.lane and m_wait < 2.5:   # an der Ampel Vorfahrt gewähren
		var d: float = (track.pit.merge - rs) * track.ds
		if d > 0.0 and d < .30:
			for o: Car in r_cars:
				if o != self and not o.rail and not track.in_lane(o.pos, o.idx):
					var g := gap_to(o)
					if g > -.28 - o.speed() * .55 and g < .10:
						goal = minf(goal, sqrt(2.0 * maxf(0.0, d - .05)))
						if rv < .1:
							m_wait += dt
						break
	for o: Car in r_cars:    # steht jemand in der Spur, dahinter warten
		if track.pit.through and o.rail and o.box_slot != box_slot and (o.in_box or o.rv < .02):
			continue
		if o != self and r_block < 5.0 and (o.pos - pos).dot(f) > 0.0 and o.pos.distance_to(pos) < .125 and absf((o.pos - pos).dot(Vector2(-f.y, f.x))) < .042:
			goal = minf(goal, 0.0 if o.pos.distance_to(pos) < .112 else o.speed())
			if not (o.in_box and pit_mode == 1):      # anstehen ist kein Stau
				r_block += dt
	rv = move_toward(rv, goal, dt * (2.4 if goal < rv else p[1]))
	rs += rv * dt / track.ds
	var a := _rail_point(rs)
	var b := _rail_point(rs + 1.5)
	var h := (b - a).angle()
	var dh := angle_difference(heading, h)
	heading = wrapf(heading + clampf(dh, -dt * 7.0, dt * 7.0), -PI, PI)
	steer = clampf(dh * 3.0, -1, 1)
	in_throttle = .5 if rv > .05 and goal >= rv else 0.0
	in_brake = 0.0 if goal >= rv else .5
	vel = (a - pos) / dt if pos.distance_to(a) < .03 else (b - a).normalized() * rv
	pos = a
	yaw = 0.0
	slip = 0.0
	grad = track.ground(pos, idx)[1]
	if pit_mode == 2 and rs >= float(track.pit.len) - 3.0:
		rail = false
		pit_mode = 0
		in_box = false
		r_block = 0.0
		vel = Vector2.from_angle(heading) * rv
		_li = -1
		li = _line_index()
		offset = loff
		crawl = 0.0
		crawl_at = progress()
		idle = 0.0

var r_block := 0.0
var box_home := 0
var through := false     # nur Durchfahrt, kein Halt
var m_wait := 0.0

var _li := -1
func _line_index() -> int:
	var n := track.n
	if _li < 0 or track.line[_li].distance_to(pos) > track.reach(idx) + .10:
		_li = 0
		var bd := INF
		for i in n:
			var d := track.line[i].distance_squared_to(pos)
			# nur Linienpunkte nahe am aktuellen Streckenabschnitt
			if d < bd and track.c[idx].distance_to(track.line[i]) < .3:
				bd = d
				_li = i
	else:
		var b := _li
		var bd2 := INF
		for k in range(-6, 13):
			var i := (_li + k + n) % n
			var d := track.line[i].distance_squared_to(pos)
			if d < bd2:
				bd2 = d
				b = i
		_li = b
	return _li

func reset_on_track() -> void:
	var i := idx
	set_at(track.c[i], track.tangent(i).angle(), i)
	_li = -1

## Fahrhilfe: 0 aus, 1 leicht, 2 stark
func assist(level: int) -> void:
	if level == 0:
		return
	var v := speed()
	var i := _line_index()
	var look := int((.10 + v * .15) / track.ds)
	var f := Vector2.from_angle(heading)
	var to := track.line[(i + look) % track.n] - pos
	var ideal := clampf(atan2(2.0 * L * sin(f.angle_to(to)), maxf(to.length(), .05)) / p[4] * 1.2, -1, 1)
	var k := .30 if level == 1 else .62
	if vel.dot(f) > .1:
		in_steer = clampf(lerpf(in_steer, ideal, k), -1, 1)
		var vt := profile[(i + 2) % track.n] * (1.22 if level == 1 else 1.04)
		if v > vt:
			in_throttle *= clampf(1.0 - (v - vt) * 6.0, 0, 1)
			if level == 2 and in_brake < .01:
				in_brake = clampf((v - vt) * 3.0, 0, .8)

func sync(dt := 0.0) -> void:
	if node == null:
		return
	var f := Vector2.from_angle(heading)
	var q := pos + vel * dt
	node.position = Vector3(q.x, y + vy * dt * (1.0 if track.custom else 0.0) + (.004 if in_box else 0.0), q.y)
	var rr := Vector2(-f.y, f.x)
	var lat := clampf(vel.dot(rr) * .05 + yaw * speed() * .008, -.06, .06)
	node.rotation = Vector3(lat - atan(grad.dot(rr)), -heading, atan(grad.dot(f)) if not air else clampf(vy * .25, -.2, .2))
	node.get_node("FL").rotation.y = -steer * .5
	node.get_node("FR").rotation.y = -steer * .5

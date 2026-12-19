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
var pit_mode := 0        # KI: 0 fährt, 1 will rein, 2 fährt raus
var box_slot := 0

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
	var vmax: float = p[0] * boost * (1.0 if surf == 1.0 else .42)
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
			acc = p[1] * in_throttle * (1.0 - clampf(vf / (vmax * maxf(in_throttle, .25)), 0, 3) ** 2)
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
	var v := vel.length()
	fuel = maxf(0.0, fuel - v * dt * use_per_m * (.35 + .75 * in_throttle))
	tyre = maxf(0.0, tyre - v * dt * use_per_m * .92 * TYRES[compound][1] * (.75 + slip * 2.2))
	var was := in_box
	if track.in_pit(pos, idx, (3.2 if pit_t > 5.0 else 1.6) if pit_mode == 1 else 1.0) and not finished:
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
				a.pos += push
				b.pos -= push
				var vn := (a.vel - b.vel).dot(nn)
				if vn < 0:
					var j := nn * vn * .62
					a.vel -= j
					b.vel += j
					a.impact = maxf(a.impact, -vn * .6)
					b.impact = maxf(b.impact, -vn * .6)
					a.yaw += fa.rotated(PI / 2).dot(nn) * signf(sa) * -vn * 4.0
					b.yaw -= fb.rotated(PI / 2).dot(nn) * signf(sb) * -vn * 4.0

## Liefert true, wenn eine Runde beendet wurde.
func track_progress(dt: float) -> bool:
	var prev := idx
	idx = track.nearest(pos, idx, 14)
	if track.c[idx].distance_to(pos) > .30 and speed() < 5:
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

func drive_ai(cars: Array, dt: float) -> void:
	var v := speed()
	var n := track.n
	var look := int((.09 + v * .13) / track.ds)
	var f := Vector2.from_angle(heading)
	var r := Vector2(-f.y, f.x)
	# liegt ein KI-Auto fest, wird es wie von Hand zurück auf die Bahn gesetzt
	idle = idle + dt if v < .06 and not in_box and pit_mode != 1 else 0.0
	# zappelt an einer Stelle: kein Fortschritt in 6 Sekunden
	crawl += dt
	if crawl > 6.0:
		crawl = 0.0
		if absf(progress() - crawl_at) < .35 and not in_box and pit_mode == 0:
			idle = 9.0
		crawl_at = progress()
	if idle > 3.0:
		idle = 0.0
		pit_mode = 0
		for k in 12:
			var q := (idx + k * 4) % n
			if cars.all(func(o): return o == self or o.pos.distance_to(track.c[q]) > .12):
				idx = q
				break
		reset_on_track()
	var i0 := _line_index()
	var want_off := 0.0
	var cap := 99.0
	for o: Car in cars:
		if o == self or absf(o.y - y) > .03:
			continue
		var d := o.pos - pos
		var ahead := d.dot(f)
		var side := d.dot(r)
		if ahead > 0.0 and ahead < .30 and absf(side) < .07:
			want_off = -.065 if side > 0 else .065
			if ahead < .13 and absf(side) < .045:
				cap = minf(cap, o.speed() + .05)
	offset = lerpf(offset, want_off, 1.0 - exp(-3.0 * dt))
	var i := (i0 + look) % n
	var t := (track.line[(i + 1) % n] - track.line[i]).normalized()
	var target := track.line[i] + Vector2(-t.y, t.x) * offset
	if offset != 0.0 and not track.on_asphalt(target + Vector2(-t.y, t.x) * signf(offset) * .03, i):
		target = track.line[i]
	var vpit := 99.0
	if wear_on:
		var pp := _pit_plan(v, i, target, cars, dt)
		target = pp[0]
		vpit = pp[1]
	var to := target - pos
	var ang := f.angle_to(to)
	in_steer = clampf(atan2(2.0 * L * sin(ang), maxf(to.length(), .05)) / p[4] * 1.25, -1, 1)
	var vt := minf(profile[(i0 + int(.05 * v / track.ds) + 1) % n] * skill * boost * _tyre_pace(), minf(cap, vpit))
	in_throttle = clampf((vt - v) * 9.0 + .25, 0, 1) if vt > v - .04 else 0.0
	in_brake = clampf((v - vt - .03) * 7.0, 0, 1)
	if vpit <= 0.0:
		in_throttle = 0.0
		in_brake = 1.0 if vel.dot(f) > .02 else 0.0
		stuck = 0.0
		return
	# festgefahren?
	if v < .05 and in_throttle > .3:
		stuck += dt
	else:
		stuck = maxf(0, stuck - dt * .5)
	if stuck > .7:
		in_throttle = 0
		in_brake = 1
		in_steer = -in_steer
		if stuck > 1.5:
			stuck = 0
	elif vel.dot(f) < -.03 and stuck > 0:
		in_steer = -in_steer

func _tyre_pace() -> float:
	return sqrt(.64 + .36 * smoothstep(0.0, .55, tyre)) * (1.0 if fuel > 0.0 else .4) if wear_on else 1.0

## Wie viele Runden noch reicht der Tank / halten die Reifen?
func laps_left() -> float:
	var per := track.length * use_per_m
	return minf(fuel / maxf(.0001, per * .86), maxf(0.0, tyre - .18) / maxf(.0001, per * .80 * TYRES[compound][1]))

var laps_goal := 99
var pit_wait := 0.0
var plan := 0            # KI: stoppt früher oder später als die anderen
var idle := 0.0
var pit_t := 0.0
var crawl := 0.0
var crawl_at := 0.0
## KI-Boxenstopp: [Zielpunkt, Tempo]
func _pit_plan(v: float, i: int, target: Vector2, cars: Array, dt: float) -> Array:
	if track.pit.is_empty():
		return [target, 99.0]
	var n := track.n
	var pit := track.pit
	if pit_mode > 0:
		i = (idx + maxi(6, int((.10 + v * .12) / track.ds))) % n
		target = track.c[i]
	var ahead: int = posmod(int(pit.i) - idx, n)
	if pit_mode == 0:
		var need := minf(laps_goal - lap, 99.0)
		if not finished and cp > 0 and laps_left() < minf(1.15 + plan * .85, need) and ahead > int(1.0 / track.ds) and ahead < int(1.9 / track.ds):
			# von vorn nach hinten belegen; ist alles voll, eine Runde warten
			var slot := 2
			for o: Car in cars:
				if o == self:
					continue
				if o.pit_mode > 0:
					slot = mini(slot, o.box_slot - 1)
				elif track.in_pit(o.pos, o.idx) and o.speed() < .1:
					var k := roundi((o.pos - track.c[pit.i]).dot(track.tangent(pit.i)) / (float(pit.half) * .62)) + 1
					slot = mini(slot, k - 1)
			if slot >= (0 if laps_left() < 1.15 else 2):
				box_slot = slot
				pit_wait = 0.0
				pit_t = 0.0
				pit_mode = 1
		return [target, 99.0]
	if not in_box:
		pit_t += dt
	if pit_t > 14.0:
		pit_mode = 0
	if pit_mode == 1:
		var t := track.tangent(pit.i)
		var stop: Vector2 = track.c[pit.i] + t * (float(box_slot) - 1.0) * float(pit.half) * .62
		var dist := (stop - pos).dot(t) if ahead < n / 2 or ahead > n - 30 else 0.0
		if ahead > int(.9 / track.ds) and ahead < n - 60:
			dist = ahead * track.ds
		if v < .05 and not in_box:
			pit_wait += dt
			if pit_wait > 7.0:
				pit_mode = 2
		if in_box:
			if fuel >= .995 and tyre >= .995:
				pit_mode = 2
				pit_t = 5.0
			return [target, 0.0]
		if ahead > 60 and ahead < n - 60 and ahead > int(2.2 / track.ds):
			pit_mode = 0    # verpasst
		var vt := sqrt(2.0 * p[2] * .30 * maxf(0.0, dist - .012)) if dist > .012 else 0.0
		var j := i
		if pit.off.has(j):
			target = track.c[j] + track.side(j) * float(pit.off[j])
		return [target, minf(vt, 1.1) if vt > .05 else 0.0]
	# Ausfahrt
	if pit.off.has(i):
		target = track.c[i] + track.side(i) * float(pit.off[i])
	if not pit.off.has(idx) or ahead < n / 2 and ahead > 40:
		pit_mode = 0
	return [target, .62]

var _li := -1
func _line_index() -> int:
	var n := track.n
	if _li < 0 or track.line[_li].distance_to(pos) > .35:
		_li = 0
		var bd := INF
		for i in n:
			var d := track.line[i].distance_squared_to(pos)
			# nur Linienpunkte nahe am aktuellen Streckenabschnitt
			if d < bd and track.c[idx].distance_to(track.line[i]) < .5:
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

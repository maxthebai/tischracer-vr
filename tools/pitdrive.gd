extends SceneTree
## Fährt wie ein Mensch (Lenken, Gas, Bremse – ohne Schiene) in jede Box und wieder hinaus. Zählt Wandkontakte.
func _init():
	Store.data["own"] = {"own_w": {"name": "", "seq": "SWLLLGGGGGGGLLLG"}, "own_wl": {"name": "", "seq": "SwLLLGGGGGGGLLLG"}, "own_q": {"name": "", "seq": "SQLLLGGGGGLLLG"}, "own_p": {"name": "", "seq": "SPLLLGGGGLLLG"}}
	for id in Track.IDS + Store.data.own.keys():
		for rev in [false, true]:
			var t := Track.new(); t.setup(id, rev, false)
			var res := []
			for s in t.pit.slots.size():
				var c := Car.new(); c.init(t, "GT3"); c.wear_on = true; c.use_per_m = .02
				var i0: int = (int(t.pit.i0) - int(1.2 / t.ds) + t.n) % t.n
				c.set_at(t.line[i0], t.tangent(i0).angle(), i0); c.fuel = .3; c.tyre = .3
				c.box_slot = s; c.pit_mode = 1; c.r_rs0 = 0.0; c.r_lat0 = maxf(.03, t.pit.ed[0] - .07) * t.pit.sg
				var tm := 0.0; var hits := 0; var where := []; var served := false; var was := false; var ok := false
				while tm < 25.0:
					var k := float(Pit.rel(t.pit, c.idx, t.n)); if k > t.n * .6: k -= t.n
					var look := .13 / t.ds
					var stop: float = t.pit.slots[s]
					if served: c.pit_mode = 2
					var aim: Vector2
					if k + look < 0: 
						var q := posmod(int(t.pit.i0) + int(k + look), t.n)
						aim = t.c[q] + t.side(q) * float(t.pit.sg) * maxf(.03, t.pit.ed[0] - .07)
					elif k + look > t.pit.len - 2:
						var q := (int(t.pit.i0) + int(k + look)) % t.n
						aim = t.c[q] + t.side(q) * float(t.pit.sg) * .04
					else: aim = c._rail_point(k + look)
					var want := .42
					if not served and k > stop - 1.0: want = 0.0
					var f := Vector2.from_angle(c.heading); var to := aim - c.pos
					c.in_steer = clampf(atan2(2.0 * Car.L * sin(f.angle_to(to)), to.length()) / c.p[4], -1, 1)
					c.in_throttle = (.35 if t.pit.lane == false or not t.in_lane(c.pos, c.idx) else 1.0) if c.speed() < want else 0.0
					c.in_brake = 0.0 if c.speed() < want + .03 else .6
					if want == 0.0 and c.speed() < .03: c.in_brake = 0.0
					c.impact = 0.0
					for q in 2: c.step(1 / 180.0)
					c.track_progress(1 / 90.0)
					if c.impact > .05 and not was: hits += 1; where.append(int(k))
					was = c.impact > .05
					if c.fuel > .99 and c.tyre > .99: served = true
					tm += 1 / 90.0
					if served and k > t.pit.len + 4 and k < t.n * .6: ok = true; break
				res.append(("ok" if ok else "FEHLER(%s k=%d)" % [served, Pit.rel(t.pit, c.idx, t.n)]) + " %.0fs %s" % [tm, where if hits else ""])
			print("%-11s %s %-2s %s" % [id, "RW" if rev else "FW", str(t.pit.size) + str(t.pit.len), res]); t.free()
	quit()

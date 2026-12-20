extends SceneTree
## Aufruf: godot --headless --path . -s tools/aitest.gd [-- rw park]
## Misst KI-Verhalten: Boxenfehler, Stillstand, Rückwärtsfahren, Überholmanöver, Nebeneinanderfahren.
func _init():
	var args := OS.get_cmdline_user_args()
	seed(int(args[-1]) if args.size() and args[-1].is_valid_int() else 7)
	var own := {}
	for k in Pieces.TEMPLATES: own["own_" + k] = {"name": k, "seq": Pieces.TEMPLATES[k]}
	var extra := ["SPLLLGGGGLLLG", "SGPRGLLGLLNLLG", "SGPLLLGUGDLLLG", "SPGLLRLLGLLG", "SWLLLGGGGGGGLLLG", "SwLLLGGGGGGGLLLG", "SQLLLGGGGGLLLG", "SqGLLLGGGGGGLLLG"]
	var made := 0
	for t in 400:   # Zufallsstrecken mit Boxengasse
		if made >= 6: break
		var bag: Array = ["L", "R", "G", "l", "K", ["C", "c", "N"][t % 3], ["V", "v"][t % 2]]; bag.shuffle()
		var s: String = "S" + ["P", "GQ", "W", "Gq"][t % 4] + "".join(bag)
		if not Pieces.overlaps(Pieces.build(s)).is_empty(): continue
		var cl: String = Pieces._meet(s, "", Pieces.build(s), 4)
		if cl != "": own["own_z%d" % made] = {"name": "z", "seq": s + cl}; made += 1
	Store.data["own"] = own
	var park := "park" in args
	var sum := [0, 0.0, 0.0, 0, 0.0, 0]
	for rev in ([true] if "rw" in args else [false]):
		for id in Track.IDS + own.keys():
			var t := Track.new(); t.setup(id, rev, false)
			var cars: Array = []; var order := range(6); order.shuffle(); var when := [[],[],[],[],[],[]]
			for s in 6:
				var c := Car.new(); c.init(t, "GT3"); c.place(s); c.skill = .79 - s * .006 + randf_range(-.008, .008)
				if c.has_method("ai_setup"): c.call("ai_setup", s)
				c.wear_on = true; c.use_per_m = 1.0 / (3.0 * t.length); c.laps_goal = 8; c.race_plan(s, (order[s] + randf()) / 6.0); cars.append(c)
			var miss := 0; var still := 0.0; var back := 0.0; var swaps := 0; var side := 0.0; var tm := 0.0; var gap := 0.0; var hits := 0
			var last := []; var mode := [0,0,0,0,0,0]; var st := [0,0,0,0,0,0]
			while tm < 260 and cars.any(func(c): return c.lap < 8):
				if cars[0].has_method("ai_setup"):
					Car.sense(cars)
					for c in cars: c.r_cars = cars
				for c in cars: c.impact = 0.0; c.drive_ai(cars, 1/90.0)
				if park:   # Auto 6 spielt einen Spieler, der immer wieder schief in der Box steht
					var pc: Car = cars[5]
					pc.wear_on = false
					if fmod(tm, 22.0) > 10.0 and fmod(tm, 22.0) < 15.0:
						var sl: float = t.pit.slots[int(tm / 22.0) % t.pit.slots.size()]
						var ii: int = (t.pit.i0 + int(sl)) % t.n
						pc.pos = t.pit_point(sl, t.pit.bay); pc.heading = t.tangent(ii).angle() + .15; pc.vel = Vector2.ZERO; pc.idx = ii; pc.rail = false; pc.pit_mode = 0
				for k in 2:
					for c in cars: c.step(1/180.0)
					for a in 6:
						for b in range(a + 1, 6): Car.collide(cars[a], cars[b])
				for i in 6:
					var c: Car = cars[i]
					c.track_progress(1/90.0)
					if c.impact > .25: hits += 1
					if mode[i] == 0 and c.pit_mode > 0: st[i] = c.stops; when[i].append("%d%s" % [c.lap, c.next_tyre[0]])
					if mode[i] > 0 and c.pit_mode == 0 and c.stops == st[i] and not c.through: miss += 1
					mode[i] = c.pit_mode
					if tm > 3 and not c.in_box and not c.get("rail") and c.speed() < .05 and not (park and i == 5): still += 1/90.0
					if c.vel.dot(Vector2.from_angle(c.heading)) < -.04 and not (park and i == 5): back += 1/90.0
				tm += 1/90.0
				if fmod(tm, .5) < 1/90.0 and tm > 4:
					var o := cars.duplicate(); o.sort_custom(func(a, b): return a.progress() > b.progress())
					for k in range(0, 6):
						if last.size() and last.find(o[k]) > k and absf(o[k].progress() - last[k].progress()) < 1.0 and o[k].pit_mode == 0 and last[k].pit_mode == 0: swaps += 1
					for k in 5:
						if o[k].progress() - o[k + 1].progress() < .10: side += .5
					last = o
			print("%-24s %s %3.0fs Boxfehler %d steht %.1fs rückw. %.1fs Überholt %d nebenein. %.0fs Rempler %d Stopps in Runde %s" % [id if not id.begins_with("own_z") else own[id].seq, "RW" if rev else "FW", tm, miss, still, back, swaps, side, hits, when])
			for k in 6: sum[k] += [miss, still, back, swaps, side, hits][k]
			t.free()
	print("SUMME Boxfehler %d, steht %.0fs, rückwärts %.0fs, Überholt %d, nebeneinander %.0fs, Rempler %d" % sum)
	quit()

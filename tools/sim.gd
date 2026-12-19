extends SceneTree
## Prüft Rundenzeiten, Boxenstopps und Zuverlässigkeit: godot --headless --path . -s tools/sim.gd
func lap_test(t: Track, cl: String) -> String:
	var c := Car.new(); c.init(t, cl); c.place(0)
	var imp := 0; var tm := 0.0; var fly := 0.0
	while c.lap < 3 and tm < 150:
		c.impact = 0
		Car.sense([c]); c.drive_ai([c], 1/90.0)
		for k in 2: c.step(1/180.0)
		c.track_progress(1/90.0)
		if c.impact > .15: imp += 1
		if c.air: fly += 1/90.0
		tm += 1/90.0
	return " | %s %.2f h%d%s" % [cl.substr(0,5), c.best_lap, imp, (" luft %.1fs" % fly) if fly > 0 else ""]
func _init():
	seed(1)
	var full := "voll" in OS.get_cmdline_user_args()
	var own := {}
	for k in Pieces.TEMPLATES:
		own["own_" + k] = {"name": k, "seq": Pieces.TEMPLATES[k]}
		print(k, " geschlossen ", Pieces.build(Pieces.TEMPLATES[k]).closed, " überl. ", Pieces.overlaps(Pieces.build(Pieces.TEMPLATES[k])))
	Store.data["own"] = own
	var ids: Array = Track.IDS + own.keys()
	for rev in ([false, true] if full else [false]):
		for id in ids:
			var t := Track.new(); var us := Time.get_ticks_msec(); t.setup(id, rev, false)
			var out := "%-22s %s %.1fm laden %dms box %s" % [id, "RW" if rev else "FW", t.length, Time.get_ticks_msec()-us, "%s@%d" % [t.pit.size if t.pit.size else "Streifen", t.pit.i] if not t.pit.is_empty() else "–"]
			for cl in (Car.CLASSES if full else ["GT3", "Formel 1", "Rallye"]): out += lap_test(t, cl)
			print(out); t.free()
	for rev in [false, true]:
		for id in ids:
			var t := Track.new(); t.setup(id, rev, false)
			var cars := []
			for s in 6:
				var c := Car.new(); c.init(t, "GT3"); c.place(s); c.skill = .88 + .02 * s; c.box_slot = s
				c.wear_on = true; c.use_per_m = 1.0 / (4.0 * t.length); c.laps_goal = 8; c.plan = s % 3; cars.append(c)
			var tm := 0.0; var us := Time.get_ticks_usec(); var fr := 0; var low := 1.0
			while tm < 300 and cars.any(func(c): return c.lap < 8):
				Car.sense(cars)
				for c in cars: c.r_cars = cars; c.drive_ai(cars, 1/90.0)
				for k in 2:
					for c in cars: c.step(1/180.0)
					for a in 6:
						for b in range(a + 1, 6): Car.collide(cars[a], cars[b])
				for c in cars:
					c.track_progress(1/90.0)
					if c.lap < 8: low = minf(low, c.fuel)
				tm += 1/90.0; fr += 1
			print("Rennen %-22s %s %.0fs Runden %s Stopps %s minSprit %.2f  %.2f ms" % [id, "RW" if rev else "FW", tm, cars.map(func(c): return c.lap), cars.map(func(c): return c.stops), low, (Time.get_ticks_usec()-us)/1000.0/fr])
			t.free()
	quit()

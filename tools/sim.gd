extends SceneTree
## Prüft Rundenzeiten und Zuverlässigkeit: godot --headless --path . -s tools/sim.gd
func _init():
	seed(1)
	for rev in [false, true]:
		for id in Track.IDS:
			var t := Track.new()
			t.setup(id, rev, false)
			var out := "%-12s %s" % [id, "RW" if rev else "FW"]
			for cl in Car.CLASSES:
				var c := Car.new()
				c.init(t, cl); c.place(0)
				var imp := 0
				var tm := 0.0
				var mx := 0.0
				while c.lap < 3 and tm < 200:
					c.impact = 0
					c.drive_ai([c], 1/90.0)
					for k in 2: c.step(1/180.0)
					c.track_progress(1/90.0)
					if c.impact > .15: imp += 1
					mx = maxf(mx, c.speed()); tm += 1/90.0
				out += " | %s %.2f h%d" % [cl.substr(0,5), c.best_lap, imp]
			print(out)
			t.free()
	# Rennen mit 6 Autos
	for id in Track.IDS:
		var t := Track.new(); t.setup(id, false, false)
		var cars := []
		for s in 6:
			var c := Car.new(); c.init(t, "GT3"); c.place(s); c.skill = .9 + .02 * s; cars.append(c)
		var tm := 0.0
		var us := Time.get_ticks_usec(); var fr := 0
		while tm < 120 and cars.any(func(c): return c.lap < 3):
			for c in cars: c.drive_ai(cars, 1/90.0)
			for k in 2:
				for c in cars: c.step(1/180.0)
				for a in 6:
					for b in range(a + 1, 6): Car.collide(cars[a], cars[b])
			for c in cars: c.track_progress(1/90.0)
			tm += 1/90.0; fr += 1
		print("Rennen %-12s %.1fs Runden %s  %.2f ms/Frame" % [id, tm, cars.map(func(c): return c.lap), (Time.get_ticks_usec()-us)/1000.0/fr])
		t.free()
	quit()

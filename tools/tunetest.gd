extends SceneTree
## Prüft Tuning-Balance (Rundenzeiten je Regler) und die automatische Bot-Stärke.
func lap(id: String, t: Array, cls := "GT3") -> float:
	var tr := Track.new(); tr.setup(id, false, false)
	var c := Car.new(); c.init(tr, cls); c.tune(t); c.place(0); c.skill = .95; var tm := 0.0
	while c.lap < 4 and tm < 160:
		Car.sense([c]); c.seed_t = 0.0; c.err_t = 0.0; c.drive_ai([c], 1/90.0)
		for k in 2: c.step(1/180.0)
		c.track_progress(1/90.0); tm += 1/90.0
	tr.free(); return c.best_lap
func race(id: String, force: float, me: float) -> float:
	var tr := Track.new(); tr.setup(id, false, false); var cars: Array = []
	for s in 5:
		var c := Car.new(); c.init(tr, "GT3"); c.place(s); c.ai_setup(s); cars.append(c)
		c.skill = .60 + .004 * (force if s < 4 else me) - (s * .006 if s < 4 else 0.0); c.laps_goal = 5
	var tm := 0.0; var pl: Car = cars[4]; pl.t_err = 1.0
	while pl.lap < 5 and tm < 200:
		Car.sense(cars)
		for c in cars:
			c.r_cars = cars; c.drive_ai(cars, 1/90.0)
		for k in 2:
			for c in cars: c.step(1/180.0)
			for a in 5:
				for b in range(a + 1, 5): Car.collide(cars[a], cars[b])
		for c in cars:
			c.track_progress(1/90.0)
			if c.lap >= 5 and not c.finished: c.finished = true; c.set_meta("ft", c.total_time)
		tm += 1/90.0
	var th := []
	for k in 4: th.append(cars[k].get_meta("ft") if cars[k].finished else tm * 5 * tr.length / cars[k].progress())
	tr.free(); return load("res://scripts/main.gd").auto_force(force, tm, th)
func _init():
	seed(3); Store.data["own"] = {}
	var a := OS.get_cmdline_user_args()
	if "auto" in a:
		for me in [20.0, 62.0, 90.0]:
			var f := 50.0; var o := []
			for r in 9: f = race(Track.IDS[r % 4], f, me); o.append(roundi(f))
			print("Fahrer %d %%: Automatik %s" % [me, o])
	else:
		for id in Track.IDS:
			var b := lap(id, [0,0,0,0,0]); var s := "%-12s %.2f s" % [id, b]
			for t in [[-3,0,0,0,0],[3,0,0,0,0],[0,-3,0,0,0],[0,3,0,0,0],[0,0,-3,0,0],[0,0,3,0,0],[0,0,0,-3,0],[0,0,0,3,0],[0,0,0,0,-3],[0,0,0,0,3],[-2,2,1,1,0],[2,-1,0,-1,1]]: s += "  %+.1f%%" % ((lap(id, t) / b - 1) * 100)
			print(s)
	quit()

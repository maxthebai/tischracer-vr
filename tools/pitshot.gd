extends "res://tools/demo.gd"
## Nahaufnahmen der Boxengassen und des Baukastens.
func board(): m._set_board(Vector3(0, .757, -.35), 0, 1.5 / m.track.size.x)
func near(n: String, off: Vector3, fov := 50.0):
	var l: Dictionary = m.track.pit
	var q: Vector2 = m.track.pit_point(l.slots[l.slots.size() / 2], 0.0)
	var w: Vector3 = m.track.to_global(Vector3(q.x, 0, q.y))
	view(w + off, w, fov); m.ui_quad.visible = false; await shot(n)
func run():
	await process_frame
	DirAccess.remove_absolute("user://tischracer.json")
	m = load("res://main.tscn").instantiate(); m.demo["offline"] = "1"; root.add_child(m); await process_frame
	room()
	var eye := Vector3(0,1.62,.85); var at := Vector3(0,1.45,-.4)
	m.demo["auto"] = "1"
	var k := 0
	for s in ["SWLLLGGGGGGGLLLG", "SQLLLGGGGGLLLG", "SPLLLGGGGLLLG", "SwLLLGGGGGGGLLLG"]:
		m._on_action("build:"); m._build_set(s, 1); m.bname = ["Groß", "Mittel", "Klein", "Links"][k]
		view(eye, at, 62); m.ui_quad.visible = true; await shot("b%d" % k)
		m._on_action("bld:save"); board()
		m.ui_quad.visible = false; view(Vector3(0,1.45,.45), Vector3(0,.74,-.36), 56); await shot("s%d" % k)
		await near("n%d" % k, Vector3(0, .20, .32 if k < 3 else .30))
		if k == 0:
			Store.put("ai", 5); m._start(); m.count_t = 99; m.set_process(false); m._countdown(.01)
			for c in m.cars: c.fuel = .25; c.tyre = .3
			for j in 60 * 25:
				m._drive(1/60.0)
				if m.cars.filter(func(c): return c.in_box).size() >= 3: break
			await near("r0", Vector3(-.1, .14, .26), 48)
			m.set_process(true); m._on_action("menu")
		k += 1
	Store.put("level", 2); view(eye, at, 62); m.ui_quad.visible = true; m._open_menu("main"); await shot("menu")
	for id in ["heckenhoim", "carlo", "cerbelona", "eifelcombo", "twin", "downunder"]:
		Store.put("track", id); m._load_track()
		board(); m.ui_quad.visible = false; view(Vector3(0,1.55,.25), Vector3(0,.74,-.36), 60); await shot("o_" + id)
		await near("p_" + id, Vector3(0, .26, .26))
	quit()

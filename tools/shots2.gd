extends "res://tools/pitshot.gd"
## Bilder der Menüs, Einführung und neuen Teile.
func click(q: Vector2, to := Vector2(-1, -1)):
	for s in 3:
		var e: InputEvent
		if s == 1 and to.x >= 0: var mm := InputEventMouseMotion.new(); mm.position = to; mm.button_mask = MOUSE_BUTTON_MASK_LEFT; m.ui_vp.push_input(mm, true); continue
		if s == 1: continue
		var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_LEFT; mb.pressed = s == 0; mb.position = to if s == 2 and to.x >= 0 else q; m.ui_vp.push_input(mb, true)
	await process_frame
func run():
	await process_frame
	DirAccess.remove_absolute("user://tischracer.json")
	m = load("res://main.tscn").instantiate(); m.demo["offline"] = "1"; root.add_child(m); await process_frame
	room(); var eye := Vector3(0,1.62,.85); var at := Vector3(0,1.45,-.4)
	m._on_action("placed"); print("Seite nach Platzieren: ", m.ui.page); board(); view(eye, at, 62); await shot("a_intro")
	m._on_action("intro:start"); m.set_process(false); print("Einführung ", m.tut, " Rennen ", m.race)
	m._drive(1/60.0); m._update_hud(); view(Vector3(0,1.5,.60), Vector3(0,.85,-.42), 68); await shot("a_tut0")
	m.demo["auto"] = "1"; var seen := {}
	for i in 60 * 60:
		m._drive(1/60.0); m.hud.flash_t -= 1/60.0
		if m.tut == 1 and i % 40 == 39: m.tut_ok = 1.0
		if m.tut == 2 and m.tut_t > 2.0: m.tut_ok = 1.0
		if not seen.has(m.tut): seen[m.tut] = snappedf(i / 60.0, .1)
		if m.tut == -1: break
	print("Schritte ", seen, " Seite ", m.ui.page); m.set_process(true); m.demo.erase("auto"); m.ui_quad.visible = true; view(eye, at, 62); await shot("a_main")
	m._on_action("next:level"); m._on_action("prev:level"); print("Stufe ", Store.cfg("level", -1), " ", UI.force())
	Store.put("level", 6); m.ui.show_page("main"); await process_frame
	var sl: Control
	for c in m.ui.body.get_children():
		if c is UI.Slide: sl = c
	await click(sl.position + Vector2(60, 20), sl.position + Vector2(260, 20)); print("Schieber ", UI.force()); await shot("a_force")
	m._on_action("go:tune"); await process_frame
	for c in m.ui.body.get_children():
		if c is UI.Slide and c.key == "tune1": sl = c
	await click(sl.position + Vector2(534, 20)); print("Flügel ", UI.tune_of("GT3")); m._on_action("set:tune0:-2"); await shot("a_tune")
	m._on_action("back"); m._on_action("go:help"); await shot("a_help"); m._on_action("back")
	m._on_action("build:"); m._build_set("SCVGvcGG", 1); await shot("b_bau"); m.ui_quad.visible = false; board(); view(Vector3(0,1.5,.35), Vector3(0,.74,-.36), 56); await shot("b_teile")
	m._on_action("bld:cancel")
	for id in Track.IDS:
		Store.put("track", id); m._load_track(); board(); m.ui_quad.visible = false; view(Vector3(0,1.55,.25), Vector3(0,.74,-.36), 60); await shot("o_" + id)
	m.demo["auto"] = "1"; Store.put("track", "viadukt"); Store.put("level", 5); Store.put("ai", 5); Store.put("race", true); m.tut = -1; m._start(); m.count_t = 99; m.set_process(false); m._countdown(.01); sim(7.0); m._update_hud()
	view(Vector3(-.45,1.08,.30), Vector3(-.1,.76,-.36), 52); await shot("r_viadukt")
	for i in 60 * 150:
		m._drive(1/60.0)
		if m.state == m.S.RESULT: break
	print("Ergebnis: ", m.ui.info); m.ui_quad.visible = true; view(eye, at, 62); await shot("r_result")
	quit()

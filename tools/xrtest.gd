extends SceneTree
## Prüft den XR-Codepfad mit simuliertem Headset (Monado).
func _init(): run()
func run():
	await process_frame
	DirAccess.remove_absolute("user://tischracer.json")
	var m = load("res://main.tscn").instantiate(); root.add_child(m)
	print("XR aktiv: ", m.xr != null)
	if m.xr == null: quit(); return
	print("Blend: ", m.xr.environment_blend_mode, " unterstützt ", m.xr.get_supported_environment_blend_modes())
	for i in 400: await process_frame
	print("Kopf ", m.cam.global_position, " rh ", m.rh.global_position, " lh ", m.lh.global_position, " aktiv ", m.rh.get_is_active())
	print("Brett ", m.board.position, " s ", m.board.scale.x, " sichtbar ", m.board.visible, " Menü ", m.ui_quad.visible, " ", m.ui_quad.global_position, " state ", m.state, " page ", m.ui.page)
	m._snap_to_controller(); print("Snap ", m.board.position)
	m._find_table(true)
	m._on_action("placed"); m._on_action("start")
	for i in 60: await process_frame
	print("state ", m.state, " HUD ", m.hud_quad.global_position, " Lampen ", m.hud.lights)
	for s in 3:
		Store.put("steer", s); m._read_input(); print("steer ", s, " = ", m.player.in_steer)
	m._pause(); for i in 20: await process_frame
	m._on_action("go:place"); for i in 20: await process_frame
	m._on_action("placed"); print("page ", m.ui.page, " state ", m.state)
	m._on_action("resume"); print("state ", m.state)
	await controllers(m)
	quit()
var L: XRControllerTracker
var R: XRControllerTracker
func pose(t, p: Vector3, b := Basis.IDENTITY):
	for n in ["default", "aim", "grip"]: t.set_pose(n, Transform3D(b, p), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
func controllers(m):
	for n in ["left_hand", "right_hand"]:
		var o = XRServer.get_tracker(n)
		if o: XRServer.remove_tracker(o)
		var t := XRControllerTracker.new(); t.name = n; XRServer.add_tracker(t)
		if n[0] == "l": L = t
		else: R = t
	m.state = 3; m.hud.lights = -1
	pose(L, Vector3(-.2, 1.1, -.3)); pose(R, Vector3(.2, 1.1, -.3))
	L.set_input("primary", Vector2(1, 0)); R.set_input("trigger", .8)
	await process_frame
	Store.put("steer", 0); m._read_input(); print("Stick rechts -> %.2f (soll >0), Gas %.2f" % [m.player.in_steer, m.player.in_throttle])
	pose(L, Vector3(-.15, 1.2, -.3)); pose(R, Vector3(.15, 1.0, -.3)); await process_frame
	Store.put("steer", 1); m._read_input(); print("Lenkrad rechts (linke Hand hoch) -> %.2f (soll >0)" % m.player.in_steer)
	pose(R, Vector3(.2, 1.1, -.3), Basis(Vector3.FORWARD, .5)); await process_frame
	Store.put("steer", 2); m._read_input(); print("Rechts neigen -> %.2f (soll >0)" % m.player.in_steer)
	# Platzieren: Greifen
	R.set_input("trigger", 0.0); L.set_input("primary", Vector2.ZERO)
	m._on_action("go:place") if m.state == 1 else m._pause(); m._on_action("go:place")
	pose(L, Vector3(-.2, 1, -.5)); pose(R, Vector3(.2, 1, -.5)); await process_frame
	m._set_board(Vector3(0, .8, -1), 0, .5)
	R.set_input("grip", 1.0); await process_frame; await process_frame
	pose(R, Vector3(.3, 1.1, -.5)); await process_frame; await process_frame
	print("Greifen +10/+10 cm -> ", m.board.position)
	L.set_input("grip", 1.0); await process_frame; await process_frame
	pose(L, Vector3(-.7, 1.05, -.5)); pose(R, Vector3(.8, 1.05, -.5)); await process_frame; await process_frame
	print("Zweihand größer -> Maßstab %.2f (vorher .50)" % m.board.scale.x)
	L.set_input("grip", 0.0); R.set_input("grip", 0.0)
	m._set_size(1.5); await process_frame
	R.set_input("ax_button", true); await process_frame; await process_frame
	print("A-Taste -> Brett ", m.board.position, " Controller ", m.rh.global_position)
	# Zeigen & Klicken auf FERTIG
	m._place_menu(false); await process_frame
	var q: MeshInstance3D = m.ui_quad
	var tgt: Vector3 = q.to_global(Vector3((190.0 / UI.W - .5) * 1.05, (.5 - 820.0 / UI.H) * 1.05 * UI.H / UI.W, 0))
	var from := Vector3(.2, 1.1, m.cam.global_position.z)
	pose(R, from, Basis.looking_at(tgt - from)); R.set_input("trigger", 0.0)
	for i in 4: await process_frame
	R.set_input("trigger", 1.0); for i in 4: await process_frame
	R.set_input("trigger", 0.0); for i in 4: await process_frame
	print("Klick FERTIG -> Seite ", m.ui.page, " (soll pause), Punkt ", m.ptr)
	# 3-Punkt-Messung auf 1° schiefer Ebene
	R.set_input("ax_button", false); m._on_action("go:place"); m._on_action("measure"); await process_frame
	var nn := Vector3(.0175, 1, 0).normalized()
	for mp in [Vector2(-.5, -.8), Vector2(.5, -.8), Vector2(0, -1.6)]:
		var py: float = .02 - nn.x * mp.x / nn.y + .022
		pose(R, Vector3(mp.x, py, mp.y)); await process_frame
		R.set_input("ax_button", true); await process_frame; await process_frame
		R.set_input("ax_button", false); await process_frame; await process_frame
	print("Messung: Neigung %.2f° (soll 1.00), Abweichung Fläche %.2f mm, Text: %s" % [rad_to_deg(m.surf_n.angle_to(Vector3.UP)), absf(m._surface_y(.3, -1.0) - (.02 - nn.x * .3 / nn.y)) * 1000, m.ui.info])
	var low: Vector3 = m.board.transform * Vector3(1.0, -.0066, .5)
	print("Unterkante über Fläche: %.2f mm" % ((low.y - m._surface_y(low.x, low.z)) * 1000))
	# Greifen mit fixierter Höhe
	R.set_input("grip", 1.0); await process_frame; await process_frame
	pose(R, Vector3(.3, .5, -1.2)); await process_frame; await process_frame
	R.set_input("grip", 0.0); await process_frame
	low = m.board.transform * Vector3(-1.0, -.0066, .5)
	print("nach Anheben: Unterkante %.2f mm über Fläche, Brett " % ((low.y - m._surface_y(low.x, low.z)) * 1000), m.board.position)
	m._on_action("nudge:5"); print("Höhe +5: ", m.surf_p.y, " Offset ", Store.cfg("ctrl_off", .022))
	m._on_action("placed"); m._on_action("menu"); m._on_action("build:")
	for p in ["L", "L", "L", "X"]: m._on_action("add:" + p)
	await process_frame
	var w: Vector3 = m.board.transform * Vector3(m.track.c[50].x, 0, m.track.c[50].y)
	m.ui_quad.global_position = Vector3(0, 5, 0)
	var fr := w + Vector3(.2, 1.0, .6); pose(R, fr, Basis.looking_at(w - fr)); R.set_input("trigger", 0.0)
	for i in 4: await process_frame
	R.set_input("trigger", 1.0); for i in 3: await process_frame
	R.set_input("trigger", 0.0); for i in 3: await process_frame
	print("Teil per Strahl gewählt: ", m.bsel, " (soll ", m.track.part[50], ")")
	R.set_input("primary", Vector2(1, 0)); await process_frame; await process_frame; R.set_input("primary", Vector2.ZERO)
	print("Stick rechts -> ", m.bsel)
	m._on_action("bld:end"); m._on_action("bld:close"); m._on_action("bld:drive"); await process_frame
	print("Gebaut & gestartet: state ", m.state, " Strecke ", m.track.id, " ", m.bseq, " Autos ", m.cars.size(), " unten %.2f mm" % (((m.board.transform * Vector3(0, -.0036, 0)).y - m._surface_y(m.board.position.x, m.board.position.z)) * 1000))
	quit()

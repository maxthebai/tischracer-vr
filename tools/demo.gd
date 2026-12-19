extends SceneTree
## Rendert Testbilder ohne Headset: godot --path . -s tools/demo.gd -- --auto --out=/tmp/x
var m: Node
var out := "/tmp/shots"
func _init():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	run()
func room():
	var t := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(1.75, .035, 1.2); t.mesh = b
	var mt := StandardMaterial3D.new(); mt.albedo_color = Color(.55,.38,.24); mt.roughness=.6; t.material_override = mt
	t.position = Vector3(0, .735, -.35); m.add_child(t)
	for x in [-.8,.8]:
		for z in [-.5,.5]:
			var l := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(.06,.72,.06); l.mesh=lb; l.material_override=mt; l.position=Vector3(x,.36,-.35+z); m.add_child(l)
	var fl := MeshInstance3D.new(); var fp := PlaneMesh.new(); fp.size=Vector2(8,8); fl.mesh=fp
	var fm := StandardMaterial3D.new(); fm.albedo_color=Color(.42,.43,.45); fl.material_override=fm; m.add_child(fl)
	var wa := MeshInstance3D.new(); var wb := BoxMesh.new(); wb.size=Vector3(8,3,.1); wa.mesh=wb; wa.position=Vector3(0,1.5,-3); var wm:=StandardMaterial3D.new(); wm.albedo_color=Color(.78,.77,.73); wa.material_override=wm; m.add_child(wa)
func shot(n: String):
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("shot ", n)
func view(p: Vector3, at: Vector3, fov := 70.0):
	m.cam.global_position = p; m.cam.look_at(at); m.cam.fov = fov
func sim(sec: float):
	var n := int(sec * 60)
	for i in n: m._drive(1/60.0)
func run():
	await process_frame
	DirAccess.remove_absolute("user://tischracer.json")
	m = load("res://main.tscn").instantiate()
	m.demo["offline"] = "1"
	root.add_child(m)
	await process_frame
	room()
	var eye := Vector3(0,1.62,.85)
	var at := Vector3(0,1.45,-.4)
	m._set_board(Vector3(0, .757, -.35), 0, 1.5 / 3.0)
	view(eye, at, 62)
	m._set_surface(Vector3(0, .7527, -.35), Vector3.UP); m._info(m._level_text())
	m._open_menu("place"); await shot("1_platzieren")
	view(Vector3(0,1.5,.75), Vector3(0,.75,-.4), 68); m.ui_quad.visible = false; await shot("1b_raster")
	view(eye, at, 62); m._on_action("placed"); await shot("2_menue")
	m._on_action("go:opts"); await shot("3_optionen")
	m.upd.version = "1.2.0"; m.upd.state = "found"; m.upd.total = 110876280; m.upd.notes = "Beispieltext"; m.ui.show_page("main"); await shot("3c_menue_update"); m.ui.show_page("update"); await shot("3d_update")
	m.upd.state = "idle"
	m.demo["auto"] = "1"
	# Rennen mit Boxenstopp auf der ersten Strecke
	Store.put("ai", 5); m._start(); m.count_t = 99; await shot("5_los")
	m.set_process(false)
	view(Vector3(0,1.5,.60), Vector3(0,.85,-.42), 68); sim(8.0); m._update_hud(); await shot("6_rennen")
	m.player.fuel = .2; m.player.tyre = .3
	for i in 60 * 14:
		m._drive(1/60.0)
		if m.player.in_box and m.player.fuel > .5: break
	m._update_hud(); await shot("7_box")
	var pp: Vector3 = m.player.node.global_position
	view(pp + Vector3(.12,.16,.22), pp, 45); await shot("7b_box_nah")
	# Baukasten
	m.set_process(true); view(eye, at, 62); m._on_action("menu"); m._on_action("tab:1"); await shot("8_eigenbau_leer")
	m._on_action("build:")
	for p in ["L", "L", "X", "R"]: m._on_action("add:" + p)
	await shot("9_bau")
	m._on_action("bld:close"); await shot("9b_geschlossen")
	var k := 0
	for t in Pieces.TEMPLATES:
		m._on_action("bld:new"); m._build_set(Pieces.TEMPLATES[t], 0); m.bname = t
		m._on_action("bld:save")
		print(t, " gespeichert ", m.state == 0, " s ", m.board.scale.x, " pos ", m.board.position)
		m._set_board(Vector3(0, .757, -.35), 0, 1.5 / m.track.size.x)
		m.ui_quad.visible = false
		view(Vector3(0,1.45,.50), Vector3(0,.74,-.36), 58); await shot("t%d_strecke" % k)
		if t.begins_with("Achter") or t.begins_with("Berg"):
			Store.put("ai", 4); m._start(); m.count_t = 99; m.set_process(false); m._countdown(.01); sim(6.5); m._update_hud()
			view(Vector3(-.55,1.06,.42), Vector3(0,.76,-.36), 52); await shot("t%d_rennen" % k)
			m.set_process(true); m._on_action("menu")
		k += 1
		if k < 4: m._on_action("build:")
	view(eye, at, 62); m._open_menu("main"); await shot("10_eigenbau_liste")
	m._on_action("build:own1"); m._on_action("bld:name"); m._on_action("key:X"); await shot("11_name")
	m._on_action("key:ok"); m._on_action("add:G"); m._on_action("add:H"); await shot("12_bau_fehler")
	quit()

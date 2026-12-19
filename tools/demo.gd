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
	root.add_child(m)
	await process_frame
	room()
	m._set_board(Vector3(0, .757, -.35), 0, 1.55 / 3.0)
	view(Vector3(0,1.62,.85), Vector3(0,1.45,-.4), 62)
	m._open_menu("place"); await shot("1_platzieren")
	m._on_action("placed"); await shot("2_menue")
	m._on_action("go:opts"); await shot("3_optionen")
	m._on_action("go:help"); await shot("3b_hilfe")
	m.demo["auto"] = "1"
	view(Vector3(0,1.55,.62), Vector3(0,.80,-.42), 68)
	Store.put("ai", 5)
	m._start(); m.count_t = 3.8; await shot("4_start")
	m.count_t = 99; await shot("5_los")
	m.set_process(false); sim(7.0); m._update_hud(); await shot("6_rennen")
	var pp: Vector3 = m.player.node.global_position
	view(pp + Vector3(.05,.16,.22), pp, 45); await shot("7_auto")
	for i in 60: if m.state == 3: sim(1.0)
	view(Vector3(0,1.62,.85), Vector3(0,1.45,-.4), 62); m._update_hud(); await shot("8_ergebnis")
	print("state ", m.state, " lap ", m.player.lap)
	# Training mit Geist
	m._on_action("menu"); Store.put("race", false); Store.put("line", true); Store.put("ghost", true); m._apply_visual_opts(); m._start(); sim(14); m._update_hud()
	view(Vector3(0,1.35,.45), Vector3(0,.78,-.38), 62); await shot("9_training")
	# Autoparade
	m._on_action("menu"); m.ui_quad.visible=false; m.track.line_node.visible=false
	var i := 0
	for c in Car.CLASSES:
		var nd: Node3D = CarMesh.build(c, UI.COLORS[i][1], UI.COLORS[i][2]); m.board.add_child(nd)
		nd.position = Vector3(-1.22 + (i % 2) * .13, 0, -.5 + .16 * (i / 2) ); nd.rotation.y = .9; i += 1
	var ce: Vector3 = m.board.to_global(Vector3(-1.15,0,-.34))
	view(ce + Vector3(.10,.12,.17), ce, 42); await shot("10_autos")
	view(ce + Vector3(-.16,.06,.13), ce, 42); await shot("11_autos")
	quit()

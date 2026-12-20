extends Node3D
## TischRacer MR – Spielablauf, Mixed Reality, Eingabe.

enum S { MENU, PLACE, COUNT, DRIVE, PAUSE, RESULT, BUILD }
const DT := 1.0 / 180.0
const NAMES := ["Kurvenkönig", "Boxenfuchs", "Driftdachs", "Vollgas-Vera", "Schikanen-Siggi"]

var state := S.MENU
var xr: XRInterface
var origin: XROrigin3D
var cam: XRCamera3D
var lh: XRController3D
var rh: XRController3D
var aim: XRController3D
var board: Node3D
var track: Track
var cars: Array[Car] = []
var player: Car
var ghost_node: Node3D
var ghost: Array = []
var rec_buf: Array = []
var rec_t := 0.0
var acc := 0.0
var race := true
var laps_total := 5
var count_t := 0.0
var lights_shown := -1
var hold := 0.0
var end_t := 0.0
var rec_key := ""
var rec_sectors := [0.0, 0.0, 0.0]
var sec_delta := [0.0, 0.0, 0.0]
var sec_show := [0.0, 0.0, 0.0]

var ui: UI
var upd: Updater
var upd_t := 0.0
var ui_vp: SubViewport
var ui_quad: MeshInstance3D
var hud: Hud
var hud_vp: SubViewport
var hud_quad: MeshInstance3D
var ray: MeshInstance3D
var dot: MeshInstance3D
var ptr := Vector2(-1, -1)
var ptr_down := false
var back_page := "main"
var state_before_place := S.MENU
var frame := 0

var sfx := {}
var engines: Array = []
var skid: AudioStreamPlayer3D
var whine: AudioStreamPlayer3D
var _btn_prev := {}
var _grab := {}
var _hap := 0.0
var scene_mgr: Node
var auto_table := false
var demo := {}
var ghost_i := 0
var box_was := false
var warned := 0

# Ausrichtung auf Tisch oder Boden
var b_yaw := 0.0
var surf_p := Vector3.ZERO      # Punkt auf der Fläche
var surf_n := Vector3.UP
var surf_ok := false            # Fläche bekannt
var surf_lock := true           # Strecke bleibt auf der Fläche
var measuring := false
var m_pts: Array[Vector3] = []
var m_marks: Array = []
var from_controller := false
var grid_node: MeshInstance3D
var floors := []

# Baumodus
var bseq := "S"
var bsel := 0
var bid := ""
var bname := ""
var bundo: Array = []
var blast := "G"
var bdel := false
var bstick := 0.0
var btpl := -1
# Einführung: -1 aus, sonst Schritt
var tut := -1
var tut_t := 0.0
var tut_ok := 0.0

func _ready() -> void:
	Store.load_all()
	if int(Store.cfg("levels", 4)) < 5:   # seit 1.3 eine Stufe mehr
		if int(Store.cfg("level", 1)) >= 2:
			Store.put("level", int(Store.cfg("level", 1)) + 1)
		Store.put("levels", 5)
	if int(Store.cfg("v", 1)) < 2:        # ab 2.0: neue Strecken, Einführung nur für Neulinge
		if not Store.data.records.is_empty() or Store.cfg("placed", false):
			Store.put("intro", true)
			Store.put("level", int(Store.cfg("level", 1)))
		Store.put("v", 2)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		demo[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_setup_world()
	_setup_xr()
	_setup_panels()
	_setup_audio()
	upd = Updater.new()
	add_child(upd)
	ui.upd = upd
	upd.changed.connect(_on_update)
	if not demo.has("offline"):
		upd.check()
	_load_track()
	if Store.cfg("placed", false):
		board.transform = _arr_to_tf(Store.cfg("tf", []))
		_open_menu("main")
	else:
		if xr == null:
			_default_place.call_deferred()
		auto_table = true
		state_before_place = S.MENU
		_open_menu("place")
		state = S.PLACE
	if xr:
		_when_tracking()

## Erst platzieren, wenn die Kopfposition wirklich bekannt ist.
func _when_tracking() -> void:
	ui_quad.visible = false
	board.visible = false
	var waited := 0.0
	while waited < 8.0 and cam.position.length() < .3:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await get_tree().create_timer(.5).timeout
	var far := Vector2(board.position.x - cam.global_position.x, board.position.z - cam.global_position.z).length() > 5.0
	if (not Store.cfg("placed", false) or far) and auto_table == (not Store.cfg("placed", false)):
		_default_place()
	board.visible = true
	ui_quad.visible = true
	_place_menu(ui.page == "place")
	_setup_scene_api()   # erst jetzt läuft die XR-Sitzung

# ---------------------------------------------------------------- Aufbau

func _setup_world() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	cam = XRCamera3D.new()
	cam.near = 0.03
	cam.far = 60
	origin.add_child(cam)
	lh = _controller("left_hand", "grip")
	rh = _controller("right_hand", "grip")
	aim = _controller("right_hand", "aim")
	board = Node3D.new()
	add_child(board)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(.92, .95, 1)
	e.ambient_light_energy = .62
	we.environment = e
	add_child(we)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-62, 35, 0)
	l.light_energy = 1.05
	add_child(l)

func _controller(tr: String, pose: String) -> XRController3D:
	var c := XRController3D.new()
	c.tracker = tr
	c.pose = pose
	origin.add_child(c)
	return c

func _setup_xr() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr and (xr.is_initialized() or xr.initialize()):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var vp := get_viewport()
		vp.use_xr = true
		vp.transparent_bg = true
		if XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in xr.get_supported_environment_blend_modes():
			xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		xr.session_begun.connect(_on_session)
		xr.session_visible.connect(_on_unfocus)
		xr.session_stopping.connect(_on_unfocus)
		xr.pose_recentered.connect(func(): if ui_quad.visible: _place_menu(ui.page == "place"))
	else:
		xr = null
		get_viewport().transparent_bg = false
		get_viewport().use_xr = false
		RenderingServer.set_default_clear_color(Color(.55, .57, .6))
		cam.position = Vector3(0, 1.55, .9)
		cam.rotation_degrees = Vector3(-40, 0, 0)
		cam.fov = 70

func _on_session() -> void:
	var rates: Array = xr.get_available_display_refresh_rates()
	var best := 0.0
	for r in rates:
		if r <= 90.5 and r > best:
			best = r
	if best > 0:
		xr.set_display_refresh_rate(best)

func _on_unfocus() -> void:
	if state in [S.DRIVE, S.COUNT]:
		_pause()

func _setup_panels() -> void:
	ui_vp = SubViewport.new()
	ui_vp.size = Vector2i(UI.W, UI.H)
	ui_vp.transparent_bg = true
	ui_vp.disable_3d = true
	ui_vp.gui_embed_subwindows = true
	ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(ui_vp)
	ui = UI.new()
	ui_vp.add_child(ui)
	ui.action.connect(_on_action)
	ui_quad = _panel_quad(ui_vp, 1.05, 1.05 * UI.H / UI.W, 20)
	hud_vp = SubViewport.new()
	hud_vp.size = Vector2i(Hud.W, Hud.H) * 3 / 4
	hud_vp.size_2d_override = Vector2i(Hud.W, Hud.H)
	hud_vp.size_2d_override_stretch = true
	hud_vp.transparent_bg = true
	hud_vp.disable_3d = true
	hud_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(hud_vp)
	hud = Hud.new()
	hud_vp.add_child(hud)
	hud_quad = _panel_quad(hud_vp, 1.0, float(Hud.H) / Hud.W, 0)
	grid_node = MeshInstance3D.new()
	grid_node.mesh = _grid_mesh()
	grid_node.material_override = _flat(Color(.35, .9, 1, .5), 1)
	grid_node.material_override.vertex_color_use_as_albedo = true
	grid_node.material_override.no_depth_test = false
	grid_node.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	grid_node.visible = false
	add_child(grid_node)
	ray = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(.0025, .0025, 1)
	ray.mesh = b
	ray.material_override = _flat(Color(1, 1, 1, .55), 30)
	add_child(ray)
	dot = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = .007
	sp.height = .014
	dot.mesh = sp
	dot.material_override = _flat(Color(1, .25, .2), 31)
	add_child(dot)

func _flat(c: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = prio
	return m

func _panel_quad(vp: SubViewport, w: float, h: float, prio: int) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = prio > 0
	m.render_priority = prio
	q.material_override = m
	add_child(q)
	return q

func _wav(n: String, loop := false) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % n)
	if loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func _loop_player(n: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _wav(n, true)
	p.unit_size = 1.2
	p.volume_db = -80
	board.add_child(p)
	p.play()
	return p

func _setup_audio() -> void:
	for i in 6:
		engines.append(_loop_player("engine"))
	skid = _loop_player("skid")
	whine = _loop_player("whine")
	for n in ["hit", "light", "go", "lap", "best", "click"]:
		var p := AudioStreamPlayer.new()
		p.stream = _wav(n)
		p.volume_db = -8
		add_child(p)
		sfx[n] = p

# ---------------------------------------------------------------- Strecke & Autos

func _load_track() -> void:
	var id := Track.valid(Store.cfg("track", ""))
	var rev: bool = Store.cfg("rev", false)
	if track and track.id == id and track.reverse == rev:
		return
	var old_w := track.size.x if track else 0.0
	_clear_cars()
	if track:
		board.remove_child(track)
		track.queue_free()
	track = Track.new()
	track.setup(id, rev)
	board.add_child(track)
	if old_w > 0.0 and board.scale.x < .98:
		# gleiche Breite auf dem Tisch beibehalten
		_set_board(board.position, b_yaw, clampf(board.scale.x * old_w / track.size.x, .08, 1.0))
	_apply_visual_opts()
	_place_hud()

func _apply_visual_opts() -> void:
	track.barriers_node.visible = Store.cfg("barriers", true)
	track.line_node.visible = Store.cfg("line", false)
	if track.pit_node:
		track.pit_node.visible = int(Store.cfg("wear", 1)) > 0 or track.pit.get("lane", false)

func _clear_cars() -> void:
	for c in cars:
		if c.node:
			c.node.queue_free()
	cars.clear()
	player = null
	if ghost_node:
		ghost_node.queue_free()
		ghost_node = null

func _make_car(cls: String, col: Array, nm: String) -> Car:
	var c := Car.new()
	c.init(track, cls)
	c.name = nm
	c.color = col[1]
	c.accent = col[2]
	c.node = CarMesh.build(cls, col[1], col[2])
	c.barriers = Store.cfg("barriers", true)
	var wear := int(Store.cfg("wear", 1))
	c.wear_on = wear > 0 and not track.pit.is_empty()
	var tank := clampf(laps_total * .6, 2.0, 8.0) if race else 6.0
	c.use_per_m = 1.0 / (tank * (.6 if wear == 2 else 1.0) * track.length)
	c.laps_goal = laps_total if race else 99
	c.boost = [.6, .8, 1.0][int(Store.cfg("pace", 2))]
	board.add_child(c.node)
	cars.append(c)
	return c

func _start() -> void:
	_load_track()
	_clear_cars()
	race = Store.cfg("race", true) and tut < 0
	laps_total = UI.LAPS[int(Store.cfg("laps", 1))]
	var cls: String = Store.cfg("cls", "GT3")
	var ci := int(Store.cfg("color", 0))
	var n_ai := int(Store.cfg("ai", 3)) if race else 0
	var base := .60 + .004 * UI.force()
	var order := range(n_ai)      # jeder Bot bekommt ein anderes Boxenfenster, jedes Rennen neu verteilt
	order.shuffle()
	for i in n_ai:
		var c := _make_car(cls, UI.COLORS[(ci + 1 + i) % UI.COLORS.size()], NAMES[i])
		c.skill = base - i * .006 + randf_range(-.008, .008)
		c.ai_setup(i, int(Store.cfg("fight", 1)))
		c.place(i)
		if c.wear_on:
			c.race_plan(i, (order[i] + randf()) / n_ai)
	player = _make_car(cls, UI.COLORS[ci], "Du")
	player.is_player = true
	player.compound = Store.cfg("tyre", "Mittel")
	if tut < 0:
		player.tune(UI.tune_of(cls))
	box_was = false
	warned = 0
	ghost_i = 0
	player.place(n_ai)
	rec_key = Store.key(track.id, track.reverse, cls)
	ghost = Store.ghost(rec_key) if not race and Store.cfg("ghost", true) else []
	if not ghost.is_empty():
		ghost_node = CarMesh.build(cls, Color.WHITE, Color.WHITE)
		CarMesh.ghostify(ghost_node)
		ghost_node.visible = false
		board.add_child(ghost_node)
	rec_buf = []
	rec_sectors = Store.data.get("sectors", {}).get(rec_key, [0.0, 0.0, 0.0])
	sec_delta = [0.0, 0.0, 0.0]
	sec_show = [0.0, 0.0, 0.0]
	end_t = 0.0
	acc = 0.0
	for c in cars:
		c.r_cars = cars
		c.sync()
	ui_quad.visible = false
	_place_hud()
	hud_quad.visible = true
	hud.flash_t = 0
	if race:
		state = S.COUNT
		count_t = 0.0
		lights_shown = 0
		hold = randf_range(.6, 1.8)
		hud.lights = 0
	else:
		state = S.DRIVE
		hud.lights = -1
		if tut < 0:
			hud.say("FREIE FAHRT", 1.6)

# ---------------------------------------------------------------- Ablauf

func _process(delta: float) -> void:
	frame += 1
	delta = minf(delta, .05)
	_buttons()
	match state:
		S.COUNT:
			_countdown(delta)
		S.DRIVE:
			_drive(delta)
		S.PLACE:
			_placing(delta)
		S.BUILD:
			_placing(delta)
			_build_input(delta)
	if ui_quad.visible:
		_pointer()
	else:
		ray.visible = false
		dot.visible = false
	grid_node.visible = state == S.PLACE
	if grid_node.visible:
		_place_grid()
	if upd.state == "loading" and ui.page == "update" and ui_quad.visible:
		upd_t -= delta
		if upd_t <= 0.0:
			upd_t = .25
			ui.show_page("update")
	_audio(delta)
	hud.flash_t -= delta
	if hud_quad.visible and player and frame % 4 == 0:
		_update_hud()

func _countdown(delta: float) -> void:
	count_t += delta
	var k := clampi(int(count_t / .9), 0, 5)
	if k != lights_shown:
		lights_shown = k
		hud.lights = k
		sfx.light.play()
	if count_t > 4.5 + hold:
		hud.lights = -1
		hud.say("LOS!", 1.0, Color(.3, 1, .45))
		sfx.go.play()
		state = S.DRIVE

func _drive(delta: float) -> void:
	if end_t == 0.0:
		_read_input()
	acc += delta
	Car.sense(cars)
	for c in cars:
		c.impact = 0.0
		c.scrape = 0.0
		if not c.is_player or end_t > 0.0 or demo.has("auto"):
			c.drive_ai(cars, delta)
			if c.finished:
				c.in_throttle *= .55
	if player and end_t == 0.0 and not demo.has("auto"):
		player.assist(int(Store.cfg("assist", 1)))
	while acc >= DT:
		acc -= DT
		for c in cars:
			c.step(DT)
		for a in cars.size():
			for b in range(a + 1, cars.size()):
				Car.collide(cars[a], cars[b])
		for c in cars:
			var s1: float = c.sectors[0]
			var s2: float = c.sectors[1]
			var done := c.track_progress(DT)
			if c == player:
				_player_timing(s1, s2, done)
			elif done and race and c.lap >= laps_total and not c.finished:
				c.finished = true
				c.set_meta("ft", c.total_time)
	for c in cars:
		c.sync(acc)
	_ghost_step(delta)
	if player:
		_feedback(delta)
		_box_info()
		if tut >= 0:
			_tutor(delta)
	if end_t > 0.0:
		end_t += delta
		if end_t > 4.0:
			_show_result()

## Einführung: ein Hinweis nach dem anderen, weiter geht es, sobald es klappt.
func _tutor(delta: float) -> void:
	tut_t += delta
	var good := false
	var txt := ""
	match tut:
		0:
			txt = "RECHTER TRIGGER  GAS"
			good = player.speed() > .35
		1:
			txt = "LINKER STICK  LENKEN" if int(Store.cfg("steer", 0)) == 0 else "HÄNDE NEIGEN  LENKEN"
			good = absf(player.in_steer) > .4 and player.speed() > .2
		2:
			txt = "LINKER TRIGGER  BREMSEN"
			good = player.in_brake > .5
		3:
			txt = "VOR KURVEN  BREMSEN"
			good = tut_t > 4.0
		4:
			txt = "A-TASTE HILFT  BEIM FESTHÄNGEN"
			good = tut_t > 4.0
		5:
			txt = "FAHR EINE  GANZE RUNDE"
			good = player.lap > 0
		6:
			txt = "SUPER!  DU KANNST ES"
			good = tut_t > 3.0
	if good:
		tut_ok += delta
	if tut_ok > (.5 if tut < 3 else 0.0):
		tut += 1
		tut_t = 0.0
		tut_ok = 0.0
		if tut == 6:
			sfx.best.play()
		else:
			sfx.light.play()
		if tut > 6:
			_tut_end()
			return
	if tut == 5 and tut_t > 5.0:     # danach nicht mehr stören
		return
	if good and tut < 3:
		hud.say("GENAU SO!", .2, Color(.3, 1, .45))
	elif txt != "":
		hud.say(txt, .2, Color(1, .8, .2) if tut < 6 else Color(.3, 1, .45))

func _tut_end() -> void:
	tut = -1
	Store.put("intro", true)
	Store.save_all()
	_clear_cars()
	hud_quad.visible = false
	state = S.MENU
	ui.info = "Strecke wählen und STARTEN tippen. Viel Spaß!"
	_open_menu("main")

## Automatische Stärke: nach jedem Rennen ein Stück zu deinem Tempo hin.
static func auto_force(now: float, mine: float, theirs: Array) -> float:
	if mine <= 0.0 or theirs.is_empty():
		return now
	var t := theirs.duplicate()
	t.sort()
	# Ziel: etwa so schnell wie die Schnellsten im Feld, damit es um den Sieg geht
	var rival: float = (t[0] + t[mini(1, t.size() - 1)]) * .5
	var gap := (rival - mine) / mine      # >0: du warst schneller
	return clampf(now + clampf(gap * 170.0, -9.0, 9.0), 0.0, 100.0)

func _auto_level() -> void:
	ui.info = ""
	if not race or UI.level() != UI.AUTO or not player.finished or cars.size() < 2:
		return
	var th := []
	for c in cars:
		if c != player:
			th.append(float(c.get_meta("ft")) if c.finished else c.total_time * laps_total * track.length / maxf(1.0, c.progress()))
	var a := UI.force()
	var b := auto_force(a, player.get_meta("ft"), th)
	UI.set_level("force_auto", b)
	Store.save_all()
	if absf(b - a) >= .5:
		ui.info = "Automatik auf dieser Strecke: Die Gegner fahren nächstes Mal etwas %s (%d %% → %d %%)." % ["schneller" if b > a else "langsamer", roundi(a), roundi(b)]
	else:
		ui.info = "Automatik auf dieser Strecke: Die Gegner passen gut zu dir (%d %%)." % roundi(b)

func _box_info() -> void:
	if not player.wear_on or end_t > 0.0:
		return
	if player.in_box:
		var k := minf(player.fuel, player.tyre)
		if k < .995:
			hud.say("BOX  %d %%" % int(k * 100), .15, Color(1, .8, .2))
			box_was = true
		elif box_was:
			box_was = false
			warned = 0
			hud.say("FERTIG  LOS!", 1.2, Color(.3, 1, .45))
			sfx.go.play()
	elif player.fuel < .22 and warned & 1 == 0:
		warned |= 1
		hud.say("SPRIT KNAPP  AB IN DIE BOX", 2.2, Color(1, .45, .2))
		sfx.light.play()
	elif player.tyre < .28 and warned & 2 == 0:
		warned |= 2
		hud.say("REIFEN AM ENDE  AB IN DIE BOX", 2.2, Color(1, .45, .2))
		sfx.light.play()

func _player_timing(s1: float, s2: float, done: bool) -> void:
	if player.sectors[0] != s1:
		_sector(0, player.sectors[0])
	if player.sectors[1] != s2:
		_sector(1, player.sectors[1])
	if not done:
		return
	_sector(2, player.sectors[2])
	var t := player.last_lap
	var old := Store.record(rec_key)
	if player.finished:
		return
	if old == 0.0 or t < old:
		var sd: Dictionary = Store.data.get("sectors", {})
		sd[rec_key] = player.sectors.duplicate()
		Store.data["sectors"] = sd
		rec_sectors = player.sectors.duplicate()
		Store.set_record(rec_key, t, rec_buf)
		if not race:
			ghost = rec_buf.duplicate() if Store.cfg("ghost", true) else []
			if not ghost.is_empty() and ghost_node == null:
				ghost_node = CarMesh.build(player.cls, Color.WHITE, Color.WHITE)
				CarMesh.ghostify(ghost_node)
				board.add_child(ghost_node)
		hud.say("BESTZEIT  " + Store.fmt(t), 2.0, Color(1, .8, .2))
		sfx.best.play()
	else:
		hud.say(Store.fmt(t), 1.5)
		sfx.lap.play()
	rec_buf = []
	if race:
		if player.lap >= laps_total:
			player.finished = true
			player.set_meta("ft", player.total_time)
			end_t = .001
			hud.say("ZIEL!  PLATZ %d" % (_order().find(player) + 1), 4.0, Color(1, .8, .2))
		elif player.lap == laps_total - 1:
			hud.say("LETZTE RUNDE", 2.0)

func _sector(i: int, t: float) -> void:
	if i == 0:
		sec_show = [0.0, 0.0, 0.0]
		sec_delta = [0.0, 0.0, 0.0]
	sec_show[i] = t
	sec_delta[i] = t - float(rec_sectors[i]) if float(rec_sectors[i]) > 0.0 else 0.0

func _ghost_step(delta: float) -> void:
	if player == null or player.cp == 0:
		return
	rec_t += delta
	if rec_t >= .05 or rec_buf.is_empty():
		rec_t = 0.0
		rec_buf.append_array([snappedf(player.lap_time, .001), snappedf(player.pos.x, .0001), snappedf(player.pos.y, .0001), snappedf(player.heading, .001)])
		if rec_buf.size() > 12000:
			rec_buf = []
	if ghost_node and ghost.size() > 8:
		var t := player.lap_time
		var lo := 0
		var hi := ghost.size() / 4 - 1
		ghost_node.visible = t <= float(ghost[hi * 4])
		while hi - lo > 1:
			var m := (lo + hi) / 2
			if float(ghost[m * 4]) <= t:
				lo = m
			else:
				hi = m
		var t0 := float(ghost[lo * 4])
		var f := clampf((t - t0) / maxf(.001, float(ghost[hi * 4]) - t0), 0, 1)
		ghost_node.position = Vector3(lerpf(ghost[lo * 4 + 1], ghost[hi * 4 + 1], f), 0, lerpf(ghost[lo * 4 + 2], ghost[hi * 4 + 2], f))
		var gp := Vector2(ghost_node.position.x, ghost_node.position.z)
		ghost_i = track.nearest(gp, ghost_i, 40)
		ghost_node.position.y = track.ground(gp, ghost_i)[0]
		ghost_node.rotation.y = -lerp_angle(ghost[lo * 4 + 3], ghost[hi * 4 + 3], f)

func _order() -> Array:
	var o := cars.duplicate()
	o.sort_custom(func(a: Car, b: Car):
		if a.finished and b.finished:
			return a.get_meta("ft") < b.get_meta("ft")
		if a.finished != b.finished:
			return a.finished
		return a.progress() > b.progress())
	return o

func _show_result() -> void:
	var rows := []
	var o := _order()
	var first := float(o[0].get_meta("ft")) if o[0].finished else 0.0
	for i in o.size():
		var c: Car = o[i]
		var tot := "–"
		if c.finished:
			tot = Store.fmt(c.get_meta("ft")) if i == 0 else "+%.3f" % (float(c.get_meta("ft")) - first)
		else:
			tot = "+%.1f m" % maxf(0, o[0].progress() - c.progress()) if c.lap >= laps_total - 1 else "+%d Rd." % (laps_total - c.lap)
		rows.append({me = c == player, v = ["%d." % (i + 1), c.name, tot, Store.fmt(c.best_lap), mini(c.lap, laps_total)]})
	ui.result_rows = rows
	_auto_level()
	ui.result_title = "SIEG!" if o[0] == player else "PLATZ %d" % (o.find(player) + 1)
	_open_menu("result")
	state = S.RESULT

func _pause() -> void:
	if state in [S.DRIVE, S.COUNT]:
		_open_menu("pause")
		state = S.PAUSE

# ---------------------------------------------------------------- Eingabe

func _pressed(c: XRController3D, b: String) -> bool:
	var k := c.tracker + b
	var now := xr != null and c.is_button_pressed(b)
	var was: bool = _btn_prev.get(k, false)
	_btn_prev[k] = now
	return now and not was

func _buttons() -> void:
	var a := _pressed(rh, "ax_button")
	var by := _pressed(rh, "by_button")
	by = _pressed(lh, "by_button") or by
	by = _pressed(lh, "menu_button") or by
	if xr == null:
		a = Input.is_key_pressed(KEY_R)
		var e := Input.is_key_pressed(KEY_ESCAPE)
		by = e and not _btn_prev.get("esc", false)
		_btn_prev["esc"] = e
	if a:
		if state == S.DRIVE and player and end_t == 0.0:
			player.reset_on_track()
		elif state == S.PLACE and xr:
			if measuring:
				_measure_point()
			else:
				_snap_to_controller()
		elif state == S.BUILD and xr:
			_build_add(blast)
	if by:
		if state in [S.DRIVE, S.COUNT]:
			_pause()
		elif state == S.PAUSE:
			_on_action("resume")
		elif state == S.MENU and not ui_quad.visible:
			_open_menu("main")

func _curve(x: float) -> float:
	var d := maxf(0.0, (absf(x) - .10) / .90)
	return signf(x) * pow(d, 1.35)

func _read_input() -> void:
	if player == null:
		return
	if xr == null:
		player.in_throttle = 1.0 if Input.is_key_pressed(KEY_UP) else 0.0
		player.in_brake = 1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0
		player.in_steer = Input.get_axis("ui_left", "ui_right")
		return
	player.in_throttle = clampf((rh.get_float("trigger") - .04) / .92, 0, 1)
	player.in_brake = clampf((lh.get_float("trigger") - .04) / .92, 0, 1)
	match int(Store.cfg("steer", 0)):
		0:
			player.in_steer = _curve(lh.get_vector2("primary").x)
		1:   # Lenkrad: Höhenunterschied der Hände
			var d := rh.global_position - lh.global_position
			var flat := Vector2(d.x, d.z).length()
			player.in_steer = clampf(atan2(-d.y, maxf(flat, .05)) / deg_to_rad(52), -1, 1)
		2:   # rechte Hand seitlich neigen
			var x := rh.global_basis.x.normalized()
			player.in_steer = _curve(clampf(asin(clampf(-x.y, -1, 1)) / deg_to_rad(42), -1, 1))

func _feedback(delta: float) -> void:
	_hap -= delta
	if player.impact > .10:
		sfx.hit.volume_db = linear_to_db(clampf(player.impact * 1.1, .06, 1.0)) - 2
		sfx.hit.pitch_scale = randf_range(.85, 1.2)
		sfx.hit.play()
		_rumble(clampf(player.impact * 1.4, .2, 1.0), .12)
		_hap = .12
	elif _hap <= 0 and player.kerb and player.speed() > .2:
		_rumble(.45, .05)
		_hap = .045
	elif _hap <= 0 and (player.slip > .12 or not player.on_track and player.speed() > .1):
		_rumble(clampf(player.slip * .8, .08, .35) if player.on_track else .3, .05)
		_hap = .05

func _rumble(a: float, t: float) -> void:
	if xr and Store.cfg("haptic", true):
		lh.trigger_haptic_pulse("haptic", 0, a, t, 0)
		rh.trigger_haptic_pulse("haptic", 0, a, t, 0)

# ---------------------------------------------------------------- Menü

func _on_update() -> void:
	if ui.page in ["update", "main"]:
		ui.show_page(ui.page)
	if upd.state == "ready":
		upd.install()

func _open_menu(p: String) -> void:
	ui.set_meta("lock", surf_lock)
	ui.show_page(p)
	ui_quad.visible = true
	ptr_down = true   # gehaltenen Trigger nicht als Klick werten
	_place_menu.call_deferred(p in ["place", "build"])

func _head_yaw() -> float:
	var f := -cam.global_basis.z
	if absf(f.y) > .9:
		f = cam.global_basis.y * signf(-f.y)
	return atan2(-f.x, -f.z)

func _place_menu(side: bool) -> void:
	var yaw := _head_yaw() + (deg_to_rad(38) if side and xr else 0.0)
	var d := Vector3(-sin(yaw), 0, -cos(yaw))
	var p := cam.global_position + d * 1.0
	p.y = maxf(cam.global_position.y - .12, .6)
	ui_quad.global_position = p
	ui_quad.global_rotation = Vector3(deg_to_rad(-7), yaw, 0)

func _pointer() -> void:
	var from: Vector3
	var dir: Vector3
	var down: bool
	if xr:
		from = aim.global_position
		dir = -aim.global_basis.z
		down = rh.get_float("trigger") > (.35 if ptr_down else .6)
	else:
		var m := get_viewport().get_mouse_position()
		from = cam.project_ray_origin(m)
		dir = cam.project_ray_normal(m)
		down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var inv := ui_quad.global_transform.affine_inverse()
	var o := inv * from
	var v := inv.basis * dir
	var ok := false
	var q := Vector2(-1, -1)
	if v.z < -.0001:
		var t := -o.z / v.z
		var hit := o + v * t
		var sz: Vector2 = (ui_quad.mesh as QuadMesh).size
		q = Vector2((hit.x / sz.x + .5) * UI.W, (.5 - hit.y / sz.y) * UI.H)
		ok = t > 0 and Rect2(0, 0, UI.W, UI.H).has_point(q)
		if ok:
			var w := ui_quad.global_transform * hit
			dot.global_position = w
			_set_ray(from, w)
	if not ok:
		q = Vector2(-50, -50)
		_set_ray(from, from + dir * .6)
		if state == S.BUILD and dir.length() > 0:
			var hit := _build_pick(from, dir.normalized())
			if hit.size() > 0:
				_set_ray(from, hit[1])
				if down and not ptr_down and hit[0] != bsel:
					bsel = hit[0]
					_build_refresh()
					sfx.click.play()
	dot.visible = ok
	ray.visible = xr != null
	if q != ptr:
		var mm := InputEventMouseMotion.new()
		mm.position = q
		mm.global_position = q
		mm.relative = q - ptr
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT if ptr_down else 0
		ptr = q
		ui_vp.push_input(mm, true)
	if down != ptr_down:
		ptr_down = down
		if ok or not down:
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = down
			mb.position = q
			mb.global_position = q
			mb.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			ui_vp.push_input(mb, true)

func _set_ray(a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b)
	if l < .01:
		return
	ray.global_position = (a + b) * .5
	var up := Vector3.UP if absf((b - a).normalized().y) < .98 else Vector3.RIGHT
	ray.look_at(b, up)
	ray.scale = Vector3(1, 1, l)

func _on_action(id: String) -> void:
	sfx.click.play()
	if xr:
		rh.trigger_haptic_pulse("haptic", 0, .3, .02, 0)
	var parts := id.split(":")
	var arg := parts[1] if parts.size() > 1 else ""
	match parts[0]:
		"track":
			Store.put("track", arg)
			_load_track()
			Store.save_all()
			ui.show_page("main")
		"next", "prev":
			_cycle(arg, 1 if parts[0] == "next" else -1)
			Store.save_all()
			ui.show_page(ui.page)
		"go":
			back_page = ui.page if ui.page in ["main", "pause"] else back_page
			ui.info = ""
			if arg == "place":
				state_before_place = state
				state = S.PLACE
				_open_menu("place")
			else:
				ui.show_page(arg)
		"update":
			match arg:
				"check":
					upd.check()
				"load":
					upd.download()
				"install":
					upd.install()
				"cancel":
					upd.cancel()
		"tab":
			ui.own_page = 0
			ui.tab = int(arg)
			ui.show_page("main")
		"ownpage":
			ui.own_page = (ui.own_page + 1) % (1 + (Store.data.own.size() - 1) / 7)
			ui.show_page("main")
		"build":
			_build_enter(arg)
		"add":
			_build_add(arg)
		"bld":
			_build_cmd(arg)
		"key":
			_build_key(arg)
		"back":
			ui.show_page(back_page)
		"start", "restart":
			_start()
		"intro":
			Store.put("intro", true)
			if arg == "start":
				tut = 0
				tut_t = 0.0
				tut_ok = 0.0
				_start()
			else:
				ui.show_page("main")
		"set":
			var v := float(parts[2])
			if arg == "force":
				UI.set_level("force", v)
			elif arg.begins_with("tune"):
				var t := UI.tune_of(Store.cfg("cls", "GT3")).duplicate()
				t[int(arg.right(1))] = int(v)
				_put_tune(t)
			Store.save_all()
			ui.show_page(ui.page)
		"preset":
			_put_tune({"bal": [0, 0, 0, 0, 0], "turn": [-1, 2, 1, 1, 0], "fast": [2, -1, 0, -1, 1], "long": [0, 0, -1, 0, -3]}[arg])
			Store.save_all()
			ui.show_page("tune")
		"resume":
			ui_quad.visible = false
			_apply_car_opts()
			state = S.COUNT if hud.lights >= 0 else S.DRIVE
		"reset":
			player.reset_on_track()
			ui_quad.visible = false
			state = S.COUNT if hud.lights >= 0 else S.DRIVE
		"menu":
			tut = -1
			ui.info = ""
			_clear_cars()
			hud_quad.visible = false
			state = S.MENU
			_open_menu("main")
		"quit":
			Store.save_all()
			get_tree().quit()
		"size":
			_set_size(float(arg))
		"infront":
			_default_place()
		"findtable":
			_find_table(true)
		"floor":
			_to_floor()
		"measure":
			_measure_start()
		"nudge":
			_nudge(float(arg) * .001)
		"flat":
			surf_n = Vector3.UP
			_set_board(board.position, b_yaw, board.scale.x)
			_info(_level_text())
		"lock":
			surf_lock = not surf_lock
			_set_board(board.position, b_yaw, board.scale.x)
			ui.set_meta("lock", surf_lock)
			ui.show_page("place")
		"placed":
			auto_table = false
			_measure_stop()
			_save_place()
			ui.info = ""
			state = state_before_place
			_place_hud()
			_open_menu("pause" if state == S.PAUSE else ("build" if state == S.BUILD else ("main" if Store.cfg("intro", false) else "intro")))

func _put_tune(t: Array) -> void:
	var all: Dictionary = Store.cfg("tune", {})
	all[Store.cfg("cls", "GT3")] = t
	Store.put("tune", all)

func _apply_car_opts() -> void:
	_apply_visual_opts()
	for c in cars:
		c.barriers = Store.cfg("barriers", true)
		if not c.barriers:
			c.on_track = true

func _cycle(k: String, d: int) -> void:
	match k:
		"race", "rev", "ghost", "barriers", "line", "haptic":
			Store.put(k, not Store.cfg(k, {"race": true, "rev": false, "ghost": true, "barriers": true, "line": false, "haptic": true}[k]))
			if k == "rev":
				_load_track()
			_apply_visual_opts()
		"cls":
			Store.put(k, Car.CLASSES[posmod(Car.CLASSES.find(Store.cfg(k, "GT3")) + d, Car.CLASSES.size())])
		"color":
			Store.put(k, posmod(int(Store.cfg(k, 0)) + d, UI.COLORS.size()))
		"laps":
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, UI.LAPS.size()))
		"ai":
			Store.put(k, posmod(int(Store.cfg(k, 3)) - 1 + d, 5) + 1)
		"level":
			UI.set_level(k, posmod(UI.level() + d, UI.AI.size()))
		"steer":
			Store.put(k, posmod(int(Store.cfg(k, 0)) + d, 3))
		"assist":
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, 3))
		"tyre":
			var ty := Car.TYRES.keys()
			Store.put(k, ty[posmod(ty.find(Store.cfg(k, "Mittel")) + d, 3)])
		"wear":
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, 3))
			_apply_visual_opts()
		"fight":
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, 3))
		"pace":
			Store.put(k, posmod(int(Store.cfg(k, 2)) + d, 3))
		"vol":
			Store.put(k, clampi(int(Store.cfg(k, 70)) + d * 10, 0, 100))

# ---------------------------------------------------------------- Platzieren

func _arr_to_tf(a: Array) -> Transform3D:
	if a.size() < 5:
		a = [0.0, .75, -1.0, 0.0, .5]
	b_yaw = a[3]
	if a.size() >= 12:
		surf_n = Vector3(a[5], a[6], a[7]).normalized()
		surf_p = Vector3(a[8], a[9], a[10])
		surf_ok = a[11] > 0.5
	return Transform3D(_level_basis(b_yaw).scaled(Vector3.ONE * float(a[4])), Vector3(a[0], a[1], a[2]))

func _save_place() -> void:
	Store.put("placed", true)
	Store.put("tf", [board.position.x, board.position.y, board.position.z, b_yaw, board.scale.x, surf_n.x, surf_n.y, surf_n.z, surf_p.x, surf_p.y, surf_p.z, 1.0 if surf_ok else 0.0])
	Store.save_all()

func _level_basis(yaw: float) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	if surf_n.y < .99999:
		b = Basis(Quaternion(Vector3.UP, surf_n)) * b
	return b

## Unterkante der Strecke unter dem Brett-Nullpunkt
func _lift(s: float) -> float:
	return (.0036 if track and track.custom else .0066) * s + .0004

func _surface_y(x: float, z: float) -> float:
	return surf_p.y - (surf_n.x * (x - surf_p.x) + surf_n.z * (z - surf_p.z)) / surf_n.y

func _set_board(p: Vector3, yaw: float, s: float) -> void:
	s = clampf(s, .08, 1.5)
	b_yaw = yaw
	if surf_ok and surf_lock:
		p.y = _surface_y(p.x, p.z) + _lift(s)
	board.transform = Transform3D(_level_basis(yaw).scaled(Vector3.ONE * s), p)

func _set_surface(p: Vector3, normal: Vector3) -> void:
	surf_p = p
	surf_n = normal
	surf_ok = true
	surf_lock = true
	_set_board(board.position, b_yaw, board.scale.x)

func _level_text() -> String:
	var deg := rad_to_deg(surf_n.angle_to(Vector3.UP))
	return "Neigung %s°, Höhe %s cm. " % [("%.1f" % deg).replace(".", ","), ("%.1f" % (_surface_y(board.position.x, board.position.z) * 100.0)).replace(".", ",")] + "Schwebt oder versinkt die Strecke noch? Mit Höhe ± nachstellen."

## Auf den von der Quest erkannten Boden legen
func _to_floor() -> void:
	auto_table = false
	from_controller = false
	var p := Vector3.ZERO
	var nn := Vector3.UP
	var found := false
	for f in floors:
		if is_instance_valid(f) and f.is_inside_tree():
			var gt: Transform3D = f.global_transform.orthonormalized()
			for ax: Vector3 in [gt.basis.z, gt.basis.y]:
				if absf(ax.y) > .985:
					nn = ax * signf(ax.y)
					p = gt.origin
					found = absf(p.y) < .4
					break
	if not found:
		p = Vector3.ZERO
		nn = Vector3.UP
	_set_surface(p, nn)
	_info(("Boden aus deinem Raum-Scan. " if found else "Boden der Quest übernommen (kein Raum-Scan gefunden). ") + _level_text())
	sfx.lap.play()

func _measure_start() -> void:
	auto_table = false
	_measure_stop()
	measuring = true
	_info("Punkt 1 von 3: Rechten Controller flach auf die Fläche legen und A drücken. Danach zwei weitere Punkte, möglichst weit auseinander.")

func _measure_stop() -> void:
	measuring = false
	m_pts.clear()
	for m in m_marks:
		m.queue_free()
	m_marks.clear()

func _measure_point() -> void:
	var p := rh.global_position - Vector3(0, float(Store.cfg("ctrl_off", .022)), 0)
	for q in m_pts:
		if q.distance_to(p) < .22:
			_info("Zu nah am letzten Punkt. Geh mindestens 25 cm weiter weg und drück nochmal A.")
			return
	m_pts.append(p)
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = .012
	sp.height = .024
	m.mesh = sp
	m.material_override = _flat(Color(1, .8, .2), 5)
	add_child(m)
	m.global_position = p
	m_marks.append(m)
	sfx.light.play()
	_rumble(.5, .06)
	if m_pts.size() < 3:
		_info("Punkt %d von 3: Controller an einer anderen Stelle flach auflegen und A drücken." % (m_pts.size() + 1))
		return
	var a := m_pts[1] - m_pts[0]
	var b := m_pts[2] - m_pts[0]
	var nn := a.cross(b)
	var flat := nn.length() / maxf(.001, maxf(a.length(), maxf(b.length(), a.distance_to(b))))
	nn = nn.normalized() * signf(nn.y)
	var mid := (m_pts[0] + m_pts[1] + m_pts[2]) / 3.0
	if flat < .12:
		_measure_start()
		_info("Die drei Punkte lagen fast auf einer Linie. Bitte als Dreieck messen. Punkt 1 von 3: auflegen und A.")
		return
	if nn.angle_to(Vector3.UP) > deg_to_rad(8):
		_measure_start()
		_info("Die Fläche wäre über 8° schief, da ist wohl ein Punkt verrutscht. Nochmal: Punkt 1 von 3 auflegen und A.")
		return
	_measure_stop()
	from_controller = true
	_set_surface(mid, nn)
	if Vector2(board.position.x - mid.x, board.position.z - mid.z).length() > 2.0:
		_set_board(mid, b_yaw, board.scale.x)
	_info("Fläche gemessen. " + _level_text())
	sfx.best.play()

func _nudge(d: float) -> void:
	auto_table = false
	if surf_ok and surf_lock:
		surf_p.y += d
		if from_controller:   # Korrektur für die nächste Messung merken
			Store.put("ctrl_off", clampf(float(Store.cfg("ctrl_off", .022)) - d, 0.0, .06))
		_set_board(board.position, b_yaw, board.scale.x)
	else:
		_set_board(board.position + Vector3(0, d, 0), b_yaw, board.scale.x)
	_info(_level_text() if surf_ok else "Höhe geändert.")

func _grid_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(-8, 9):
		var x := k * .25
		var w := .0022 if k % 4 == 0 else .0010
		for j in 16:
			var z0 := -2.0 + j * .25
			var z1 := z0 + .25
			var fade := func(z: float) -> Color: return Color(1, 1, 1, clampf(1.0 - Vector2(x, z).length() / 2.0, 0, 1))
			for t in 2:
				var m := func(a: float, b: float) -> Vector3: return Vector3(a, 0, b) if t == 0 else Vector3(b, 0, a)
				for q in [[x - w, z0], [x + w, z0], [x + w, z1], [x - w, z0], [x + w, z1], [x - w, z1]]:
					st.set_color(fade.call(q[1]))
					st.add_vertex(m.call(q[0], q[1]))
	var msh := st.commit()
	return msh

func _place_grid() -> void:
	var p := board.position
	p.y -= _lift(board.scale.x) - .0012
	grid_node.transform = Transform3D(_level_basis(b_yaw), p)

func _default_place() -> void:
	var yaw := _head_yaw()
	var s := board.scale.x if Store.cfg("placed", false) else 1.5 / track.size.x
	var d := Vector3(-sin(yaw), 0, -cos(yaw))
	var p := cam.global_position + d * (.40 + track.size.y * s * .5)
	p.y = board.position.y if Store.cfg("placed", false) else .76
	_set_board(p, yaw, s)

func _set_size(w: float) -> void:
	auto_table = false
	if w == 0.0:
		_set_board(board.position, b_yaw, 1.0)
		_to_floor()
	else:
		_set_board(board.position, b_yaw, w / track.size.x)

func _snap_to_controller() -> void:
	auto_table = false
	var p := rh.global_position
	p.y -= float(Store.cfg("ctrl_off", .022))
	from_controller = true
	surf_n = Vector3.UP
	_set_surface(p, Vector3.UP)
	_set_board(p, b_yaw, board.scale.x)
	_info(_level_text())
	sfx.lap.play()
	_rumble(.5, .06)

func _placing(delta: float) -> void:
	if xr == null:
		return
	var gl := lh.get_float("grip") > .6
	var gr := rh.get_float("grip") > .6
	var mode := (1 if gl else 0) + (2 if gr else 0)
	if mode != _grab.get("mode", 0):
		_grab = {mode = mode, tf = board.transform, l = lh.global_position, r = rh.global_position, by = b_yaw, yaw = _hand_yaw(lh if mode == 1 else rh)}
		if mode:
			auto_table = false
	if mode == 3:
		var a0: Vector3 = _grab.r - _grab.l
		var a1 := rh.global_position - lh.global_position
		var k := clampf(a1.length() / maxf(.05, a0.length()), .2, 5)
		var dy := atan2(a0.z, a0.x) - atan2(a1.z, a1.x)
		var m0: Vector3 = (_grab.l + _grab.r) * .5
		var m1 := (lh.global_position + rh.global_position) * .5
		var t: Transform3D = _grab.tf
		var s := clampf(t.basis.get_scale().x * k, .08, 1.5)
		k = s / t.basis.get_scale().x
		var off := (t.origin - m0).rotated(Vector3.UP, dy)
		_set_board(m1 + Vector3(off.x * k, off.y, off.z * k), float(_grab.by) + dy, s)
	elif mode:
		var c := lh if mode == 1 else rh
		var t: Transform3D = _grab.tf
		var dy := _hand_yaw(c) - float(_grab.yaw)
		var p0: Vector3 = _grab.l if mode == 1 else _grab.r
		var off := (t.origin - p0).rotated(Vector3.UP, dy)
		_set_board(c.global_position + off, float(_grab.by) + dy, t.basis.get_scale().x)
	var st := rh.get_vector2("primary")
	var sl := lh.get_vector2("primary")
	if state == S.BUILD:
		return
	if st.length() > .25 or absf(sl.y) > .25:
		auto_table = false
		var tw := -st.x * delta * 1.2 if absf(st.x) > absf(st.y) else 0.0
		var sc := 1.0 + st.y * delta * .7 if absf(st.y) >= absf(st.x) else 1.0
		if absf(sl.y) > .25 and surf_ok and surf_lock:
			surf_p.y += sl.y * delta * .04
		_set_board(board.position + Vector3(0, (sl.y * delta * .04 if absf(sl.y) > .25 else 0.0), 0), b_yaw + tw, board.scale.x * sc)

func _hand_yaw(c: XRController3D) -> float:
	var f := -c.global_basis.z
	if absf(f.y) > .85:
		f = c.global_basis.y * signf(f.y) * -1.0
	return atan2(-f.x, -f.z)

func _place_hud() -> void:
	if hud_quad == null or track == null:
		return
	var s := board.scale.x
	var cp := cam.global_position
	var d := board.position - cp
	d.y = 0
	if d.length() < .05:
		d = -board.basis.z
		d.y = 0
	d = d.normalized()
	var lx := board.basis.x.normalized()
	var lz := board.basis.z.normalized()
	var ext := (absf(d.dot(lx)) * track.size.x + absf(d.dot(lz)) * track.size.y) * .5 * s
	var w := clampf(track.size.x * s * .72, .62, 1.7)
	var h := w * Hud.H / Hud.W
	(hud_quad.mesh as QuadMesh).size = Vector2(w, h)
	if track.custom:
		ext += .04
	hud_quad.global_position = board.position + d * (ext + .10) + Vector3(0, h * .5 + .04, 0)
	var to := cp - hud_quad.global_position
	hud_quad.global_rotation = Vector3(clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -.7, .2), atan2(to.x, to.z), 0)
	if state in [S.MENU, S.PLACE] and player == null:
		hud_quad.visible = false

# ---------------------------------------------------------------- Tischerkennung (Meta Scene API)

func _setup_scene_api() -> void:
	if not ClassDB.class_exists("OpenXRFbSceneManager"):
		return
	scene_mgr = ClassDB.instantiate("OpenXRFbSceneManager")
	scene_mgr.set("default_scene", load("res://anchor.tscn"))
	scene_mgr.set("auto_create", false)
	scene_mgr.connect("openxr_fb_scene_anchor_created", _on_anchor)
	scene_mgr.connect("openxr_fb_scene_data_missing", func(): _info("Noch kein Raum gespeichert. Tippe auf „Tisch automatisch suchen“, um ihn zu scannen, oder stelle die Strecke von Hand auf."))
	scene_mgr.connect("openxr_fb_scene_capture_completed", func(_ok): _recreate_anchors())
	origin.add_child(scene_mgr)
	get_tree().on_request_permissions_result.connect(func(_p, granted): if granted: _recreate_anchors())
	_recreate_anchors()

var tables := []
var _capture_asked := false

func _recreate_anchors() -> void:
	if scene_mgr == null:
		return
	tables.clear()
	floors.clear()
	if scene_mgr.call("are_scene_anchors_created"):
		scene_mgr.call("remove_scene_anchors")
	scene_mgr.call("create_scene_anchors")

func _on_anchor(node: Object, entity: Object) -> void:
	var labels: PackedStringArray = entity.call("get_semantic_labels")
	for l in labels:
		if l.to_lower().contains("floor"):
			floors.append(node)
			return
		if l.to_lower().contains("table") or l.to_lower().contains("desk"):
			tables.append([node, entity])
			await get_tree().create_timer(1.0).timeout
			if auto_table and state == S.PLACE:
				_find_table(false)
			return

func _info(t: String) -> void:
	if ui == null:
		return
	ui.info = t
	if ui.page == "place":
		ui.show_page("place")

func _find_table(by_user: bool) -> void:
	if scene_mgr == null:
		_info("Tischerkennung ist auf diesem Gerät nicht verfügbar.")
		return
	var best: Array = []
	var bd := INF
	for t in tables:
		if not is_instance_valid(t[0]) or not t[0].is_inside_tree():
			continue
		var r := _table_rect(t[0], t[1])
		if r.is_empty():
			continue
		var d := Vector2(r[0].x - cam.global_position.x, r[0].z - cam.global_position.z).length()
		if d < bd:
			bd = d
			best = r
	if best.is_empty():
		if by_user:
			if not _capture_asked and scene_mgr.call("is_scene_capture_supported"):
				_capture_asked = true
				_info("Raum wird gescannt. Markiere dabei deinen Tisch als „Tisch“.")
				scene_mgr.call("request_scene_capture")
			else:
				_info("Kein Tisch gefunden. Erlaube „Räumliche Daten“ und markiere den Tisch im Raum-Setup der Quest, oder stelle die Strecke mit dem Controller auf.")
				_recreate_anchors()
		return
	# lange Seite der Strecke auf lange Seite des Tisches, Vorderkante zum Spieler
	var p: Vector3 = best[0]
	var ax: Vector3 = best[1]
	var lx: float = best[2]
	var lz: float = best[3]
	var yaw := atan2(-ax.z, ax.x)
	if lz > lx:
		yaw += PI / 2
		var h := lx
		lx = lz
		lz = h
	var to := cam.global_position - p
	if Vector3(sin(yaw), 0, cos(yaw)).dot(to) < 0:
		yaw += PI
	from_controller = false
	surf_n = Vector3.UP
	surf_p = p
	surf_ok = true
	surf_lock = true
	_set_board(p, yaw, minf(lx / track.size.x, lz / track.size.y) * .97)
	_info("Tisch gefunden: %d × %d cm. Passt die Lage nicht, einfach mit der Grifftaste verschieben." % [roundi(lx * 100), roundi(lz * 100)])
	sfx.lap.play()

## [Mitte der Oberseite, Achse, Länge Achse, Länge quer]
func _table_rect(node: Node3D, e: Object) -> Array:
	var r: Rect2 = e.call("get_bounding_box_2d")
	if r.size.x < .2 or r.size.y < .2:
		return []
	var gt := node.global_transform.orthonormalized()
	var c := r.get_center()
	var p := gt * Vector3(c.x, c.y, 0)
	var ax := gt.basis.x
	if absf(ax.y) > .5 or p.y < .1 or p.y > 1.6:
		return []
	ax.y = 0
	return [p, ax.normalized(), r.size.x, r.size.y]

# ---------------------------------------------------------------- HUD & Ton

func _update_hud() -> void:
	var cls := player.cls
	var f := Vector2.from_angle(player.heading)
	hud.v = {
		title = "%s · %s" % [track.title, "RW" if track.reverse else "FW"],
		sub = "%s · %s m · %s" % ["Rennen" if race else "Training", ("%.1f" % track.length).replace(".", ","), UI.cls_name(cls)],
		lap = "%d/%d" % [mini(player.lap + 1, laps_total), laps_total] if race else str(player.lap),
		cur = Store.fmt(player.lap_time) if player.cp > 0 else "0.000", last = Store.fmt(player.last_lap), best = Store.fmt(player.best_lap), rec = Store.fmt(Store.record(rec_key)),
		kmh = int(player.kmh()), gear = "R" if player.vel.dot(f) < -.02 else "D", draft = player.draft > .25 and player.speed() > .5, gas = player.in_throttle, brk = player.in_brake, wear = player.wear_on, fuel = player.fuel, tyre = player.tyre, comp = player.compound,
		s = sec_show, sd = sec_delta}
	var o := _order()
	var rows := []
	for i in o.size():
		var c: Car = o[i]
		var gap := "Führt" if race else Store.fmt(c.best_lap)
		if i > 0:
			gap = "+%.1f s" % maxf(0, (o[0].progress() - c.progress()) / maxf(.5, track.length / maxf(6.0, c.best_lap if c.best_lap > 0 else 12.0)))
			if o[0].finished and c.finished:
				gap = "+%.2f s" % (float(c.get_meta("ft")) - float(o[0].get_meta("ft")))
		if c.in_box:
			gap = "BOX"
		rows.append({me = c == player, col = c.color, name = c.name, gap = gap})
	hud.order = rows
	hud.queue_redraw()
	hud_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _audio(_delta: float) -> void:
	var vol := float(Store.cfg("vol", 70)) / 100.0
	var on := state in [S.DRIVE, S.COUNT] and vol > 0.0
	for i in engines.size():
		var p: AudioStreamPlayer3D = engines[i]
		if on and i < cars.size():
			var c := cars[i]
			var k := clampf(c.speed() / c.p[0], 0, 1)
			var gear := fmod(k * 4.0, 1.0) if k < .98 else 1.0
			var rpm := .55 + k * .9 + gear * .35 + c.in_throttle * .10
			p.position = Vector3(c.pos.x, .02 + c.y, c.pos.y)
			p.pitch_scale = lerpf(p.pitch_scale, rpm, .25)
			p.volume_db = linear_to_db(vol * (.55 if c == player else .20) * (.5 + .5 * c.in_throttle))
		else:
			p.volume_db = -80
	var sl := clampf((player.slip - .07) * 2.6, 0, 1) if on and player else 0.0
	skid.volume_db = linear_to_db(maxf(.0001, sl * vol * .5))
	skid.pitch_scale = .9 + sl * .3
	whine.volume_db = linear_to_db(maxf(.0001, vol * .05 * clampf(player.speed(), 0, 1))) if on and player else -80.0
	if player:
		whine.pitch_scale = .5 + player.speed() * .9
		skid.position = Vector3(player.pos.x, .02, player.pos.y)
		whine.position = skid.position

# ---------------------------------------------------------------- Streckenbaukasten

func _build_enter(id: String) -> void:
	_clear_cars()
	hud_quad.visible = false
	bid = id
	bundo.clear()
	bdel = false
	btpl = -1
	if id == "":
		bseq = "SG"
		var k := 1
		while Store.data.get("own", {}).has("own%d" % k):
			k += 1
		bid = "own%d" % k
		bname = "Eigenbau %d" % k
	else:
		var o: Dictionary = Store.data.own[id]
		bseq = o.seq
		bname = o.name
	bsel = bseq.length() - 1
	# Brett so verschieben, dass die Strecke beim Bauen liegen bleibt
	var b := Pieces.build(bseq)
	var ctr := _bounds_center(b)
	state = S.BUILD
	_build_refresh(false)
	_set_board(board.transform * Vector3(-ctr.x, 0, -ctr.y), b_yaw, board.scale.x)
	_open_menu("build")

static func _bounds_center(b: Dictionary) -> Vector2:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in b.c.size():
		var w := Vector2.ONE * maxf(b.l[i], b.r[i])
		lo = lo.min(b.c[i] - w)
		hi = hi.max(b.c[i] + w)
	return (lo + hi) * .5

func _build_refresh(update_ui := true) -> void:
	var b := Pieces.build(bseq)
	var bad := Pieces.overlaps(b)
	var marks := {}
	for k in bad:
		marks[k] = "bad"
	if not marks.has(bsel):
		marks[bsel] = "sel"
	if track:
		board.remove_child(track)
		track.queue_free()
	track = Track.new()
	track.id = "_bau"
	track.setup_custom(bseq, false, true, [], marks)
	board.add_child(track)
	var gap: float = b.end.length()
	ui.build = {seq = bseq, sel = bsel, name = bname, len = track.length, size = track.size, closed = b.closed, bad = bad.size(), gap = gap, level = b.level, undo = not bundo.is_empty(), old = Store.data.get("own", {}).has(bid), del = bdel}
	if update_ui and ui.page == "build":
		ui.show_page("build")

func _levels_ok(s: String) -> bool:
	var l := 0
	for ch in s:
		l += 1 if ch == "U" else (-1 if ch == "D" else 0)
		if l < 0 or l > 1 or l == 1 and Pit.is_pit(ch):
			return false
	return true

func _build_set(s: String, sel: int) -> void:
	bundo.append([bseq, bsel])
	if bundo.size() > 60:
		bundo.pop_front()
	bseq = s
	bsel = clampi(sel, 0, s.length() - 1)
	bdel = false
	_build_refresh()

func _build_add(id: String) -> void:
	var ins := "UGD" if id == "X" else id
	if bseq.length() > 70:
		ui.info = "Mehr als 70 Teile gehen nicht."
		_build_refresh()
		return
	var s := bseq.substr(0, bsel + 1) + ins + bseq.substr(bsel + 1)
	if Pit.is_pit(id):
		for ch in bseq:
			if Pit.is_pit(ch):
				ui.info = "Es gibt schon eine Boxengasse. Entferne sie zuerst, dann passt eine andere Größe."
				_build_refresh()
				return
	if not _levels_ok(s):
		ui.info = {"U": "Höher geht es nicht, du bist schon oben.", "D": "Für eine Abfahrt musst du zuerst hochfahren.", "X": "Hier bist du schon auf der Brücke.", "P": "Die Boxengasse geht nur am Boden.", "Q": "Die Boxengasse geht nur am Boden.", "W": "Die Boxengasse geht nur am Boden."}.get(id, "Das passt hier nicht.")
		_build_refresh()
		return
	ui.info = ""
	blast = id
	sfx.click.play()
	_build_set(s, bsel + ins.length())

func _build_cmd(c: String) -> void:
	ui.info = ""
	match c:
		"undo":
			if not bundo.is_empty():
				var u: Array = bundo.pop_back()
				bseq = u[0]
				bsel = u[1]
				_build_refresh()
		"del":
			if bsel == 0:
				ui.info = "Das Startteil bleibt immer drin."
				_build_refresh()
				return
			var s := bseq.substr(0, bsel) + bseq.substr(bsel + 1)
			var cut := bseq[bsel]
			if not _levels_ok(s) and cut in ["U", "D"]:   # passende Rampe mit entfernen
				var o := bseq.find("D", bsel) if cut == "U" else bseq.rfind("U", bsel)
				if o > 0:
					s = bseq.substr(0, mini(o, bsel)) + bseq.substr(mini(o, bsel) + 1, absi(o - bsel) - 1) + bseq.substr(maxi(o, bsel) + 1)
			if _levels_ok(s):
				_build_set(s, bsel - 1)
		"left", "right":
			bsel = posmod(bsel + (1 if c == "right" else -1), bseq.length())
			_build_refresh()
		"end":
			bsel = bseq.length() - 1
			_build_refresh()
		"flip":
			var ch := bseq[bsel]
			_build_set(bseq.substr(0, bsel) + (ch.to_lower() if ch == ch.to_upper() else ch.to_upper()) + bseq.substr(bsel + 1), bsel)
		"new":
			_build_set("S", 0)
		"tpl":
			btpl = (btpl + 1) % Pieces.TEMPLATES.size()
			var k: String = Pieces.TEMPLATES.keys()[btpl]
			ui.info = "Vorlage: " + k
			_build_set(Pieces.TEMPLATES[k], 99)
		"close":
			var add := Pieces.close(bseq)
			if Pieces.build(bseq).closed:
				ui.info = "Die Strecke ist schon geschlossen."
				_build_refresh()
			elif add == "":
				ui.info = "Von hier finde ich keinen Weg zurück zum Start. Nimm ein paar Teile weg oder bau näher heran."
				_build_refresh()
			else:
				ui.info = "%d Teile ergänzt." % add.length()
				_build_set(bseq + add, 99)
		"save", "drive":
			if not _build_save():
				return
			_build_leave()
			if c == "drive":
				_start()
		"cancel":
			_build_leave()
		"erase":
			if not bdel:
				bdel = true
				ui.info = "Nochmal tippen, um „%s“ endgültig zu löschen." % bname
				_build_refresh()
			else:
				Store.data.own.erase(bid)
				Store.cfg("by_track", {}).erase(bid)
				_forget(bid)
				Store.put("track", Track.IDS[0])
				_build_leave()
		"name":
			ui.show_page("keys")

func _forget(id: String) -> void:
	for d in ["records", "sectors"]:
		for k in Store.data.get(d, {}).keys():
			if k.begins_with(id + "|"):
				Store.data[d].erase(k)
	Store.save_all()

func _build_save() -> bool:
	var b := Pieces.build(bseq)
	if not b.closed:
		ui.info = "Die Strecke ist noch offen. Tippe auf „Automatisch schließen“."
	elif not Pieces.overlaps(b).is_empty():
		ui.info = "Die roten Teile liegen übereinander. Nutze eine Brücke oder bau sie um."
	else:
		var t := Track.new()
		t.setup_custom(bseq, false, false)
		if not Store.data.has("own"):
			Store.data["own"] = {}
		if Store.data.own.has(bid) and Store.data.own[bid].seq != bseq:
			_forget(bid)
		Store.data.own[bid] = {"name": bname, "seq": bseq, "line": t.line_offsets()}
		t.free()
		Store.put("track", bid)
		Store.save_all()
		ui.info = ""
		return true
	_build_refresh()
	return false

func _build_leave() -> void:
	var ctr := _bounds_center(Pieces.build(bseq))
	var keep := board.transform * Vector3(ctr.x, 0, ctr.y)
	var s := board.scale.x
	ui.info = ""
	ui.tab = 1
	state = S.MENU
	track.size.x = 0.0   # Größe nicht an die Vorschau anpassen
	_load_track()
	_set_board(keep, b_yaw, s)
	_save_place()
	_open_menu("main")

func _build_input(delta: float) -> void:
	if xr == null:
		return
	var x := rh.get_vector2("primary").x
	bstick -= delta
	if absf(x) < .5:
		bstick = 0.0
	elif bstick <= 0.0:
		bstick = .22
		_build_cmd("right" if x > 0 else "left")

## Teil unter dem Zeigestrahl: [Index, Punkt]
func _build_pick(from: Vector3, dir: Vector3) -> Array:
	var best := INF
	var out := []
	for i in range(0, track.n, 3):
		var w: Vector3 = board.transform * Vector3(track.c[i].x, track.h[i], track.c[i].y)
		var t := (w - from).dot(dir)
		if t < .05:
			continue
		var d := w.distance_to(from + dir * t)
		if d < .13 * board.scale.x and d + t * .02 < best:
			best = d + t * .02
			out = [track.part[i], w]
	return out

func _build_key(k: String) -> void:
	match k:
		"ok":
			if bname.strip_edges() == "":
				bname = "Eigenbau"
			_build_refresh(false)
			ui.show_page("build")
			return
		"del":
			bname = bname.left(-1)
		"space":
			bname += " "
		_:
			if bname.length() < 18:
				bname += k if bname == "" or bname.ends_with(" ") else k.to_lower()
	ui.build["name"] = bname
	ui.show_page("keys")

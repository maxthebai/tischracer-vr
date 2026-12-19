extends Node3D
## TischRacer MR – Spielablauf, Mixed Reality, Eingabe.

enum S { MENU, PLACE, COUNT, DRIVE, PAUSE, RESULT }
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

func _ready() -> void:
	Store.load_all()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		demo[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_setup_world()
	_setup_xr()
	_setup_panels()
	_setup_audio()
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
	var id: String = Store.cfg("track", "heckenhoim")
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
		board.scale = Vector3.ONE * clampf(board.scale.x * old_w / track.size.x, .08, 1.0)
	_apply_visual_opts()
	_place_hud()

func _apply_visual_opts() -> void:
	track.barriers_node.visible = Store.cfg("barriers", true)
	track.line_node.visible = Store.cfg("line", false)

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
	board.add_child(c.node)
	cars.append(c)
	return c

func _start() -> void:
	_load_track()
	_clear_cars()
	race = Store.cfg("race", true)
	laps_total = UI.LAPS[int(Store.cfg("laps", 1))]
	var cls: String = Store.cfg("cls", "GT3")
	var ci := int(Store.cfg("color", 0))
	var n_ai := int(Store.cfg("ai", 3)) if race else 0
	var lvl := int(Store.cfg("level", 1))
	for i in n_ai:
		var c := _make_car(cls, UI.COLORS[(ci + 1 + i) % UI.COLORS.size()], NAMES[i])
		c.skill = [.66, .79, .90, .985][lvl] - i * .018 + randf_range(-.008, .008)
		c.place(i)
	player = _make_car(cls, UI.COLORS[ci], "Du")
	player.is_player = true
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
	if ui_quad.visible:
		_pointer()
	else:
		ray.visible = false
		dot.visible = false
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
		c.sync()
		c.node.position += Vector3(c.vel.x, 0, c.vel.y) * acc
	_ghost_step(delta)
	if player:
		_feedback(delta)
	if end_t > 0.0:
		end_t += delta
		if end_t > 4.0:
			_show_result()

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
			_snap_to_controller()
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
	elif _hap <= 0 and (player.slip > .12 or not player.on_track and player.speed() > .1):
		_rumble(clampf(player.slip * .8, .08, .35) if player.on_track else .3, .05)
		_hap = .05

func _rumble(a: float, t: float) -> void:
	if xr and Store.cfg("haptic", true):
		lh.trigger_haptic_pulse("haptic", 0, a, t, 0)
		rh.trigger_haptic_pulse("haptic", 0, a, t, 0)

# ---------------------------------------------------------------- Menü

func _open_menu(p: String) -> void:
	ui.show_page(p)
	ui_quad.visible = true
	ptr_down = true   # gehaltenen Trigger nicht als Klick werten
	_place_menu.call_deferred(p == "place")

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
		"back":
			ui.show_page(back_page)
		"start", "restart":
			_start()
		"resume":
			ui_quad.visible = false
			_apply_car_opts()
			state = S.COUNT if hud.lights >= 0 else S.DRIVE
		"reset":
			player.reset_on_track()
			ui_quad.visible = false
			state = S.COUNT if hud.lights >= 0 else S.DRIVE
		"menu":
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
		"placed":
			auto_table = false
			_save_place()
			ui.info = ""
			state = state_before_place
			_place_hud()
			_open_menu("pause" if state == S.PAUSE else "main")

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
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, UI.AI.size()))
		"steer":
			Store.put(k, posmod(int(Store.cfg(k, 0)) + d, 3))
		"assist":
			Store.put(k, posmod(int(Store.cfg(k, 1)) + d, 3))
		"vol":
			Store.put(k, clampi(int(Store.cfg(k, 70)) + d * 10, 0, 100))

# ---------------------------------------------------------------- Platzieren

func _arr_to_tf(a: Array) -> Transform3D:
	if a.size() < 5:
		return Transform3D(Basis.IDENTITY, Vector3(0, .75, -1))
	return Transform3D(Basis(Vector3.UP, a[3]).scaled(Vector3.ONE * float(a[4])), Vector3(a[0], a[1], a[2]))

func _save_place() -> void:
	Store.put("placed", true)
	Store.put("tf", [board.position.x, board.position.y, board.position.z, board.rotation.y, board.scale.x])
	Store.save_all()

func _set_board(p: Vector3, yaw: float, s: float) -> void:
	board.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * clampf(s, .08, 1.5)), p)

func _default_place() -> void:
	var yaw := _head_yaw()
	var s := board.scale.x if Store.cfg("placed", false) else 1.5 / track.size.x
	var d := Vector3(-sin(yaw), 0, -cos(yaw))
	var p := cam.global_position + d * (.40 + track.size.y * s * .5)
	p.y = .76
	_set_board(p, yaw, s)

func _set_size(w: float) -> void:
	auto_table = false
	if w == 0.0:
		var p := board.position
		p.y = .004
		_set_board(p, board.rotation.y, 1.0)
	else:
		_set_board(board.position, board.rotation.y, w / track.size.x)

func _snap_to_controller() -> void:
	auto_table = false
	var p := rh.global_position
	p.y -= .022
	_set_board(p, board.rotation.y, board.scale.x)
	sfx.lap.play()
	_rumble(.5, .06)

func _placing(delta: float) -> void:
	if xr == null:
		return
	var gl := lh.get_float("grip") > .6
	var gr := rh.get_float("grip") > .6
	var mode := (1 if gl else 0) + (2 if gr else 0)
	if mode != _grab.get("mode", 0):
		_grab = {mode = mode, tf = board.transform, l = lh.global_position, r = rh.global_position, yaw = _hand_yaw(lh if mode == 1 else rh)}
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
		_set_board(m1 + Vector3(off.x * k, off.y, off.z * k), t.basis.get_euler().y + dy, s)
	elif mode:
		var c := lh if mode == 1 else rh
		var t: Transform3D = _grab.tf
		var dy := _hand_yaw(c) - float(_grab.yaw)
		var p0: Vector3 = _grab.l if mode == 1 else _grab.r
		var off := (t.origin - p0).rotated(Vector3.UP, dy)
		_set_board(c.global_position + off, t.basis.get_euler().y + dy, t.basis.get_scale().x)
	var st := rh.get_vector2("primary")
	var sl := lh.get_vector2("primary")
	if st.length() > .25 or absf(sl.y) > .25:
		auto_table = false
		var tw := -st.x * delta * 1.2 if absf(st.x) > absf(st.y) else 0.0
		var sc := 1.0 + st.y * delta * .7 if absf(st.y) >= absf(st.x) else 1.0
		_set_board(board.position + Vector3(0, (sl.y * delta * .12 if absf(sl.y) > .25 else 0.0), 0), board.rotation.y + tw, board.scale.x * sc)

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
	if scene_mgr.call("are_scene_anchors_created"):
		scene_mgr.call("remove_scene_anchors")
	scene_mgr.call("create_scene_anchors")

func _on_anchor(node: Object, entity: Object) -> void:
	var labels: PackedStringArray = entity.call("get_semantic_labels")
	for l in labels:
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
	_set_board(p + Vector3(0, .004, 0), yaw, minf(lx / track.size.x, lz / track.size.y) * .97)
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
		sub = "%s · %s m · %s" % ["Rennen" if race else "Training", ("%.1f" % track.length).replace(".", ","), cls],
		lap = "%d/%d" % [mini(player.lap + 1, laps_total), laps_total] if race else str(player.lap),
		cur = Store.fmt(player.lap_time) if player.cp > 0 else "0.000", last = Store.fmt(player.last_lap), best = Store.fmt(player.best_lap), rec = Store.fmt(Store.record(rec_key)),
		kmh = int(player.kmh()), gear = "R" if player.vel.dot(f) < -.02 else "D", gas = player.in_throttle, brk = player.in_brake,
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
			p.position = Vector3(c.pos.x, .02, c.pos.y)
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

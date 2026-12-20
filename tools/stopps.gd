extends "res://tools/pitshot.gd"
## Ganze Rennen im echten Spielablauf: Boxenstopps der Bots und KI-Stärke je Strecke.
func run():
	await process_frame
	var f := FileAccess.open("user://tischracer.json", FileAccess.WRITE); f.store_string(JSON.stringify({"records": {}, "cfg": {"v": 2, "levels": 5, "intro": true, "placed": true, "level": 5, "force_auto": 64, "track": "tannengrund", "tf": [0, .757, -.35, 0, .5]}})); f.close()
	m = load("res://main.tscn").instantiate(); m.demo["offline"] = "1"; root.add_child(m); await process_frame
	var show := func(t): m._on_action("track:" + t); return "%s %s %d%%" % [t, UI.AI[UI.level()], UI.force()]
	print("Start      ", show.call("tannengrund"), " | ", show.call("hafenring"))
	m._on_action("prev:level"); print("Hafen -1   ", show.call("tannengrund"), " | ", show.call("hafenring"), " | ", show.call("vulkania"))
	show.call("tannengrund"); m._on_action("next:level"); m._on_action("set:force:83"); print("Tannen 83  ", show.call("tannengrund"), " | ", show.call("hafenring"))
	room(); m.demo["auto"] = "1"; m.set_process(false); Store.put("ai", 5); Store.put("race", true)
	for r in [["tannengrund", 1], ["tannengrund", 1], ["vulkania", 1], ["vulkania", 2], ["hafenring", 0], ["hafenring", 0], ["frostbogen", 0], ["duenenlauf", 1]]:
		show.call(r[0]); UI.set_level("level", 5); Store.put("laps", r[1]); m._start(); m.count_t = 99; m._countdown(.01)
		var st := [[], [], [], [], []]; var md := [0, 0, 0, 0, 0]; var ty: Array = m.cars.slice(0, 5).map(func(c): return c.compound[0])
		for i in 60 * 330:
			m._drive(1/60.0)
			for k in 5:
				if md[k] == 0 and m.cars[k].pit_mode > 0: st[k].append(m.cars[k].lap + 1)
				md[k] = m.cars[k].pit_mode
			if m.state == m.S.RESULT: break
		print(r[0], " ", m.laps_total, " Runden, Startreifen ", ty, " Stopps in Runde ", st, " leer: ", m.cars.slice(0, 5).filter(func(c): return c.fuel <= 0.0).size(), " | ", m.ui.info)
		m._on_action("menu")
	print("Ende       ", show.call("tannengrund"), " | ", show.call("hafenring"), " | ", show.call("vulkania"))
	quit()

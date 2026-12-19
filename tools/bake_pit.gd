extends SceneTree
## Sucht auf den gedruckten Strecken Platz für eine Boxengasse und schreibt ihn samt Fahrbahnbreiten in die JSON-Dateien.
## pitlane = [Beginn, Anzahl Punkte, Seite, Größe]; ohne Platz bleibt pit = [Punkt, Versatz] (Haltestreifen).
func fits(t: Track, i0: int, cnt: int, sg: float, size: String) -> float:
	var l := Pit.lane(t, i0, cnt, sg, size, func(q): return t.wr[q] if sg > 0 else t.wl[q])
	var bend := 0.0
	var rowa := floori(l.slots[0]) - 4
	var rowb := ceili(l.slots[-1]) + 4
	for k in range(0, cnt, 2):
		var i := (i0 + k) % t.n
		var j := (i + 2) % t.n
		var kap := t.tangent(i).angle_to(t.tangent(j)) / (2 * t.ds) * sg     # >0: Gasse liegt innen
		var far: float = l.go[k] + (.055 if k >= rowa and k <= rowb else .012)
		if 1.0 - kap * far < .45 or l.ed[k] > .24:
			return INF
		if k >= rowa and k <= rowb:
			bend += absf(kap) * .25
			if absf(kap) > .9: return INF
		else:
			bend += absf(kap) * .04
		if l.go[k] < l.ed[k] + .004:
			continue
		var s := t.side(i) * sg
		var x: float = l.ed[k] + .022
		while x < far + .012:
			var p := t.c[i] + s * x
			if absf(p.x) > t.size.x * .5 - .008 or absf(p.y) > t.size.y * .5 - .008 or t.on_asphalt(p):
				return INF
			x += .016
	return bend
func _init():
	for id in Track.IDS:
		if Track.read(id).has("seq"): continue
		var p := "res://tracks/%s.json" % id
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p))
		for k in ["pit", "pitlane", "wl", "wr"]: d.erase(k)
		var fw := FileAccess.open(p, FileAccess.WRITE); fw.store_string(JSON.stringify(d)); fw.close()
		var t := Track.new(); t.setup(id, false, false)
		var l := []; var r := []
		for i in t.n: l.append(snappedf(t._width(i, -1.0), .001)); r.append(snappedf(t._width(i, 1.0), .001))
		d["wl"] = l; d["wr"] = r
		d["pit"] = [t.pit.i, snappedf(t.pit.lat[t.pit.lat.size() / 2] * t.pit.sg, .0001)]
		t.wl = PackedFloat32Array(l); t.wr = PackedFloat32Array(r); t.pit = {}
		var found := ""
		for size in ["W", "Q", "P"]:
			var best := INF
			for parts: float in {"W": [5.2, 4.8], "Q": [3.2, 3.0, 2.8], "P": [2.3, 2.1, 2.0]}[size]:
				var cnt := int(parts * Pieces.G / t.ds)
				for i0 in range(0, t.n, 2):
					for sg: float in [-1.0, 1.0]:
						var f := fits(t, i0, cnt, sg, size)
						if f < INF:
							var mid := (i0 + cnt / 2) % t.n
							f += minf(mid, t.n - mid) * t.ds * .10
							if f < best:
								best = f; d["pitlane"] = [i0, cnt, sg, size]
				if best < INF: break
			if best < INF:
				found = "%s %s (%.2f)" % [size, d.pitlane, best]; break
		fw = FileAccess.open(p, FileAccess.WRITE); fw.store_string(JSON.stringify(d)); fw.close()
		print(id, " ", t.size, " ", "%.1f m  " % t.length, found if found else "kein Platz: Streifen"); t.free()
	quit()

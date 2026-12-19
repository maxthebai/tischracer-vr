extends SceneTree
## Berechnet Boxenplatz und Fahrbahnbreiten der gedruckten Strecken einmalig und schreibt ihn in die JSON-Dateien.
func _init():
	for id in Track.IDS:
		var p := "res://tracks/%s.json" % id
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p))
		d.erase("pit"); d.erase("wl"); d.erase("wr")
		var fw := FileAccess.open(p, FileAccess.WRITE); fw.store_string(JSON.stringify(d)); fw.close()
		var t := Track.new(); t.setup(id, false, false)
		var l := []; var r := []
		for i in t.n: l.append(snappedf(t._width(i, -1.0), .001)); r.append(snappedf(t._width(i, 1.0), .001))
		d["wl"] = l; d["wr"] = r
		d["pit"] = [t.pit.i, snappedf(t.pit.lat, .0001)]
		fw = FileAccess.open(p, FileAccess.WRITE); fw.store_string(JSON.stringify(d)); fw.close()
		print(id, d.pit); t.free()
	quit()

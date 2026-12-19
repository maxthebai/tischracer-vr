extends SceneTree
## Backt die festen 3D-Strecken aus Baukastenteilen (Ideallinie, Umriss) nach tracks/*.json.
const T := {
	"viadukt": ["Viadukt", ["SQvLClUGDrVgRrrL"]],
	"steilwand": ["Steilwand", ["SWKKlKKkkCBLlLLg"]],
}
func _init():
	for id in T:
		for s: String in T[id][1]:
			var q := s
			if not Pieces.build(s).closed:
				var add := Pieces.close(s)
				if add == "": print(id, " ", s, " geht nicht zu ", Pieces.overlaps(Pieces.build(s))); continue
				q += add
			var b := Pieces.build(q)
			if not Pieces.overlaps(b).is_empty(): print(s, " überlappt"); continue
			var t := Track.new(); t.setup_custom(q, false, false)
			print(id, " ", q, " %.1f m  %.1f x %.1f" % [t.length, t.size.x, t.size.y])
			if "--alle" in OS.get_cmdline_user_args(): t.free(); continue
			var r := func(a: PackedVector2Array) -> Array:
				var o := []
				for p in a: o.append(snappedf(p.x, .001)); o.append(snappedf(p.y, .001))
				return o
			var f := FileAccess.open("res://tracks/%s.json" % id, FileAccess.WRITE)
			f.store_string(JSON.stringify({id = id, name = T[id][0], maker = "TischRacer", seq = q, w = snappedf(t.size.x, .1), h = snappedf(t.size.y, .1), length = t.length, line = t.line_offsets(), o = r.call(t.outer), i = r.call(t.inner)})); f.close()
			t.free(); break
	quit()

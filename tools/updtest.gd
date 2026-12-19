extends SceneTree
## Prüft den Updater gegen das echte GitHub-Release.
func _init(): run()
func run():
	print(Updater.newer("1.10.0", "1.9.9"), Updater.newer("1.1.0", "1.1.0"), Updater.newer("v1.1", "1.0.9"))
	await process_frame
	var u := Updater.new(); root.add_child(u)
	var px := OS.get_environment("HTTPS_PROXY").trim_prefix("http://").trim_suffix("/")
	if px != "":
		var ca := X509Certificate.new(); ca.load(OS.get_environment("HOME") + "/.ccr/ca-bundle.crt")
		u.setup_http = func(h: HTTPRequest): h.set_https_proxy(px.get_slice(":", 0), int(px.get_slice(":", 1))); h.set_tls_options(TLSOptions.client(ca))
	await u.check()
	print("aktuell ", u.current, " neuestes ", u.version, " -> ", u.state, " ", u.message)
	u.current = "0.9.0"; await u.check(); print("als 0.9.0 -> ", u.state, " ", u.url, " ", u.total, " ", u.digest)
	if u.state == "found":
		await u.download(); print("-> ", u.state, " ", u.message, " ", FileAccess.open(u.FILE, FileAccess.READ).get_length() if FileAccess.file_exists(u.FILE) else 0)
	quit()

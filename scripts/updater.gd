class_name Updater extends Node
## Sucht auf GitHub nach einer neueren Version, lädt die APK und öffnet den Installer.

signal changed

const REPO := "maxthebai/tischracer-vr"
const OWNER := "https://github.com/maxthebai/"   # Download auch nach einer Umbenennung des Repos erlauben
const FILE := "user://update.apk"

var state := "idle"      # idle, checking, none, found, building, loading, ready, error
var version := ""
var notes := ""
var url := ""
var total := 0
var digest := ""
var message := ""
var current: String = ProjectSettings.get_setting("application/config/version", "0")
var _http: HTTPRequest
var setup_http := Callable()   # nur für Tests (Proxy)

func _ready() -> void:
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))

static func newer(a: String, b: String) -> bool:
	var x := a.trim_prefix("v").split(".")
	var y := b.trim_prefix("v").split(".")
	for i in 3:
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

func _set_state(s: String, msg := "") -> void:
	state = s
	message = msg
	changed.emit()

func _request() -> HTTPRequest:
	if _http:
		_http.queue_free()
	_http = HTTPRequest.new()
	add_child(_http)
	if setup_http.is_valid():
		setup_http.call(_http)
	return _http

func check() -> void:
	if state in ["checking", "loading"]:
		return
	_set_state("checking")
	var h := _request()
	h.timeout = 15.0
	var err := h.request("https://api.github.com/repos/%s/releases/latest" % REPO, ["Accept: application/vnd.github+json", "User-Agent: TischRacerMR"])
	if err != OK:
		_set_state("error", "Keine Verbindung möglich.")
		return
	var r: Array = await h.request_completed
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		_set_state("error", "GitHub ist gerade nicht erreichbar. Hast du WLAN?")
		return
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary or not d.has("tag_name"):
		_set_state("error", "Unerwartete Antwort von GitHub.")
		return
	version = str(d.tag_name).trim_prefix("v")
	notes = str(d.get("body", "")).replace("**", "").replace("#", "").replace("`", "").strip_edges()
	if not newer(version, current):
		_set_state("none")
		return
	url = ""
	for a in d.get("assets", []):
		var u := str(a.get("browser_download_url", ""))
		if str(a.get("name", "")).ends_with(".apk") and u.begins_with(OWNER):
			url = u
			total = int(a.get("size", 0))
			digest = str(a.get("digest", "")) if a.get("digest") != null else ""
	_set_state("found" if url != "" else "building")

func download() -> void:
	if url == "" or state == "loading":
		return
	var h := _request()
	h.use_threads = true
	h.download_file = FILE
	h.download_chunk_size = 262144
	_set_state("loading")
	if h.request(url, ["User-Agent: TischRacerMR"]) != OK:
		_set_state("error", "Der Download konnte nicht starten.")
		return
	var r: Array = await h.request_completed
	if state != "loading":
		return
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		_set_state("error", "Der Download ist abgebrochen. Versuch es nochmal.")
		return
	var f := FileAccess.open(FILE, FileAccess.READ)
	var ok := f != null and (total == 0 or f.get_length() == total)
	if f:
		f.close()
	if ok and digest.begins_with("sha256:"):
		ok = FileAccess.get_sha256(FILE) == digest.trim_prefix("sha256:")
	if not ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
		_set_state("error", "Die Datei kam beschädigt an und wurde gelöscht. Versuch es nochmal.")
		return
	_set_state("ready")

func install() -> void:
	OS.shell_open(ProjectSettings.globalize_path(FILE))

func cancel() -> void:
	if _http:
		_http.cancel_request()
	_set_state("found")

func progress() -> float:
	return clampf(float(_http.get_downloaded_bytes()) / total, 0, 1) if _http and total > 0 else 0.0

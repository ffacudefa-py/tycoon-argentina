extends Node
## 15.5: Firebase App Check sin el SDK de Firebase.
##
## Cada petición a Firebase (Auth, Firestore) lleva el header
## "X-Firebase-AppCheck: <token>", que demuestra que viene del juego original
## instalado desde Google Play y no de un script con la API key. Flujo:
##   1. generatePlayIntegrityChallenge (REST)  → desafío
##   2. plugin CoronadosAppCheck (Android)     → token de Play Integrity
##   3. exchangePlayIntegrityToken (REST)      → token de App Check (dura 1 h)
## Si no hay plugin (PC, editor) o algo falla, get_token() entrega "" y la
## petición sale igual sin header: mientras App Check no sea obligatorio en
## Firebase, eso sólo se ve en las métricas como "no verificada".
##
## Desarrollo: si existe user://appcheck_debug_token.txt (token de depuración
## dado de alta en Firebase, NUNCA dentro del juego exportado) se canjea ese.

signal ready_changed

const HEADER := "X-Firebase-AppCheck"
const API := "https://firebaseappcheck.googleapis.com/v1/projects/%s/apps/%s:%s?key=%s"
const DEBUG_TOKEN_PATH := "user://appcheck_debug_token.txt"
const TIMEOUT := 12.0
const RETRY_AFTER := 60.0        ## tras un fallo, no reintentar antes (cuota de Play Integrity)
const REFRESH_MARGIN := 300.0    ## renovar 5 min antes de que venza

var project_id := ""
var app_id := ""
var project_number := ""
var api_key := ""
var last_error := ""

var _plugin: Object = null
var _token := ""
var _expires := 0.0
var _failed_at := -1e9
var _waiters: Array[Callable] = []
var _busy := false
var _req_id := 0


func _ready() -> void:
	var f := FileAccess.open("res://data/firebase.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			project_id = str(d.get("project_id", ""))
			api_key = str(d.get("api_key", ""))
			var ac: Dictionary = d.get("app_check", {})
			app_id = str(ac.get("android_app_id", ""))
			project_number = str(ac.get("project_number", ""))
	if Engine.has_singleton("CoronadosAppCheck"):
		_plugin = Engine.get_singleton("CoronadosAppCheck")
		_plugin.connect("integrity_token", _on_integrity_token)
		_plugin.connect("integrity_error", _on_integrity_error)
	if available():
		get_token.call_deferred(func(_t: String) -> void: pass)   # precalentar
		# Renueva solo antes de que venza: al pasar a segundo plano la partida se
		# sube enseguida y no hay tiempo de pedir un token nuevo.
		var t := Timer.new()
		t.wait_time = 60.0
		t.autostart = true
		t.timeout.connect(_keep_fresh)
		add_child(t)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and available():
		_keep_fresh()


func _keep_fresh() -> void:
	if not _busy and Time.get_unix_time_from_system() >= _expires - REFRESH_MARGIN:
		get_token(func(_t: String) -> void: pass)


## Hay forma de conseguir token en esta instalación.
func available() -> bool:
	if OS.get_environment("TYCOON_EMULATOR") != "" or app_id == "" or api_key == "":
		return false
	return _plugin != null or _debug_token() != ""


## Header listo para sumar a una petición ("" = no mandar nada).
func header(token: String) -> String:
	return (HEADER + ": " + token) if token != "" else ""


## Entrega el token vigente (o "" si no se pudo) llamando a done(token).
func get_token(done: Callable) -> void:
	var now := Time.get_unix_time_from_system()
	if _token != "" and now < _expires - REFRESH_MARGIN:
		done.call(_token)
		return
	if not available() or now - _failed_at < RETRY_AFTER:
		done.call(_token if now < _expires else "")
		return
	_waiters.append(done)
	if _busy:
		return
	_busy = true
	_req_id += 1
	var id := _req_id
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		if _busy and id == _req_id:
			_fail("tiempo agotado"))
	var dbg := _debug_token()
	if dbg != "":
		_post("exchangeDebugToken", {"debugToken": dbg}, _on_exchanged.bind(id))
	else:
		_post("generatePlayIntegrityChallenge", {}, func(ok: bool, d: Dictionary) -> void:
			if id != _req_id or not _busy:
				return
			if not ok or str(d.get("challenge", "")) == "":
				_fail("desafío: " + _err(d))
				return
			_plugin.call("requestToken", id, str(d["challenge"]), project_number))


func _on_integrity_token(id: int, integrity: String) -> void:
	if id != _req_id or not _busy:
		return
	_post("exchangePlayIntegrityToken", {"playIntegrityToken": integrity}, _on_exchanged.bind(id))


func _on_integrity_error(id: int, msg: String) -> void:
	if id == _req_id and _busy:
		_fail("Play Integrity: " + msg)


func _on_exchanged(ok: bool, d: Dictionary, id: int) -> void:
	if id != _req_id or not _busy:
		return
	if not ok or str(d.get("token", "")) == "":
		_fail("canje: " + _err(d))
		return
	_token = str(d["token"])
	_expires = Time.get_unix_time_from_system() + float(str(d.get("ttl", "3600s")).trim_suffix("s"))
	last_error = ""
	_finish(_token)


func _fail(msg: String) -> void:
	last_error = msg
	_failed_at = Time.get_unix_time_from_system()
	push_warning("App Check: " + msg)
	_finish(_token if Time.get_unix_time_from_system() < _expires else "")


func _finish(t: String) -> void:
	_busy = false
	var w := _waiters.duplicate()
	_waiters.clear()
	for cb in w:
		cb.call(t)
	ready_changed.emit()


func _post(action: String, body: Dictionary, cb: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray) -> void:
		http.queue_free()
		var d = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else {}
		cb.call(result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300, d if d is Dictionary else {}))
	var url := API % [project_id, app_id, action, api_key]
	if http.request(url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		http.queue_free()
		cb.call(false, {})


static func _err(d: Dictionary) -> String:
	var e = d.get("error", {})
	return str(e.get("message", "sin respuesta")) if e is Dictionary else "sin respuesta"


func _debug_token() -> String:
	if not FileAccess.file_exists(DEBUG_TOKEN_PATH):
		return ""
	return FileAccess.get_file_as_string(DEBUG_TOKEN_PATH).strip_edges()

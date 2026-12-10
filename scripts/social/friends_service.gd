extends Node
## Autoload "Friends": amigos con Firestore (API REST), para cuentas con el
## email verificado. Cada jugador tiene un código de 6 letras para que lo
## agreguen; los amigos aparecen en un ranking y se pueden convidar un mate
## por día (un premio chico al abrirlo). Reglas y formato: FriendLogic y
## docs/AMIGOS.md.
##
## Se actualiza al iniciar sesión y al abrir la ventana de amigos (nunca en
## segundo plano, para no gastar lecturas).
##
## Las acciones son corrutinas: `var r = await Friends.add_by_code("ABC123")`
## devuelve {ok, msg}. Sin internet no pasa nada grave: se avisa y listo.

signal changed

const STATE_PATH := "user://friends.cfg"
const TIMEOUT := 20.0

var _above := {}   ## 15.4: uid -> el amigo estaba arriba tuyo en el ranking (ver _check_overtakes)
var project_id := ""
## off (sin cuenta verificada) · loading · ok · error
var status := "off"
var last_error := ""
var my_code := ""
var friends: Array = []        ## perfiles de los amigos (FriendLogic.profile_from_doc)
var requests: Array = []       ## [{uid, company, avatar, at}]
var gifts: Array = []          ## [{uid, company, day}]
var blocked: Array = []        ## (15.2) [{uid, company}] a quién bloqueé

var _uid := ""
var _sent := {}                ## uid del amigo -> día en que le convidé un mate
var _busy := false
var _published := {}
var _publishing := false           ## hay un PATCH del perfil en curso
var _photo_key := ""            ## de qué archivo de foto salió _photo_b64
var _photo_b64 := ""
var _photo_rejected := false    ## las reglas de Firestore todavía no aceptan "photo"
## (15.2) Moderación por denuncias (moderation/{uid}, la escribe la administración
## desde web/pioneros-admin.html): {photo_off, name_off, banned}. Las reglas la
## exigen al publicar el perfil, las solicitudes y los mates.
var moderation := {}


func _ready() -> void:
	var f := FileAccess.open("res://data/firebase.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			project_id = str(d.get("project_id", ""))
	Auth.changed.connect(_on_auth_changed)
	# Compartir la foto es opcional; dejar de hacerlo la saca del perfil en el momento.
	Settings.changed.connect(func(key: String, _v: Variant) -> void:
		if key == "share_photo_ok" and enabled() and my_code != "":
			publish_profile())
	await get_tree().process_frame
	_on_auth_changed()


func enabled() -> bool:
	return project_id != "" and Auth.verified() and not _dev_mode()


## Las capturas y las pruebas nunca tocan la red (salvo contra el emulador).
func _dev_mode() -> bool:
	if Auth.emulator_host() != "":
		return false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev-save=") or a.begins_with("--shots="):
			return true
	return false


func _on_auth_changed() -> void:
	if enabled():
		if _uid != Auth.uid:
			_uid = Auth.uid
			_load_state()
		refresh()
	else:
		_uid = ""
		my_code = ""
		friends = []
		requests = []
		gifts = []
		blocked = []
		moderation = {}
		_published = {}
		_set_status("off")


## Cosas para atender (solicitudes + regalos): el globito de la sección.
func pending_count() -> int:
	return requests.size() + gifts.size()


func is_friend(uid: String) -> bool:
	for p in friends:
		if p["uid"] == uid:
			return true
	return false


func is_blocked(uid: String) -> bool:
	for b in blocked:
		if b["uid"] == uid:
			return true
	return false


func sent_today(uid: String) -> bool:
	return int(_sent.get(uid, -1)) == ProgressionSystem.day_index(Game.m)


## Mi fila para el ranking (con la miniatura de mi foto si la comparto).
func me() -> Dictionary:
	var p := FriendLogic.profile_of(Game.m, Auth.uid, my_code)
	p["photo"] = my_photo()
	if moderation.get("name_off", false):
		p["company"] = FriendLogic.MOD_NAME
	return p


## Aviso para la ventana de amigos si la administración moderó algo ("" si nada).
func moderation_note() -> String:
	return FriendLogic.moderation_note(moderation)


func my_photo() -> String:
	if _photo_rejected or moderation.get("photo_off", false) or not Settings.get_value("share_photo_ok") or not ProfileWidgets.has_photo():
		return ""
	var path := ProfileImages.path_for("photo")
	var key := "%s:%d" % [path, FileAccess.get_modified_time(path)]
	if key != _photo_key:
		_photo_key = key
		_photo_b64 = ProfileImages.thumb_b64("photo")
	return _photo_b64


# ---------------------------------------------------------------- acciones

## Publica el perfil y trae amigos, solicitudes y regalos.
func refresh() -> Dictionary:
	if not enabled() or _busy:
		return {"ok": false, "msg": "Sin cuenta verificada."}
	_busy = true
	_set_status("loading")
	var r := await _refresh_inner()
	_busy = false
	if r["ok"]:
		last_error = ""
		_check_overtakes()
		_set_status("ok")
		if PioneerRegistry.active():
			register_pioneer()
	else:
		last_error = r["msg"]
		_set_status("error")
	return r


func _refresh_inner() -> Dictionary:
	var r := await _ensure_profile()
	if not r["ok"]:
		return r
	var bl := await _list("players/%s/blocked" % Auth.uid)
	if not bl["ok"]:
		return bl
	blocked = []
	for d in bl["docs"]:
		blocked.append({"uid": FriendLogic.doc_id(d), "company": FriendLogic.text(d.get("fields", {}), "company")})
	var reqs := await _list("players/%s/requests" % Auth.uid)
	if not reqs["ok"]:
		return reqs
	requests = []
	for d in reqs["docs"]:
		var f: Dictionary = d.get("fields", {})
		var rid := FriendLogic.doc_id(d)
		if not is_blocked(rid):
			requests.append({"uid": rid, "company": FriendLogic.text(f, "company"), "avatar": FriendLogic.text(f, "avatar"), "at": FriendLogic.num(f, "at")})
	# Solicitudes de cuentas que se borraron (ya no tienen perfil): se descartan.
	if not requests.is_empty():
		var senders := await _batch_get(requests.map(func(q: Dictionary) -> String: return "players/" + q["uid"]))
		if senders["ok"]:
			var gone: Array = requests.filter(func(q: Dictionary) -> bool: return not senders["by_id"].has(q["uid"]))
			if not gone.is_empty():
				await _commit(gone.map(func(q: Dictionary) -> Dictionary: return {"delete": _name("players/%s/requests/%s" % [Auth.uid, q["uid"]])}))
				requests = requests.filter(func(q: Dictionary) -> bool: return senders["by_id"].has(q["uid"]))
	var gl := await _list("players/%s/gifts" % Auth.uid)
	if not gl["ok"]:
		return gl
	gifts = []
	for d in gl["docs"]:
		var f: Dictionary = d.get("fields", {})
		gifts.append({"uid": FriendLogic.doc_id(d), "company": FriendLogic.text(f, "company"), "day": FriendLogic.integer(f, "day")})
	var fl := await _list("players/%s/friends" % Auth.uid)
	if not fl["ok"]:
		return fl
	var ids: Array = []
	for d in fl["docs"]:
		ids.append(FriendLogic.doc_id(d))
	var profiles := await _batch_get(ids.map(func(id: String) -> String: return "players/" + id))
	if not profiles["ok"]:
		return profiles
	friends = []
	for id in ids:
		var p: Dictionary = profiles["by_id"].get(id, {})
		if p.is_empty():
			p = {"uid": id, "company": "(sin datos)", "avatar": "emprendedor", "stage": 1, "lifetime": 0, "prestige": 0, "code": ""}
		friends.append(p)
	return {"ok": true, "msg": ""}


## Perfil público + código propio (se crea la primera vez).
func _ensure_profile() -> Dictionary:
	var mod := await _call(HTTPClient.METHOD_GET, "moderation/" + Auth.uid)
	if mod["code"] == 200:
		moderation = FriendLogic.moderation_from_doc(mod["data"])
	elif mod["code"] == 404:
		moderation = {}
	# Otro error (reglas viejas sin moderation, sin red): se sigue con lo último conocido.
	if moderation.get("banned", false):
		return GameModel.fail(FriendLogic.moderation_note(moderation))
	if my_code == "":
		var got := await _call(HTTPClient.METHOD_GET, "players/" + Auth.uid)
		if got["code"] == 200:
			my_code = FriendLogic.profile_from_doc(got["data"]).get("code", "")
		elif got["code"] != 404:
			return _fail(got)
	if my_code == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for attempt in 6:
			var code := FriendLogic.make_code(rng)
			# exists=false: si el código ya es de otro, falla y se prueba otro.
			var res := await _call(HTTPClient.METHOD_PATCH, "codes/%s?currentDocument.exists=false" % code,
				{"fields": {"uid": {"stringValue": Auth.uid}}})
			if res["code"] == 200:
				my_code = code
				break
			if res["code"] == 0 or res["code"] == 401:
				return _fail(res)
		if my_code == "":
			return {"ok": false, "msg": "No se pudo crear tu código de amigo. Probá más tarde."}
		_save_state()
	return await publish_profile(true)


## De a una por vez: cada PATCH reemplaza el documento entero, así que si se
## cruzaran podría ganar uno viejo (por ejemplo, con la foto recién desactivada).
func publish_profile(force := false) -> Dictionary:
	while _publishing:
		await get_tree().process_frame
	_publishing = true
	var r := await _publish_now(force)
	_publishing = false
	return r


func _publish_now(force: bool) -> Dictionary:
	var p := me()
	if not force and p == _published:
		return {"ok": true, "msg": ""}
	var res := await _call(HTTPClient.METHOD_PATCH, "players/" + Auth.uid, FriendLogic.profile_fields(p, Time.get_unix_time_from_system()))
	if res["code"] == 403 and str(p.get("photo", "")) != "":
		# Reglas viejas (sin el campo "photo"): se publica sin foto y no se insiste.
		push_warning("Friends: las reglas de Firestore no aceptan la foto; se publica sin ella.")
		_photo_rejected = true
		p["photo"] = ""
		res = await _call(HTTPClient.METHOD_PATCH, "players/" + Auth.uid, FriendLogic.profile_fields(p, Time.get_unix_time_from_system()))
	if res["code"] != 200:
		return _fail(res)
	_published = p
	return {"ok": true, "msg": ""}


func add_by_code(text: String) -> Dictionary:
	if not enabled():
		return GameModel.fail("Verificá tu email para agregar amigos.")
	var code := FriendLogic.normalize_code(text)
	if code == "":
		return GameModel.fail("El código tiene %d letras y números (por ejemplo K7M2QX)." % FriendLogic.CODE_LEN)
	if code == my_code:
		return GameModel.fail("Ese es tu propio código: pasáselo a tus amigos.")
	if friends.size() >= int(Game.data.friends_cfg["max_friends"]):
		return GameModel.fail("Llegaste al máximo de %d amigos." % int(Game.data.friends_cfg["max_friends"]))
	var res := await _call(HTTPClient.METHOD_GET, "codes/" + code)
	if res["code"] == 404:
		return GameModel.fail("No hay nadie con el código %s." % code)
	if res["code"] != 200:
		return _fail(res)
	var fid := FriendLogic.text(res["data"].get("fields", {}), "uid")
	if fid == "" or fid == Auth.uid:
		return GameModel.fail("Ese código no sirve.")
	if is_friend(fid):
		return GameModel.fail("Ya son amigos.")
	if is_blocked(fid):
		return GameModel.fail("Tenés bloqueado a ese jugador. Desbloquealo en Amigos → Bloqueados.")
	for rq in requests:
		if rq["uid"] == fid:
			return await accept(fid)        # ya me había mandado una: se acepta
	# 15.2: la solicitud y el contador del día van juntos (las reglas lo exigen).
	var now := Time.get_unix_time_from_system()
	var lim := await _call(HTTPClient.METHOD_GET, "limits/" + Auth.uid)
	if lim["code"] != 200 and lim["code"] != 404:
		return _fail(lim)
	var cur := {}
	if lim["code"] == 200:
		var lf: Dictionary = lim["data"].get("fields", {})
		cur = {"day": FriendLogic.integer(lf, "day"), "count": FriendLogic.integer(lf, "count")}
	var nxt := FriendLogic.next_limit(cur, now)
	if int(nxt["count"]) > FriendLogic.REQUESTS_PER_DAY:
		return GameModel.fail("Mandaste %d solicitudes hoy, el máximo por día. Mañana podés mandar más." % FriendLogic.REQUESTS_PER_DAY)
	var req := FriendLogic.request_fields(Auth.uid, me(), now)
	var sent := await _commit([
		{"update": {"name": _name("players/%s/requests/%s" % [fid, Auth.uid]), "fields": req["fields"]},
			"currentDocument": {"exists": false}},
		{"update": {"name": _name("limits/" + Auth.uid), "fields": {
			"day": {"integerValue": str(nxt["day"])}, "count": {"integerValue": str(nxt["count"])}}}},
	])
	if sent["code"] == 403 or sent["code"] == 409 or sent["code"] == 400:
		# Ya existe (409/400 por la condición) o las reglas no la dejan (403):
		# pendiente, bloqueado o el reloj del teléfono muy corrido.
		return GameModel.fail("No se pudo mandar: quizás ya le mandaste una solicitud y falta que la acepte.")
	if sent["code"] != 200:
		return _fail(sent)
	return GameModel.ok("¡Solicitud enviada! Cuando la acepte, aparece en tu ranking. (%d/%d hoy)" % [int(nxt["count"]), FriendLogic.REQUESTS_PER_DAY])


## Acepta una solicitud: los dos quedan en la lista del otro (un solo commit).
func accept(fid: String) -> Dictionary:
	var now := {"fields": {"since": {"doubleValue": Time.get_unix_time_from_system()}}}
	var res := await _commit([
		{"update": {"name": _name("players/%s/friends/%s" % [Auth.uid, fid]), "fields": now["fields"]}},
		{"update": {"name": _name("players/%s/friends/%s" % [fid, Auth.uid]), "fields": now["fields"]}},
		{"delete": _name("players/%s/requests/%s" % [Auth.uid, fid])},
	])
	if res["code"] != 200:
		return _fail(res)
	await refresh()
	return GameModel.ok("¡Ahora son amigos!")


func reject(fid: String) -> Dictionary:
	var res := await _call(HTTPClient.METHOD_DELETE, "players/%s/requests/%s" % [Auth.uid, fid])
	if res["code"] != 200 and res["code"] != 404:
		return _fail(res)
	requests = requests.filter(func(r: Dictionary) -> bool: return r["uid"] != fid)
	changed.emit()
	return GameModel.ok("Solicitud rechazada.")


func remove(fid: String) -> Dictionary:
	var res := await _commit([
		{"delete": _name("players/%s/friends/%s" % [Auth.uid, fid])},
		{"delete": _name("players/%s/friends/%s" % [fid, Auth.uid])},
	])
	if res["code"] != 200:
		return _fail(res)
	friends = friends.filter(func(p: Dictionary) -> bool: return p["uid"] != fid)
	changed.emit()
	return GameModel.ok("Lo sacaste de tus amigos.")


## 15.2: anota (o suma un día) en el registro de pioneros. Sólo en el AAB de
## la prueba cerrada y con cuenta verificada; si falla no molesta al jugador.
func register_pioneer(force_active := false) -> Dictionary:
	if not enabled() or not (force_active or PioneerRegistry.active()):
		return {"ok": false, "msg": ""}
	var got := await _call(HTTPClient.METHOD_GET, "pioneers/" + Auth.uid)
	if got["code"] != 200 and got["code"] != 404:
		return _fail(got)
	var cur := PioneerRegistry.from_fields(got["data"]) if got["code"] == 200 else {}
	var doc := PioneerRegistry.next_doc(cur, Auth.email, str(Game.m.profile["company"]),
		str(ProjectSettings.get_setting("application/config/version")), Time.get_unix_time_from_system())
	if doc.is_empty():
		return {"ok": true, "msg": "", "doc": cur}
	var res := await _call(HTTPClient.METHOD_PATCH, "pioneers/" + Auth.uid, PioneerRegistry.to_fields(doc))
	if res["code"] != 200:
		return _fail(res)
	return {"ok": true, "msg": "", "doc": doc}


## 15.2 (política de contenido de usuarios de Google Play): bloquear corta todo
## con esa cuenta en un solo commit: la saca de amigos (de los dos lados), borra
## su solicitud y su mate, y las reglas ya no le dejan mandar nada nuevo ni ver
## mi perfil.
func block(fid: String, company: String) -> Dictionary:
	if not enabled():
		return GameModel.fail("Verificá tu email para usar Amigos.")
	if fid == "" or fid == Auth.uid:
		return GameModel.fail("No podés bloquearte a vos.")
	var writes := [
		{"update": {"name": _name("players/%s/blocked/%s" % [Auth.uid, fid]), "fields": FriendLogic.block_fields(company, Time.get_unix_time_from_system())["fields"]}},
		{"delete": _name("players/%s/friends/%s" % [Auth.uid, fid])},
		{"delete": _name("players/%s/friends/%s" % [fid, Auth.uid])},
		{"delete": _name("players/%s/requests/%s" % [Auth.uid, fid])},
		{"delete": _name("players/%s/gifts/%s" % [Auth.uid, fid])},
	]
	var res := await _commit(writes)
	if res["code"] != 200:
		return _fail(res)
	friends = friends.filter(func(p: Dictionary) -> bool: return p["uid"] != fid)
	requests = requests.filter(func(q: Dictionary) -> bool: return q["uid"] != fid)
	gifts = gifts.filter(func(g: Dictionary) -> bool: return g["uid"] != fid)
	if not is_blocked(fid):
		blocked.append({"uid": fid, "company": company.left(40)})
	changed.emit()
	return GameModel.ok("Bloqueaste a %s: ya no te puede mandar solicitudes ni ver tu perfil." % company)


func unblock(fid: String) -> Dictionary:
	var res := await _call(HTTPClient.METHOD_DELETE, "players/%s/blocked/%s" % [Auth.uid, fid])
	if res["code"] != 200 and res["code"] != 404:
		return _fail(res)
	blocked = blocked.filter(func(b: Dictionary) -> bool: return b["uid"] != fid)
	changed.emit()
	return GameModel.ok("Desbloqueado. Si quieren volver a ser amigos, se agregan con el código.")


## Denuncia (nombre, foto, acoso…) y bloqueo. La denuncia la revisa el equipo
## desde la consola de Firebase; nadie más la puede leer.
func report(fid: String, company: String, reason: String) -> Dictionary:
	if not enabled():
		return GameModel.fail("Verificá tu email para usar Amigos.")
	var res := await _call(HTTPClient.METHOD_POST, "reports",
		FriendLogic.report_fields(Auth.uid, fid, reason, company, Time.get_unix_time_from_system()))
	if res["code"] != 200:
		return _fail(res)
	var b := await block(fid, company)
	if not b["ok"]:
		return b
	return GameModel.ok("Gracias: recibimos la denuncia y bloqueaste a %s." % company)


## Convida un mate a un amigo (uno por día por amigo).
func send_gift(fid: String) -> Dictionary:
	if sent_today(fid):
		return GameModel.fail("Hoy ya le convidaste un mate.")
	var day := ProgressionSystem.day_index(Game.m)
	var res := await _call(HTTPClient.METHOD_PATCH, "players/%s/gifts/%s" % [fid, Auth.uid],
		FriendLogic.gift_fields(Auth.uid, str(me()["company"]), day, Time.get_unix_time_from_system()))
	if res["code"] != 200:
		return _fail(res)
	_sent[fid] = day
	_save_state()
	changed.emit()
	return GameModel.ok("¡Mate enviado! Mañana le podés convidar otro.")


## Abre un regalo recibido: se borra del servidor y después se da el premio.
func claim_gift(fid: String) -> Dictionary:
	var gift := {}
	for g in gifts:
		if g["uid"] == fid:
			gift = g
	if gift.is_empty():
		return GameModel.fail("Ese regalo ya no está.")
	if FriendLogic.gifts_left_today(Game.m) <= 0:
		return FriendLogic.claim_gift(Game.m, gift["company"])     # mensaje de cupo
	var res := await _call(HTTPClient.METHOD_DELETE, "players/%s/gifts/%s" % [Auth.uid, fid])
	if res["code"] != 200:
		return _fail(res)
	gifts = gifts.filter(func(g: Dictionary) -> bool: return g["uid"] != fid)
	var r := FriendLogic.claim_gift(Game.m, gift["company"])
	Game.save()
	changed.emit()
	return r


# ---------------------------------------------------------------- red

func _name(path: String) -> String:
	return "projects/%s/databases/(default)/documents/%s" % [project_id, path]


func _list(path: String) -> Dictionary:
	var res := await _call(HTTPClient.METHOD_GET, path + "?pageSize=100")
	if res["code"] != 200:
		return _fail(res)
	var docs = res["data"].get("documents", []) if res["data"] is Dictionary else []
	return {"ok": true, "docs": docs if docs is Array else []}


func _batch_get(paths: Array) -> Dictionary:
	var by_id := {}
	if paths.is_empty():
		return {"ok": true, "by_id": by_id}
	var res := await _call(HTTPClient.METHOD_POST, ":batchGet", {"documents": paths.map(_name)})
	if res["code"] != 200:
		return _fail(res)
	if res["data"] is Array:
		for item in res["data"]:
			if item is Dictionary and item.get("found") is Dictionary:
				var p := FriendLogic.profile_from_doc(item["found"])
				if not p.is_empty():
					by_id[p["uid"]] = p
	return {"ok": true, "by_id": by_id}


func _commit(writes: Array) -> Dictionary:
	return await _call(HTTPClient.METHOD_POST, ":commit", {"writes": writes})


## Borra todo lo de esta cuenta en Firestore (antes de borrar la cuenta):
## partida, perfil público, código de amigo, la lista de amigos de los dos
## lados, solicitudes y mates recibidos y los mates que mandé. Un solo commit:
## o se borra todo o nada.
func delete_my_data() -> Dictionary:
	if project_id == "" or not Auth.verified():
		return {"ok": true, "msg": ""}
	var me_uid := Auth.uid
	var writes := []
	for sub in ["friends", "requests", "gifts", "blocked"]:
		var l := await _list("players/%s/%s" % [me_uid, sub])
		if not l["ok"]:
			return l
		for d in l["docs"]:
			var id := FriendLogic.doc_id(d)
			writes.append({"delete": _name("players/%s/%s/%s" % [me_uid, sub, id])})
			if sub == "friends":
				writes.append({"delete": _name("players/%s/friends/%s" % [id, me_uid])})
				writes.append({"delete": _name("players/%s/gifts/%s" % [id, me_uid])})
	# Solicitudes que mandé y nadie aceptó todavía (en el buzón de otros).
	var sent := await _call(HTTPClient.METHOD_POST, ":runQuery", {"structuredQuery": {
		"from": [{"collectionId": "requests", "allDescendants": true}],
		"where": {"fieldFilter": {"field": {"fieldPath": "from"}, "op": "EQUAL", "value": {"stringValue": me_uid}}}}})
	if sent["code"] != 200:
		return _fail(sent)
	for row in (sent["data"] if sent["data"] is Array else []):
		if row is Dictionary and row.get("document") is Dictionary:
			writes.append({"delete": str(row["document"]["name"])})
	# 15.2: las denuncias que hice (llevan mi uid).
	var reps := await _call(HTTPClient.METHOD_POST, ":runQuery", {"structuredQuery": {
		"from": [{"collectionId": "reports"}],
		"where": {"fieldFilter": {"field": {"fieldPath": "reporter"}, "op": "EQUAL", "value": {"stringValue": me_uid}}}}})
	if reps["code"] != 200:
		return _fail(reps)
	for row in (reps["data"] if reps["data"] is Array else []):
		if row is Dictionary and row.get("document") is Dictionary:
			writes.append({"delete": str(row["document"]["name"])})
	var code := my_code
	if code == "":
		var got := await _call(HTTPClient.METHOD_GET, "players/" + me_uid)
		if got["code"] == 200:
			code = FriendLogic.profile_from_doc(got["data"]).get("code", "")
		elif got["code"] != 404:
			return _fail(got)
	if code != "":
		# Sólo si el código es mío (la regla de borrado mira el dueño).
		var c := await _call(HTTPClient.METHOD_GET, "codes/" + code)
		if c["code"] == 200 and FriendLogic.text(c["data"].get("fields", {}), "uid") == me_uid:
			writes.append({"delete": _name("codes/" + code)})
	writes.append({"delete": _name("players/" + me_uid)})
	writes.append({"delete": _name("saves/" + me_uid)})
	writes.append({"delete": _name("pioneers/" + me_uid)})      # 15.2 (si estuvo en la prueba cerrada)
	# Firestore acepta hasta 500 escrituras por commit; con 50 amigos son ~160.
	var res := await _commit(writes)
	if res["code"] != 200:
		return _fail(res)
	friends = []
	requests = []
	gifts = []
	blocked = []
	my_code = ""
	_sent = {}
	if FileAccess.file_exists(STATE_PATH):
		DirAccess.remove_absolute(STATE_PATH)
	return {"ok": true, "msg": ""}


## Una petición a Firestore. Devuelve {code, data}; code 0 = sin conexión.
func _call(method: int, path: String, body: Variant = null) -> Dictionary:
	var box := [null]
	Auth.get_token(func(t: String) -> void: box[0] = t)
	while box[0] == null:
		await get_tree().process_frame
	var token: String = box[0]
	if token == "":
		return {"code": 401, "data": {}}
	# 15.5: App Check (ver scripts/auth/app_check.gd); sin token sale igual.
	var acb := [null]
	AppCheck.get_token(func(t: String) -> void: acb[0] = t)
	while acb[0] == null:
		await get_tree().process_frame
	var url := CloudSync.docs_root(project_id) + ("" if path.begins_with(":") else "/") + path
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + token, "Content-Type: application/json"])
	if str(acb[0]) != "":
		headers.append(AppCheck.header(str(acb[0])))
	var err := http.request(url, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"code": 0, "data": {}}
	var res: Array = await http.request_completed
	http.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"code": 0, "data": {}}
	var raw: PackedByteArray = res[3]
	var data = JSON.parse_string(raw.get_string_from_utf8()) if raw.size() > 0 else {}
	return {"code": int(res[1]), "data": data if data != null else {}}


func _fail(res: Dictionary) -> Dictionary:
	var code: int = res.get("code", 0)
	var msg := ""
	match code:
		0:
			msg = "Sin conexión. Probá de nuevo en un rato."
		401:
			msg = "La sesión venció. Volvé a iniciar sesión."
		403:
			msg = "El servidor no permitió la acción (¿email sin verificar?)."
		_:
			var d = res.get("data", {})
			var detail := str(d.get("error", {}).get("message", "")) if d is Dictionary and d.get("error") is Dictionary else ""
			msg = "No se pudo completar (%d). %s" % [code, detail]
	push_warning("Friends: " + msg)
	return {"ok": false, "msg": msg}


func _set_status(s: String) -> void:
	status = s
	changed.emit()


## 15.4: avisa si un amigo te pasó en el ranking (o si vos lo pasaste).
func _check_overtakes() -> void:
	var res := FriendLogic.overtakes(_above, me(), friends)
	_above = res["state"]
	_save_state()
	var m := Game.m
	if m == null:
		return
	for c in res["passed_me"]:
		m.notify.emit("¡%s te pasó en el ranking de amigos! Hay que recuperar el puesto." % c, "bad")
	for c in res["i_passed"]:
		m.notify.emit("¡Pasaste a %s en el ranking de amigos!" % c, "reward")


func _save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("friends", "uid", _uid)
	cfg.set_value("friends", "code", my_code)
	cfg.set_value("friends", "sent", _sent)
	cfg.set_value("friends", "above", _above)
	cfg.save(STATE_PATH)


func _load_state() -> void:
	my_code = ""
	_sent = {}
	_above = {}
	var cfg := ConfigFile.new()
	if cfg.load(STATE_PATH) != OK or str(cfg.get_value("friends", "uid", "")) != _uid:
		return
	my_code = str(cfg.get_value("friends", "code", ""))
	var s = cfg.get_value("friends", "sent", {})
	_sent = s if s is Dictionary else {}
	var ab = cfg.get_value("friends", "above", {})
	_above = ab if ab is Dictionary else {}

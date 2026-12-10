class_name DilemmaSystem
extends RefCounted
## 15.4 Decisiones con personajes (data/dilemmas.json).
##
## Cada tanto (sólo con la app abierta) un personaje plantea un dilema con 2-3
## opciones. Las opciones pagan o cobran (en segundos de ganancia, así escalan
## con la partida), disparan eventos de historia, mueven al rival o la cuota de
## la provincia en disputa, dan cofres y dejan marcas (flags) que habilitan
## dilemas posteriores: ayudar a Ramón hoy hace que vuelva mañana.
##
## Estado (m.story, se conserva con el prestigio porque es la historia de la
## cuenta): {next_in, pending: {id, remaining[, move, params]}, flags,
## seen: {id: veces}, last, move_in, last_move}.
## Las jugadas de los magnates (MagnateSystem) usan esta misma conversación:
## pending.move = true y params = {zone, business, rival, magnate, q}; sus
## efectos de cuota, rival y evento van a la provincia de la jugada.


static func default_state(m: GameModel) -> Dictionary:
	return {"next_in": float(cfg(m).get("first_delay", 360)), "pending": {}, "flags": {}, "seen": {}, "last": ""}


static func cfg(m: GameModel) -> Dictionary:
	return m.data.dilemmas_cfg


static func character(m: GameModel, cid: String) -> Dictionary:
	# Los magnates (con apodo) están en data/magnates.json.
	if m.data.magnate_by_id.has(cid):
		var mg: Dictionary = m.data.magnate_by_id[cid]
		return {"name": MagnateSystem.full_name(mg), "role": mg.get("role", ""), "portrait": mg.get("portrait", cid)}
	return cfg(m).get("characters", {}).get(cid, {"name": cid, "role": "", "portrait": ""})


## Quién habla en la conversación pendiente.
static func speaker(m: GameModel) -> Dictionary:
	var p: Dictionary = m.story.get("pending", {})
	if p.get("move", false):
		return character(m, str(p.get("params", {}).get("magnate", "")))
	var d := pending(m)
	return character(m, d.get("character", "")) if not d.is_empty() else {}


## Texto con los datos de la jugada del magnate (si la hay).
static func fmt(m: GameModel, text: String) -> String:
	return MagnateSystem.fmt(m, text, m.story.get("pending", {}).get("params", {}))


static func has_flag(m: GameModel, f: String) -> bool:
	return bool(m.story.get("flags", {}).get(f, false))


static func pending(m: GameModel) -> Dictionary:
	var p: Dictionary = m.story.get("pending", {})
	if p.is_empty():
		return {}
	if p.get("move", false):
		return m.data.magnate_move_by_id.get(p.get("id", ""), {})
	return m.data.dilemma_by_id.get(p.get("id", ""), {})


## 15.4: jugada de un magnate como conversación pendiente.
static func spawn_move(m: GameModel, mv: Dictionary, params: Dictionary) -> Dictionary:
	m.story["pending"] = {"id": mv["id"], "remaining": float(cfg(m).get("expire_seconds", 300)), "move": true, "params": params}
	var mg: Dictionary = m.data.magnate_by_id.get(str(params.get("magnate", "")), {})
	m.notify.emit("%s te hace una jugada en %s." % [mg.get("nickname", mg.get("name", "Un rival")), m.data.zone_by_id[params["zone"]]["name"]], "bad")
	m.celebrate.emit("dilemma", {"id": mv["id"], "move": true})
	m.events_changed.emit()
	return mv


static func advance(m: GameModel, dt: float) -> void:
	if m.data.dilemmas.is_empty():
		return
	if advance_pending(m, dt):
		return
	if m.owned_ids().size() < int(cfg(m).get("min_businesses", 2)) or not bool(m.tutorial.get("done", false)):
		return
	m.story["next_in"] = float(m.story.get("next_in", 0.0)) - dt
	if m.story["next_in"] <= 0.0:
		m.story["next_in"] = m.rng.randf_range(float(cfg(m)["interval_min"]), float(cfg(m)["interval_max"]))
		spawn(m)


## Descuenta la espera de la decisión abierta; true si había una. Corre también
## con la app cerrada (GameModel.advance_clocks): si vence, elige la opción por defecto.
static func advance_pending(m: GameModel, dt: float) -> bool:
	var p: Dictionary = m.story.get("pending", {})
	if p.is_empty():
		return false
	p["remaining"] = float(p.get("remaining", 0.0)) - dt
	if p["remaining"] <= 0.0:
		_expire(m)
	return true


static func eligible(m: GameModel) -> Array:
	var out := []
	var seen: Dictionary = m.story.get("seen", {})
	for d in m.data.dilemmas:
		if d["id"] == m.story.get("last", ""):
			continue
		if m.stage < int(d.get("stage", 1)):
			continue
		if d.get("once", false) and seen.has(d["id"]):
			continue
		var ok := true
		for f in d.get("requires", []):
			if not has_flag(m, f):
				ok = false
		for f in d.get("forbids", []):
			if has_flag(m, f):
				ok = false
		if ok:
			out.append(d)
	return out


static func _weight(d: Dictionary) -> float:
	return 3.0 if not (d.get("requires", []) as Array).is_empty() else 1.0


## Sortea un dilema (las continuaciones de una historia pesan el triple).
static func spawn(m: GameModel, forced_id := "") -> Dictionary:
	var pool := eligible(m)
	if forced_id != "":
		pool = m.data.dilemmas.filter(func(d: Dictionary) -> bool: return d["id"] == forced_id)
	if pool.is_empty():
		return {}
	var total := 0.0
	for d in pool:
		total += _weight(d)
	var roll := m.rng.randf() * total
	var chosen: Dictionary = pool[0]
	for d in pool:
		roll -= _weight(d)
		if roll <= 0.0:
			chosen = d
			break
	m.story["pending"] = {"id": chosen["id"], "remaining": float(cfg(m).get("expire_seconds", 300))}
	m.story["last"] = chosen["id"]
	var ch := character(m, chosen["character"])
	m.notify.emit("%s quiere hablar con vos." % ch["name"], "info")
	m.celebrate.emit("dilemma", {"id": chosen["id"]})
	m.events_changed.emit()
	return chosen


## Plata de un efecto "money" (segundos de ganancia; negativo = costo).
static func money_for(m: GameModel, secs: float) -> int:
	var amount := maxf(float(cfg(m).get("min_money", 200)) * m.income_rate(), m.earning_rate() * absf(secs))
	return Economy.to_int_ceil(amount) * (1 if secs >= 0.0 else -1)


## Lo que cuesta una opción por adelantado (0 si no cuesta nada).
static func option_cost(m: GameModel, opt: Dictionary) -> int:
	var eff: Dictionary = opt.get("effects", {})
	if eff.has("money") and float(eff["money"]) < 0.0:
		return -money_for(m, float(eff["money"]))
	return 0


static func can_choose(m: GameModel, opt: Dictionary) -> bool:
	return m.economy.can_afford(option_cost(m, opt))


## Elegís la opción `index` del dilema pendiente. Devuelve {ok, msg}; msg es el
## desenlace para mostrar. forced = venció el tiempo (si no alcanza, no se cobra).
static func choose(m: GameModel, index: int, forced := false) -> Dictionary:
	var d := pending(m)
	if d.is_empty():
		return GameModel.fail("Esa conversación ya terminó.")
	var opts: Array = d["options"]
	if index < 0 or index >= opts.size():
		return GameModel.fail("Opción inválida.")
	var opt: Dictionary = opts[index]
	var params: Dictionary = m.story["pending"].get("params", {})
	var price := option_cost(m, opt)
	var charge := true
	if price > 0 and not m.economy.can_afford(price):
		if not forced:
			return GameModel.fail("No te alcanza (%s)." % Fmt.cost(price))
		charge = false
	m.story["pending"] = {}
	var seen: Dictionary = m.story["seen"]
	seen[d["id"]] = int(seen.get(d["id"], 0)) + 1
	m._count("rival_moves" if not params.is_empty() else "dilemmas", 1)
	var luck := apply(m, opt.get("effects", {}), charge, params)
	var text := str(opt.get("result", ""))
	if luck != "":
		text = (text + " " + luck).strip_edges()
	text = MagnateSystem.fmt(m, text, params)
	m.events_changed.emit()
	m.progress_changed.emit()
	return GameModel.ok(text)


## Aplica los efectos. Devuelve el texto del sorteo (si hubo).
static func apply(m: GameModel, eff: Dictionary, charge := true, params := {}) -> String:
	var text := ""
	if eff.has("money"):
		var amount := money_for(m, float(eff["money"]))
		if amount > 0:
			m.economy.earn(amount, "decisiones")
		elif charge:
			m.economy.spend(-amount, "decisiones")
	if eff.has("boost"):
		m.add_boost(float(eff["boost"]["mult"]), float(eff["boost"]["seconds"]))
	if eff.has("event"):
		EventSystem.start(m, str(eff["event"]), str(params.get("business", "")))
	var zid := str(params.get("zone", "")) if not params.is_empty() else contested_zone(m)
	if zid != "" and ConquestSystem.is_conquered(m, zid):
		zid = ""
	if eff.has("share") and zid != "":
		var st: Dictionary = m.zones[zid]
		st["share"] = minf(0.999, float(st.get("share", 0.0)) + float(eff["share"]))
		m.world_changed.emit()
	if eff.has("rival") and zid != "":
		var rid: String = m.data.zone_by_id[zid].get("rival", "")
		if m.rivals.has(rid):
			var r: Dictionary = m.data.rival_by_id[rid]
			var top := mini(10, int(r["start_power"]) + int(m.data.world.get("rival_max_growth", 10)))
			m.rivals[rid]["power"] = clampi(int(m.rivals[rid]["power"]) + int(eff["rival"]), 1, top)
			m.rivals[rid]["trend"] = -1 if int(eff["rival"]) < 0 else 1
			m.invalidate()
			m.world_changed.emit()
	if eff.has("chest"):
		Engagement.grant_chest(m, "Premio de una decisión.", int(eff["chest"]))
	if eff.has("flag"):
		m.story["flags"][str(eff["flag"])] = true
	if eff.has("chance"):
		var c: Dictionary = eff["chance"]
		var win := m.rng.randf() < float(c.get("p", 0.5))
		apply(m, c.get("win", {}) if win else c.get("lose", {}), charge, params)
		text = str(c.get("win_text" if win else "lose_text", ""))
	return text


## Provincia abierta sin conquistar con más cuota (la que estás peleando).
static func contested_zone(m: GameModel) -> String:
	var best := ""
	var best_share := -1.0
	for zid in m.zones:
		if ConquestSystem.is_conquered(m, zid):
			continue
		var sh := ConquestSystem.share(m, zid)
		if sh > best_share:
			best_share = sh
			best = zid
	return best


## Nadie contestó: se aplica la opción por defecto.
static func _expire(m: GameModel) -> void:
	var d := pending(m)
	if d.is_empty():
		m.story["pending"] = {}
		return
	var ch := speaker(m)
	var r := choose(m, int(d.get("default", 0)), true)
	m.notify.emit("%s se cansó de esperar. %s" % [ch.get("name", ""), str(r.get("msg", ""))], "info")


static func sanitize(m: GameModel, src: Variant) -> Dictionary:
	var out := default_state(m)
	if not src is Dictionary:
		return out
	out["next_in"] = maxf(0.0, float(src.get("next_in", out["next_in"])))
	if src.get("flags") is Dictionary:
		for f in src["flags"]:
			out["flags"][str(f)] = bool(src["flags"][f])
	if src.get("seen") is Dictionary:
		for id in src["seen"]:
			out["seen"][str(id)] = maxi(0, int(src["seen"][id]))
	out["last"] = str(src.get("last", ""))
	out["last_move"] = str(src.get("last_move", ""))
	if src.has("move_in"):
		out["move_in"] = maxf(0.0, float(src["move_in"]))
	var p = src.get("pending")
	if p is Dictionary:
		var rem := clampf(float(p.get("remaining", 0.0)), 0.0, float(cfg(m).get("expire_seconds", 300)))
		var pr = p.get("params")
		if p.get("move", false) and m.data.magnate_move_by_id.has(p.get("id", "")) and pr is Dictionary \
				and m.data.zone_by_id.has(pr.get("zone", "")) and m.data.magnate_by_id.has(pr.get("magnate", "")):
			var z: Dictionary = m.data.zone_by_id[pr["zone"]]
			out["pending"] = {"id": str(p["id"]), "remaining": rem, "move": true, "params": {"zone": pr["zone"], "business": z["business"],
				"rival": z.get("rival", ""), "magnate": pr["magnate"], "q": str(pr.get("q", ""))}}
		elif not p.get("move", false) and m.data.dilemma_by_id.has(p.get("id", "")):
			out["pending"] = {"id": str(p["id"]), "remaining": rem}
	return out

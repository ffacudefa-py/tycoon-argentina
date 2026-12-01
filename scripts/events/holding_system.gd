class_name HoldingSystem
extends RefCounted
## 15.4 Rival final: el Holding del Plata (data/holding.json).
##
## Cuando conquistaste las 24 provincias aparece Ignacio Varela. Cada tanto
## (sólo con la app abierta) lanza una compra hostil contra una provincia tuya:
## su negocio vende 40 % menos (evento story_opa) y tenés attack_seconds para
## defenderla: pagando una contraoferta o ganándole la pulseada a Varela
## (minijuego de tocar rápido, gratis; la interfaz llama a win_pulse()).
## - Defendida: el Holding pierde 1 de resistencia.
## - Perdida: la provincia queda tomada (rinde taken_mult) hasta recuperarla.
## Con la resistencia en 0 se puede ganar la asamblea final: cofres, puntos de
## prestigio y la insignia "Coronado de Gloria". En cada grupo nuevo (prestigio)
## el Holding vuelve más fuerte.
##
## Estado por partida (m.holding): {health, max, next_in, attack: {zone,
## remaining}, taken: {zid: true}, defended, lost, defeated}.
## Victorias de la cuenta: contador "holding_defeats".


static func cfg(m: GameModel) -> Dictionary:
	return m.data.holding_cfg


static func default_state(m: GameModel) -> Dictionary:
	return {"health": 0, "max": 0, "next_in": 0.0, "attack": {}, "taken": {}, "defended": 0, "lost": 0, "defeated": false, "started": false}


static func boss(m: GameModel) -> Dictionary:
	return DilemmaSystem.character(m, str(cfg(m).get("boss", "varela")))


## El Holding juega cuando toda la Argentina es tuya (y todavía no lo venciste).
static func active(m: GameModel) -> bool:
	return not cfg(m).is_empty() and not bool(m.holding.get("defeated", false)) \
		and ConquestSystem.conquered_count(m) >= m.data.zones.size()


static func start_health(m: GameModel) -> int:
	var c := cfg(m)
	var hp := int(c.get("base_health", 5)) + int(c.get("health_per_win", 2)) * int(m.counter("holding_defeats"))
	if DilemmaSystem.has_flag(m, "varela_socio"):
		hp += int(c.get("partner_health", 0))
	if DilemmaSystem.has_flag(m, "varela_expuesto"):
		hp -= int(c.get("exposed_damage", 0))
	if m.data.perk_by_id.has("lobby"):
		hp -= int(m.data.perk_by_id["lobby"]["effects"]["holding_health"]) * m.perk_level("lobby")
	return clampi(hp, 1, int(c.get("max_health", 13)))


static func advance(m: GameModel, dt: float) -> void:
	if not active(m):
		return
	var h: Dictionary = m.holding
	if not h.get("started", false):
		h["started"] = true
		h["health"] = start_health(m)
		h["max"] = h["health"]
		h["next_in"] = float(cfg(m).get("first_delay", 240))
		m.add_milestone("Apareció el %s: Ignacio Varela quiere tu imperio." % cfg(m)["name"])
		m.notify.emit("¡Apareció el %s! Varela va a intentar comprarte provincias." % cfg(m)["name"], "bad")
		m.celebrate.emit("holding", {"phase": "start"})
		m.world_changed.emit()
	if health(m) <= 0:
		return  # espera la asamblea final
	var atk: Dictionary = h.get("attack", {})
	if not atk.is_empty():
		atk["remaining"] = float(atk["remaining"]) - dt
		if atk["remaining"] <= 0.0:
			_lost(m)
		return
	h["next_in"] = float(h.get("next_in", 0.0)) - dt
	if h["next_in"] <= 0.0:
		h["next_in"] = m.rng.randf_range(float(cfg(m)["interval_min"]), float(cfg(m)["interval_max"]))
		attack(m)


static func health(m: GameModel) -> int:
	return int(m.holding.get("health", 0))


static func attacking(m: GameModel) -> bool:
	return not (m.holding.get("attack", {}) as Dictionary).is_empty()


static func attack_zone(m: GameModel) -> String:
	return str(m.holding.get("attack", {}).get("zone", ""))


static func _zone_business(m: GameModel, zid: String) -> String:
	return m.data.zone_by_id[zid]["business"]


static func _line(m: GameModel, kind: String, zid: String) -> String:
	var lines: Array = cfg(m).get("lines", {}).get(kind, ["{p}"])
	return (lines[m.rng.randi() % lines.size()] as String).replace("{p}", m.data.zone_by_id[zid]["name"])


## Lanza una compra hostil contra una provincia tuya no tomada.
static func attack(m: GameModel, forced_zone := "") -> Dictionary:
	var options := []
	for z in m.data.zones:
		if ConquestSystem.is_conquered(m, z["id"]) and not is_taken(m, z["id"]) and m.biz[z["business"]]["owned"]:
			options.append(z["id"])
	if forced_zone != "":
		options = [forced_zone]
	if options.is_empty():
		return {}
	var zid: String = options[m.rng.randi() % options.size()]
	var bid := _zone_business(m, zid)
	m.holding["attack"] = {"zone": zid, "remaining": float(cfg(m).get("attack_seconds", 300))}
	EventSystem.start(m, "story_opa", bid)
	m.notify.emit(_line(m, "attack", zid), "bad")
	m.celebrate.emit("holding", {"phase": "attack", "zone": zid})
	m.world_changed.emit()
	return m.holding["attack"]


## Pulseada ganada en la interfaz (HoldingModal): defensa gratis.
static func win_pulse(m: GameModel) -> Dictionary:
	if not attacking(m):
		return GameModel.fail("No hay ninguna compra hostil en curso.")
	m._count("holding_pulses", 1)
	_defended(m)
	return GameModel.ok()


static func _cost(m: GameModel, key: String) -> int:
	return maxi(1000, Economy.to_int_ceil(m.earning_rate() * float(cfg(m).get(key, 150))))


static func defend_cost(m: GameModel) -> int:
	return _cost(m, "defend_cost_seconds")


static func recover_cost(m: GameModel) -> int:
	return _cost(m, "recover_cost_seconds")


static func final_cost(m: GameModel) -> int:
	return _cost(m, "final_cost_seconds")


## Contraoferta: pagás y la compra hostil fracasa.
static func defend(m: GameModel) -> Dictionary:
	if not attacking(m):
		return GameModel.fail("No hay ninguna compra hostil en curso.")
	var price := defend_cost(m)
	if not m.economy.spend(price, "holding"):
		return GameModel.fail("No te alcanza (%s)." % Fmt.cost(price))
	_defended(m)
	return GameModel.ok()


static func _defended(m: GameModel) -> void:
	var zid := attack_zone(m)
	m.holding["attack"] = {}
	m.holding["health"] = maxi(0, health(m) - 1)
	m.holding["defended"] = int(m.holding.get("defended", 0)) + 1
	m._count("holding_defenses", 1)
	EventSystem.end(m, "story_opa", _zone_business(m, zid))
	m.notify.emit(_line(m, "defend", zid), "good")
	m.celebrate.emit("holding", {"phase": "defended", "zone": zid})
	if health(m) <= 0:
		m.notify.emit("¡El %s está contra las cuerdas! Llamá a la asamblea final." % cfg(m)["name"], "reward")
	m.world_changed.emit()
	m.progress_changed.emit()


static func _lost(m: GameModel) -> void:
	var zid := attack_zone(m)
	m.holding["attack"] = {}
	m.holding["taken"][zid] = true
	m.holding["lost"] = int(m.holding.get("lost", 0)) + 1
	EventSystem.end(m, "story_opa", _zone_business(m, zid))
	m.invalidate()
	m.notify.emit(_line(m, "lost", zid), "bad")
	m.add_milestone("El %s tomó %s." % [cfg(m)["name"], m.data.zone_by_id[zid]["name"]])
	m.world_changed.emit()
	m.businesses_changed.emit()


static func is_taken(m: GameModel, zid: String) -> bool:
	return bool(m.holding.get("taken", {}).get(zid, false))


static func taken_zones(m: GameModel) -> Array:
	return (m.holding.get("taken", {}) as Dictionary).keys()


static func recover(m: GameModel, zid: String) -> Dictionary:
	if not is_taken(m, zid):
		return GameModel.fail("Esa provincia no está tomada.")
	var price := recover_cost(m)
	if not m.economy.spend(price, "holding"):
		return GameModel.fail("No te alcanza (%s)." % Fmt.cost(price))
	m.holding["taken"].erase(zid)
	m.invalidate()
	m.notify.emit("¡Recuperaste %s!" % m.data.zone_by_id[zid]["name"], "good")
	m.world_changed.emit()
	m.businesses_changed.emit()
	return GameModel.ok()


## Multiplicador de ingresos del negocio (si su provincia está tomada).
static func income_mult(m: GameModel, bid: String) -> float:
	if m.holding.get("taken", {}).is_empty():
		return 1.0
	return float(cfg(m).get("taken_mult", 0.6)) if is_taken(m, m.data.zone_for_business(bid)) else 1.0


static func final_ready(m: GameModel) -> bool:
	return active(m) and bool(m.holding.get("started", false)) and health(m) <= 0


## Asamblea final: con la resistencia en 0, pagás y el Holding cae.
static func final_assembly(m: GameModel) -> Dictionary:
	if not final_ready(m):
		return GameModel.fail("El Holding todavía resiste.")
	if not taken_zones(m).is_empty():
		return GameModel.fail("Primero recuperá tus provincias tomadas.")
	var price := final_cost(m)
	if not m.economy.spend(price, "holding"):
		return GameModel.fail("No te alcanza (%s)." % Fmt.cost(price))
	var rw: Dictionary = cfg(m).get("reward", {})
	m.holding["defeated"] = true
	m._count("holding_defeats", 1)
	var pts := int(rw.get("prestige_points", 0))
	if pts > 0:
		m.prestige["points"] = int(m.prestige["points"]) + pts
		m.invalidate()
	if rw.has("badge"):
		Badges.grant(m, str(rw["badge"]))
	m.add_milestone("Venciste al %s. ¡Sos Coronado de Gloria!" % cfg(m)["name"])
	m.notify.emit("¡Venciste al %s! +%d puntos de prestigio." % [cfg(m)["name"], pts], "reward")
	m.celebrate.emit("holding", {"phase": "defeated"})
	Engagement.grant_chest(m, "Premio por vencer al %s." % cfg(m)["name"], int(rw.get("chests", 3)))
	m.world_changed.emit()
	m.profile_changed.emit()
	m.progress_changed.emit()
	return GameModel.ok()


static func sanitize(m: GameModel, src: Variant) -> Dictionary:
	var out := default_state(m)
	if not src is Dictionary:
		return out
	out["started"] = bool(src.get("started", false))
	out["defeated"] = bool(src.get("defeated", false))
	out["health"] = clampi(int(src.get("health", 0)), 0, int(cfg(m).get("max_health", 13)))
	out["max"] = clampi(int(src.get("max", out["health"])), 0, int(cfg(m).get("max_health", 13)))
	out["next_in"] = maxf(0.0, float(src.get("next_in", 0.0)))
	out["defended"] = maxi(0, int(src.get("defended", 0)))
	out["lost"] = maxi(0, int(src.get("lost", 0)))
	if src.get("taken") is Dictionary:
		for zid in src["taken"]:
			if m.data.zone_by_id.has(zid):
				out["taken"][zid] = true
	var atk = src.get("attack")
	if atk is Dictionary and m.data.zone_by_id.has(atk.get("zone", "")):
		out["attack"] = {"zone": str(atk["zone"]), "remaining": maxf(0.0, float(atk.get("remaining", 0.0)))}
	return out

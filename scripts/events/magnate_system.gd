class_name MagnateSystem
extends RefCounted
## 15.4 Magnates regionales (data/magnates.json).
##
## Cada región tiene un dueño de sus empresas rivales, con nombre, apodo y
## retrato: Clotilde «La Dama del Azúcar» Aráoz en el NOA, Atilio «El Colorado»
## Kunz en el NEA, Valentina «La Condesa» Bressan en Cuyo, Graciela «La
## Tormenta» Lofredo en la Patagonia, Facundo «El Toro» Irigoyen en la Pampa e
## Ignacio «El Lobo» Varela (Holding del Plata) en el Centro.
## - Mientras peleás una provincia, su magnate te hace jugadas cada tanto
##   (dilemas de data/magnates.json → moves, vía DilemmaSystem.spawn_move).
## - La última provincia de la región es la del jefe: al abrirla aparece el
##   magnate a provocarte; al conquistarla cae (cofre) y, salvo Varela, le
##   vende sus empresas al Holding del Plata. Así el rival final se ve crecer.
## Estado: m.story["move_in"] (cuenta regresiva de la próxima jugada) y
## m.rivals[rid]["intro"] (el jefe ya se presentó en esta partida).


static func cfg(m: GameModel) -> Dictionary:
	return m.data.magnates_cfg


static func for_zone(m: GameModel, zid: String) -> Dictionary:
	var z: Dictionary = m.data.zone_by_id.get(zid, {})
	return m.data.magnate_of_region.get(z.get("region", ""), {})


static func for_rival(m: GameModel, rid: String) -> Dictionary:
	return m.data.magnate_by_id.get(str(m.data.rival_by_id.get(rid, {}).get("magnate", "")), {})


## "Ignacio «El Lobo» Varela": el apodo entre el nombre y el apellido.
static func full_name(mg: Dictionary) -> String:
	var parts := str(mg.get("name", "")).split(" ", false, 1)
	if str(mg.get("nickname", "")) == "" or parts.size() < 2:
		return str(mg.get("name", ""))
	return "%s «%s» %s" % [parts[0], mg["nickname"], parts[1]]


static func is_boss_zone(m: GameModel, zid: String) -> bool:
	return for_zone(m, zid).get("boss_zone", "") == zid


static func defeated(m: GameModel, mid: String) -> bool:
	var mg: Dictionary = m.data.magnate_by_id.get(mid, {})
	return not mg.is_empty() and ConquestSystem.is_conquered(m, mg["boss_zone"])


## Frase del magnate (fija por día y por motivo, para que no cambie a cada rato).
static func quote(m: GameModel, mg: Dictionary, salt := "") -> String:
	var qs: Array = mg.get("quotes", [])
	if qs.is_empty():
		return ""
	return qs[abs(hash("%s-%s-%d" % [mg["id"], salt, ProgressionSystem.day_index(m)])) % qs.size()]


static func advance(m: GameModel, dt: float) -> void:
	if m.data.magnates.is_empty():
		return
	_check_intros(m)
	if not bool(m.tutorial.get("done", false)):
		return
	m.story["move_in"] = float(m.story.get("move_in", float(cfg(m).get("first_move_delay", 200)))) - dt
	if m.story["move_in"] > 0.0:
		return
	m.story["move_in"] = m.rng.randf_range(float(cfg(m).get("move_interval_min", 300)), float(cfg(m).get("move_interval_max", 540)))
	if not DilemmaSystem.pending(m).is_empty():
		return  # hay otra conversación abierta: esta jugada se pierde
	make_move(m)


## Jugada del magnate de la provincia que estás peleando.
static func make_move(m: GameModel, forced_move := "", forced_zone := "") -> Dictionary:
	var zid := forced_zone if forced_zone != "" else DilemmaSystem.contested_zone(m)
	if zid == "" or m.data.magnate_moves.is_empty():
		return {}
	var mg := for_zone(m, zid)
	if mg.is_empty():
		return {}
	var mv: Dictionary = m.data.magnate_move_by_id.get(forced_move, {})
	if mv.is_empty():
		var pool: Array = m.data.magnate_moves.filter(func(x: Dictionary) -> bool: return x["id"] != str(m.story.get("last_move", "")))
		mv = pool[m.rng.randi() % pool.size()]
	m.story["last_move"] = mv["id"]
	var z: Dictionary = m.data.zone_by_id[zid]
	var params := {"zone": zid, "business": z["business"], "rival": z.get("rival", ""), "magnate": mg["id"],
		"q": quote(m, mg, mv["id"])}
	return DilemmaSystem.spawn_move(m, mv, params)


## Texto de una jugada con sus datos ({m}, {n}, {g}, {r}, {p}, {q}).
static func fmt(m: GameModel, text: String, params: Dictionary) -> String:
	if params.is_empty():
		return text
	var mg: Dictionary = m.data.magnate_by_id.get(str(params.get("magnate", "")), {})
	var r: Dictionary = m.data.rival_by_id.get(str(params.get("rival", "")), {})
	var z: Dictionary = m.data.zone_by_id.get(str(params.get("zone", "")), {})
	return text.replace("{m}", full_name(mg)).replace("{n}", str(mg.get("nickname", mg.get("name", "")))) \
		.replace("{g}", str(mg.get("group", ""))).replace("{r}", str(r.get("name", "el rival"))) \
		.replace("{p}", str(z.get("name", ""))).replace("{q}", str(params.get("q", "")))


## Al abrir la provincia del jefe, el magnate se presenta (una vez por partida).
static func _check_intros(m: GameModel) -> void:
	for mg in m.data.magnates:
		var zid: String = mg["boss_zone"]
		if not m.zones.has(zid) or ConquestSystem.is_conquered(m, zid):
			continue
		var rid: String = m.data.zone_by_id[zid].get("rival", "")
		if not m.rivals.has(rid) or m.rivals[rid].get("intro", false):
			continue
		m.rivals[rid]["intro"] = true
		m.add_milestone("%s te espera en %s." % [full_name(mg), m.data.zone_by_id[zid]["name"]])
		m.notify.emit("%s: %s" % [mg.get("nickname", mg["name"]), mg.get("intro", "")], "bad")
		m.celebrate.emit("magnate", {"phase": "intro", "id": mg["id"]})


## Lo llama ConquestSystem.conquer: si era la provincia del jefe, cae el magnate.
static func on_conquer(m: GameModel, zid: String) -> void:
	if not is_boss_zone(m, zid):
		return
	var mg := for_zone(m, zid)
	m._count("magnates_defeated", 1)
	m.add_milestone("Venciste a %s (%s)." % [full_name(mg), mg["group"]])
	m.notify.emit("¡Venciste a %s! %s" % [mg.get("nickname", mg["name"]), mg.get("defeat", "")], "reward")
	Engagement.grant_chest(m, "Premio por vencer a %s." % mg.get("nickname", mg["name"]))
	if mg["id"] != "varela" and m.data.magnate_by_id.has("varela"):
		var lobo: Dictionary = m.data.magnate_by_id["varela"]
		m.add_milestone("%s le vendió %s al %s." % [mg["name"], mg["group"], lobo["group"]])
	m.celebrate.emit("magnate", {"phase": "defeat", "id": mg["id"]})


## 15.4: quién puede pasar a mirar tu negocio (sólo visual, BusinessScene):
## el jefe de su región si todavía no lo venciste; si no, El Lobo (hasta que
## caiga el Holding). "" = nadie.
static func visitor_for(m: GameModel, bid: String) -> String:
	if m.data.magnates.is_empty() or not m.biz.has(bid):
		return ""
	var mg := for_zone(m, m.data.zone_for_business(bid))
	if not mg.is_empty() and not defeated(m, mg["id"]):
		return mg["id"]
	if m.data.magnate_by_id.has("varela") and not bool(m.holding.get("defeated", false)):
		return "varela"
	return ""


## Magnates vencidos en esta partida.
static func defeated_count(m: GameModel) -> int:
	var n := 0
	for mg in m.data.magnates:
		if defeated(m, mg["id"]):
			n += 1
	return n

class_name ChainSystem
extends RefCounted
## 15.4 Cadenas productivas (data/chains.json).
##
## Una cadena junta 2 a 4 negocios de distintas provincias (el algodón de
## Santiago y Formosa se desmota en Chaco). Tiene 3 contratos en orden; para
## firmar el siguiente, TODOS los negocios de la cadena tienen que estar
## abiertos y en el nivel mínimo de ese contrato. Firmar cuesta segundos de la
## ganancia sumada de esos negocios, así el precio acompaña el progreso.
##
## Efecto: +bonus a los ingresos de cada negocio de la cadena por contrato
## firmado; un negocio en varias cadenas suma los bonus (1 + suma).
## Estado: m.chains = {chain_id: contratos firmados (0..3)}. Se reinicia con el
## prestigio; la ventaja "Red logística" abarata los contratos.


static func cfg(m: GameModel) -> Dictionary:
	return m.data.chains_cfg


static func levels(m: GameModel) -> Array:
	return cfg(m).get("levels", [])


static func level(m: GameModel, cid: String) -> int:
	return int(m.chains.get(cid, 0))


static func max_level(m: GameModel) -> int:
	return levels(m).size()


static func chains_of(m: GameModel, bid: String) -> Array:
	return m.data.chains.filter(func(c: Dictionary) -> bool: return (c["members"] as Array).has(bid))


## Bonus acumulado de una cadena con `lvl` contratos firmados.
static func bonus_at(m: GameModel, lvl: int) -> float:
	var total := 0.0
	var ls := levels(m)
	for i in mini(lvl, ls.size()):
		total += float(ls[i]["bonus"])
	return total


## Multiplicador de ingresos de un negocio por sus cadenas.
static func income_mult(m: GameModel, bid: String) -> float:
	if m.chains.is_empty():
		return 1.0
	var extra := 0.0
	for c in chains_of(m, bid):
		extra += bonus_at(m, level(m, c["id"]))
	return 1.0 + extra


## Cuántos negocios de la cadena ya cumplen el nivel del próximo contrato.
static func members_ready(m: GameModel, cid: String) -> int:
	var c: Dictionary = m.data.chain_by_id[cid]
	var lvl := level(m, cid)
	if lvl >= max_level(m):
		return (c["members"] as Array).size()
	var need := int(levels(m)[lvl]["min_level"])
	var n := 0
	for bid in c["members"]:
		if m.biz[bid]["owned"] and int(m.biz[bid]["level"]) >= need:
			n += 1
	return n


static func cost(m: GameModel, cid: String) -> int:
	var lvl := level(m, cid)
	if lvl >= max_level(m):
		return 0
	var c: Dictionary = m.data.chain_by_id[cid]
	var base := 0.0
	for bid in c["members"]:
		if m.biz[bid]["owned"]:
			base += maxf(0.0, float(m.derive(bid)["profit_sec"]))
	var secs := float(levels(m)[lvl]["cost_seconds"])
	var disc := 1.0
	if m.data.perk_by_id.has("logistica"):
		disc = maxf(0.3, 1.0 - float(m.data.perk_by_id["logistica"]["effects"]["chain_cost"]) * m.perk_level("logistica"))
	return maxi(int(cfg(m).get("min_cost", 500)), Economy.to_int_ceil(base * secs * disc))


## {ok, msg}: si se puede firmar el próximo contrato (sin mirar la plata).
static func status(m: GameModel, cid: String) -> Dictionary:
	if not m.data.chain_by_id.has(cid):
		return GameModel.fail("Cadena desconocida.")
	var lvl := level(m, cid)
	if lvl >= max_level(m):
		return GameModel.fail("La cadena ya tiene todos sus contratos.")
	var c: Dictionary = m.data.chain_by_id[cid]
	var need := int(levels(m)[lvl]["min_level"])
	for bid in c["members"]:
		var bname: String = m.data.business_by_id[bid]["name"]
		if not m.biz[bid]["owned"]:
			return GameModel.fail("Falta abrir %s." % bname)
		if int(m.biz[bid]["level"]) < need:
			return GameModel.fail("%s tiene que llegar al nivel %d." % [bname, need])
	return GameModel.ok()


static func sign(m: GameModel, cid: String) -> Dictionary:
	var st := status(m, cid)
	if not st["ok"]:
		return st
	var price := cost(m, cid)
	if not m.economy.spend(price, "cadenas"):
		return GameModel.fail("No te alcanza (%s)." % Fmt.cost(price))
	var lvl := level(m, cid) + 1
	m.chains[cid] = lvl
	var c: Dictionary = m.data.chain_by_id[cid]
	var lname: String = levels(m)[lvl - 1]["name"]
	m._count("chain_contracts", 1)
	m.invalidate()
	m.add_milestone("Firmaste %s en la cadena %s." % [lname.to_lower(), c["name"]])
	m.notify.emit("¡%s firmado! %s: +%d %% en sus negocios." % [lname, c["name"], int(round(bonus_at(m, lvl) * 100))], "reward")
	m.celebrate.emit("chain", {"chain": cid, "level": lvl})
	if lvl >= max_level(m):
		Engagement.grant_chest(m, "Premio por completar la cadena %s." % c["name"])
	m.businesses_changed.emit()
	m.progress_changed.emit()
	return GameModel.ok()


## Cadenas con un contrato listo para firmar (y que se puede pagar).
static func signable(m: GameModel) -> Array:
	var out := []
	for c in m.data.chains:
		if status(m, c["id"])["ok"] and m.economy.can_afford(cost(m, c["id"])):
			out.append(c["id"])
	return out


## Contratos firmados en total (métrica "chain_levels").
static func total_levels(m: GameModel) -> int:
	var n := 0
	for cid in m.chains:
		n += int(m.chains[cid])
	return n


static func complete_count(m: GameModel) -> int:
	var n := 0
	for cid in m.chains:
		if int(m.chains[cid]) >= max_level(m):
			n += 1
	return n


static func sanitize(m: GameModel, src: Variant) -> Dictionary:
	var out := {}
	if src is Dictionary:
		for cid in src:
			if m.data.chain_by_id.has(cid):
				out[cid] = clampi(int(src[cid]), 0, max_level(m))
	return out

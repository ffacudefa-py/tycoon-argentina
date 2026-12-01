class_name PrestigeSystem
extends RefCounted
## "Fundar un nuevo grupo empresarial": vendés todo a cambio de puntos de
## prestigio permanentes. Siempre opcional y siempre con confirmación (la UI
## muestra qué se pierde y qué se conserva antes de llamar a perform()).
##
## 15.4: los puntos salen de lo CONQUISTADO en la partida (provincias, regiones
## completas y toda la Argentina; ver progression.json → prestige), no de la
## plata ganada. Con la fórmula vieja (2·√(ganancias/4e9)) llegar a CABA daba
## miles de puntos y se compraban todas las ventajas en el primer reinicio;
## ahora una conquista completa da 60 y las ventajas cuestan 300 en total.
##
## Se pierde: dinero, negocios, niveles, mejoras, mercadería, empleados,
##            provincias, cadenas, eventos activos, turbos y la etapa.
## Se conserva: puntos y ventajas de prestigio, logros, insignias, avatares,
##            nombre, historia con los personajes, estadísticas históricas,
##            misiones cumplidas, recompensa diaria, configuración y tutorial.


static func cfg(m: GameModel) -> Dictionary:
	return m.data.prestige_cfg


static func unlocked(m: GameModel) -> bool:
	return m.stage >= int(cfg(m)["min_stage"]) or int(m.prestige.get("count", 0)) > 0


## Detalle de los puntos que da la partida actual: [{label, points}].
static func breakdown(m: GameModel) -> Array:
	var c := cfg(m)
	var per: Dictionary = c.get("province_points", {})
	var out := []
	var total_regions := 0
	for r in m.data.regions:
		var n := ConquestSystem.conquered_in_region(m, r["id"])
		if n <= 0:
			continue
		var pts := n * int(per.get(r["id"], 1))
		var label := "%s: %d provincia%s" % [r["name"], n, "" if n == 1 else "s"]
		if ConquestSystem.region_complete(m, r["id"]):
			pts += int(c.get("region_complete_points", 0))
			label += " + región"
			total_regions += 1
		out.append({"label": label, "points": pts})
	if total_regions >= m.data.regions.size() and m.data.regions.size() > 0:
		out.append({"label": "¡Toda la Argentina!", "points": int(c.get("argentina_points", 0))})
	return out


## Puntos de una conquista completa (para mostrar "x de y").
static func max_run_points(m: GameModel) -> int:
	var c := cfg(m)
	var per: Dictionary = c.get("province_points", {})
	var total := int(c.get("argentina_points", 0))
	for r in m.data.regions:
		total += m.data.zones_in_region(r["id"]).size() * int(per.get(r["id"], 1)) + int(c.get("region_complete_points", 0))
	return total


static func pending_points(m: GameModel) -> int:
	if m.stage < int(cfg(m)["min_stage"]):
		return 0
	var total := 0
	for it in breakdown(m):
		total += int(it["points"])
	return total


static func available_points(m: GameModel) -> int:
	return int(m.prestige["points"]) - int(m.prestige["spent"])


## +% de ingresos que dan `pts` puntos (ganados, gastados o no).
static func bonus_for(m: GameModel, pts: int) -> int:
	return int(round(pts * float(cfg(m)["bonus_per_point"]) * 100))


## 15.4: aviso violeta al llegar a la última provincia (CABA). Se apaga solo al
## fundar el grupo (la partida nueva arranca sin esa provincia).
static func should_suggest(m: GameModel) -> bool:
	var zid := str(cfg(m).get("suggest_zone", ""))
	return zid != "" and m.zones.has(zid) and pending_points(m) > 0


static func perform(m: GameModel) -> Dictionary:
	var gain := pending_points(m)
	if gain <= 0:
		return GameModel.fail("Todavía no ganarías puntos de prestigio.")
	m.prestige["points"] = int(m.prestige["points"]) + gain
	m.prestige["count"] = int(m.prestige.get("count", 0)) + 1
	var company: String = m.profile["company"]
	m._reset_run()
	# Las diarias de ganancias usan el histórico, así que siguen bien.
	m.add_milestone("Fundaste un nuevo grupo empresarial (+%d puntos de prestigio)." % gain)
	m.notify.emit("¡Nuevo grupo empresarial! +%d puntos de prestigio." % gain, "reward")
	m.celebrate.emit("prestige", {"points": gain})
	m.profile["company"] = company
	m.businesses_changed.emit()
	m.world_changed.emit()
	m.update_progress()
	return GameModel.ok()


static func perk_cost(m: GameModel, pid: String) -> int:
	var p: Dictionary = m.data.perk_by_id[pid]
	return int(p["cost"]) * (m.perk_level(pid) + 1)


static func buy_perk(m: GameModel, pid: String) -> Dictionary:
	if not m.data.perk_by_id.has(pid):
		return GameModel.fail("Ventaja desconocida.")
	var p: Dictionary = m.data.perk_by_id[pid]
	var lvl := m.perk_level(pid)
	if lvl >= int(p["max_level"]):
		return GameModel.fail("Ya está al máximo.")
	var cost := perk_cost(m, pid)
	if available_points(m) < cost:
		return GameModel.fail("Te faltan puntos de prestigio.")
	m.prestige["spent"] = int(m.prestige["spent"]) + cost
	m.prestige["perks"][pid] = lvl + 1
	m.invalidate()
	m.celebrate.emit("upgrade", {"perk": pid})
	m.notify.emit("%s nivel %d" % [p["name"], lvl + 1], "good")
	m.progress_changed.emit()
	return GameModel.ok()


## Puntos que cuesta llevar todas las ventajas al máximo.
static func total_perk_cost(m: GameModel) -> int:
	var total := 0
	for p in cfg(m)["perks"]:
		var mx := int(p["max_level"])
		total += int(p["cost"]) * mx * (mx + 1) / 2
	return total


## Ventajas que se pueden comprar ahora (para el aviso en la pestaña).
static func affordable_perks(m: GameModel) -> int:
	var n := 0
	for p in cfg(m)["perks"]:
		if m.perk_level(p["id"]) < int(p["max_level"]) and available_points(m) >= perk_cost(m, p["id"]):
			n += 1
	return n

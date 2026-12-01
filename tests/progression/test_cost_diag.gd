extends TestCase
## Diagnóstico de costos (sólo a pedido: COST_DIAG=1). Para cada provincia nueva,
## con las anteriores al máximo (nivel 100 + todas las mejoras) y conquistadas,
## mide cuántos segundos de la ganancia total cuesta el negocio nuevo: abrirlo,
## llevarlo a nivel 25 / 100 y comprarle todas las mejoras. Si esos números
## caen a casi nada, todo "se vuelve barato" (el jugador compra sin pensar).
## CHAINS=1 suma las cadenas completas; PRESTIGE_PTS=n, puntos de prestigio.


func _max_out(m: GameModel, bid: String) -> void:
	m.biz[bid]["level"] = int(data().business_by_id[bid]["max_level"])
	for u in data().upgrades:
		m.biz[bid]["upgrades"][u["id"]] = int(u["max_level"])


func _total_upgrades(m: GameModel, bid: String) -> float:
	var total := 0.0
	var saved: Dictionary = m.biz[bid]["upgrades"].duplicate()
	for u in data().upgrades:
		m.biz[bid]["upgrades"][u["id"]] = 0
		for lv in int(u["max_level"]):
			total += float(m.upgrade_cost(bid, u["id"]))
			m.biz[bid]["upgrades"][u["id"]] = lv + 1
	m.biz[bid]["upgrades"] = saved
	return total


func test_diagnostico_costos() -> void:
	if OS.get_environment("COST_DIAG") == "":
		print("    (salteada: COST_DIAG=1 para correrla)")
		return
	var chains := OS.get_environment("CHAINS") != ""
	var prestige_pts := int(OS.get_environment("PRESTIGE_PTS")) if OS.get_environment("PRESTIGE_PTS") != "" else 0
	print("    %-22s %10s %8s %8s %8s %8s" % ["negocio nuevo", "ingreso/s", "abrir", "nv25", "nv100", "mejoras"])
	var list := data().businesses
	for k in range(1, list.size()):
		var m := make_model(1, false)
		m.prestige["points"] = prestige_pts
		for i in k:
			var bid: String = list[i]["id"]
			m._own_business(bid, 1.0)
			_max_out(m, bid)
			ConquestSystem.conquer(m, m.data.zone_for_business(bid))
		if chains:
			for c in m.data.chains:
				var ok := true
				for b in c["members"]:
					if not m.biz[b]["owned"]:
						ok = false
				if ok:
					m.chains[c["id"]] = ChainSystem.max_level(m)
		m.invalidate()
		var income := 0.0
		for i in k:
			income += float(m.derive(list[i]["id"])["profit_sec"])
		var nb: String = list[k]["id"]
		var open_cost := float(list[k]["unlock"].get("cost", 0)) * m.income_rate()
		m._own_business(nb, 1.0)
		var l25 := float(m.level_cost(nb, 24))
		var l100 := float(m.level_cost(nb, 99))
		var ups := _total_upgrades(m, nb)
		print("    %-22s %10s %8s %8s %8s %8s" % [str(list[k]["name"]).left(22), Fmt.per_sec(income),
			Fmt.duration(open_cost / income), Fmt.duration(l25 / income), Fmt.duration(l100 / income), Fmt.duration(ups / income)])


## CALIBRATE=1: propone level_cost_base, level_cost_growth, unlock.cost y
## upgrade_cost_base por negocio (desde el 2.º) para que, con los anteriores al
## máximo, abrir cueste OPEN, el nivel 25 cueste L25 y el 100 siga costando lo
## de hoy (no cambia el ritmo de conquista); las mejoras suman UP × nivel 100.
## Imprime una línea CALIB {json} por negocio.
func test_calibrar_costos() -> void:
	if OS.get_environment("CALIBRATE") == "":
		return
	var list := data().businesses
	for k in range(1, list.size()):
		var m := make_model(1, false)
		for i in k:
			var bid: String = list[i]["id"]
			m._own_business(bid, 1.0)
			_max_out(m, bid)
			ConquestSystem.conquer(m, m.data.zone_for_business(bid))
		m.invalidate()
		# Ingreso realista al abrir k: las provincias viejas al máximo y la recién
		# conquistada (k-1) con lo justo para ganar su mercado.
		var income := 0.0
		for i in k - 1:
			income += float(m.derive(list[i]["id"])["profit_sec"])
		income += ConquestSystem.market_needed(m, m.data.zone_for_business(list[k - 1]["id"]))
		var nb: String = list[k]["id"]
		m._own_business(nb, 1.0)
		var t := float(k - 1) / float(list.size() - 2)
		# Curva que arranca suave (el NOA sigue ágil) y sube hacia el final.
		var open_s := 45.0 + (360.0 - 45.0) * pow(t, 1.3)
		var l25_s := 30.0 + (480.0 - 30.0) * pow(t, 1.3)
		var l100 := float(m.level_cost(nb, 99))
		var l25 := l25_s * income
		l100 = maxf(l100, l25 * 6.0)
		var r := l100 / l25
		var lo := 1.0005
		var hi := 1.3
		for it in 80:
			var g := (lo + hi) / 2.0
			if (pow(g, 99) - 1.0) / (pow(g, 24) - 1.0) > r:
				hi = g
			else:
				lo = g
		var gg := (lo + hi) / 2.0
		var base := l25 * (gg - 1.0) / (pow(gg, 24) - 1.0)
		var ups_now := _total_upgrades(m, nb)
		var up_base := float(list[k]["level_cost_base"]) * (lerpf(0.7, 1.2, t) * l100) / maxf(1.0, ups_now)
		var out := {"id": nb, "level_cost_base": snappedf(base, 0.001) if base < 1000 else roundf(base),
			"level_cost_growth": snappedf(gg, 0.0001), "unlock_cost": roundf(open_s * income / m.income_rate()),
			"old_unlock": list[k]["unlock"].get("cost", 0), "income": roundf(income),
			"upgrade_cost_base": snappedf(up_base, 0.001) if up_base < 1000 else roundf(up_base)}
		print("CALIB " + JSON.stringify(out))

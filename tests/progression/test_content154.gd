extends TestCase
## 15.4: prestigio por conquista, cadenas productivas, decisiones con
## personajes y el Holding del Plata (rival final).


func _all(m: GameModel) -> void:
	conquer_first(m, m.data.businesses.size())


# ------------------------------------------------------------------ prestigio

func test_prestige_points_by_conquest() -> void:
	var m := make_model()
	conquer_first(m, 11)
	eq(PrestigeSystem.pending_points(m), 0, "antes de la etapa 4 no da puntos")
	conquer_first(m, 14)   # NOA + NEA + Cuyo
	# NOA 6×1 + NEA 5×1 + Cuyo 3×2 + 3 regiones × 2
	eq(PrestigeSystem.pending_points(m), 6 + 5 + 6 + 6, "puntos por provincias y regiones")
	m.economy.earn(900_000_000_000_000, "test")
	eq(PrestigeSystem.pending_points(m), 23, "la plata ganada no cambia los puntos")


func test_prestige_full_run_is_far_from_all_perks() -> void:
	var m := make_model()
	_all(m)
	var full := PrestigeSystem.pending_points(m)
	eq(full, PrestigeSystem.max_run_points(m), "conquista completa = máximo")
	eq(full, 60)
	check(full * 4 < PrestigeSystem.total_perk_cost(m), "hacen falta 5+ grupos para todas las ventajas (%d de %d)" % [full, PrestigeSystem.total_perk_cost(m)])


func test_prestige_suggest_at_caba() -> void:
	var m := make_model()
	conquer_first(m, m.data.businesses.size() - 1)
	check(not PrestigeSystem.should_suggest(m), "sin CABA no hay aviso")
	m._own_business("panaderia", 1.0)
	check(PrestigeSystem.should_suggest(m), "al abrir CABA aparece el aviso violeta")
	check(PrestigeSystem.perform(m)["ok"], "funda el grupo")
	check(not PrestigeSystem.should_suggest(m), "el grupo nuevo arranca sin aviso")


func test_old_prestige_is_reset_on_load() -> void:
	var m := make_model()
	var d := m.to_dict()
	d["prestige"] = {"points": 3000, "spent": 258, "count": 2, "perks": {"inversores": 10, "franquicia": 2}}
	var m2 := make_model()
	m2.from_dict(d)
	eq(int(m2.prestige["points"]), 0, "puntos a cero")
	eq(m2.perk_level("inversores"), 0, "ventajas a cero")
	eq(int(m2.prestige["count"]), 2, "conserva los grupos fundados")
	check(m2.prestige.get("reset_notice", false), "queda el aviso")
	m2.prestige["points"] = 40
	var m3 := make_model()
	m3.from_dict(m2.to_dict())
	eq(int(m3.prestige["points"]), 40, "una partida 15.4 se carga tal cual")


# ------------------------------------------------------------------- cadenas

func test_chain_contract_flow() -> void:
	var m := make_model()
	conquer_first(m, 6)
	var cid := "empanada_nortena"
	check(not ChainSystem.status(m, cid)["ok"], "nivel bajo: no se puede firmar")
	for bid in m.data.chain_by_id[cid]["members"]:
		m.biz[bid]["level"] = 25
	m.invalidate()
	check(ChainSystem.status(m, cid)["ok"], "todos en nivel 25")
	var before := float(m.derive("citricola")["revenue_sec"])
	m.economy.earn(ChainSystem.cost(m, cid) + 10, "test")
	check(ChainSystem.sign(m, cid)["ok"], "firma el acuerdo")
	eq(ChainSystem.level(m, cid), 1)
	near(float(m.derive("citricola")["revenue_sec"]), before * 1.15, before * 0.01, "+15 % en las ventas de sus negocios")
	check(not ChainSystem.status(m, cid)["ok"], "el contrato pide nivel 50")
	m._reset_run()
	eq(ChainSystem.level(m, cid), 0, "se pierden con el grupo nuevo")


func test_chain_save_roundtrip() -> void:
	var m := make_model()
	m.chains = {"oro_verde": 2, "inexistente": 3}
	var m2 := make_model()
	m2.from_dict(m.to_dict())
	eq(ChainSystem.level(m2, "oro_verde"), 2)
	check(not m2.chains.has("inexistente"), "descarta cadenas que no existen")


# ---------------------------------------------------------------- decisiones

func test_dilemma_spawns_and_chain_of_flags() -> void:
	var m := make_model()
	m.tutorial["done"] = true
	conquer_first(m, 3)
	m.economy.earn(1_000_000, "test")
	var d := DilemmaSystem.spawn(m, "ramon_prestamo")
	eq(d["id"], "ramon_prestamo")
	var money := m.economy.money
	check(DilemmaSystem.choose(m, 0)["ok"], "presta la plata")
	check(m.economy.money < money, "cobra el préstamo")
	check(DilemmaSystem.has_flag(m, "ramon_ayudado"), "queda la marca")
	var ids := DilemmaSystem.eligible(m).map(func(x: Dictionary) -> String: return x["id"])
	check(not ids.has("ramon_prestamo"), "once: no se repite")
	m.stage = 2
	ids = DilemmaSystem.eligible(m).map(func(x: Dictionary) -> String: return x["id"])
	check(ids.has("ramon_cosecha"), "la continuación queda habilitada")
	check(not ids.has("ramon_radio"), "la otra rama no")


func test_dilemma_expires_with_default() -> void:
	var m := make_model()
	m.tutorial["done"] = true
	conquer_first(m, 3)
	DilemmaSystem.spawn(m, "lola_nota")
	run(m, float(m.data.dilemmas_cfg["expire_seconds"]) + 1.0)
	check(DilemmaSystem.pending(m).is_empty(), "venció")
	eq(int(m.story["seen"].get("lola_nota", 0)), 1, "contó como respondido (opción por defecto)")


func test_dilemma_story_event_and_cost_guard() -> void:
	var m := make_model()
	conquer_first(m, 3)
	m.economy.money = 0
	DilemmaSystem.spawn(m, "marta_fiesta")
	check(not DilemmaSystem.choose(m, 0)["ok"], "sin plata no se puede auspiciar")
	m.economy.earn(10_000_000, "test")
	check(DilemmaSystem.choose(m, 0)["ok"], "auspicia")
	var found := false
	for inst in m.events["active"]:
		if inst["id"] == "story_fiesta":
			found = true
	check(found, "arranca el evento de historia")
	check(EventSystem.modifiers_for(m, B0)["revenue"] > 1.2, "todos los negocios venden más")
	check(EventSystem.eligible(m).all(func(e: Dictionary) -> bool: return not e.get("story", false)), "los de historia nunca salen por sorteo")


func test_dilemmas_survive_prestige_and_save() -> void:
	var m := make_model()
	m.story["flags"]["ramon_ayudado"] = true
	m.story["seen"]["ramon_prestamo"] = 1
	m._reset_run()
	check(DilemmaSystem.has_flag(m, "ramon_ayudado"), "la historia sigue después del prestigio")
	var m2 := make_model()
	m2.from_dict(m.to_dict())
	check(DilemmaSystem.has_flag(m2, "ramon_ayudado"), "y se guarda")


# ------------------------------------------------------------------- holding

func test_holding_appears_only_after_all_conquered() -> void:
	var m := make_model()
	conquer_first(m, 23)
	run(m, 2.0)
	check(not HoldingSystem.active(m), "falta CABA")
	_all(m)
	run(m, 1.0)
	check(bool(m.holding["started"]), "aparece")
	eq(HoldingSystem.health(m), 5, "resistencia inicial")


func test_holding_attack_defend_lose_recover_and_final() -> void:
	var m := make_model()
	_all(m)
	run(m, 1.0)
	m.economy.earn(900_000_000_000_000, "test")
	var atk := HoldingSystem.attack(m, "salta")
	eq(atk["zone"], "salta")
	var bid: String = m.data.zone_by_id["salta"]["business"]
	check(EventSystem.modifiers_for(m, bid)["revenue"] < 0.7, "el negocio atacado vende menos")
	check(HoldingSystem.defend(m)["ok"], "contraoferta")
	eq(HoldingSystem.health(m), 4)
	near(EventSystem.modifiers_for(m, bid)["revenue"], 1.0, 0.001, "termina el ataque")
	HoldingSystem.attack(m, "jujuy")
	check(HoldingSystem.win_pulse(m)["ok"], "pulseada ganada")
	eq(HoldingSystem.health(m), 3)
	HoldingSystem.attack(m, "catamarca")
	var cbid: String = m.data.zone_by_id["catamarca"]["business"]
	run(m, float(m.data.holding_cfg["attack_seconds"]) + 0.5)
	check(HoldingSystem.is_taken(m, "catamarca"), "queda tomada")
	near(HoldingSystem.income_mult(m, cbid), 0.6, 0.001, "rinde menos")
	m.holding["health"] = 0
	check(HoldingSystem.final_ready(m), "lista la asamblea")
	check(not HoldingSystem.final_assembly(m)["ok"], "primero hay que recuperar")
	check(HoldingSystem.recover(m, "catamarca")["ok"], "recupera")
	var pts := int(m.prestige["points"])
	check(HoldingSystem.final_assembly(m)["ok"], "lo vence")
	eq(int(m.prestige["points"]), pts + 5, "puntos de premio")
	check(Badges.owns(m, "coronado"), "insignia Coronado de Gloria")
	check(not HoldingSystem.active(m), "no vuelve en esta partida")
	m._reset_run()
	_all(m)
	run(m, 1.0)
	eq(HoldingSystem.health(m), 7, "en el grupo nuevo vuelve más fuerte")


func test_holding_save_roundtrip() -> void:
	var m := make_model()
	_all(m)
	run(m, 1.0)
	HoldingSystem.attack(m, "salta")
	m.holding["taken"]["jujuy"] = true
	var m2 := make_model()
	m2.from_dict(m.to_dict())
	eq(HoldingSystem.attack_zone(m2), "salta")
	check(HoldingSystem.is_taken(m2, "jujuy"), "conserva tomadas")


# ------------------------------------------------------------------ magnates

func test_magnates_own_rivals_and_bosses() -> void:
	var m := make_model()
	eq(m.data.magnates.size(), 6, "seis magnates, uno por región")
	for r in m.data.rivals:
		check(r.has("magnate"), "todo rival tiene dueño (%s)" % r["id"])
	var tuc: Dictionary = m.data.rival_by_id[m.data.zone_by_id["tucuman"]["rival"]]
	check(tuc.get("boss", false), "Tucumán es la provincia jefe del NOA")
	eq(MagnateSystem.full_name(m.data.magnate_by_id["varela"]), "Ignacio «El Lobo» Varela", "apodo entre nombre y apellido")
	for mg in m.data.magnates:
		check(str(mg.get("nickname", "")) != "", "%s tiene apodo" % mg["id"])


func test_magnate_move_targets_contested_province() -> void:
	var m := make_model()
	m.tutorial["done"] = true
	conquer_first(m, 2)
	m._own_business(m.data.businesses[2]["id"], 1.0)   # Catamarca en disputa
	m.economy.earn(10_000_000, "test")
	var zid := DilemmaSystem.contested_zone(m)
	eq(zid, "catamarca")
	var mv := MagnateSystem.make_move(m, "mv_sucursal")
	eq(mv["id"], "mv_sucursal")
	eq(DilemmaSystem.speaker(m)["name"], "Clotilde «La Dama del Azúcar» Aráoz", "habla el magnate de la región")
	check(DilemmaSystem.fmt(m, mv["text"]).contains("Catamarca"), "el texto nombra la provincia")
	var rid: String = m.data.zone_by_id[zid]["rival"]
	var power := int(m.rivals[rid]["power"])
	var share := ConquestSystem.share(m, zid)
	var r := DilemmaSystem.choose(m, 0)
	check(r["ok"], "responde con campaña de barrio")
	check(not str(r["msg"]).contains("{"), "el desenlace no deja marcas sin reemplazar")
	eq(int(m.rivals[rid]["power"]), maxi(1, power - 2), "baja el rival de esa provincia")
	check(ConquestSystem.share(m, zid) > share, "sube la cuota ahí")
	eq(m.counter("rival_moves"), 1.0)


func test_magnate_move_event_hits_that_business() -> void:
	var m := make_model()
	conquer_first(m, 2)
	var bid: String = m.data.businesses[2]["id"]
	m._own_business(bid, 1.0)
	MagnateSystem.make_move(m, "mv_rumor", "catamarca")
	DilemmaSystem.choose(m, 1)
	check(EventSystem.modifiers_for(m, bid)["revenue"] < 0.9, "el rumor pega en ese negocio")
	near(EventSystem.modifiers_for(m, B0)["revenue"], 1.0, 0.001, "y no en los demás")


func test_magnate_moves_spawn_over_time_and_save() -> void:
	var m := make_model()
	m.tutorial["done"] = true
	conquer_first(m, 2)
	m._own_business(m.data.businesses[2]["id"], 1.0)
	m.story["move_in"] = 1.0
	m.story["next_in"] = 99999.0
	run(m, 2.0)
	check(m.story["pending"].get("move", false), "el magnate hizo su jugada")
	var m2 := make_model()
	m2.from_dict(m.to_dict())
	check(m2.story["pending"].get("move", false), "la jugada pendiente se guarda")
	eq(m2.story["pending"]["params"]["zone"], "catamarca")


func test_magnate_intro_and_defeat() -> void:
	var m := make_model()
	conquer_first(m, 5)
	var tuc_bid: String = m.data.zone_by_id["tucuman"]["business"]
	m._own_business(tuc_bid, 1.0)
	m.update_progress()
	run(m, 0.2)
	check(bool(m.rivals[m.data.zone_by_id["tucuman"]["rival"]].get("intro", false)), "La Dama del Azúcar se presenta")
	var chests := int(m.engage["chests"])
	ConquestSystem.conquer(m, "tucuman")
	check(MagnateSystem.defeated(m, "araoz"), "cae al conquistar Tucumán")
	eq(m.counter("magnates_defeated"), 1.0)
	check(int(m.engage["chests"]) >= chests + 2, "cofre de la provincia + cofre del magnate (y el de región)")
	var hist: Array = m.profile["milestones"]
	check(str(hist[-2]["text"]).contains("Holding del Plata") or str(hist[-1]["text"]).contains("Holding del Plata") or hist.any(func(h: Dictionary) -> bool: return str(h["text"]).contains("le vendió")), "le vende al Holding")


# --------------------------------------------------------------- ranking amigos

func test_friend_overtakes() -> void:
	var me := {"uid": "yo", "lifetime": 1000}
	var friends := [{"uid": "a", "company": "Ana SA", "lifetime": 2000}, {"uid": "b", "company": "Beto SRL", "lifetime": 500}, {"uid": "c", "company": "Nuevo", "lifetime": 5000}]
	var prev := {"a": false, "b": true}
	var r := FriendLogic.overtakes(prev, me, friends)
	eq(r["passed_me"], ["Ana SA"], "Ana te pasó")
	eq(r["i_passed"], ["Beto SRL"], "pasaste a Beto")
	eq(r["state"]["c"], true, "el amigo nuevo se anota sin avisar")
	var r2 := FriendLogic.overtakes(r["state"], me, friends)
	check(r2["passed_me"].is_empty() and r2["i_passed"].is_empty(), "no repite avisos")

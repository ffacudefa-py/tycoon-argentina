class_name MagnateModal
extends RefCounted
## 15.4: los magnates regionales con cara. La lista de rivales (quién manda en
## cada región, a quién ya venciste), la presentación del jefe al abrir la
## última provincia de su región y la ventana de su derrota.


static func _head(m: GameModel, mg: Dictionary, size := 56) -> HBoxContainer:
	var head := U.hbox(8)
	var pic := DilemmaModal.portrait(str(mg.get("portrait", mg["id"])), size)
	if MagnateSystem.defeated(m, mg["id"]):
		pic.modulate = Color(0.55, 0.55, 0.6)
	head.add_child(pic)
	var col := U.vbox(0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(U.label("«%s»" % str(mg.get("nickname", "")), U.SIZE_BODY, Color("b5700a"), true))
	col.add_child(U.label(str(mg["name"]), U.SIZE_BODY, U.TEXT, true))
	col.add_child(U.para(str(mg.get("role", "")), U.SIZE_SMALL, U.TEXT_SOFT))
	head.add_child(col)
	return head


## Lista de los magnates: estado de cada uno en esta partida.
static func open_list() -> void:
	var m := Game.m
	var body := U.vbox(6)
	body.add_child(U.para("Cada región tiene un dueño. Te hacen jugadas mientras peleás sus provincias y te esperan en la última. Los que vencés le venden sus empresas al Holding del Plata.", U.SIZE_SMALL, U.TEXT_SOFT))
	for mg in m.data.magnates:
		var done := MagnateSystem.defeated(m, mg["id"])
		var card := U.panel("Inset" if done else "Card", 5)
		var col := U.vbox(3)
		card.add_child(col)
		col.add_child(_head(m, mg, 48))
		var region: Dictionary = m.data.region_by_id[mg["region"]]
		var boss_z: Dictionary = m.data.zone_by_id[mg["boss_zone"]]
		var status := ""
		var color := U.TEXT
		if done:
			status = "Vencido: %s ya es tuyo." % region["name"]
			color = U.GREEN
		elif m.zones.has(mg["boss_zone"]):
			status = "Te espera en %s: «%s»" % [boss_z["name"], MagnateSystem.quote(m, mg, "lista")]
			color = U.RED
		elif _region_open(m, mg["region"]):
			status = "Peleás su región (%s). Te espera en %s." % [region["name"], boss_z["name"]]
		else:
			status = "Manda en %s. Todavía no te conoce." % region["name"]
			color = U.TEXT_SOFT
		col.add_child(U.para(status, U.SIZE_SMALL, color))
		body.add_child(card)
	Main.instance.modal_host.open("Rivales (%d/%d vencidos)" % [MagnateSystem.defeated_count(m), m.data.magnates.size()], body, true, 330).with_help("rivales")


static func _region_open(m: GameModel, rid: String) -> bool:
	for z in m.data.zones_in_region(rid):
		if m.zones.has(z["id"]):
			return true
	return false


## El jefe se presenta (al abrir la última provincia de su región).
static func intro(mid: String) -> void:
	var m := Game.m
	var mg: Dictionary = m.data.magnate_by_id.get(mid, {})
	if mg.is_empty():
		return
	var body := U.vbox(6)
	body.add_child(_head(m, mg, 64))
	var bubble := U.panel("WhiteCard", 6)
	bubble.add_child(U.para(str(mg.get("intro", "")), U.SIZE_BODY, U.TEXT))
	body.add_child(bubble)
	body.add_child(U.para("%s es la última provincia de %s y su rival arranca más fuerte. Conquistala y %s cae." % [m.data.zone_by_id[mg["boss_zone"]]["name"], m.data.region_by_id[mg["region"]]["name"], mg["nickname"]], U.SIZE_SMALL, U.TEXT_SOFT))
	var ok := U.button("¡Vamos!", "rojo", "rayo", 38)
	U.on_press(ok, func() -> void: Main.instance.modal_host.close_top())
	body.add_child(ok)
	Main.instance.modal_host.open("¡Jefe de región!", body, true, 310)


## Derrota del magnate.
static func defeat(mid: String) -> void:
	var m := Game.m
	var mg: Dictionary = m.data.magnate_by_id.get(mid, {})
	if mg.is_empty():
		return
	var body := U.vbox(6)
	body.add_child(_head(m, mg, 64))
	var bubble := U.panel("GoldCard", 6)
	bubble.add_child(U.para(str(mg.get("defeat", "")), U.SIZE_BODY, U.TEXT))
	body.add_child(bubble)
	if mid != "varela" and m.data.magnate_by_id.has("varela"):
		var lobo: Dictionary = m.data.magnate_by_id["varela"]
		var row := U.hbox(6)
		row.add_child(DilemmaModal.portrait(str(lobo.get("portrait", "varela")), 32))
		row.add_child(U.para("%s le vendió %s al %s. «%s» se hace cada vez más grande..." % [mg["name"], mg["group"], lobo["group"], lobo["nickname"]], U.SIZE_SMALL, U.TEXT_SOFT))
		body.add_child(row)
	var ok := U.button("¡Seguimos!", "verde", "check", 38)
	U.on_press(ok, func() -> void: Main.instance.modal_host.close_top())
	body.add_child(ok)
	Main.instance.modal_host.open("¡Jefe vencido!", body, true, 310)

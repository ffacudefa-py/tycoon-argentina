class_name ChainsModal
extends RefCounted
## 15.4: cadenas productivas. Una tarjeta por cadena con sus negocios (abiertos
## o no, y en qué nivel), los contratos firmados, lo que suma y el botón para
## firmar el próximo. Primero las que se pueden firmar ya.


static func open(focus_bid := "") -> void:
	var m := Game.m
	var body := U.vbox(6)
	var w := Main.instance.modal_host.open("Cadenas productivas", body, true, 330).with_help("cadenas")
	var refill := func() -> void:
		if is_instance_valid(body):
			U.clear(body)
			_build(m, body, focus_bid)
	refill.call()
	m.businesses_changed.connect(refill)
	w.closed.connect(func() -> void:
		if m.businesses_changed.is_connected(refill):
			m.businesses_changed.disconnect(refill))


static func _build(m: GameModel, body: VBoxContainer, focus_bid: String) -> void:
	var lv: Array = ChainSystem.levels(m)
	var need := []
	for l in lv:
		need.append("%s nv %d (+%d %%)" % [l["name"], int(l["min_level"]), int(round(float(l["bonus"]) * 100))])
	body.add_child(U.para("Juntá negocios que se abastecen entre sí. Con todos en el nivel pedido firmás un contrato y todos venden más: %s. Se pierden al fundar un nuevo grupo." % ", ".join(need), U.SIZE_SMALL, U.TEXT_SOFT))
	var list: Array = m.data.chains.duplicate()
	if focus_bid != "":
		list = list.filter(func(c: Dictionary) -> bool: return (c["members"] as Array).has(focus_bid))
	# Primero las listas para firmar, después las que tienen más negocios abiertos.
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _rank(m, a) > _rank(m, b))
	for c in list:
		body.add_child(_card(m, c))
	if focus_bid != "":
		var all := U.button("Ver todas las cadenas", "crema", "", 32, U.SIZE_SMALL)
		U.on_press(all, func() -> void:
			Main.instance.modal_host.close_top()
			open())
		body.add_child(all)


static func _rank(m: GameModel, c: Dictionary) -> float:
	var r := float(ChainSystem.members_ready(m, c["id"])) / float((c["members"] as Array).size())
	if ChainSystem.status(m, c["id"])["ok"]:
		r += 10.0
	if ChainSystem.level(m, c["id"]) >= ChainSystem.max_level(m):
		r -= 5.0
	return r


static func _card(m: GameModel, c: Dictionary) -> Control:
	var lvl := ChainSystem.level(m, c["id"])
	var mx := ChainSystem.max_level(m)
	var card := U.panel("GoldCard" if lvl >= mx else "Card", 5)
	var col := U.vbox(3)
	card.add_child(col)
	var head := U.hbox(4)
	head.add_child(U.icon(c["icon"]))
	var title := U.label(c["name"], U.SIZE_BODY, U.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	for i in mx:
		var st_icon := U.icon("estrella")
		st_icon.modulate = Color.WHITE if i < lvl else Color(0.25, 0.2, 0.2, 0.35)
		head.add_child(st_icon)
	col.add_child(head)
	col.add_child(U.para(c["description"], U.SIZE_SMALL, U.TEXT_SOFT))
	var need := int(ChainSystem.levels(m)[lvl]["min_level"]) if lvl < mx else 0
	for bid in c["members"]:
		var s: Dictionary = m.biz[bid]
		var def: Dictionary = m.data.business_by_id[bid]
		var prov: String = m.data.zone_by_id[m.data.zone_for_business(bid)]["name"]
		var txt := "%s (%s)" % [def["name"], prov]
		var val := "sin abrir"
		var color := U.TEXT_SOFT
		if s["owned"]:
			val = "nv %d" % int(s["level"])
			color = U.GREEN if (lvl >= mx or int(s["level"]) >= need) else U.TEXT
		col.add_child(U.stat_row(txt, val, color))
	if lvl > 0:
		col.add_child(U.label("Suma +%d %% a los ingresos de estos negocios" % int(round(ChainSystem.bonus_at(m, lvl) * 100)), U.SIZE_SMALL, U.GREEN, true))
	if lvl < mx:
		var l: Dictionary = ChainSystem.levels(m)[lvl]
		var st := ChainSystem.status(m, c["id"])
		var price := ChainSystem.cost(m, c["id"])
		if st["ok"]:
			var b := U.button("Firmar %s (+%d %%) · %s" % [str(l["name"]).to_lower(), int(round(float(l["bonus"]) * 100)), Fmt.cost(price)], "verde", "check", 36, U.SIZE_SMALL)
			b.disabled = not m.economy.can_afford(price)
			var cid: String = c["id"]
			U.on_press(b, func() -> void: Main.instance.result(ChainSystem.sign(m, cid)), "")
			col.add_child(b)
		else:
			col.add_child(U.para("Próximo: %s (todos en nivel %d). %s" % [l["name"], int(l["min_level"]), st["msg"]], U.SIZE_SMALL, U.TEXT_SOFT))
	return card

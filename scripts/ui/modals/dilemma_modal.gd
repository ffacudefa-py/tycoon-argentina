class_name DilemmaModal
extends RefCounted
## 15.4: un personaje te plantea algo y elegís. Retrato grande, quién es, lo
## que dice y una opción por botón (con lo que cuesta si cuesta plata). Después
## de elegir se ve el desenlace en la misma ventana.


static func portrait(pid: String, size := 64) -> TextureRect:
	var r := TextureRect.new()
	r.texture = U.tex("res://assets/iconos/story/%s.png" % pid)
	if r.texture == null:
		r.texture = U.tex("avatars/emprendedor.png")
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func open() -> void:
	var m := Game.m
	var d := DilemmaSystem.pending(m)
	if d.is_empty():
		return
	var ch := DilemmaSystem.speaker(m)
	var is_move: bool = m.story["pending"].get("move", false)
	var body := U.vbox(6)
	var head := U.hbox(8)
	head.add_child(portrait(str(ch.get("portrait", ""))))
	var who := U.vbox(0)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	# Magnates: el apodo arriba (dorado) y el nombre abajo, para que entre.
	var nm := str(ch.get("name", ""))
	var a := nm.find("«")
	var z := nm.find("»")
	if a >= 0 and z > a:
		who.add_child(U.label(nm.substr(a, z - a + 1), U.SIZE_BODY, Color("b5700a"), true))
		who.add_child(U.label((nm.substr(0, a) + nm.substr(z + 1)).replace("  ", " ").strip_edges(), U.SIZE_BODY, U.TEXT, true))
	else:
		var t := U.label(nm, U.SIZE_TITLE, U.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = 1
		who.add_child(t)
	who.add_child(U.para(ch.get("role", ""), U.SIZE_SMALL, U.TEXT_SOFT))
	var left := U.label("", U.SIZE_SMALL, U.TEXT_SOFT)
	who.add_child(left)
	head.add_child(who)
	body.add_child(head)
	var bubble := U.panel("WhiteCard", 6)
	bubble.add_child(U.para(DilemmaSystem.fmt(m, d["text"]), U.SIZE_BODY, U.TEXT))
	body.add_child(bubble)
	var opts := U.vbox(4)
	body.add_child(opts)
	var w := Main.instance.modal_host.open("¡Jugada rival!" if is_move else "Decisión", body, true, 320).with_help("rivales" if is_move else "decisiones")
	var opt_list: Array = d["options"]
	var answered := [false]
	for i in opt_list.size():
		var o: Dictionary = opt_list[i]
		var price := DilemmaSystem.option_cost(m, o)
		var hint := _hint(m, o.get("effects", {}))
		var text := DilemmaSystem.fmt(m, str(o["label"])) + ((" · " + Fmt.cost(price)) if price > 0 else "")
		var b := U.button(text, "celeste" if i == 0 else "crema", "", 36, U.SIZE_BODY)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = not DilemmaSystem.can_choose(m, o)
		var idx := i
		U.on_press(b, func() -> void:
			var r := DilemmaSystem.choose(m, idx)
			if not r["ok"]:
				Main.instance.result(r)
				return
			answered[0] = true
			_outcome(opts, r["msg"]))
		opts.add_child(b)
		if hint != "":
			opts.add_child(U.para(hint, U.SIZE_SMALL, U.TEXT_SOFT))
	# Cuánto falta para que el personaje se canse de esperar.
	var tick := func() -> void:
		var p: Dictionary = m.story.get("pending", {})
		# 15.5: si se cansó de esperar con la ventana abierta, se cierra (ya eligió por vos).
		if p.is_empty() and not answered[0] and is_instance_valid(w):
			w.close()
			return
		if is_instance_valid(left):
			left.text = ("Espera tu respuesta: %s" % Fmt.duration(float(p.get("remaining", 0.0)))) if not p.is_empty() else ""
	tick.call()
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(tick)
	w.add_child(timer)


## Pista corta de lo que hace una opción (sin revelar los sorteos).
static func _hint(m: GameModel, eff: Dictionary) -> String:
	var parts := []
	if eff.has("money") and float(eff["money"]) > 0.0:
		parts.append("Cobrás " + Fmt.money(DilemmaSystem.money_for(m, float(eff["money"]))))
	if eff.has("event"):
		var e: Dictionary = m.data.event_by_id.get(str(eff["event"]), {})
		if not e.is_empty():
			parts.append("%s (%s)" % [e["name"], Fmt.duration(float(e["duration"]))])
	if eff.has("share"):
		parts.append("+%d %% de cuota" % int(round(float(eff["share"]) * 100)))
	if eff.has("rival") and int(eff["rival"]) < 0:
		parts.append("el rival pierde fuerza")
	if eff.has("chest"):
		parts.append("%d cofre%s" % [int(eff["chest"]), "" if int(eff["chest"]) == 1 else "s"])
	if eff.has("chance"):
		parts.append("puede salir bien o mal")
	return " · ".join(parts)


static func _outcome(opts: VBoxContainer, text: String) -> void:
	U.clear(opts)
	var card := U.panel("GoldCard", 6)
	card.add_child(U.para(text if text != "" else "Listo.", U.SIZE_BODY, U.TEXT))
	opts.add_child(card)
	var ok := U.button("Seguir", "verde", "check", 36)
	U.on_press(ok, func() -> void: Main.instance.modal_host.close_top())
	opts.add_child(ok)

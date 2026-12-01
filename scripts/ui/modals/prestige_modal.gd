class_name PrestigeModal
extends RefCounted
## 15.4: pantalla del prestigio, toda en violeta con la corona dorada.
## Arriba lo que tenés (puntos y bonificación), después lo que te da esta
## partida punto por punto y el botón para fundar el nuevo grupo, y abajo las
## ventajas permanentes para comprar con los puntos.

const LIGHT := Color("f3eaff")
const SOFT := Color("cdb8ef")
const GOLD := Color("ffd458")
const OUTLINE := Color("1e0c34")


static func open() -> void:
	var m := Game.m
	var body := U.vbox(8)
	var w_ref := []
	_build(m, body, w_ref)
	var w := Main.instance.modal_host.open("Prestigio", body, true, 330).royal().with_help("prestigio")
	w_ref.append(w)
	# Al comprar una ventaja se rearma en el lugar.
	var rebuild := func() -> void:
		if is_instance_valid(body):
			U.clear(body)
			_build(m, body, w_ref)
	m.progress_changed.connect(rebuild)
	w.closed.connect(func() -> void:
		if m.progress_changed.is_connected(rebuild):
			m.progress_changed.disconnect(rebuild))


static func _lbl(text: String, size: int, color: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := U.label(text, size, color, bold, align)
	if size >= U.SIZE_TITLE:
		l.add_theme_color_override("font_outline_color", OUTLINE)
		l.add_theme_constant_override("outline_size", 4)
	return l


static func _para(text: String, color := SOFT) -> Label:
	return U.para(text, U.SIZE_SMALL, color)


static func _sep() -> ColorRect:
	var c := U.separator()
	c.color = Color(0.95, 0.82, 0.45, 0.45)
	return c


static func _row(key: String, value: String) -> HBoxContainer:
	var h := U.hbox(4)
	var k := U.label(key, U.SIZE_SMALL, LIGHT)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.clip_text = true
	k.custom_minimum_size.x = 40
	h.add_child(k)
	h.add_child(U.label(value, U.SIZE_SMALL, GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT))
	return h


## Corona dorada grande con un halo que late (con "Reducir movimiento" queda quieta).
static func crown(size := 64) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(size + 8, size + 4)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.83, 0.35, 0.22)
	sb.set_corner_radius_all(size)
	glow.add_theme_stylebox_override("panel", sb)
	glow.custom_minimum_size = Vector2(size + 6, size + 2)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)
	var c := TextureRect.new()
	c.texture = U.icon32_tex("corona")
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(c)
	if not Settings.get_value("reduce_motion"):
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.35, 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)
	return holder


static func _build(m: GameModel, body: VBoxContainer, w_ref: Array) -> void:
	body.add_child(crown())
	if bool(m.prestige.get("reset_notice", false)):
		var note := U.panel("GoldCard", 5)
		note.add_child(U.para("¡Nuevo prestigio! Antes los puntos salían de la plata ganada y alcanzaban para comprar todo de una. Ahora salen de lo que conquistás, así que tus puntos y ventajas volvieron a cero. Los grupos que fundaste siguen contando.", U.SIZE_SMALL, U.TEXT))
		body.add_child(note)
		m.prestige.erase("reset_notice")
	var pts := int(m.prestige["points"])
	var avail := PrestigeSystem.available_points(m)
	body.add_child(_lbl("%d puntos de prestigio" % pts, U.SIZE_TITLE, GOLD, true, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(_lbl("%d para gastar · ingresos x%s para siempre" % [avail, str(snappedf(m.prestige_multiplier(), 0.01))], U.SIZE_SMALL, LIGHT, false, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(_sep())

	# --- Esta partida ---
	body.add_child(_lbl("Fundar un nuevo grupo", U.SIZE_BODY, GOLD, true))
	var min_stage := int(m.data.prestige_cfg["min_stage"])
	if not PrestigeSystem.unlocked(m):
		body.add_child(_para("Se habilita al llegar a la etapa %d (%s). Vendés todo y arrancás de nuevo desde el NOA, pero con puntos que suben tus ingresos para siempre." % [min_stage, m.data.stage_name(min_stage)], LIGHT))
	else:
		var gain := PrestigeSystem.pending_points(m)
		body.add_child(_para("Vendés todo y empezás otra vez desde el NOA con un grupo nuevo. Cada punto suma +%d %% de ingresos para siempre y se gasta en ventajas." % PrestigeSystem.bonus_for(m, 1), LIGHT))
		var inset := U.panel("RoyalCard", 2)
		var list := U.vbox(1)
		inset.add_child(list)
		for it in PrestigeSystem.breakdown(m):
			list.add_child(_row(str(it["label"]), "+%d" % int(it["points"])))
		if m.stage < min_stage:
			list.add_child(_para("Esta partida todavía no da puntos: llegá a la etapa %d." % min_stage, LIGHT))
		elif gain <= 0:
			list.add_child(_para("Conquistá provincias para ganar puntos.", LIGHT))
		list.add_child(_lbl("Una conquista completa da %d puntos." % PrestigeSystem.max_run_points(m), U.SIZE_SMALL, SOFT))
		body.add_child(inset)
		var b := U.button("FUNDAR NUEVO GRUPO  +%d" % gain, "violeta", "corona", 44, U.SIZE_BODY)
		b.disabled = gain <= 0
		U.on_press(b, func() -> void: _confirm(m, gain, w_ref))
		body.add_child(b)
		body.add_child(_para("Perdés: plata, negocios, niveles, empleados, provincias y cadenas. Conservás: puntos, ventajas, logros, insignias, avatares, tu nombre y la historia con los personajes.", SOFT))
	body.add_child(_sep())

	# --- Ventajas ---
	var head := U.hbox(4)
	head.add_child(_lbl("Ventajas permanentes", U.SIZE_BODY, GOLD, true))
	var spent := int(m.prestige["spent"])
	var total := PrestigeSystem.total_perk_cost(m)
	var prog := _lbl("%d/%d pts" % [mini(spent, total), total], U.SIZE_SMALL, SOFT)
	prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(prog)
	body.add_child(head)
	var bar := U.progress("amarillo", 6)
	bar.value = float(spent) / maxf(1.0, float(total))
	body.add_child(bar)
	for p in m.data.prestige_cfg["perks"]:
		body.add_child(_perk_row(m, p))


static func _perk_row(m: GameModel, p: Dictionary) -> Control:
	var card := U.panel("RoyalCard", 2)
	var row := U.hbox(6)
	card.add_child(row)
	row.add_child(U.icon(p["icon"]))
	var v := U.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lvl := m.perk_level(p["id"])
	var mx := int(p["max_level"])
	var name_row := U.hbox(4)
	name_row.add_child(_lbl(p["name"], U.SIZE_SMALL, LIGHT, true))
	name_row.add_child(U.label("%d/%d" % [lvl, mx], U.SIZE_SMALL, GOLD, true))
	v.add_child(name_row)
	v.add_child(_para(p["description"], SOFT))
	row.add_child(v)
	var maxed := lvl >= mx
	var cost := PrestigeSystem.perk_cost(m, p["id"])
	var b := U.button("Máx." if maxed else "%d pts" % cost, "amarillo", "", 30, U.SIZE_SMALL)
	b.custom_minimum_size.x = 64
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = maxed or PrestigeSystem.available_points(m) < cost
	var pid: String = p["id"]
	U.on_press(b, func() -> void: Main.instance.result(PrestigeSystem.buy_perk(m, pid)), "")
	row.add_child(b)
	return card


static func _confirm(m: GameModel, gain: int, w_ref: Array) -> void:
	Main.instance.confirm("¿Fundar un nuevo grupo?", "Vendés todo a cambio de %d puntos de prestigio (+%d %% de ingresos para siempre). Tu partida vuelve a empezar desde el NOA. No se puede deshacer." % [gain, PrestigeSystem.bonus_for(m, gain)], "Fundar",
		func() -> void:
			if not w_ref.is_empty() and is_instance_valid(w_ref[0]):
				w_ref[0].close()
			if Main.instance.result(PrestigeSystem.perform(m)):
				Main.instance.select_business(Game.m.first_business()), true, true)

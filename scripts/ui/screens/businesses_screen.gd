class_name BusinessesScreen
extends Control
## Sección NEGOCIOS: tus negocios (con su rendimiento) y el catálogo de los
## que podés abrir, con requisitos claros.

var m: GameModel
var _list: VBoxContainer
var _rows := {}      ## id -> {per_sec, bar, level, buy}
var _timer := 0.0
var _open := {}      ## 15.4: región -> abierta/cerrada (por defecto, sólo la actual)


func _ready() -> void:
	m = Game.m
	_list = U.vbox(5)
	var sc := U.scroll(U.margin(_list, 6, 6, 6, 8))
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sc)
	m.businesses_changed.connect(rebuild)
	m.stage_changed.connect(func(_s: int) -> void: rebuild())
	m.world_changed.connect(rebuild)
	rebuild()


func on_shown() -> void:
	rebuild()


func rebuild() -> void:
	# Oculta no se rearma: on_shown() la reconstruye al mostrarla.
	if not is_visible_in_tree():
		return
	U.clear(_list)
	_rows.clear()
	var owned := m.owned_ids()
	var head := U.hbox(4)
	head.add_child(U.icon("tienda"))
	var t := U.label("Tus negocios (%d/%d)" % [owned.size(), m.data.businesses.size()], U.SIZE_TITLE, U.TEXT_LIGHT, true)
	head.add_child(t)
	_list.add_child(head)
	_list.add_child(_extras())
	# 15.4: agrupados por región, cada una con su banner del color del mapa.
	# Por defecto sólo se abre la región que estás peleando; el resto queda
	# plegada con su resumen (tocar el banner la abre o la cierra).
	var next_locked := []
	var hidden := 0
	for def in m.data.businesses:
		if m.biz[def["id"]]["owned"]:
			continue
		if next_locked.size() < 3:
			next_locked.append(def["id"])
		else:
			hidden += 1
	var current := _current_region()
	for r in m.data.regions:
		var rid: String = r["id"]
		var own_ids: Array = []
		var lock_ids: Array = []
		for z in m.data.zones_in_region(rid):
			var bid: String = z["business"]
			if m.biz[bid]["owned"]:
				own_ids.append(bid)
			elif next_locked.has(bid):
				lock_ids.append(bid)
		if own_ids.is_empty() and lock_ids.is_empty():
			continue
		var open: bool = _open.get(rid, rid == current)
		_list.add_child(_region_banner(r, own_ids, open))
		if not open:
			continue
		for id in own_ids:
			_list.add_child(_owned_card(id))
		for id in lock_ids:
			_list.add_child(_locked_card(id))
	if hidden > 0:
		_list.add_child(U.para("Y %d negocios más que se revelan a medida que crece tu imperio." % hidden, U.SIZE_SMALL, Color("f0dcc0")))
	_refresh()


## Región que se abre sola: la del próximo negocio, o la última con negocios.
func _current_region() -> String:
	for def in m.data.businesses:
		if not m.biz[def["id"]]["owned"]:
			return m.data.zone_by_id[m.data.zone_for_business(def["id"])]["region"]
	return m.data.regions[-1]["id"] if not m.data.regions.is_empty() else ""


## Banner de región (colores del mapa, tools/art/map_art.py REGION_RAMP).
const REGION_COLORS := {
	"noa": ["8A4A1F", "C8752F", "E39A4F"], "nea": ["2D6A3E", "4C9A4F", "6DB35C"],
	"cuyo": ["6B2335", "9C3A4E", "BE5A68"], "patagonia": ["2F6EA8", "5A93CC", "86B6E0"],
	"pampeana": ["9C6A12", "D4A22A", "E8C25A"], "centro": ["4A3F7A", "6E62A8", "9288C6"],
}


func _region_banner(r: Dictionary, own_ids: Array, open: bool) -> Control:
	var rid: String = r["id"]
	var cols: Array = REGION_COLORS.get(rid, ["5c3520", "8e461f", "b5700a"])
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 44
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(cols[1])
	sb.border_color = Color("1b1a2e")
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(3)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(panel)
	var shine := ColorRect.new()
	shine.color = Color(cols[2])
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shine.set_anchors_preset(Control.PRESET_TOP_WIDE)
	shine.offset_left = 2
	shine.offset_right = -2
	shine.offset_top = 2
	shine.offset_bottom = 5
	b.add_child(shine)
	var row := U.hbox(6)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.offset_top = 3
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var col := U.vbox(0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := U.label(str(r.get("long_name", r["name"])), U.SIZE_BODY, U.TEXT_LIGHT, true)
	title.add_theme_color_override("font_outline_color", Color(cols[0]).darkened(0.4))
	title.add_theme_constant_override("outline_size", 3)
	title.clip_text = true
	col.add_child(title)
	var total := 0.0
	for id in own_ids:
		total += float(m.derive(id)["profit_sec"])
	var zs := m.data.zones_in_region(rid)
	var done := ConquestSystem.conquered_in_region(m, rid)
	var sub := "¡Conquistada!" if done >= zs.size() else "%d/%d provincias" % [done, zs.size()]
	if not own_ids.is_empty():
		sub += " · +%s" % Fmt.per_sec(total)
	var s := U.label(sub, U.SIZE_SMALL, Color("fff6e6"))
	s.clip_text = true
	col.add_child(s)
	row.add_child(col)
	var arrow := U.icon("flecha_arriba")
	arrow.flip_v = not open
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	U.on_press(b, func() -> void:
		_open[rid] = not open
		rebuild())
	return b


## 15.4: accesos a las cadenas productivas y (con toda la Argentina) al Holding.
func _extras() -> Control:
	var row := U.hbox(4)
	var ready := ChainSystem.signable(m).size()
	var done := ChainSystem.total_levels(m)
	var cb := U.button("Cadenas · %d listas" % ready if ready > 0 else "Cadenas · %d/%d" % [done, m.data.chains.size() * ChainSystem.max_level(m)],
		"verde" if ready > 0 else "crema", "camion", 36, U.SIZE_SMALL)
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	U.on_press(cb, func() -> void: ChainsModal.open())
	if ready > 0:
		EmpireScreen._attention_glow(cb)
	row.add_child(cb)
	if not m.data.magnates.is_empty():
		var rb := U.button("Rivales · %d/%d" % [MagnateSystem.defeated_count(m), m.data.magnates.size()], "rojo", "trofeo", 36, U.SIZE_SMALL)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		U.on_press(rb, MagnateModal.open_list)
		row.add_child(rb)
	if HoldingSystem.active(m) or bool(m.holding.get("defeated", false)) or m.counter("holding_defeats") > 0:
		var attacking := HoldingSystem.attacking(m)
		var hb := U.button("¡Ataque del Holding!" if attacking else "Holding del Plata", "rojo" if attacking else "violeta", "corona", 36, U.SIZE_SMALL)
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		U.on_press(hb, HoldingModal.open)
		row.add_child(hb)
	return row


func _owned_card(id: String) -> Control:
	var def: Dictionary = m.data.business_by_id[id]
	var card := U.panel("Card")
	var row := U.hbox(6)
	card.add_child(row)
	row.add_child(U.badge_for(id))
	var col := U.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := U.hbox(4)
	var name := U.label(def["name"], U.SIZE_BODY, U.TEXT, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	top.add_child(name)
	var lvl := U.label("", U.SIZE_SMALL, U.TEXT_SOFT, true)
	top.add_child(lvl)
	col.add_child(top)
	var info := U.label("", U.SIZE_SMALL, U.TEXT_SOFT)
	info.clip_text = true
	col.add_child(info)
	var bar := U.progress("verde", 6)
	col.add_child(bar)
	row.add_child(col)
	var btns := U.vbox(2)
	var see := U.button("Ver", "amarillo", "", 22, U.SIZE_SMALL)
	U.on_press(see, func() -> void: Main.instance.select_business(id))
	btns.add_child(see)
	var mg := U.button("Admin.", "celeste", "", 22, U.SIZE_SMALL)
	U.on_press(mg, func() -> void: ManageBusinessModal.open(id))
	btns.add_child(mg)
	row.add_child(btns)
	_rows[id] = {"level": lvl, "info": info, "bar": bar}
	return card


func _locked_card(id: String) -> Control:
	var def: Dictionary = m.data.business_by_id[id]
	var st := m.unlock_status(id)
	var card := U.panel("Card" if st["available"] else "SlateCard")
	var col := U.vbox(4)
	card.add_child(col)
	var row := U.hbox(6)
	var badge := U.badge_for(id)
	if not st["available"]:
		badge.modulate = Color(0.45, 0.45, 0.55)
	row.add_child(badge)
	var txt := U.vbox(1)
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dark: bool = not st["available"]
	txt.add_child(U.label(def["name"], U.SIZE_BODY, U.TEXT_LIGHT if dark else U.TEXT, true))
	txt.add_child(U.para(def["description"], U.SIZE_SMALL, Color("f0dcc0") if dark else U.TEXT_SOFT))
	row.add_child(txt)
	col.add_child(row)
	var products := []
	for p in def["products"]:
		products.append(p["name"])
	col.add_child(U.para("Vende: " + ", ".join(products) + ". Ciclo de %s." % Fmt.cycle(def["cycle"]), U.SIZE_SMALL, Color("f0dcc0") if dark else U.TEXT_SOFT))
	for req in m.requirements_for_business(id):
		col.add_child(UiColors.requirement_row(req, dark))
	var buy := UiColors.buy_button("ABRIR", st["cost"], func() -> void: BuyBusinessModal.open(id), 40)
	UiColors.set_cost(buy, st["cost"], "" if st["available"] else "Falta cumplir lo de arriba")
	col.add_child(buy)
	_rows[id] = {"buy": buy}
	return card


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		_refresh()


func _refresh() -> void:
	for id in _rows:
		var r: Dictionary = _rows[id]
		if r.has("buy"):
			var st := m.unlock_status(id)
			UiColors.set_cost(r["buy"], st["cost"], "" if st["available"] else "Falta cumplir lo de arriba")
			continue
		var d := m.derive(id)
		var s: Dictionary = m.biz[id]
		r["level"].text = "Nv %d" % int(s["level"])
		var state := "vende solo" if d["auto_sell"] else "manual"
		var color := UiColors.GAIN
		if not m.has_stock(id) and s["orders"].is_empty():
			state = "¡SIN STOCK!"
			color = UiColors.LOSS
		elif m.stock_ratio(id) < 0.3 and not d["auto_restock"]:
			state = "poco stock"
			color = UiColors.WARN
		r["info"].text = "+%s · %s" % [Fmt.per_sec(d["profit_sec"]), state]
		r["info"].add_theme_color_override("font_color", color)
		r["bar"].value = float(s["progress"]) / float(d["cycle"]) if s["running"] else 0.0

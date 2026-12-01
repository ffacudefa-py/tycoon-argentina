class_name ManageBusinessModal
extends VBoxContainer
## "Administrar": todo lo del negocio agrupado en 4 categorías.
##   NEGOCIO      mercadería por producto, reponer, conquista de la provincia
##   EMPLEADOS    equipo actual y candidatos
##   MEJORAS      la próxima disponible primero; bloqueadas abajo con motivo
##   ESTADÍSTICAS números del negocio
## Colores: verde = ganancia, rojo = gasto/falta, amarillo = aviso,
## celeste = acción (ver UiColors).

const TABS := ["Negocio", "Empleados", "Mejoras", "Datos"]
const STAT_TEXT := {
	"capacity": "+%d %% capacidad de mercadería",
	"cost_reduction": "-%d %% costo de mercadería",
	"speed": "+%d %% velocidad",
	"units": "+%d %% clientes por venta",
	"revenue": "+%d %% precio de venta",
	"slots": "+%d puesto de empleado",
	"employee_eff": "+%d %% rendimiento del equipo",
	"salary_reduction": "-%d %% sueldos",
}

var m: GameModel
var bid: String
var tab := 0
var _content: VBoxContainer
var _refreshers: Array[Callable] = []
var _timer := 0.0
var _window: ModalHost.ModalWindow
## Mejora recién comprada: su tarjeta brilla cuando se rearma la lista.
var _shine_uid := ""


## start_tab: 0 negocio, 1 empleados, 2 mejoras, 3 datos.
static func open(id: String, start_tab := 0) -> void:
	var v := ManageBusinessModal.new()
	v.bid = id
	v.tab = start_tab
	v._window = Main.instance.modal_host.open(Game.m.data.business_by_id[id]["name"], v).with_help("administrar")


func _ready() -> void:
	m = Game.m
	add_theme_constant_override("separation", 8)
	var tabs := U.tabs(TABS, func(i: int) -> void:
		tab = i
		_build(), tab)
	for b in tabs.get_children():
		(b as Button).custom_minimum_size.y = 40
	add_child(tabs)
	_content = U.vbox(8)
	add_child(_content)
	m.business_changed.connect(_on_changed)
	_build()


func _on_changed(id: String) -> void:
	if id == bid and is_inside_tree():
		_build.call_deferred()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.4:
		_timer = 0.0
		for r in _refreshers:
			r.call()


func _build() -> void:
	U.clear(_content)
	_refreshers.clear()
	match tab:
		0: _build_business()
		1: _build_employees()
		2: _build_upgrades()
		3: _build_data()


func _section(text: String) -> Label:
	return U.label(text, U.SIZE_BODY, U.TEXT, true)


# ------------------------------------------------------------------ NEGOCIO

func _build_business() -> void:
	var d := m.derive(bid)
	var s: Dictionary = m.biz[bid]
	_content.add_child(_security_card(s["zone"]))
	_content.add_child(_section("Mercadería"))
	_content.add_child(U.para("Cada venta atiende %s clientes repartidos según lo que más se pide. Si un producto se acaba, esa venta se pierde." % Fmt.num(d["units"]), U.SIZE_SMALL, U.TEXT_SOFT))
	for p in d["products"]:
		var card := U.panel("Inset")
		var col := U.vbox(3)
		card.add_child(col)
		var top := U.hbox(6)
		top.add_child(U.icon(p["icon"]))
		var n := U.label(p["name"], U.SIZE_BODY, U.TEXT, true)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(n)
		var margin_pct := (1.0 - float(p["cost"]) / float(p["price"])) * 100.0
		top.add_child(U.label("ganás %d %%" % int(margin_pct), U.SIZE_SMALL, UiColors.GAIN, true))
		col.add_child(top)
		var prices := U.hbox(8)
		prices.add_child(U.label("Vendés " + Fmt.money(p["price"]), U.SIZE_SMALL, UiColors.GAIN, true))
		prices.add_child(U.label("Comprás " + Fmt.money(p["cost"]), U.SIZE_SMALL, UiColors.LOSS, true))
		if float(p["demand_mult"]) > 1.0:
			prices.add_child(U.label("¡más demanda!", U.SIZE_SMALL, UiColors.WARN, true))
		col.add_child(prices)
		var bar_row := U.hbox(6)
		var bar := U.progress("amarillo", 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_row.add_child(bar)
		var lbl := U.label("", U.SIZE_SMALL, U.TEXT, true)
		bar_row.add_child(lbl)
		col.add_child(bar_row)
		var pid: String = p["id"]
		var upd := func() -> void:
			for pp in m.derive(bid)["products"]:
				if pp["id"] == pid:
					var hv := float(m.biz[bid]["stock"].get(pid, 0.0))
					var ratio := hv / maxf(float(pp["cap"]), 1.0)
					bar.value = ratio
					bar.theme_type_variation = "Bar_rojo" if ratio < 0.01 else ("Bar_amarillo" if ratio < 0.3 else "Bar_verde")
					var pe := float(m.biz[bid]["orders"].get(pid, {}).get("units", 0.0))
					lbl.text = "%s/%s%s" % [Fmt.num(floorf(hv)), Fmt.num(pp["cap"]), (" (+%s)" % Fmt.num(floorf(pe))) if pe > 0.0 else ""]
		upd.call()
		_refreshers.append(upd)
		_content.add_child(card)
	_content.add_child(U.para("El pedido tarda %s en llegar · reposición %s" % [Fmt.cycle(d["restock_time"]), "automática (empleado)" if d["auto_restock"] else "manual"], U.SIZE_SMALL, U.TEXT_SOFT))
	var b := U.button("", UiColors.BTN_WARN, "camion", 44, U.SIZE_BODY)
	U.on_press(b, func() -> void: Main.instance.result(m.restock(bid)), "whoosh")
	var upd_b := func() -> void:
		var q := m.restock_quote(bid)
		b.disabled = q["items"].is_empty() or m.economy.money <= 0
		b.text = "DEPÓSITO LLENO" if q["items"].is_empty() else ("REPONER TODO · " + Fmt.cost(q["total"]))
	upd_b.call()
	_refreshers.append(upd_b)
	_content.add_child(b)

	_content.add_child(U.separator())
	var zid: String = s["zone"]
	_content.add_child(_section("Conquista de " + m.data.zone_by_id[zid]["name"]))
	var row := U.hbox(6)
	var bar := U.progress("amarillo", 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var pct := U.label("", U.SIZE_SMALL, U.TEXT, true)
	row.add_child(pct)
	_content.add_child(row)
	var upd_c := func() -> void:
		bar.value = ConquestSystem.share(m, zid)
		pct.text = "¡Tuya!" if ConquestSystem.is_conquered(m, zid) else "%d %%" % int(floorf(ConquestSystem.share(m, zid) * 100.0))
	upd_c.call()
	_refreshers.append(upd_c)
	var mb := U.button("VER EN EL MAPA", "crema", "mapa", 36, U.SIZE_SMALL)
	U.on_press(mb, func() -> void:
		_window.close()
		ZoneModal.open(zid))
	_content.add_child(mb)
	# 15.4: cadenas productivas de este negocio.
	var chains := ChainSystem.chains_of(m, bid)
	if not chains.is_empty():
		_content.add_child(U.separator())
		_content.add_child(_section("Cadenas productivas"))
		for c in chains:
			var lvl := ChainSystem.level(m, c["id"])
			var ready: bool = ChainSystem.status(m, c["id"])["ok"]
			var txt := "%s · %d/%d contratos" % [c["name"], lvl, ChainSystem.max_level(m)]
			if lvl > 0:
				txt += " (+%d %%)" % int(round(ChainSystem.bonus_at(m, lvl) * 100))
			_content.add_child(U.stat_row(txt, "¡lista!" if ready else "", UiColors.GAIN))
		var cb := U.button("VER CADENAS", "verde" if not ChainSystem.signable(m).is_empty() else "crema", "camion", 36, U.SIZE_SMALL)
		var b_id: String = bid
		U.on_press(cb, func() -> void:
			_window.close()
			ChainsModal.open(b_id))
		_content.add_child(cb)


## Seguridad de la provincia (los dos modos desde la 11.2): estado, multa y
## botón de coima, que abre el minijuego de los documentos (BribeView).
func _security_card(zid: String) -> Control:
	var card := U.panel("Inset")
	var col := U.vbox(4)
	card.add_child(col)
	var top := U.hbox(6)
	top.add_child(U.icon("candado"))
	var st := U.label("", U.SIZE_SMALL, U.TEXT, true)
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(st)
	col.add_child(top)
	var fine := U.label("", U.SIZE_SMALL, UiColors.LOSS, true)
	col.add_child(fine)
	var b := UiColors.buy_button("COIMEAR A LA POLICÍA", Security.bribe_cost(m), func() -> void:
		var r := Security.can_bribe(m, zid)
		if Main.instance.result(r):
			Main.instance.modal_host.close_all()
			MinigameHost.play_bribe(zid), 36)
	col.add_child(b)
	var upd := func() -> void:
		var left := Security.protected_left(m, zid)
		st.text = ("Seguridad arreglada: %s" % Fmt.duration(left)) if left > 0.0 else "Sin seguridad: te pueden robar mercadería"
		st.add_theme_color_override("font_color", UiColors.GAIN if left > 0.0 else UiColors.LOSS)
		var fl := Security.fine_left(m)
		fine.visible = fl > 0.0
		fine.text = "Multa: -%d %% de ingresos por %s" % [int(round(Security.fine_income(m) * 100)), Fmt.duration(fl)]
		var n := Security.bribes_left_today(m)
		b.set_meta("label", "COIMEAR (%d/%d HOY)" % [n, Security.bribe_daily(m)])
		UiColors.set_cost(b, Security.bribe_cost(m), "" if n > 0 else "COMISARÍA CERRADA HASTA MAÑANA")
	upd.call()
	_refreshers.append(upd)
	return card


# ---------------------------------------------------------------- EMPLEADOS

func _build_employees() -> void:
	var d := m.derive(bid)
	var team := m.employees_of(bid)
	var head := U.hbox(6)
	var hl := _section("Equipo %d/%d" % [team.size(), d["slots"]])
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hl)
	head.add_child(U.label("Sueldos -" + Fmt.per_sec(d["salary_sec"]), U.SIZE_SMALL, UiColors.LOSS, true))
	_content.add_child(head)
	if m.salary_debt > 0:
		_content.add_child(U.para("Hay sueldos atrasados (%s): el equipo rinde 50 %% hasta que se paguen." % Fmt.cost(m.salary_debt), U.SIZE_SMALL, UiColors.LOSS))
	for e in team:
		_content.add_child(_employee_row(e, true, -1))
	if team.is_empty():
		_content.add_child(U.para("Todavía atendés vos. Contratá a alguien y el negocio trabaja solo.", U.SIZE_SMALL, U.TEXT_SOFT))
	_content.add_child(U.separator())
	var ch := U.hbox(6)
	var cl := _section("Candidatos")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(cl)
	var reroll := U.button("Buscar otros", "crema", "", 36, U.SIZE_BODY)
	U.on_press(reroll, func() -> void: Main.instance.result(EmployeeSystem.reroll(m, bid)))
	var upd_r := func() -> void:
		var cd := float(m.biz[bid]["reroll_cd"])
		reroll.disabled = cd > 0.0
		reroll.text = "Buscar otros" if cd <= 0.0 else "Nuevos en " + Fmt.duration(cd)
	upd_r.call()
	_refreshers.append(upd_r)
	ch.add_child(reroll)
	_content.add_child(ch)
	if team.size() >= int(d["slots"]):
		_content.add_child(U.para("No hay puestos libres. Se suman en los niveles 10, 50 y 100 y con la mejora de confianza.", U.SIZE_SMALL, UiColors.WARN))
	EmployeeSystem.ensure_candidates(m, bid)
	var cands: Array = m.biz[bid]["candidates"]
	for i in cands.size():
		_content.add_child(_employee_row(cands[i], false, i))


func _employee_row(e: Dictionary, hired: bool, index: int) -> Control:
	var role: Dictionary = m.data.role_by_id[e["role"]]
	var eff := m.employee_efficiency(e) if hired else float(e["eff"])
	var card := U.panel("Inset")
	var outer := U.vbox(6)
	card.add_child(outer)
	var row := U.hbox(8)
	outer.add_child(row)
	row.add_child(_portrait(int(e["variant"])))
	var col := U.vbox(1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var top := U.hbox(4)
	var n := U.label(e["name"], U.SIZE_BODY, U.TEXT, true)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	top.add_child(n)
	top.add_child(U.label("%d %%" % int(round(eff * 100)), U.SIZE_SMALL, UiColors.GAIN if eff >= 0.9 else U.TEXT_SOFT, true))
	col.add_child(top)
	var sub: String = role["name"]
	if hired:
		sub += " · nv %d" % EmployeeSystem.xp_level(m, e)
	col.add_child(U.label(sub, U.SIZE_SMALL, UiColors.INFO, true))
	col.add_child(U.para(_benefit(role, eff), U.SIZE_SMALL, UiColors.GAIN))
	var cons := _drawbacks(role)
	if cons != "":
		col.add_child(U.para(cons, U.SIZE_SMALL, UiColors.LOSS))
	# El sueldo sube con el negocio (15.0): se muestra el de hoy y cómo crece.
	var growth := float(role.get("salary_exp", m.data.employees_cfg.get("salary_level_exp", 0.85)))
	var how := "casi no sube" if growth < 0.5 else ("sube igual que el negocio" if growth >= 1.0 else "sube con el negocio")
	col.add_child(U.label("Sueldo %s · %s" % [Fmt.per_sec(EmployeeSystem.salary_of(m, e, bid)), how], U.SIZE_SMALL, UiColors.LOSS))
	row.add_child(col)
	if hired:
		var fire := U.button("Despedir", UiColors.BTN_DANGER, "", 32, U.SIZE_SMALL)
		var eid: String = e["id"]
		U.on_press(fire, func() -> void:
			Main.instance.confirm("¿Despedir a %s?" % e["name"],
				"Se paga una indemnización de %s y el negocio pierde lo que aporta." % Fmt.cost(EmployeeSystem.severance(m, eid)),
				"Despedir", func() -> void: Main.instance.result(EmployeeSystem.fire(m, eid))))
		outer.add_child(fire)
	else:
		var hire := UiColors.buy_button("CONTRATAR", int(e["hire"]), func() -> void: Main.instance.result(EmployeeSystem.hire(m, bid, index)), 40)
		hire.icon = U.icon_tex("persona")
		var upd := func() -> void:
			var dd := m.derive(bid)
			UiColors.set_cost(hire, int(e["hire"]), "Sin puestos libres" if int(dd["team_size"]) >= int(dd["slots"]) else "")
			if not hire.disabled:
				hire.icon = U.icon_tex("persona")
		upd.call()
		_refreshers.append(upd)
		outer.add_child(hire)
	return card


## Retrato del empleado: cabeza y torso del sprite (32x48) a escala x2,
## en un marco fijo para que nunca se estire con el alto de la tarjeta.
func _portrait(variant: int) -> Control:
	var at := AtlasTexture.new()
	at.atlas = U.tex("characters/worker_%d.png" % variant)
	var fw := 32
	at.region = Rect2(4 * fw + 4, 2, 24, 24)
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("a9d2f2")
	sb.border_color = Color("3d1b0b")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := TextureRect.new()
	face.texture = at
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(48, 48)
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(face)
	return frame


## Lo malo del rol (efectos negativos, fijos): "Contra: -10 % velocidad".
func _drawbacks(role: Dictionary) -> String:
	var parts := []
	var fx: Dictionary = role["effects"]
	var names := {"speed": "velocidad", "revenue": "ingresos", "restock_speed": "reposición", "team_eff": "al resto del equipo"}
	for k in names:
		if fx.has(k) and float(fx[k]) < 0.0:
			parts.append("%d %% %s" % [int(round(float(fx[k]) * 100)), names[k]])
	return ("Contra: " + " · ".join(parts)) if not parts.is_empty() else ""


## Qué hace, en pocas palabras: "Vende solo · +4 % velocidad".
func _benefit(role: Dictionary, eff: float) -> String:
	var parts := []
	if role.get("auto_sell", false):
		parts.append("vende solo")
	if role.get("auto_restock", false):
		parts.append("repone solo")
	var fx: Dictionary = role["effects"]
	var pct := func(k: String) -> int: return int(round(float(fx[k]) * eff * 100))
	var good := func(k: String) -> bool: return fx.has(k) and float(fx[k]) > 0.0
	if good.call("speed"):
		parts.append("+%d %% velocidad" % pct.call("speed"))
	if good.call("revenue"):
		parts.append("+%d %% ingresos" % pct.call("revenue"))
	if good.call("restock_speed"):
		parts.append("+%d %% reposición" % pct.call("restock_speed"))
	if good.call("team_eff"):
		parts.append("+%d %% al equipo" % pct.call("team_eff"))
	if good.call("zone_revenue"):
		parts.append("+%d %% en la zona" % pct.call("zone_revenue"))
	if good.call("salary_cut"):
		parts.append("-%d %% sueldos del local" % pct.call("salary_cut"))
	if good.call("theft_guard"):
		parts.append("%d %% de espantar robos" % mini(90, pct.call("theft_guard")))
	if float(fx.get("xp_rate", 1.0)) > 1.0:
		parts.append("aprende x%s más rápido" % str(fx["xp_rate"]).trim_suffix(".0"))
	if role.get("manager", false):
		parts.append("arregla fallas")
	var t := " · ".join(parts)
	return t.substr(0, 1).to_upper() + t.substr(1)


# ------------------------------------------------------------------ MEJORAS

func _build_upgrades() -> void:
	var items := []
	for u in m.data.upgrades:
		var st := m.upgrade_status(bid, u["id"])
		var order := 0 if (not st["locked"] and not st["maxed"]) else (1 if st["locked"] else 2)
		items.append([order, u, st])
	items.sort_custom(func(a, b): return a[0] < b[0])
	var last_group := -1
	for it in items:
		var group: int = it[0]
		if group != last_group:
			last_group = group
			if group == 1:
				_content.add_child(_section("Bloqueadas"))
			elif group == 2:
				_content.add_child(_section("Completas"))
		_content.add_child(_upgrade_card(it[1], it[2]))


func _upgrade_card(u: Dictionary, st: Dictionary) -> Control:
	var uid: String = u["id"]
	var locked: bool = st["locked"]
	var card := U.panel("InsetDark" if locked else "Inset")
	var col := U.vbox(3)
	card.add_child(col)
	var head := U.hbox(6)
	head.add_child(U.icon(u["icon"] if not locked else "candado"))
	var name := U.label(m.upgrade_name(bid, uid), U.SIZE_BODY, U.TEXT_LIGHT if locked else U.TEXT, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	head.add_child(name)
	head.add_child(U.label("Nv %d/%d" % [st["level"], st["max"]], U.SIZE_SMALL, U.GOLD if locked else U.TEXT_SOFT, true))
	col.add_child(head)
	col.add_child(U.para(_effect_text(u), U.SIZE_SMALL, UiColors.GAIN_LIGHT if locked else UiColors.GAIN))
	if locked:
		for r in st["reasons"]:
			var rr := U.hbox(4)
			rr.add_child(U.icon("candado"))
			rr.add_child(U.para(r, U.SIZE_SMALL, UiColors.LOSS_LIGHT))
			col.add_child(rr)
		var req_lvl := int(u["requires_level"])
		if int(m.biz[bid]["level"]) < req_lvl:
			col.add_child(UiColors.requirement_row({"text": "Nivel del negocio", "current": float(m.biz[bid]["level"]), "target": float(req_lvl), "met": false, "money": false}, true))
	elif not st["maxed"]:
		var gain := m.preview_profit_gain(bid, func(s: Dictionary) -> void: s["upgrades"][uid] = int(s["upgrades"].get(uid, 0)) + 1)
		if gain > 0.01:
			col.add_child(U.label("Te suma +%s" % Fmt.per_sec(gain), U.SIZE_SMALL, UiColors.GAIN, true))
		var buy := func() -> void:
			_shine_uid = uid
			if not Main.instance.result(m.buy_upgrade(bid, uid)):
				_shine_uid = ""
		var b := UiColors.buy_button("COMPRAR", int(st["cost"]), buy, 40)
		_refreshers.append(func() -> void:
			var s2 := m.upgrade_status(bid, uid)
			if not s2["maxed"]:
				UiColors.set_cost(b, int(s2["cost"])))
		col.add_child(b)
	if uid == _shine_uid:
		_shine_uid = ""
		Juice.gold_shine.call_deferred(card)
	return card


## Lo que da cada nivel, corto: "+50 % capacidad de mercadería".
func _effect_text(u: Dictionary) -> String:
	var parts := []
	for e in u["effects"]:
		var mult := 1 if e["stat"] == "slots" else 100
		parts.append(STAT_TEXT[e["stat"]] % int(round(float(e["value"]) * mult)))
	return " y ".join(parts) + " por nivel"


# ----------------------------------------------------------------- DATOS

func _build_data() -> void:
	var d := m.derive(bid)
	var s: Dictionary = m.biz[bid]
	var def: Dictionary = m.data.business_by_id[bid]
	_content.add_child(U.para(def["description"], U.SIZE_SMALL, U.TEXT))
	_content.add_child(_section("Por segundo"))
	_content.add_child(U.stat_row("Ingresos", "+" + Fmt.per_sec(d["revenue_sec"]), UiColors.GAIN))
	_content.add_child(U.stat_row("Mercadería", "-" + Fmt.per_sec(d["cost_cycle"] / d["cycle"]), UiColors.LOSS))
	_content.add_child(U.stat_row("Sueldos", "-" + Fmt.per_sec(d["salary_sec"]), UiColors.LOSS))
	var net := float(d["profit_sec"]) - float(d["salary_sec"])
	_content.add_child(U.stat_row("Ganancia neta", ("+" if net >= 0 else "") + Fmt.per_sec(net), UiColors.GAIN if net >= 0 else UiColors.LOSS))
	_content.add_child(_section("El negocio"))
	var rows := [
		["Nivel", "%d / %d" % [int(s["level"]), int(def["max_level"])]],
		["Clientes por venta", Fmt.num(d["units"])],
		["Cada venta tarda", Fmt.cycle(d["cycle"])],
		["Ingreso por venta", Fmt.money(d["revenue_cycle"])],
		["Automatización", ["Manual", "Vende solo", "Vende y repone solo", "Gestión total"][int(d["automation"])]],
		["Clientes extra por la zona", "+%d %%" % int(round(float(d["zone_demand"]) * 100))],
		["Competencia", "-%d %%" % int(round(float(d["competition"]) * 100))],
		["Eventos", "x%s" % str(snappedf(d["event_revenue"], 0.01))],
		["Prestigio y turbos", "x%s" % str(snappedf(m.prestige_multiplier() * m.boost_multiplier(), 0.01))],
		["Ventas realizadas", Fmt.integer(s["sales"])],
		["Ganado en total", Fmt.money(s["earned"])],
		["Invertido", Fmt.money(s["invested"])],
	]
	for r in rows:
		_content.add_child(U.stat_row(r[0], r[1]))

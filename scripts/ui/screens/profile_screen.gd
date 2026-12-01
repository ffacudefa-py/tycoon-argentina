class_name ProfileScreen
extends Control
## Sección PERFIL: identidad de la empresa, nivel empresarial, prestigio y
## accesos (logros, amigos, estadísticas, historia, bonos y ajustes).
## 15.4: simplificada. Antes apilaba siete tarjetas largas (resumen, amigos,
## todos los logros, prestigio, hitos, tienda, botones); ahora es la cabecera,
## la tarjeta violeta del prestigio y una grilla de 6 accesos que abren su
## ventana. El resumen vive en Estadísticas.

var m: GameModel
var _col: VBoxContainer
var _stage_bar: ProgressBar
var _stage_label: Label
var _timer := 0.0


func _ready() -> void:
	m = Game.m
	_col = U.vbox(6)
	var sc := U.scroll(U.margin(_col, 6, 6, 6, 8))
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sc)
	m.profile_changed.connect(rebuild)
	m.progress_changed.connect(rebuild)
	m.stage_changed.connect(func(_s: int) -> void: rebuild())
	Friends.changed.connect(_on_friends_changed)
	Auth.changed.connect(rebuild)
	rebuild()


func on_shown() -> void:
	rebuild()


func rebuild() -> void:
	# Oculta no se rearma: on_shown() la reconstruye al mostrarla.
	if not is_visible_in_tree():
		return
	U.clear(_col)
	_col.add_child(_header())
	_col.add_child(_prestige())
	_col.add_child(_tiles())
	_col.add_child(U.para("Coronados de Gloria v%s · %s Fuente VT323 (licencia OFL). Arte, sonidos y nombres originales y ficticios." % [ProjectSettings.get_setting("application/config/version"), Cloud.status_text() if Auth.signed_in() else "Progreso guardado en este teléfono (con una cuenta, también en la nube)."], U.SIZE_SMALL, Color("8c8aa8")))
	_refresh()


func _header() -> Control:
	var card := U.panel("Card", 0)
	var outer := U.vbox(0)
	card.add_child(outer)
	# Banner 3:1 con botón para cambiarlo
	var banner_box := Control.new()
	banner_box.custom_minimum_size.y = 96
	banner_box.clip_contents = true
	var banner := TextureRect.new()
	ProfileWidgets.apply_banner(banner)
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.add_child(banner)
	var bbtn := U.button("Cambiar banner", "crema", "", 26, U.SIZE_SMALL)
	bbtn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bbtn.position = Vector2(-112, 6)
	bbtn.custom_minimum_size.x = 106
	U.on_press(bbtn, ProfileWidgets.banner_menu)
	banner_box.add_child(bbtn)
	outer.add_child(banner_box)
	var row := U.hbox(8)
	outer.add_child(U.margin(row, 6, 6, 6, 6))
	# Foto circular (o avatar pixel) que se toca para cambiar
	var av := Button.new()
	av.flat = true
	av.focus_mode = Control.FOCUS_NONE
	av.custom_minimum_size = Vector2(70, 70)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ring := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("5a2e1e")
	sb.set_corner_radius_all(35)
	sb.border_color = Color("fff6e6")
	sb.set_border_width_all(2)
	ring.add_theme_stylebox_override("panel", sb)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(ring)
	var big := TextureRect.new()
	ProfileWidgets.apply_avatar(big)
	big.set_anchors_preset(Control.PRESET_FULL_RECT)
	big.offset_left = 3
	big.offset_top = 3
	big.offset_right = -3
	big.offset_bottom = -3
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(big)
	U.on_press(av, ProfileWidgets.photo_menu)
	row.add_child(av)
	var col := U.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_row := U.hbox(4)
	# Nombres largos: hasta dos líneas y, si igual no entra, "…". Ninguna
	# etiqueta de esta columna fija un ancho mínimo (si no, empujaban el botón
	# Editar fuera de la tarjeta).
	var n := U.label(m.profile["company"], U.SIZE_TITLE, U.TEXT, true)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.custom_minimum_size.x = 1
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(n)
	var edit := U.button("Editar", "crema", "", 22, U.SIZE_SMALL)
	edit.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	U.on_press(edit, RenameDialog.open)
	name_row.add_child(edit)
	col.add_child(name_row)
	col.add_child(_shown_badges())
	col.add_child(_fit(U.label("Etapa %d de %d · %s" % [m.stage, m.data.stages.size(), m.data.stage_name(m.stage)], U.SIZE_SMALL, U.GREEN, true)))
	_stage_bar = U.progress("violeta", 8)
	col.add_child(_stage_bar)
	_stage_label = _fit(U.label("", U.SIZE_SMALL, U.TEXT_SOFT))
	col.add_child(_stage_label)
	row.add_child(col)
	return card


## Etiqueta de una línea que se recorta con "…" en vez de ensanchar la tarjeta.
func _fit(l: Label) -> Label:
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.custom_minimum_size.x = 1
	return l


## 15.4: los seis accesos del perfil, en grilla de 2 columnas.
func _tiles() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.add_child(_tile("Logros", "%d/%d" % [m.achievements.size(), m.data.achievements.size()], "estrella", "amarillo", _open_achievements))
	var pending := Friends.pending_count()
	var fsub := "Ranking y mates"
	var fstyle := "celeste"
	if not Auth.signed_in():
		fsub = "Creá tu cuenta"
	elif not Auth.email_verified:
		fsub = "Verificá tu email"
		fstyle = "amarillo"
	elif pending > 0:
		fsub = "%d solicitud%s" % [pending, "" if pending == 1 else "es"]
		fstyle = "verde"
	elif Friends.my_code != "":
		fsub = "%d amigo%s" % [Friends.friends.size(), "" if Friends.friends.size() == 1 else "s"]
	grid.add_child(_tile("Amigos", fsub, "persona", fstyle, FriendsModal.open))
	grid.add_child(_tile("Estadísticas", "Tu empresa en números", "grafico", "crema", func() -> void: StatsModal.open()))
	grid.add_child(_tile("Historia", "Tus hitos", "calendario", "crema", _open_history))
	grid.add_child(_tile("Bonos", "Premios por anuncio", "regalo", "crema", func() -> void: AdsModal.open()))
	grid.add_child(_tile("Ajustes", "Sonido, cuenta…", "engranaje", "crema", func() -> void: SettingsModal.open()))
	return grid


func _tile(title: String, sub: String, icon_name: String, style: String, fn: Callable) -> Button:
	var b := U.button("", style, "", 58, U.SIZE_BODY)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.x = 1
	var row := U.hbox(6)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(U.icon32(icon_name))
	var col := U.vbox(0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var light := style in ["verde", "rojo", "violeta"]
	var t := _fit(U.label(title, U.SIZE_BODY, U.TEXT_LIGHT if light else U.TEXT, true))
	col.add_child(t)
	col.add_child(_fit(U.label(sub, U.SIZE_SMALL, Color("eafff0") if light else U.TEXT_SOFT)))
	row.add_child(col)
	b.add_child(row)
	U.on_press(b, fn)
	return b


## Los amigos se actualizan solos cada tanto: sólo se rearma si se ve el perfil.
func _on_friends_changed() -> void:
	if is_visible_in_tree():
		rebuild()


const ACH_CATEGORIES := {"ventas": "Ventas", "dinero": "Dinero", "negocios": "Negocios", "equipo": "Equipo",
	"conquista": "Conquista", "aventura": "Aventuras"}
const ACH_TIERS := {"bronce": "Bronce", "plata": "Plata", "oro": "Oro", "diamante": "Diamante"}


## 15.2: las insignias elegidas para mostrar (hasta Badges.MAX_SHOWN). Se tocan
## para ver el detalle; sin ninguna elegida, una pista de cómo hacerlo.
func _shown_badges() -> Control:
	var ids := Badges.shown(m)
	if ids.is_empty():
		return _fit(U.label("Elegí tus insignias en Logros.", U.SIZE_SMALL, U.TEXT_SOFT))
	var row := U.hbox(3)
	for id in ids:
		var b := _badge_button(id, true, Vector2(26, 26))
		row.add_child(b)
	return row


## Botón de una insignia (de logro o especial) que abre su detalle.
func _badge_button(id: String, got: bool, size: Vector2) -> TextureButton:
	var b := TextureButton.new()
	if Badges.is_special(id):
		b.texture_normal = ProfileWidgets.badge_tex(m, id)
	else:
		b.texture_normal = badge_tex(m.data.achievement_by_id[id], got)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.ignore_texture_size = true
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = Badges.display_name(m, id)
	U.on_press(b, func() -> void:
		if Badges.is_special(id):
			_special_info(id)
		else:
			_achievement_info(m.data.achievement_by_id[id]))
	return b


## Marca (tilde) en la esquina de las insignias que se muestran en el perfil.
func _mark_shown(b: Control) -> void:
	var tick := U.icon("check")
	tick.custom_minimum_size = Vector2(12, 12)
	tick.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tick.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tick.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tick.position = Vector2(-13, 0)
	tick.size = Vector2(12, 12)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tick)


## Botón "Mostrar en mi perfil" / "Dejar de mostrar" del detalle de una insignia.
func _show_toggle(id: String) -> Button:
	var on := Badges.is_shown(m, id)
	var b := U.button("Dejar de mostrar" if on else "Mostrar en mi perfil", "crema" if on else "verde", "persona", 30, U.SIZE_SMALL)
	U.on_press(b, func() -> void:
		var r := Badges.toggle_shown(m, id)
		Main.instance.result(r)
		if r["ok"]:
			Main.instance.modal_host.close_top())
	return b


func _special_info(id: String) -> void:
	var s: Dictionary = Badges.SPECIAL[id]
	var body := U.vbox(6)
	var big := TextureRect.new()
	big.texture = ProfileWidgets.badge_tex(m, id)
	big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.custom_minimum_size = Vector2(64, 64)
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(big)
	body.add_child(U.label("Insignia especial", U.SIZE_SMALL, U.TEXT_SOFT, true, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(U.para(s["description"], U.SIZE_BODY, U.TEXT))
	var at := float((m.profile.get("badges", {}) as Dictionary).get(id, 0.0))
	if at > 0.0:
		body.add_child(U.label("Ganada el " + Time.get_date_string_from_unix_time(int(at)), U.SIZE_SMALL, U.TEXT_SOFT))
	if id == "pionero" and PioneerRegistry.active() and not Auth.verified():
		# Sin cuenta la insignia queda sólo en este teléfono y no se cuentan sus días.
		body.add_child(U.para("Creá una cuenta (Perfil → Amigos) para quedar en el registro de pioneros y no perder la insignia si cambiás de teléfono.", U.SIZE_SMALL, U.RED))
	body.add_child(_show_toggle(id))
	Main.instance.modal_host.open(s["name"], body, true, 280)


## Insignia del logro (15.0, tools/art/badges15.py): la suya o la bloqueada de su categoría.
static func badge_tex(a: Dictionary, got: bool) -> Texture2D:
	var t := U.tex("res://assets/iconos/badges/%s.png" % (a["id"] if got else "locked_" + str(a.get("category", "aventura"))))
	return t if t else U.icon_tex(a["icon"] if got else "candado")


## 15.4: los logros pasaron a su propia ventana (se rearma al elegir insignias).
func _open_achievements() -> void:
	var body := U.vbox(6)
	body.add_child(_achievements())
	var w := Main.instance.modal_host.open("Logros (%d/%d)" % [m.achievements.size(), m.data.achievements.size()], body, true, 330)
	var refill := func() -> void:
		if is_instance_valid(body):
			U.clear(body)
			body.add_child(_achievements())
	m.profile_changed.connect(refill)
	w.closed.connect(func() -> void:
		if m.profile_changed.is_connected(refill):
			m.profile_changed.disconnect(refill))


func _achievements() -> Control:
	var col := U.vbox(6)
	col.add_child(U.para("Tocá una insignia ganada para mostrarla en tu perfil (hasta %d)." % Badges.MAX_SHOWN, U.SIZE_SMALL, U.TEXT_SOFT))
	var specials := Badges.special_owned(m)
	if not specials.is_empty():
		col.add_child(U.label("Especiales", U.SIZE_SMALL, U.TEXT_SOFT, true))
		var srow := U.hbox(2)
		for id in specials:
			var sb := _badge_button(id, true, Vector2(42, 40))
			if Badges.is_shown(m, id):
				_mark_shown(sb)
			srow.add_child(sb)
		col.add_child(srow)
	for cat in ACH_CATEGORIES:
		var list: Array = m.data.achievements.filter(func(a: Dictionary) -> bool: return str(a.get("category", "aventura")) == cat)
		if list.is_empty():
			continue
		var got_n := list.filter(func(a: Dictionary) -> bool: return m.achievements.has(a["id"])).size()
		col.add_child(U.label("%s · %d/%d" % [ACH_CATEGORIES[cat], got_n, list.size()], U.SIZE_SMALL, U.TEXT_SOFT, true))
		var grid := GridContainer.new()
		grid.columns = 7
		grid.add_theme_constant_override("h_separation", 2)
		grid.add_theme_constant_override("v_separation", 2)
		for a in list:
			var got := m.achievements.has(a["id"])
			var b := TextureButton.new()
			b.texture_normal = badge_tex(a, got)
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			b.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
			b.ignore_texture_size = true
			b.custom_minimum_size = Vector2(42, 40)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = a["name"]
			var aa: Dictionary = a
			U.on_press(b, func() -> void: _achievement_info(aa))
			if got and Badges.is_shown(m, a["id"]):
				_mark_shown(b)
			grid.add_child(b)
		col.add_child(grid)
	return col


func _achievement_info(a: Dictionary) -> void:
	var body := U.vbox(6)
	var got := m.achievements.has(a["id"])
	var big := TextureRect.new()
	big.texture = badge_tex(a, got)
	big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.custom_minimum_size = Vector2(64, 64)
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(big)
	body.add_child(U.label("%s · %s" % [ACH_TIERS.get(str(a.get("tier", "bronce")), "Bronce"), ACH_CATEGORIES.get(str(a.get("category", "aventura")), "")],
		U.SIZE_SMALL, U.TEXT_SOFT, true, HORIZONTAL_ALIGNMENT_CENTER))
	body.add_child(U.para(a["description"], U.SIZE_BODY, U.TEXT))
	body.add_child(U.label("Premio: " + ProgressionSystem.describe(m, a["reward"]), U.SIZE_SMALL, U.GREEN, true))
	var v := m.metric(a["metric"])
	var bar := U.progress("amarillo", 8)
	bar.value = 1.0 if got else clampf(v / float(a["target"]), 0.0, 1.0)
	body.add_child(bar)
	if got:
		body.add_child(U.label("Desbloqueado el " + Time.get_date_string_from_unix_time(int(m.achievements[a["id"]])), U.SIZE_SMALL, U.TEXT_SOFT))
		body.add_child(_show_toggle(a["id"]))
	else:
		body.add_child(U.label("%s / %s" % [Fmt.num(minf(v, float(a["target"]))), Fmt.num(float(a["target"]))], U.SIZE_SMALL, U.TEXT_SOFT))
	Main.instance.modal_host.open(a["name"], body, true, 280)


## 15.4: tarjeta violeta con la corona dorada; toda la tarjeta abre el prestigio.
func _prestige() -> Control:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 76
	var card := U.panel("RoyalCard", 4)
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(card)
	var row := U.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var crown := PrestigeModal.crown(44)
	row.add_child(crown)
	var col := U.vbox(1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pts := int(m.prestige["points"])
	var title := _fit(U.label("Prestigio · %d punto%s" % [pts, "" if pts == 1 else "s"], U.SIZE_BODY, PrestigeModal.GOLD, true))
	col.add_child(title)
	var sub := ""
	var gain := PrestigeSystem.pending_points(m)
	var perks := PrestigeSystem.affordable_perks(m)
	if not PrestigeSystem.unlocked(m):
		sub = "Se habilita en la etapa %d" % int(m.data.prestige_cfg["min_stage"])
	elif gain > 0:
		sub = "Fundar un grupo nuevo: +%d puntos" % gain
	elif perks > 0:
		sub = "%d ventaja%s para comprar" % [perks, "" if perks == 1 else "s"]
	else:
		sub = "Ingresos x%s para siempre" % str(snappedf(m.prestige_multiplier(), 0.01))
	col.add_child(_fit(U.label(sub, U.SIZE_SMALL, PrestigeModal.LIGHT)))
	if PrestigeSystem.unlocked(m):
		col.add_child(_fit(U.label("Ingresos x%s · %d ventaja%s compradas" % [str(snappedf(m.prestige_multiplier(), 0.01)), _perks_bought(), "" if _perks_bought() == 1 else "s"], U.SIZE_SMALL, PrestigeModal.SOFT)))
	row.add_child(col)
	var go := U.icon("derecha")
	go.modulate = PrestigeModal.GOLD
	row.add_child(go)
	U.on_press(b, PrestigeModal.open)
	return b


func _perks_bought() -> int:
	var n := 0
	for pid in m.prestige.get("perks", {}):
		n += int(m.prestige["perks"][pid])
	return n


## 15.4: los hitos de tu historia, en su propia ventana.
func _open_history() -> void:
	var col := U.vbox(3)
	var list: Array = m.profile.get("milestones", [])
	if list.is_empty():
		col.add_child(U.para("Todavía no hay hitos. Abrí negocios y conquistá provincias.", U.SIZE_SMALL, U.TEXT_SOFT))
	for i in range(list.size() - 1, -1, -1):
		var it: Dictionary = list[i]
		col.add_child(U.para("%s · %s" % [Time.get_date_string_from_unix_time(int(it["t"])), it["text"]], U.SIZE_SMALL, U.TEXT_SOFT))
	Main.instance.modal_host.open("Hitos de tu historia", col, true, 320)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_timer += delta
	if _timer >= 0.5:
		_timer = 0.0
		_refresh()


func _refresh() -> void:
	if _stage_bar == null or not is_instance_valid(_stage_bar):
		return
	# 10.0: la etapa avanza con cada región conquistada.
	if m.stage >= m.data.stages.size():
		_stage_bar.value = 1.0
		_stage_label.text = "¡Toda la Argentina es tuya!"
	else:
		var region: Dictionary = m.data.regions[m.stage - 1]
		var total := m.data.zones_in_region(region["id"]).size()
		var done := ConquestSystem.conquered_in_region(m, region["id"])
		_stage_bar.value = float(done) / maxf(1.0, float(total))
		_stage_label.text = "%s: %d/%d provincias para la etapa %d" % [region["name"], done, total, m.stage + 1]

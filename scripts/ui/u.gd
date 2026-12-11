class_name U
extends RefCounted
## Fábrica de widgets pixel art y utilidades de interfaz.
## Mantiene un único estilo en todo el juego (lección de PassIdle: un kit de
## UI compartido en vez de estilos sueltos por pantalla).

const PA := "res://assets/pixel_art/"
## Paleta 11 (docs/style-guide.md §1): texto marrón sobre crema, fondo de madera cálida.
const TEXT := Color("3d1b0b")
const TEXT_SOFT := Color("6b3f26")
const TEXT_LIGHT := Color("fff6e6")
const GOLD := Color("f2d173")
const GREEN := Color("256b42")
const RED := Color("c0394a")
const BG := Color("5c3520")

## Tamaños pensados para VT323 (alta y angosta): mismo ancho de línea que
## la fuente anterior, letras más altas.
const SIZE_SMALL := 16
const SIZE_BODY := 18
const SIZE_TITLE := 24
const SIZE_BIG := 32

static var _tex_cache := {}
static var font_regular: Font
static var font_bold: Font


## Arte 11 (docs/style-guide.md): primero se busca en las carpetas nuevas
## (personajes / escenarios / íconos); si no está, el arte anterior.
const ART11 := {
	"characters/": "res://assets/personajes/",
	"businesses/": "res://assets/escenarios/businesses/", "locations/": "res://assets/escenarios/locations/",
	"interiors/": "res://assets/escenarios/interiors/", "backgrounds/": "res://assets/escenarios/backgrounds/",
	"map/": "res://assets/escenarios/map/", "effects/": "res://assets/escenarios/effects/",
	"icons/": "res://assets/iconos/icons/", "icons32/": "res://assets/iconos/icons32/",
	"start/": "res://assets/escenarios/start/",
	"particles/": "res://assets/iconos/particles/", "avatars/": "res://assets/iconos/avatars/",
	"ui/": "res://assets/iconos/ui/", "logo/": "res://assets/iconos/logo/",
}


static func tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		var full := path if path.begins_with("res://") else PA + path
		if not path.begins_with("res://"):
			for pre in ART11:
				if path.begins_with(pre):
					var alt: String = ART11[pre] + path.substr(pre.length())
					if ResourceLoader.exists(alt):
						full = alt
					break
		_tex_cache[path] = load(full) if ResourceLoader.exists(full) else null
	return _tex_cache[path]


static func icon_tex(name: String) -> Texture2D:
	var t := tex("icons/%s.png" % name)
	return t if t else tex("icons/estrella.png")


## Ícono 2.0 de 32x32 (navegación, fichas, botones grandes). Si no existe
## la versión grande, usa la de 16x16.
static func icon32_tex(name: String) -> Texture2D:
	var t := tex("icons32/%s.png" % name)
	return t if t else icon_tex(name)


## 15.6: ícono de 24x24 (botones de la escena: fachada, anuncios, cofres).
## Si no existe, el de 16.
static func icon24_tex(name: String) -> Texture2D:
	var t := tex("res://assets/iconos/icons24/%s.png" % name)
	return t if t else icon_tex(name)


static func icon32(name: String) -> TextureRect:
	var r := icon("")
	r.texture = icon32_tex(name)
	r.custom_minimum_size = r.texture.get_size()
	return r


static func label(text: String, size := SIZE_BODY, color := TEXT, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	# Nunca por debajo del mínimo legible (16 px virtuales de VT323).
	l.add_theme_font_size_override("font_size", maxi(size, SIZE_SMALL))
	l.add_theme_color_override("font_color", color)
	if bold and font_bold:
		l.add_theme_font_override("font", font_bold)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Texto largo que hace salto de línea (descripciones).
static func para(text: String, size := SIZE_SMALL, color := TEXT_SOFT) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 40
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func icon(name: String, path := "") -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(path) if path != "" else icon_tex(name)
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if r.texture:
		r.custom_minimum_size = r.texture.get_size()
	return r


## Botón con estilo de color. style: verde, amarillo, rojo, celeste, crema, gris, violeta.
static func button(text: String, style := "crema", icon_name := "", min_h := 26, size := SIZE_BODY) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "Btn_" + style
	b.custom_minimum_size.y = maxi(min_h, 32)   # objetivo táctil cómodo
	b.add_theme_font_size_override("font_size", maxi(size, SIZE_SMALL))
	if icon_name != "":
		b.icon = icon_tex(icon_name)
		b.expand_icon = false
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	press_feedback(b)
	return b


## 15.5: botón cuyo texto cambia (precios que crecen hasta "mil B"). El texto
## ya no cuenta para el ancho mínimo (clip_text): si no, un precio largo estira
## la columna entera y deja botones fuera de la pantalla. fit_button_font()
## elige la letra más grande de `sizes` con la que entra cada renglón.
static func fit_button(b: Button) -> void:
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


static func fit_button_font(b: Button, sizes: Array) -> void:
	var avail := b.size.x
	if avail <= 1.0:
		return
	var sb := b.get_theme_stylebox("normal")
	if sb:
		avail -= sb.get_minimum_size().x
	if b.icon:
		avail -= b.icon.get_width() + b.get_theme_constant("h_separation")
	var font := b.get_theme_font("font")
	var chosen: int = sizes[-1]
	for s in sizes:
		var fits := true
		for line in b.text.split("\n"):
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > avail:
				fits = false
				break
		if fits:
			chosen = s
			break
	if b.get_theme_font_size("font_size") != chosen:
		b.add_theme_font_size_override("font_size", chosen)


## Feedback al tocar: el botón se aplasta un poco (además del "hundido" del
## estilo) y se aclara; al soltar vuelve con un rebote elástico. Sólo visual:
## no cambia el área táctil. Con "Reducir movimiento" sólo vibra.
static func press_feedback(b: BaseButton) -> void:
	b.button_down.connect(func() -> void:
		Sfx.vibrate(10)
		if Settings.get_value("reduce_motion") or b.disabled:
			return
		b.pivot_offset = b.size / 2.0
		_kill_press_tween(b)
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector2(0.94, 0.9), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "modulate", Color(1.15, 1.15, 1.15), 0.06)
		b.set_meta("press_tween", tw))
	b.button_up.connect(func() -> void:
		if Settings.get_value("reduce_motion"):
			b.scale = Vector2.ONE
			b.modulate = Color.WHITE
			return
		_kill_press_tween(b)
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "modulate", Color.WHITE, 0.2)
		b.set_meta("press_tween", tw))


static func _kill_press_tween(b: BaseButton) -> void:
	if not b.has_meta("press_tween"):
		return
	var old = b.get_meta("press_tween")
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()


## Conecta una acción protegida contra dobles toques accidentales.
static func on_press(b: BaseButton, fn: Callable, sound := "tap") -> void:
	b.pressed.connect(func() -> void:
		var now := Time.get_ticks_msec()
		if now - int(b.get_meta("last_press", 0)) < 120:
			return
		b.set_meta("last_press", now)
		if sound != "":
			Sfx.play(sound)
		fn.call())


static func icon_button(icon_name: String, style := "crema", min_size := 28) -> Button:
	var b := button("", style, icon_name, min_size)
	b.custom_minimum_size = Vector2(min_size, min_size)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


static func panel(style := "Card", pad := 6) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = style
	return p


static func vbox(sep := 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 4) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func margin(node: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.add_child(node)
	return m


static func spacer(expand := true) -> Control:
	var c := Control.new()
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func progress(color := "verde", h := 8) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.min_value = 0.0
	p.max_value = 1.0
	p.step = 0.0
	p.custom_minimum_size.y = h
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.theme_type_variation = "Bar_" + color
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func scroll(child: Control) -> ScrollContainer:
	var s := DragScroll.new()
	# SHOW_NEVER (no DISABLED): el ancho mínimo del contenido no empuja la pantalla.
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.follow_focus = false
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s


## Fila "etiqueta ...... valor".
static func stat_row(key: String, value: String, value_color := TEXT) -> HBoxContainer:
	var h := hbox(4)
	var k := label(key, SIZE_SMALL, TEXT_SOFT)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.clip_text = true
	h.add_child(k)
	var v := label(value, SIZE_SMALL, value_color, true, HORIZONTAL_ALIGNMENT_RIGHT)
	k.custom_minimum_size.x = 40
	v.name = "Value"
	h.add_child(v)
	return h


static func separator() -> ColorRect:
	var c := ColorRect.new()
	c.color = Color("e0c79a")
	c.custom_minimum_size.y = 1
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


## Segmento de pestañas propio (botones). Devuelve el HBox; on_change(index).
static func tabs(names: Array, on_change: Callable, selected := 0) -> HBoxContainer:
	var h := hbox(2)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := button(names[i], "crema", "", 24, SIZE_SMALL)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.theme_type_variation = "Tab"
		var idx: int = i
		b.toggled.connect(func(on: bool) -> void:
			if on:
				Sfx.play("tap")
				on_change.call(idx))
		h.add_child(b)
	return h


static func rich(text: String, size := SIZE_SMALL) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = text
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", TEXT)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font_bold:
		r.add_theme_font_override("bold_font", font_bold)
	return r


static func avatar(aid: String) -> TextureRect:
	return icon("", "avatars/%s.png" % aid)


static func badge_for(business_id: String) -> TextureRect:
	return icon("", "businesses/%s_badge.png" % business_id)

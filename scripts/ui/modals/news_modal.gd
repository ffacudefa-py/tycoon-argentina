class_name NewsModal
extends RefCounted
## "Novedades": se muestra una vez por versión al entrar al juego (Ajustes guarda
## la última vista en news_seen). No aparece en las capturas automáticas.

const VERSION := "15.4"
const TITLE := "Novedades 15.4"
const ITEMS := [
	["corona", "Prestigio nuevo", "Los puntos ahora salen de lo que conquistás (60 por toda la Argentina) y no de la plata. Si ya habías fundado grupos, tus puntos y ventajas volvieron a cero: los grupos fundados siguen contando. Al llegar a CABA te avisa la franja violeta."],
	["trofeo", "Seis jefes de región", "Cada región tiene un magnate con apodo: La Dama del Azúcar, El Colorado, La Condesa, La Tormenta, El Toro y El Lobo. Te hacen jugadas, te esperan en la última provincia y a veces pasan por tu negocio."],
	["persona", "Decisiones con personajes", "Ramón, el inspector Gómez, la intendenta, el sindicato y más te plantean dilemas. Lo que elegís vuelve más adelante."],
	["camion", "Cadenas productivas", "Juntá negocios que se abastecen entre sí y firmá contratos: hasta +65 % en las ventas de toda la cadena."],
	["alerta", "El Holding del Plata", "Con toda la Argentina conquistada, El Lobo intenta comprarte provincias. Defendelas y ganale la asamblea final."],
	["grafico", "Precios más justos", "Abrir un negocio y sus primeros niveles ya no son gratis. Las mejoras de los últimos negocios cuestan mucho menos que antes."],
]


static func should_show() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			return false
	return str(Settings.get_value("news_seen")) != VERSION


static func open() -> void:
	Settings.set_value("news_seen", VERSION)
	var body := U.vbox(8)
	for it in ITEMS:
		var row := U.hbox(8)
		var ic := U.icon32(it[0])
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(ic)
		var col := U.vbox(1)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(U.label(it[1], U.SIZE_BODY, U.TEXT, true))
		col.add_child(U.para(it[2], U.SIZE_SMALL, U.TEXT_SOFT))
		row.add_child(col)
		body.add_child(row)
	var w_ref := []
	var ok := U.button("¡VAMOS!", "verde", "check", 44)
	U.on_press(ok, func() -> void: w_ref[0].close(), "coin")
	body.add_child(ok)
	w_ref.append(Main.instance.modal_host.open(TITLE, body))

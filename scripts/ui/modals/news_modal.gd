class_name NewsModal
extends RefCounted
## "Novedades": se muestra una vez por versión al entrar al juego (Ajustes guarda
## la última vista en news_seen). No aparece en las capturas automáticas.

const VERSION := "15.5"
const TITLE := "Novedades 15.5"
const ITEMS := [
	["billete", "Plata sin techo", "El tope de plata sube a $999 mil T: ninguna mejora del final queda fuera de alcance."],
	["calendario", "Relojes en vivo", "Turbos, eventos, esperas y la recompensa diaria cuentan solos con el menú abierto y siguen corriendo con el juego cerrado. La diaria se habilita sola a medianoche."],
	["check", "Más seguridad", "El juego comprueba con Google Play que es la app original antes de hablar con el servidor: así se frenan bots y abusos que podían dejar a todos sin partida en la nube."],
	["grafico", "Botones que entran", "Los precios largos ya no empujan los botones fuera de la pantalla y la barra de venta avanza fluida."],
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

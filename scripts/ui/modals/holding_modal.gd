class_name HoldingModal
extends RefCounted
## 15.4: el Holding del Plata (rival final). Muestra a Varela, su resistencia,
## la compra hostil en curso (contraoferta o pulseada), las provincias tomadas
## para recuperar y, con la resistencia en 0, la asamblea final.
##
## Pulseada: una barra que Varela tira para su lado todo el tiempo
## (pulse_pull por segundo) y vos empujás tocando rápido (pulse_push por
## toque). Si llegás al final antes de pulse_seconds, defendiste la provincia
## sin pagar; si no, podés volver a intentar mientras dure la compra hostil.

const BAD := Color("c0394a")


static func open() -> void:
	var m := Game.m
	var body := U.vbox(6)
	var w := Main.instance.modal_host.open(str(HoldingSystem.cfg(m).get("name", "Holding")), body, true, 320).with_help("holding")
	var refill := func() -> void:
		if is_instance_valid(body):
			U.clear(body)
			_build(m, body)
	refill.call()
	m.world_changed.connect(refill)
	w.closed.connect(func() -> void:
		if m.world_changed.is_connected(refill):
			m.world_changed.disconnect(refill))
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		var lbl := body.find_child("Countdown", true, false) as Label
		if lbl and HoldingSystem.attacking(m):
			lbl.text = "Te quedan %s para defenderla" % Fmt.duration(float(m.holding["attack"]["remaining"])))
	w.add_child(timer)


static func _build(m: GameModel, body: VBoxContainer) -> void:
	var c := HoldingSystem.cfg(m)
	var head := U.hbox(8)
	head.add_child(DilemmaModal.portrait(str(HoldingSystem.boss(m).get("portrait", "varela"))))
	var who := U.vbox(1)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_child(U.label(HoldingSystem.boss(m)["name"], U.SIZE_TITLE, U.TEXT, true))
	who.add_child(U.para(HoldingSystem.boss(m).get("role", ""), U.SIZE_SMALL, U.TEXT_SOFT))
	head.add_child(who)
	body.add_child(head)

	if bool(m.holding.get("defeated", false)):
		body.add_child(U.para("¡Lo venciste! El Holding del Plata vuelve más fuerte cuando fundes un nuevo grupo.", U.SIZE_BODY, U.GREEN))
		return
	if not HoldingSystem.active(m) or not bool(m.holding.get("started", false)):
		body.add_child(U.para("Cuando conquistes las 24 provincias, Varela va a intentar quedarse con tu imperio con compras hostiles. Defendé tus provincias y ganale la asamblea final.", U.SIZE_SMALL, U.TEXT))
		return

	var hp := HoldingSystem.health(m)
	var mx := maxi(1, int(m.holding.get("max", hp)))
	var row := U.hbox(6)
	row.add_child(U.label("Resistencia", U.SIZE_SMALL, U.TEXT, true))
	var bar := U.progress("rojo", 10)
	bar.value = float(hp) / float(mx)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(U.label("%d/%d" % [hp, mx], U.SIZE_SMALL, U.TEXT, true))
	body.add_child(row)
	body.add_child(U.para("Cada provincia que defendés le baja 1. Con 0, llamás a la asamblea final y lo sacás del país.", U.SIZE_SMALL, U.TEXT_SOFT))

	if HoldingSystem.attacking(m):
		var zid := HoldingSystem.attack_zone(m)
		var card := U.panel("WhiteCard", 6)
		var col := U.vbox(4)
		card.add_child(col)
		col.add_child(U.label("¡Compra hostil en %s!" % m.data.zone_by_id[zid]["name"], U.SIZE_BODY, BAD, true))
		col.add_child(U.para("%s vende 40 %% menos mientras dure. Si no la defendés, el Holding se queda con la provincia." % m.data.business_by_id[m.data.zone_by_id[zid]["business"]]["name"], U.SIZE_SMALL, U.TEXT))
		var cd := U.label("", U.SIZE_SMALL, U.TEXT_SOFT, true)
		cd.name = "Countdown"
		cd.text = "Te quedan %s para defenderla" % Fmt.duration(float(m.holding["attack"]["remaining"]))
		col.add_child(cd)
		var pay := U.button("Contraoferta · " + Fmt.cost(HoldingSystem.defend_cost(m)), "celeste", "billete", 38)
		pay.disabled = not m.economy.can_afford(HoldingSystem.defend_cost(m))
		U.on_press(pay, func() -> void: Main.instance.result(HoldingSystem.defend(m)))
		col.add_child(pay)
		var pulse := U.button("Pulseada con Varela (gratis)", "amarillo", "rayo", 38)
		U.on_press(pulse, func() -> void: _pulse(m, col))
		col.add_child(pulse)
		body.add_child(card)
	elif HoldingSystem.final_ready(m):
		var card2 := U.panel("RoyalCard", 6)
		var col2 := U.vbox(4)
		card2.add_child(col2)
		col2.add_child(U.label("Asamblea final", U.SIZE_BODY, PrestigeModal.GOLD, true))
		var rw: Dictionary = c.get("reward", {})
		col2.add_child(U.para("El Holding está contra las cuerdas. Comprá sus acciones y sacalo del país: %d cofres, +%d puntos de prestigio y la insignia Coronado de Gloria." % [int(rw.get("chests", 3)), int(rw.get("prestige_points", 0))], U.SIZE_SMALL, PrestigeModal.LIGHT))
		var fb := U.button("ASAMBLEA FINAL · " + Fmt.cost(HoldingSystem.final_cost(m)), "violeta", "corona", 42)
		fb.disabled = not m.economy.can_afford(HoldingSystem.final_cost(m)) or not HoldingSystem.taken_zones(m).is_empty()
		U.on_press(fb, func() -> void: Main.instance.result(HoldingSystem.final_assembly(m)))
		col2.add_child(fb)
		if not HoldingSystem.taken_zones(m).is_empty():
			col2.add_child(U.para("Antes recuperá tus provincias tomadas.", U.SIZE_SMALL, PrestigeModal.GOLD))
		body.add_child(card2)
	else:
		body.add_child(U.para("Varela prepara su próxima jugada. Tené plata a mano para defenderte.", U.SIZE_SMALL, U.TEXT_SOFT))

	var taken := HoldingSystem.taken_zones(m)
	if not taken.is_empty():
		body.add_child(U.label("Provincias tomadas (rinden %d %% menos)" % int(round((1.0 - float(c.get("taken_mult", 0.6))) * 100)), U.SIZE_SMALL, BAD, true))
		for zid in taken:
			var b := U.button("Recuperar %s · %s" % [m.data.zone_by_id[zid]["name"], Fmt.cost(HoldingSystem.recover_cost(m))], "verde", "bandera", 34, U.SIZE_SMALL)
			b.disabled = not m.economy.can_afford(HoldingSystem.recover_cost(m))
			var z: String = zid
			U.on_press(b, func() -> void: Main.instance.result(HoldingSystem.recover(m, z)))
			body.add_child(b)
	body.add_child(U.stat_row("Provincias defendidas", str(int(m.holding.get("defended", 0)))))
	body.add_child(U.stat_row("Veces que lo venciste", str(int(m.counter("holding_defeats")))))


## Minijuego de la pulseada dentro de la tarjeta de la compra hostil.
static func _pulse(m: GameModel, col: VBoxContainer) -> void:
	var c := HoldingSystem.cfg(m)
	U.clear(col)
	col.add_child(U.label("¡Tocá rápido para ganar la pulseada!", U.SIZE_BODY, U.TEXT, true, HORIZONTAL_ALIGNMENT_CENTER))
	var bar := U.progress("verde", 18)
	bar.value = 0.3
	col.add_child(bar)
	var info := U.label("", U.SIZE_SMALL, U.TEXT_SOFT, true, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(info)
	var tap := U.button("¡EMPUJAR!", "verde", "rayo", 64, U.SIZE_TITLE)
	tap.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	col.add_child(tap)
	var state := {"t": 0.0, "done": false}
	var push := float(c.get("pulse_push", 0.06))
	var pull := float(c.get("pulse_pull", 0.2))
	var limit := float(c.get("pulse_seconds", 12.0))
	tap.pressed.connect(func() -> void:
		if state["done"]:
			return
		bar.value = minf(1.0, bar.value + push)
		Sfx.play("tap", 0.9 + bar.value * 0.4)
		Sfx.vibrate(8))
	var timer := Timer.new()
	timer.wait_time = 0.05
	timer.autostart = true
	col.add_child(timer)
	timer.timeout.connect(func() -> void:
		if state["done"] or not is_instance_valid(bar):
			return
		state["t"] = float(state["t"]) + timer.wait_time
		bar.value = maxf(0.0, bar.value - pull * timer.wait_time)
		info.text = "Varela tira para su lado · %s" % Fmt.duration(maxf(0.0, limit - float(state["t"])))
		if bar.value >= 1.0:
			state["done"] = true
			Main.instance.result(HoldingSystem.win_pulse(m))
		elif bar.value <= 0.0 or float(state["t"]) >= limit:
			state["done"] = true
			tap.disabled = true
			info.text = "Varela ganó esta vez. Podés intentar de nuevo."
			var again := U.button("Otra vez", "amarillo", "rayo", 34)
			U.on_press(again, func() -> void: _pulse(m, col))
			col.add_child(again))

class_name ObjectiveStrip
extends PanelContainer
## Franja fija "OBJETIVO" bajo la barra superior: siempre responde
## "¿qué hago ahora?". Muestra el paso del tutorial guiado, o la misión
## principal en curso, o los premios pendientes de reclamar.
## Tocarla lleva a OBJETIVOS.
## 15.4: al llegar a CABA se vuelve violeta con la corona dorada e invita a
## fundar un nuevo grupo (prestigio); tocarla abre la pantalla del prestigio.
## También avisa (antes que nada, salvo el tutorial) si el Holding del Plata
## ataca una provincia o si un personaje quiere hablar con vos.

var _title: Label
var _bar: ProgressBar
var _progress: Label
var _reward: Label
var _icon: TextureRect
var _timer := 0.0
var _royal := false
var _action := ""      ## "" (OBJETIVOS), "prestige", "holding" o "dilemma"
var _style := "GoldCard"
var _shine: Tween


func _ready() -> void:
	theme_type_variation = "GoldCard"
	custom_minimum_size.y = 44
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row := U.hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = U.icon32("bandera")
	row.add_child(_icon)
	var col := U.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = U.label("", U.SIZE_BODY, U.TEXT, true)
	_title.clip_text = true
	col.add_child(_title)
	var prow := U.hbox(6)
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = U.progress("verde", 8)
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(_bar)
	_progress = U.label("", U.SIZE_SMALL, U.TEXT, true)
	prow.add_child(_progress)
	_reward = U.label("", U.SIZE_SMALL, U.GREEN, true)
	prow.add_child(_reward)
	col.add_child(prow)
	row.add_child(col)
	gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if not TutorialSteps.active(Game.m):
				Sfx.play("tap")
				_on_tap())
	_refresh()


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.3:
		_timer = 0.0
		_refresh()


func _refresh() -> void:
	var m := Game.m
	if TutorialSteps.active(m):
		var step := int(m.tutorial["step"])
		var st := TutorialSteps.current(m)
		_title.text = "OBJETIVO: " + st["goal"]
		_bar.value = float(step) / TutorialSteps.STEPS.size()
		_progress.text = "Paso %d/%d" % [step + 1, TutorialSteps.STEPS.size()]
		_reward.text = ("Premio: " + ProgressionSystem.describe(m, st["reward"])) if not st["reward"].is_empty() else ""
		_icon.texture = U.icon32_tex("bandera")
		_set_royal(false)
		_set_style("GoldCard", "")
		return
	if HoldingSystem.attacking(m):
		var zid := HoldingSystem.attack_zone(m)
		_set_royal(false)
		_set_style("Toast_bad", "holding")
		_title.text = "¡Compra hostil en %s! Defendela" % m.data.zone_by_id[zid]["name"]
		_bar.value = float(m.holding["attack"]["remaining"]) / maxf(1.0, float(HoldingSystem.cfg(m).get("attack_seconds", 300)))
		_progress.text = Fmt.duration(float(m.holding["attack"]["remaining"]))
		_reward.text = "Holding del Plata"
		_icon.texture = U.icon32_tex("alerta")
		return
	if HoldingSystem.final_ready(m):
		_set_royal(true)
		_set_style("RoyalCard", "holding")
		_title.text = "¡Asamblea final contra el Holding!"
		_bar.value = 1.0
		_progress.text = "Tocá acá"
		_reward.text = ""
		_icon.texture = U.icon32_tex("corona")
		return
	var dil := DilemmaSystem.pending(m)
	if not dil.is_empty():
		var ch := DilemmaSystem.speaker(m)
		var is_move: bool = m.story["pending"].get("move", false)
		_set_royal(false)
		_set_style("Toast_bad" if is_move else "Toast_info", "dilemma")
		_title.text = ("¡%s te hace una jugada!" if is_move else "%s quiere hablar con vos") % _short(ch.get("name", ""))
		var rem := float(m.story["pending"].get("remaining", 0.0))
		_bar.value = rem / maxf(1.0, float(DilemmaSystem.cfg(m).get("expire_seconds", 300)))
		_progress.text = Fmt.duration(rem)
		_reward.text = "Tocá para decidir"
		var tex := U.tex("res://assets/iconos/story/%s.png" % str(ch.get("portrait", "")))
		_icon.texture = tex if tex else U.icon32_tex("persona")
		return
	if PrestigeSystem.should_suggest(m):
		var gain := PrestigeSystem.pending_points(m)
		_set_royal(true)
		_set_style("RoyalCard", "prestige")
		_title.text = "¡Llegaste a CABA! Fundá un nuevo grupo"
		_bar.value = float(gain) / maxf(1.0, float(PrestigeSystem.max_run_points(m)))
		_progress.text = "+%d puntos" % gain
		_reward.text = "+%d %% ingresos para siempre" % PrestigeSystem.bonus_for(m, gain)
		_icon.texture = U.icon32_tex("corona")
		return
	_set_royal(false)
	_set_style("GoldCard", "")
	var pending := ProgressionSystem.unclaimed_count(m)
	if pending > 0:
		_title.text = "¡Tenés %d premio%s para reclamar!" % [pending, "" if pending == 1 else "s"]
		_bar.value = 1.0
		_progress.text = "Tocá acá"
		_reward.text = ""
		_icon.texture = U.icon32_tex("regalo")
		return
	var idx := int(m.missions["main_index"])
	if idx >= m.data.missions_main.size():
		_title.text = "OBJETIVO: ¡expandí tu imperio!"
		_bar.value = 1.0
		_progress.text = ""
		_reward.text = ""
		return
	var mis: Dictionary = m.data.missions_main[idx]
	var v := m.metric(mis["metric"])
	var target := float(mis["target"])
	_title.text = "OBJETIVO: " + mis["title"]
	_bar.value = clampf(v / target, 0.0, 1.0)
	var money: bool = mis["metric"] in ["money", "net_worth"]
	_progress.text = ("%s/%s" % [Fmt.money(minf(v, target)), Fmt.money(target)]) if money else ("%s/%s" % [Fmt.num(floorf(minf(v, target))), Fmt.num(target)])
	_reward.text = "Premio: " + ProgressionSystem.describe(m, mis["reward"])
	_icon.texture = U.icon32_tex("bandera")


## Estilo violeta y dorado del prestigio (o vuelta al dorado de siempre).
func _set_royal(on: bool) -> void:
	if on == _royal:
		return
	_royal = on
	_title.add_theme_color_override("font_color", Color("ffd458") if on else U.TEXT)
	_progress.add_theme_color_override("font_color", Color("f3eaff") if on else U.TEXT)
	_reward.add_theme_color_override("font_color", Color("ffd458") if on else U.GREEN)
	_bar.theme_type_variation = "Bar_violeta" if on else "Bar_verde"
	if _shine:
		_shine.kill()
		_shine = null
	modulate = Color.WHITE
	if on and not Settings.get_value("reduce_motion"):
		# Destello suave para que se note que es algo nuevo.
		_shine = create_tween().set_loops()
		_shine.tween_property(self, "modulate", Color(1.18, 1.1, 1.25), 0.7).set_trans(Tween.TRANS_SINE)
		_shine.tween_property(self, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)


func _set_style(variation: String, action: String) -> void:
	_action = action
	if variation != _style:
		_style = variation
		theme_type_variation = variation


func _on_tap() -> void:
	if _action == "prestige":
		PrestigeModal.open()
	elif _action == "holding":
		HoldingModal.open()
	elif _action == "dilemma":
		DilemmaModal.open()
	else:
		Main.instance.go_to(3)


## "Ignacio «El Lobo» Varela" -> "El Lobo" (en la franja no entra el nombre entero).
static func _short(n: String) -> String:
	var a := n.find("«")
	var b := n.find("»")
	if a >= 0 and b > a:
		return n.substr(a + 1, b - a - 1)
	return n

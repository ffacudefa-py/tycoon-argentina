class_name BusinessScene
extends Control
## Escena pixel art del negocio seleccionado. Dos vistas:
##
## - INTERIOR (por defecto): corte del local hecho con PXL (pared, piso y
##   muebles según el rubro y el nivel), empleados en sus puestos de trabajo
##   (data/interiors.json), mostradores en primer plano, animaciones del
##   ambiente (humo, vapor, neón, TV...) y clientes que entran y hacen fila.
## - FACHADA: la calle de la zona con el edificio del negocio y peatones.
##
## Todo es DECORATIVO: la cantidad de clientes sigue las ventas reales, pero
## nada de esto calcula la economía. Con calidad baja o "animaciones del
## escenario" desactivadas se reducen los personajes y se congelan los efectos.

const H := 170
## Fachada: el arte de la calle mide 480x200 y se recorta el cielo.
const ART_H := 200
const BG_W := 480
const BUILDING_BASE_Y := 168
const SHADOW_TOP := 130           # fila del cuadro del edificio donde empieza su sombra
const WALK_Y := 178
## Calzada de la calle (asfalto entre y=186 y 200 del arte): carril de adelante.
## StreetTraffic se dibuja DELANTE del negocio y de los peatones.
const ROAD_Y := 198
const WORKER_Y := 171
## Interior: lienzo 400x170.
const INT_W := 400
const CHAR_W := 32
const CHAR_FEET := 46
## Clientes a la vez según la calidad de efectos (15.0: menos gente, se veía amontonado).
const MAX_WALKERS := [2, 4, 6]
## 12.1: ningún cliente se queda trabado: a los WALKER_MAX_T segundos se va sí o sí,
## y si en STUCK_T segundos no avanzó (por ejemplo, la escena cambió de tamaño) se quita.
const WALKER_MAX_T := 18.0
const STUCK_T := 4.0
const QUEUE_GAP := 22.0
## 15.0: qué hace un empleado trabajando según el rubro (tools/art/work_anims15.py).
## Se toma la primera etiqueta del negocio que aparezca en esta lista (de lo
## más específico a lo más general).
const WORK_BY_TAG := [["vino", "servir"], ["bebida", "servir"], ["panaderia", "amasar"], ["lacteo", "servir"],
	["ganaderia", "carnear"], ["fruta", "cajon"], ["infusion", "bolsa"], ["industria", "martillo"],
	["fabrica", "martillo"], ["comida", "amasar"], ["campo", "cosechar"], ["agro", "cosechar"]]
## Roles que hacen siempre lo mismo, para que se entienda quién es quién.
const WORK_BY_ROLE := {"cajero": "cobrar", "repositor": "cajon", "cadete": "cajon"}
const WORK_FPS := 10.0
## Detrás de un mostrador el empleado se dibuja más arriba: así se le ven las
## manos y lo que hace, no sólo la cabeza.
const COUNTER_LIFT := 10
const WORK_FRAMES := 8

static var _interiors := {}

var bid := ""
## Vista elegida en Configuración; `view` es la que se muestra de verdad
## (los niveles sin local cerrado siempre se ven desde la calle).
var preferred_view := "interior"
var view := "interior"
var _world: Node2D
var _bg: Sprite2D
var _building: Sprite2D
var _shadow: Sprite2D          # 14.0: sombra del edificio sobre la vereda (atrás-derecha)
var _int_back: Sprite2D
var _int_front: Sprite2D
var _fx_layer: Node2D
var _people: Node2D
var _customers: Node2D
var _workers: Array = []          ## [{sprite, station}]
var _walkers: Array = []
var _fx: Array = []               ## [{sprite, durations, t}]
var _traffic: StreetTraffic
var _spawn_t := 0.0
var _boss_cd := 60.0   ## 15.4: segundos hasta que un jefe pueda volver a pasar
## Probabilidad de que un transeúnte sea el jefe de la región (si pasó el _boss_cd).
const BOSS_CHANCE := 0.07
const BOSS_COOLDOWN := 150.0
var force_boss := ""  ## sólo QA (dev_shots): el próximo transeúnte es este jefe
var _anim_t := 0.0
var _happy_until := 0.0   ## personajes 11: empleados felices tras una venta
var _party_until := 0.0   ## y festejando tras un hito
var _last_tier := -1
var _last_float := 0
var _closed: Label


func _init() -> void:
	custom_minimum_size.y = H
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_world = Node2D.new()
	add_child(_world)
	_bg = _sprite(_world)
	_add_ambient(SceneAmbient.Layer.SKY)          # nubes y pájaros (detrás del edificio)
	_shadow = _sprite(_world)
	_building = _sprite(_world)
	_int_back = _sprite(_world)
	_add_ambient(SceneAmbient.Layer.SPARKS)       # destellos en ventanas / motas adentro
	_fx_layer = Node2D.new()
	_world.add_child(_fx_layer)
	_people = Node2D.new()
	_world.add_child(_people)
	_int_front = _sprite(_world)
	_customers = Node2D.new()
	_world.add_child(_customers)
	_traffic = StreetTraffic.new()                # autos y colectivos, delante de negocio y peatones
	_traffic.near_y = ROAD_Y
	_traffic.far_y = ROAD_Y - 8.0
	_world.add_child(_traffic)
	resized.connect(_layout)
	preferred_view = str(Settings.get_value("scene_view"))
	view = preferred_view
	var m := Game.m
	m.business_changed.connect(_on_business_changed)
	m.sale.connect(_on_sale)
	m.celebrate.connect(func(kind: String, _info: Dictionary) -> void:
		if kind in ["tier", "unlock", "conquest", "region", "chest_open", "stage", "hire"]:
			_party_until = _anim_t + (2.0 if kind in ["conquest", "region", "stage"] else 1.2))
	m.businesses_changed.connect(refresh)
	Settings.changed.connect(_on_setting)


func _sprite(parent: Node) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(s)
	return s


func _add_ambient(layer: int) -> void:
	var a := SceneAmbient.new()
	a.setup(self, layer)
	_world.add_child(a)


func _on_business_changed(id: String) -> void:
	if id == bid:
		refresh()


func _on_setting(key: String, _v: Variant) -> void:
	if key == "scene_view":
		set_view(str(Settings.get_value("scene_view")))


## ¿El nivel visual tiene local con interior? La mesita, el carrito y el
## lavadero a cielo abierto no: ahí no se puede cambiar a "adentro".
static func has_interior(id: String, tier: int) -> bool:
	var tiers: Array = interiors_data().get("businesses", {}).get(id, [])
	# 10.0: los negocios sin interior dibujado todavía sólo muestran la fachada.
	if tier < 0 or tier >= tiers.size():
		return false
	return bool(tiers[tier].get("has_interior", true))


static func interiors_data() -> Dictionary:
	if _interiors.is_empty():
		var f := FileAccess.open("res://data/interiors.json", FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_interiors = d
	return _interiors


func set_business(id: String) -> void:
	if id == bid:
		return
	bid = id
	_last_tier = -1
	_clear_walkers()
	# Otra calle: el tránsito arranca de cero y según la región.
	_traffic.clear()
	if Game.m.biz.has(id):
		_traffic.set_street(str(Game.m.data.zone_by_id[Game.m.biz[id]["zone"]].get("street", "")))
	refresh()


func set_view(v: String) -> void:
	preferred_view = v
	refresh()


func _clear_walkers() -> void:
	for w in _walkers:
		w["sprite"].queue_free()
	_walkers.clear()


func refresh() -> void:
	if bid == "" or not is_inside_tree():
		return
	var m := Game.m
	var s: Dictionary = m.biz[bid]
	var d := m.derive(bid)
	var tier: int = d["tier"]
	var shown := preferred_view if has_interior(bid, tier) else "fachada"
	if shown != view:
		view = shown
		_clear_walkers()
	var interior := view == "interior"
	_bg.visible = not interior
	_building.visible = not interior
	_shadow.visible = not interior
	_int_back.visible = interior
	_int_front.visible = interior
	if interior:
		_int_back.texture = U.tex("interiors/%s_%d_back.png" % [bid, tier])
		_int_front.texture = U.tex("interiors/%s_%d_front.png" % [bid, tier])
	else:
		# Fondo propio de la provincia si existe; si no, el provisorio de su región.
		var street: String = Game.m.data.zone_by_id[s["zone"]].get("street", s["zone"])
		# 14.0: U.tex busca primero en escenarios/ (ahí están las variantes por provincia).
		var bg_tex := U.tex("locations/street_%s.png" % s["zone"])
		if bg_tex == null:
			bg_tex = U.tex("locations/street_%s.png" % street)
		_bg.texture = bg_tex if bg_tex else U.tex("backgrounds/street_%s.png" % street)
		_building.texture = U.tex("businesses/%s_%d.png" % [bid, tier])
		_building.hframes = 2 if _building.texture and _building.texture.get_width() >= 384 else 1
		var sh_path := "businesses/%s_%d_shadow.png" % [bid, tier]
		_shadow.texture = U.tex(sh_path)
	if _last_tier >= 0 and tier > _last_tier:
		_tier_flash()
	_last_tier = tier
	_rebuild_fx(tier)
	_rebuild_workers(tier)
	_closed_sign(s.get("closed", false))
	_layout()


func _tier_info(tier: int) -> Dictionary:
	var all: Dictionary = interiors_data().get("businesses", {})
	var tiers: Array = all.get(bid, [])
	return tiers[tier] if tier < tiers.size() else {"stations": [], "queue": [], "fx": []}


func _origin_x() -> float:
	return floor((size.x - INT_W) / 2.0)


func _layout() -> void:
	var w := size.x
	if view == "interior":
		_world.position = Vector2.ZERO
		_int_back.position = Vector2(_origin_x(), 0)
		_int_front.position = _int_back.position
	else:
		_world.position = Vector2(0, H - ART_H)
		_bg.position = Vector2(floor((w - BG_W) / 2.0), 0)
		_building.position = Vector2(floor(w / 2.0) - 96, BUILDING_BASE_Y - 149)
		_shadow.position = _building.position + Vector2(0, SHADOW_TOP)
	_place_workers()
	_place_fx()


# ---------------------------------------------------------------- empleados

func _rebuild_workers(tier: int) -> void:
	for wk in _workers:
		wk["sprite"].queue_free()
	_workers.clear()
	var team := Game.m.employees_of(bid)
	var shown := []
	if team.is_empty():
		shown.append({"variant": 0})          # sin empleados atiende el dueño (vos)
	else:
		for e in team:
			shown.append({"variant": int(e["variant"]), "role": e["role"]})
	var stations: Array = _tier_info(tier).get("stations", [])
	var limit: int = stations.size() if view == "interior" else 4
	for i in mini(shown.size(), maxi(1, limit)):
		var sp := _sprite(_people)
		var base := U.tex("characters/worker_%d.png" % shown[i]["variant"])
		sp.texture = base
		sp.hframes = maxi(1, base.get_width() / CHAR_W)
		sp.frame = 4
		var st: Dictionary = stations[i] if i < stations.size() else {}
		sp.flip_h = bool(st.get("flip", false))
		var action := work_action(str(shown[i].get("role", "")))
		# Detrás del mostrador, la variante sin mesa propia (la mesa es el mostrador).
		var suffix := "_c" if view == "interior" and str(st.get("kind", "")) == "counter" else ""
		var work := U.tex("characters/work/worker_%d_%s%s.png" % [int(shown[i]["variant"]) % 8, action, suffix])
		_workers.append({"sprite": sp, "station": st, "index": i, "base": base, "work": work})
	_place_workers()


## Acción de trabajo de un empleado: la de su rol si tiene una propia, si no
## la del rubro del negocio.
func work_action(role: String) -> String:
	if WORK_BY_ROLE.has(role):
		return WORK_BY_ROLE[role]
	var tags: Array = Game.m.data.business_by_id[bid].get("tags", []) if Game.m.data.business_by_id.has(bid) else []
	for pair in WORK_BY_TAG:
		if tags.has(pair[0]):
			return pair[1]
	return "cobrar"


func _place_workers() -> void:
	var w := size.x
	for wk in _workers:
		var sp: Sprite2D = wk["sprite"]
		if view == "interior" and not wk["station"].is_empty():
			var st: Dictionary = wk["station"]
			var lift := COUNTER_LIFT if str(st.get("kind", "")) == "counter" else 0
			sp.position = Vector2(_origin_x() + float(st["x"]) - CHAR_W / 2, float(st["y"]) - CHAR_FEET - lift)
		else:
			var off: int = [-44, 40, -78, 74][int(wk["index"]) % 4]
			sp.position = Vector2(floor(w / 2.0) + off - CHAR_W / 2, WORKER_Y - CHAR_FEET)


# ---------------------------------------------------------------- efectos

func _rebuild_fx(tier: int) -> void:
	for f in _fx:
		f["sprite"].queue_free()
	_fx.clear()
	if view != "interior":
		return
	for e in _tier_info(tier).get("fx", []):
		var path := "effects/%s.png" % e["anim"]
		var tex := U.tex(path)
		if tex == null:
			continue
		var meta := {"frames": 1, "durations_ms": [100]}
		var jf := FileAccess.open(U.PA + "effects/%s.json" % e["anim"], FileAccess.READ)
		if jf:
			var parsed = JSON.parse_string(jf.get_as_text())
			if parsed is Dictionary:
				meta = parsed
		var sp := _sprite(_fx_layer)
		sp.texture = tex
		sp.hframes = maxi(1, int(meta["frames"]))
		_fx.append({"sprite": sp, "x": float(e["x"]), "y": float(e["y"]), "durations": meta["durations_ms"], "t": randf() * 0.5, "frame": 0})
	_place_fx()


func _place_fx() -> void:
	for f in _fx:
		f["sprite"].position = Vector2(_origin_x() + f["x"], f["y"])


func _animate_fx(delta: float) -> void:
	if Settings.fx_level() == 0 or not Settings.get_value("scene_anim"):
		return
	for f in _fx:
		var durs: Array = f["durations"]
		f["t"] = float(f["t"]) + delta
		var cur: int = f["frame"]
		if f["t"] * 1000.0 >= float(durs[cur % durs.size()]):
			f["t"] = 0.0
			f["frame"] = (cur + 1) % maxi(1, durs.size())
			f["sprite"].frame = f["frame"]


# ---------------------------------------------------------------- bucle

func _process(delta: float) -> void:
	if bid == "" or not is_visible_in_tree():
		return
	var m := Game.m
	var d := m.derive(bid)
	var s: Dictionary = m.biz[bid]
	_anim_t += delta
	var tick := int(_anim_t / 0.25)
	var anim_on := Settings.fx_level() > 0 and bool(Settings.get_value("scene_anim"))
	if _building.visible and _building.hframes > 1:
		_building.frame = int(_anim_t * 2.5) % 2 if anim_on else 0
	var busy: bool = s["running"] or (d["auto_sell"] and m.has_stock(bid))
	for wk in _workers:
		var i: int = wk["index"]
		var spr: Sprite2D = wk["sprite"]
		var f := (6 + (tick + i) % 2) if busy else (4 + int(_anim_t / 0.8 + i) % 2)
		var base_tex: Texture2D = wk["base"]
		# Hojas de 12 cuadros (personajes 11): 8-9 festejar, 10 feliz, 11 triste.
		var special := false
		if base_tex.get_width() / CHAR_W >= 12:
			if _anim_t < _party_until:
				f = 8 + (tick + i) % 2
				special = true
			elif bool(s.get("stockout", false)):
				f = 11
				special = true
			elif _anim_t < _happy_until and i == 0:
				f = 10
				special = true
		# 15.0: trabajando, la animación del rubro (8 cuadros, cada uno desfasado).
		var work_tex: Texture2D = wk["work"]
		if busy and not special and work_tex != null and anim_on:
			if spr.texture != work_tex:
				spr.texture = work_tex
				spr.hframes = WORK_FRAMES
			spr.frame = int(_anim_t * WORK_FPS + i * 3) % WORK_FRAMES
			continue
		if spr.texture != base_tex:
			spr.texture = base_tex
			spr.hframes = maxi(1, base_tex.get_width() / CHAR_W)
		spr.frame = f
	_animate_fx(delta)
	_update_traffic(anim_on)

	# Clientes: frecuencia según ventas reales por segundo (sólo visual).
	var level := Settings.fx_level()
	var max_w: int = MAX_WALKERS[level] if anim_on else 1
	var rate := 0.08
	if s.get("closed", false):
		rate = 0.1                                  # igual pasa gente por la vereda
	elif d["auto_sell"] and m.has_stock(bid):
		rate = clampf(1.0 / float(d["cycle"]), 0.15, 0.5)
	elif s["running"]:
		rate = 0.45
	_spawn_t += delta * rate
	_boss_cd = maxf(0.0, _boss_cd - delta)
	if _spawn_t >= 1.0 and _walkers.size() < max_w:
		_spawn_t = 0.0
		_spawn_walker()
	_update_walkers(delta)


func _spawn_walker() -> void:
	var w := size.x
	var parent: Node2D = _customers if view == "interior" else _people
	var sp := _sprite(parent)
	sp.texture = U.tex("characters/customer_%d.png" % (randi() % 8))
	# 15.4: de vez en cuando pasa el jefe de la región a mirar tu negocio.
	var boss := ""
	if force_boss != "" or (_boss_cd <= 0.0 and randf() < BOSS_CHANCE):
		boss = force_boss if force_boss != "" else MagnateSystem.visitor_for(Game.m, bid)
		force_boss = ""
		var tex := U.tex("characters/boss_%s.png" % boss) if boss != "" else null
		if tex:
			sp.texture = tex
			_boss_cd = BOSS_COOLDOWN
			_boss_tag(sp, boss)
		else:
			boss = ""
	sp.hframes = maxi(1, sp.texture.get_width() / CHAR_W)
	var dir := 1.0 if randf() < 0.5 else -1.0
	var y: float
	var stop_x: float
	if view == "interior":
		var q: Array = _tier_info(_last_tier).get("queue", [[INT_W / 2, 164]])
		var spot: Array = q[randi() % q.size()]
		y = float(spot[1]) - CHAR_FEET + randi() % 3
		stop_x = _origin_x() + float(spot[0]) - CHAR_W / 2 + randf_range(-10, 10)
		# Si ya hay alguien comprando ahí, hace fila detrás (no se encima).
		for o in _walkers:
			if o["state"] == "shop" and absf(float(o["sprite"].position.x) - stop_x) < QUEUE_GAP:
				stop_x -= float(dir) * QUEUE_GAP
	else:
		y = WALK_Y - CHAR_FEET + randi() % 3
		stop_x = floor(w / 2.0) + randf_range(-30, 30) - CHAR_W / 2
	stop_x = clampf(stop_x, 4.0, w - CHAR_W - 4.0)          # siempre dentro de la pantalla
	sp.position = Vector2(-float(CHAR_W) if dir > 0 else w, y)
	sp.flip_h = dir < 0
	_walkers.append({"sprite": sp, "dir": dir, "speed": 20.0 if boss != "" else randf_range(26, 40), "state": "walk", "stop_x": stop_x, "t": 0.0,
		"shop": boss != "" or randf() < 0.8, "age": 0.0, "last_x": sp.position.x, "still": 0.0, "fx": sp.position.x, "boss": boss})


## Cartel con el apodo del jefe sobre su cabeza (y aviso en pantalla).
func _boss_tag(sp: Sprite2D, boss: String) -> void:
	var gm := Game.m
	var mg: Dictionary = gm.data.magnate_by_id.get(boss, {})
	var tag := U.label("«%s»" % str(mg.get("nickname", "")), U.SIZE_SMALL, Color("ffd458"), true, HORIZONTAL_ALIGNMENT_CENTER)
	tag.add_theme_color_override("font_outline_color", Color("3d1b0b"))
	tag.add_theme_constant_override("outline_size", 4)
	tag.custom_minimum_size.x = 120
	tag.position = Vector2(CHAR_W / 2.0 - 60.0, -16.0)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(tag)
	if is_visible_in_tree():
		gm.notify.emit("%s pasó a mirar tu negocio: «%s»" % [str(mg.get("nickname", "")), MagnateSystem.quote(gm, mg, "visita")], "info")


func _update_walkers(delta: float) -> void:
	var w := size.x
	for i in range(_walkers.size() - 1, -1, -1):
		var wk: Dictionary = _walkers[i]
		var sp: Sprite2D = wk["sprite"]
		wk["t"] = float(wk["t"]) + delta
		wk["age"] = float(wk.get("age", 0.0)) + delta
		if float(wk["age"]) > WALKER_MAX_T and wk["state"] != "leave":
			wk["state"] = "leave"                     # nunca se queda para siempre
			wk["shop"] = false
			wk["t"] = 0.0
			sp.flip_h = float(wk["dir"]) < 0
		match wk["state"]:
			"walk":
				wk["fx"] = float(wk.get("fx", sp.position.x)) + float(wk["dir"]) * float(wk["speed"]) * delta
				sp.frame = int(float(wk["t"]) * 8.0) % 4
				var passed: bool = (wk["dir"] > 0 and sp.position.x >= wk["stop_x"]) or (wk["dir"] < 0 and sp.position.x <= wk["stop_x"])
				if wk["shop"] and passed:
					wk["state"] = "shop"
					wk["t"] = 0.0
					sp.flip_h = false if view == "interior" else sp.flip_h
			"shop":
				sp.frame = 4 + int(float(wk["t"]) * 2.0) % 2
				if float(wk["t"]) > (4.0 if str(wk.get("boss", "")) != "" else randf_range(1.0, 2.0)):
					wk["state"] = "leave"
					wk["shop"] = false
					sp.flip_h = float(wk["dir"]) < 0
			"leave":
				wk["fx"] = float(wk.get("fx", sp.position.x)) + float(wk["dir"]) * float(wk["speed"]) * delta
				sp.frame = int(float(wk["t"]) * 8.0) % 4
		# 12.1: la posición exacta vive en "fx"; antes se redondeaba la del sprite en
		# cada cuadro y a 60 fps los que caminan a <30 px/s avanzaban <0,5 px, volvían
		# al mismo píxel y quedaban caminando en el lugar para siempre.
		sp.position.x = round(float(wk.get("fx", sp.position.x)))
		# Caminando sin avanzar = trabado: se quita (no queda "caminando en el lugar").
		if wk["state"] != "shop":
			if absf(sp.position.x - float(wk.get("last_x", sp.position.x))) < 0.5:
				wk["still"] = float(wk.get("still", 0.0)) + delta
			else:
				wk["still"] = 0.0
			wk["last_x"] = sp.position.x
		if sp.position.x < -CHAR_W - 4 or sp.position.x > w + 4 or float(wk.get("still", 0.0)) > STUCK_T or float(wk["age"]) > WALKER_MAX_T * 2.0:
			sp.queue_free()
			_walkers.remove_at(i)


## Colectivo que pasa por la calle cada tanto (sólo en la vista de fachada).
## El sprite mira a la derecha: entra por la izquierda y sale por la derecha.
## Las ventas (refresh) no lo tocan, así no se reinicia el recorrido.
## 15.0: autos y colectivos los maneja StreetTraffic; adentro del local no hay calle.
func _update_traffic(anim_on: bool) -> void:
	_traffic.width = size.x
	var on := anim_on and view != "interior" and SceneAmbient.enabled()
	if _traffic.active and not on:
		_traffic.clear()
	_traffic.active = on
	_traffic.visible = on


func _on_sale(id: String, revenue: int) -> void:
	if id != bid or not is_visible_in_tree() or Main.instance == null:
		return
	_happy_until = _anim_t + 0.45
	if Main.instance.in_start_menu():
		return              # detrás del inicio: sin monedas ni "clinc"
	_happy_until = _anim_t + 0.45
	var center := get_global_rect().position + Vector2(size.x / 2.0, 60)
	if view == "interior":
		var q: Array = _tier_info(_last_tier).get("queue", [])
		if not q.is_empty():
			center = get_global_rect().position + Vector2(_origin_x() + float(q[0][0]), 96)
	var now := Time.get_ticks_msec()
	if now - _last_float > 350:
		_last_float = now
		Main.instance.fx.coin_burst(center, 2)
		Main.instance.fx.float_text(center + Vector2(randf_range(-20, 20), -10), "+" + Fmt.money(revenue))
		# Las monedas vuelan al saldo; el "clinc" suena cuando llegan.
		var bar := Main.instance.top_bar
		Main.instance.fx.coin_fly(center, bar.money_anchor(), 2, bar.coin_landed)


func _tier_flash() -> void:
	if Main.instance == null:
		return
	var center := get_global_rect().position + Vector2(size.x / 2.0, 70)
	Main.instance.fx.sparkle_burst(center, 10)
	for n in [_building, _int_back, _int_front]:
		n.modulate = Color(2, 2, 2)
		var tw := create_tween()
		tw.tween_property(n, "modulate", Color.WHITE, 0.4)


## Cartel "CERRADO" mientras el puesto no se abrió (misión guiada, paso 1).
func _closed_sign(on: bool) -> void:
	if _closed == null:
		_closed = U.label("CERRADO", U.SIZE_BODY, Color.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("b83a3f")
		sb.border_color = Color("3d1b0b")
		sb.set_border_width_all(2)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		_closed.add_theme_stylebox_override("normal", sb)
		add_child(_closed)
	_closed.visible = on
	_closed.position = Vector2(floor(size.x / 2.0) + 52, 70)    # cartelito al costado: no pisa nada
	var dim := Color(0.6, 0.6, 0.7) if on else Color.WHITE
	_building.modulate = dim
	_int_back.modulate = dim
	_int_front.modulate = dim

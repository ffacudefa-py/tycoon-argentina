class_name DevShots
extends Node
## Herramienta de QA visual (sólo se activa con -- --shots=<carpeta>).
## Recorre pantallas y estados del juego y guarda capturas reales del
## render. Usa un guardado aparte (--dev-save=...) para no tocar partidas.
## Ver tools/screenshots.sh.

var out_dir := "user://shots"
## Primeros tres negocios (10.0: provincias del NOA), tomados de los datos.
var B0 := ""
var B1 := ""
var B2 := ""


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


var size := Vector2i.ZERO
var audit := false


func _shot(name: String, wait := 0.35) -> void:
	if DisplayServer.get_name() == "headless":
		# Prueba de humo sin ventana: recorre todo, sin guardar imágenes.
		await get_tree().process_frame
		await get_tree().process_frame
		print("visitado: ", name)
		return
	# El gestor de ventanas del escritorio a veces la agranda: se fuerza el tamaño.
	if size == Vector2i.ZERO:
		size = get_window().size
	get_window().size = size
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, name])
	print("captura: ", name, " ", img.get_size())
	if audit:
		_audit(name, img)


## 15.0: --shots-audit: mide cada texto visible contra el fondo real de la captura
## (contraste) y avisa si no entra en su caja. El contorno cuenta como fondo.
func _audit(screen: String, img: Image) -> void:
	var seen := {}
	var main := Main.instance
	var top: Node = get_tree().root            # sólo lo que está arriba: lo tapado no se lee
	if not main.modal_host._stack.is_empty():
		top = main.modal_host
	elif main.start.visible:
		top = main.start
	_audit_node(top, screen, img, seen)


func _audit_node(n: Node, screen: String, img: Image, seen: Dictionary) -> void:
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if (n is Label or n is Button) and (n as Control).is_visible_in_tree():
		_audit_text(n, screen, img, seen)
	for c in n.get_children():
		_audit_node(c, screen, img, seen)


func _audit_text(c: Control, screen: String, img: Image, seen: Dictionary) -> void:
	var text: String = c.text
	if text.strip_edges() == "":
		return
	var col := c.get_theme_color("font_color", "Label" if c is Label else "Button")
	if c is Button and (c as Button).disabled:
		col = c.get_theme_color("font_disabled_color", "Button")
	var outline := c.get_theme_constant("outline_size", "Label" if c is Label else "Button")
	var scale_k := float(img.get_width()) / get_viewport().get_visible_rect().size.x
	var r := Rect2(c.get_global_rect().position * scale_k, c.get_global_rect().size * scale_k).intersection(Rect2(Vector2.ZERO, Vector2(img.get_size())))
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	var counts := {}
	var step := maxi(1, int(r.size.x * r.size.y / 900.0))
	var i := 0
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			i += 1
			if i % step:
				continue
			var p := img.get_pixel(x, y)
			if absf(p.r - col.r) + absf(p.g - col.g) + absf(p.b - col.b) < 0.3:
				continue
			var key := p.to_html(false)
			counts[key] = int(counts.get(key, 0)) + 1
	var best := ""
	for k in counts:
		if best == "" or int(counts[k]) > int(counts[best]):
			best = k
	if best == "":
		return
	var ratio := _contrast(col, Color(best))
	if outline >= 3:
		var oc := c.get_theme_color("font_outline_color", "Label" if c is Label else "Button")
		ratio = maxf(ratio, _contrast(col, oc))
	var font := c.get_theme_font("font", "Label" if c is Label else "Button")
	var fs := c.get_theme_font_size("font_size", "Label" if c is Label else "Button")
	var wrapped: bool = (c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF) or (c is Button and (c as Button).autowrap_mode != TextServer.AUTOWRAP_OFF)
	var cut := false
	if not wrapped and not ("
" in text):
		var pad := 14.0 if c is Button else 0.0
		cut = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad > c.size.x + 1.0
	if ratio < 4.5 or cut:
		var key2 := "%s|%s|%s" % [text.left(30), col.to_html(false), best]
		if not seen.has(key2):
			seen[key2] = true
			print("AUDIT	%.2f	%s	%s	%s	%s	%s" % [ratio, "CORTADO" if cut else "-", screen, col.to_html(false), best, text.left(44).replace("
", " / ")])


func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


func _run() -> void:
	var bl: Array = Game.m.data.businesses
	B0 = bl[0]["id"]
	B1 = bl[1]["id"]
	B2 = bl[2]["id"]
	audit = "--shots-audit" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		# --shots-scale=2: dibuja a x2 dentro de la misma ventana (como un
		# teléfono de alta densidad) para revisar la nitidez de la letra.
		if a.begins_with("--shots-scale="):
			get_window().content_scale_factor = float(a.get_slice("=", 1))
	for a in OS.get_cmdline_user_args():
		if a == "--shots-set=v11":
			await _run_v11()
			return
		if a == "--shots-set=escenas":
			await _run_scenes()
			return
		if a == "--shots-set=minijuegos":
			await _run_minigames()
			return
		if a == "--shots-set=transito":
			await _run_traffic()
			return
		if a == "--shots-set=postal":
			await _run_postal()
			return
		if a == "--shots-set=video":
			await _run_video()
			return
		if a == "--shots-set=trailer":
			await DevTrailer.new(self).run()
			return
		if a == "--shots-set=insignias":
			await _run_badges()
			return
		if a == "--shots-set=tienda":
			await _run_store()
			return
		if a == "--shots-set=contenido":
			await _run_content154()
			return
		if a == "--shots-set=anchos":
			await _run_widths()
			return
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	main.start.open(false)
	await _shot("00_inicio", 1.2)
	LoginModal.open()
	await _shot("00b_login", 0.5)
	main.modal_host.close_all()
	SettingsModal.open()
	await _shot("00c_configuracion_inicio", 0.5)
	main.modal_host.close_all()
	main.start.enter_game()
	await get_tree().create_timer(0.5).timeout
	print("ENTRAR_JUEGO ", "OK" if not main.start.is_open() else "FALLÓ")
	main.modal_host.close_all()          # resumen de "mientras no estabas"
	await get_tree().create_timer(0.4).timeout   # que termine la animación de cierre
	await _shot("01_paso1_abrir", 1.0)
	# Misión guiada con TOQUES REALES (eventos de entrada) sobre el botón principal.
	await _tap(main.targets["main"])
	await _shot("02_paso2_reponer", 0.6)
	print("TOQUE_ABRIR ", "OK" if not m.biz[B0]["closed"] else "FALLÓ")
	await _tap(main.targets["main"])
	await get_tree().create_timer(3.6).timeout
	await _shot("03_paso3_vender", 0.3)
	var before := m.counter("sales_total")
	await _tap(main.targets["main"])
	await get_tree().create_timer(1.3).timeout
	print("TOQUE_VENDER ", "OK" if m.counter("sales_total") > before else "FALLÓ")
	await _shot("04_paso4_subir", 0.4)
	m.engage["chests"] = 2
	m.engage["combo"] = 1.6
	m.engage["combo_t"] = 30.0
	await _shot("04e_combo_cofre", 0.4)
	ChestModal.open()
	await _shot("04f_cofre", 0.3)
	var abrir := _find_button(main.modal_host, "ABRIR")
	if abrir:
		await _tap(abrir)
	await _shot("04g_cofre_girando", 0.9)
	await get_tree().create_timer(ChestModal.SPIN_TIME).timeout
	await _shot("04h_cofre_premio", 0.2)
	print("COFRE_RULETA ", "OK" if int(m.engage["chests"]) == 1 else "FALLÓ")
	main.modal_host.close_all()
	m.engage["combo"] = 1.0
	# Partida avanzada para ver el resto de la interfaz
	m.economy.earn(3_000_000, "dev")
	m.update_progress()
	m.biz[B0]["level"] = 28
	m.invalidate()
	ConquestSystem.conquer(m, m.data.zone_for_business(B0))
	m.buy_business(B1)
	m.biz[B1]["level"] = 12
	ConquestSystem.conquer(m, m.data.zone_for_business(B1))
	m.buy_business(B2)
	await _shot("05a_festejo_negocio", 1.2)
	UnlockShow.dismiss_all()
	m.invalidate()
	for id in [B0, B1]:
		EmployeeSystem.generate_candidates(m, id)
		EmployeeSystem.hire(m, id, 0)
	m.buy_upgrade(B0, "stock_ampliado")
	m.buy_upgrade(B0, "caja_rapida")
	m.update_progress()
	EventSystem.try_spawn(m, "ola_calor")
	main.select_business(B0)
	main.tutorial._skip()
	await _shot("03b_imperio_automatizado", 1.2)
	main.select_business(B2)
	await _shot("04b_imperio_comida", 1.0)
	main.select_business(B1)
	await _shot("04c_imperio_kiosco_interior", 1.5)
	Settings.set_value("scene_view", "fachada")
	await _shot("04d_imperio_kiosco_fachada", 1.0)
	Settings.set_value("scene_view", "interior")
	main.select_business(B0)
	for i in 5:
		main.go_to(i)
		await _shot("05_seccion_%d_%s" % [i, Main.SECTIONS[i].to_lower()], 0.6)
	main.go_to(0)
	await _bus_check()
	ManageBusinessModal.open(B0, 0)
	await _shot("06_admin_negocio", 0.6)
	main.modal_host.close_all()
	ManageBusinessModal.open(B0, 1)
	await _shot("07_admin_empleados", 0.6)
	await _drag_check()
	main.modal_host.close_all()
	m.biz[B0]["reroll_cd"] = 205.0                 # 15.0: la espera tiene que leerse
	ManageBusinessModal.open(B0, 1)
	await _shot("07b_empleados_esperando", 0.4)
	main.modal_host.close_all()
	m.biz[B0]["reroll_cd"] = 0.0
	ManageBusinessModal.open(B0, 2)
	await _shot("08_admin_mejoras", 0.6)
	main.modal_host.close_all()
	SettingsModal.open()
	await _shot("09_ajustes", 0.5)
	main.modal_host.close_all()
	NewsModal.open()
	await _shot("09b_novedades", 0.5)
	main.modal_host.close_all()
	HardModeModal.open()
	await _shot("09c_modo_de_juego", 0.5)
	main.modal_host.close_all()
	var hard_before: Dictionary = m.hard.duplicate(true)
	HardMode.choose(m, true)
	ManageBusinessModal.open(B0, 0)
	await _shot("09d_seguridad", 0.5)
	main.modal_host.close_all()
	m.hard = hard_before
	m.invalidate()
	main.modal_host.close_all()
	StatsModal.open()
	await _shot("10_estadisticas", 0.5)
	main.modal_host.close_all()
	main.go_to(2)
	ZoneModal.open(m.data.zone_for_business(B2))
	await _shot("11_zona", 0.5)
	main.modal_host.close_all()
	await _map_check()
	OfflineReport.open({"elapsed": 12000.0, "credited": 12000.0, "capped": false, "clock_issue": false, "earned": 845000,
		"spent": 120000, "per_business": {B0: 600000, B1: 245000}, "stockouts": [{"business": B2, "after": 1500.0}], "salaries": 2000})
	await _shot("12_offline", 0.5)
	main.modal_host.close_all()
	main.go_to(0)
	await _shot("13_fx_venta", 0.2)
	m.economy.earn(Economy.clamp_int(m.economy.money), "misiones")      # premio grande: rodillos girando
	await _shot("13b_jackpot_girando", 0.2)
	await _shot("13c_jackpot_final", 1.4)
	AdsModal.open(B0)
	await _shot("14_bonos_anuncio", 0.5)
	main.modal_host.close_all()
	# Recorte con una imagen sintética (degradé + cuadrícula, 1200x800)
	var img := Image.create(1200, 800, false, Image.FORMAT_RGBA8)
	for y in 800:
		for x in 1200:
			img.set_pixel(x, y, Color.from_hsv(float(x) / 1200.0, 0.5, 0.6 + 0.4 * float(y) / 800.0) if (x / 100 + y / 100) % 2 == 0 else Color(0.95, 0.93, 0.9))
	var crop := CropScreen.open("photo", img)
	await _shot("15_recorte_foto", 0.6)
	crop._zoom(1.6, crop._frame_center())
	crop._confirm()
	var crop2 := CropScreen.open("banner", img)
	await _shot("16_recorte_banner", 0.6)
	crop2._confirm()
	main.go_to(4)
	await _shot("17_perfil_con_foto", 0.6)
	print("FOTO_GUARDADA ", "OK" if ProfileWidgets.has_photo() and ProfileWidgets.has_banner() else "FALLÓ")
	m.set_company_name("Distribuidora Hermanos Fernández")
	await _shot("17b_perfil_nombre_largo", 0.6)
	RenameDialog.open()
	await _shot("17c_renombrar", 0.5)
	main.modal_host.close_all()
	ProfileImages.clear("photo")
	ProfileImages.clear("banner")
	m.set_profile_image("photo", false)
	m.set_profile_image("banner", false)
	await _juice_shots()
	await _social_shots()
	await _account_switch_check()
	await _minigame_check(false)
	main.go_to(0)
	main.start.open(false)
	await _shot("18_volver_al_inicio", 0.6)
	get_tree().quit()


## 0.8: mejora que brilla en dorado y misión que se reclama (verde, tick y
## salida hacia la izquierda), con toques reales sobre los botones.
func _juice_shots() -> void:
	var main := Main.instance
	var m := Game.m
	m.economy.earn(50_000_000, "dev", false)
	ManageBusinessModal.open(B0, 2)
	await get_tree().create_timer(0.4).timeout
	var buy := _find_button(main.modal_host, "COMPRAR")
	if buy:
		await _tap(buy)
	await _shot("23_mejora_brillo_a", 0.5)
	await _shot("23_mejora_brillo_b", 0.4)
	main.modal_host.close_all()
	main.go_to(3)
	await get_tree().create_timer(0.4).timeout
	var screen: ObjectivesScreen = main.find_children("*", "ObjectivesScreen", true, false)[0]
	var claim: Button = null
	for t in 3:
		screen.tab = t
		screen._build_list()
		await get_tree().process_frame
		claim = _find_button(screen, "RECLAMAR")
		if claim:
			break
	print("MISION_RECLAMABLE ", "OK" if claim else "FALLÓ")
	if claim:
		await _tap(claim)
		await _shot("24_mision_llenando", 0.25)
		await _shot("24_mision_tick", 0.35)
		await _shot("24_mision_saliendo", 0.55)
		await _shot("24_mision_lista", 0.8)
	# Premios esperando: dos desafíos completos y la recompensa diaria.
	var n := 0
	for c in m.data.challenges:
		if n < 2 and not m.missions["claimed"].has(c["id"]):
			m.missions["completed"][c["id"]] = true
			n += 1
	m.daily_reward["last_day"] = -1
	screen.tab = 1
	m.progress_changed.emit()
	await get_tree().process_frame
	var all := _find_button(main, "RECLAMAR TODO")
	print("RECLAMAR_TODO ", "OK" if all else "FALLÓ")
	if all:
		var before := ProgressionSystem.unclaimed_count(m)
		await _shot("25_reclamar_todo", 0.3)
		await _tap(all)
		await _shot("25b_reclamar_todo_animando", 0.5)
		await _shot("25c_reclamar_todo_listo", 1.6)
		print("RECLAMAR_TODO_COBRO ", "OK" if before > 0 and ProgressionSystem.unclaimed_count(m) == 0 else "FALLÓ")
	await _claim_after_tab_check()
	main.go_to(0)


func _exact_button(root_node: Node, text: String) -> Button:
	for b in root_node.find_children("*", "Button", true, false):
		if (b as Button).text == text and b.is_visible_in_tree() and not (b as Button).disabled:
			return b
	return null


## Bug 10.0: reclamar y cambiar de pestaña a mitad de la animación dejaba
## Objetivos trabado (ningún RECLAMAR respondía hasta reiniciar).
func _claim_after_tab_check() -> void:
	var main := Main.instance
	var m := Game.m
	main.go_to(3)
	var screen: ObjectivesScreen = main.find_children("*", "ObjectivesScreen", true, false)[0]
	var ids := []
	for c in m.data.challenges:
		if not m.missions["claimed"].has(c["id"]) and ids.size() < 2:
			m.missions["completed"][c["id"]] = true
			ids.append(c["id"])
	var tabs := _find_button(screen, "Desafíos")
	var other := _find_button(screen, "Principales")
	await _tap(tabs)
	await get_tree().create_timer(0.3).timeout
	var first := _exact_button(screen, "RECLAMAR")
	if first == null or ids.size() < 2:
		print("RECLAMO_TRAS_PESTANA FALLÓ (sin desafíos)")
		return
	await _tap(first)
	await get_tree().process_frame
	await _tap(other)            # cambio de pestaña en plena animación
	await get_tree().create_timer(0.2).timeout
	await _tap(tabs)
	await get_tree().create_timer(0.3).timeout
	var second := _exact_button(screen, "RECLAMAR")
	if second:
		await _tap(second)
		await get_tree().create_timer(1.5).timeout
	var ok: bool = m.missions["claimed"].has(ids[0]) and m.missions["claimed"].has(ids[1])
	print("RECLAMO_TRAS_PESTANA ", "OK" if ok else "FALLÓ (reclamados: %s)" % str(ids.filter(func(i): return m.missions["claimed"].has(i))))


## 0.7.1: entrar con otra cuenta en el mismo teléfono aparta la partida de la
## anterior (no se sube a la cuenta nueva) y volver la recupera. Usa cuentas
## ficticias y deja el estado de la nube (user://cloud.cfg) como estaba.
func _account_switch_check() -> void:
	var cloud := get_node("/root/Cloud")
	var cfg_path: String = cloud.STATE_PATH
	var cfg_bak := cfg_path + ".devshots_bak"
	var had_cfg := FileAccess.file_exists(cfg_path)
	if had_cfg:
		DirAccess.copy_absolute(cfg_path, cfg_bak)
	var keep := [cloud._synced_uid, cloud._synced_saved_at, cloud._cloud_update_time, cloud._stash.duplicate()]
	var m := Game.m
	cloud._synced_uid = "devshots_a"
	m.set_company_name("Empresa de A")
	cloud._switch_local_game("devshots_a", "devshots_b")
	await get_tree().process_frame
	var fresh := str(m.profile["company"]) != "Empresa de A" and FileAccess.file_exists(CloudSync.stash_path("devshots_a"))
	m.set_company_name("Empresa de B")
	cloud._switch_local_game("devshots_b", "devshots_a")
	await get_tree().process_frame
	var back := str(m.profile["company"]) == "Empresa de A" and FileAccess.file_exists(CloudSync.stash_path("devshots_b"))
	print("CAMBIO_CUENTA ", "OK" if fresh and back else "FALLÓ (nueva=%s vuelta=%s)" % [fresh, back])
	for uid in ["devshots_a", "devshots_b"]:
		SaveSystem.new(CloudSync.stash_path(uid)).delete_all()
	cloud._synced_uid = keep[0]
	cloud._synced_saved_at = keep[1]
	cloud._cloud_update_time = keep[2]
	cloud._stash = keep[3]
	if had_cfg:
		DirAccess.rename_absolute(cfg_bak, cfg_path)
	else:
		DirAccess.remove_absolute(cfg_path)


func _find_button(root_node: Node, text: String) -> Button:
	for b in root_node.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and b.is_visible_in_tree() and not (b as Button).disabled:
			return b
	return null


## 0.7: saldo negativo, verificación de email y amigos. La cuenta y los
## amigos son de mentira (no se emite Auth.changed: nada toca la red).
func _social_shots() -> void:
	var main := Main.instance
	var m := Game.m
	main.go_to(0)
	var cash := Economy.clamp_int(m.economy.money)
	m.economy.spend(cash, "dev")
	m.salary_debt = 48_500
	main.top_bar._show_balance(false)      # sin esperar el refresco de 0,3 s (humo headless)
	await _shot("19_saldo_negativo", 0.8)
	print("SALDO_NEGATIVO ", "OK" if main.top_bar.is_negative() else "FALLÓ")
	var hard_prev: Dictionary = m.hard.duplicate(true)
	HardMode.choose(m, true)
	if m.employees.is_empty():
		EmployeeSystem.ensure_candidates(m, B0)
		m.economy.earn(1_000_000, "dev", false)
		EmployeeSystem.hire(m, B0, 0)
		m.economy.spend(Economy.clamp_int(m.economy.money), "dev")
	m.hard["debt_time"] = 95.0
	await get_tree().create_timer(0.6).timeout
	await _shot("19b_cuenta_juicio", 0.2)
	m.hard = hard_prev
	m.invalidate()
	m.salary_debt = 0
	m.economy.earn(cash, "dev", false)
	var saved := [Auth.uid, Auth.email, Auth.email_verified]
	Auth.uid = "dev-uid"
	Auth.email = "jugador@ejemplo.com"
	Auth.email_verified = false
	VerifyEmailModal.open()
	await _shot("20_verificar_email", 0.5)
	main.modal_host.close_all()
	Auth.email_verified = true
	Friends.my_code = "K7M2QX"
	Friends.status = "ok"
	Friends.requests = [{"uid": "r1", "company": "Kiosco La Esquina", "avatar": "gorra", "at": 0.0}]
	Friends.gifts = [{"uid": "f1", "company": "Parrilla Don Tito", "day": 0}]
	Friends.friends = [
		{"uid": "f1", "company": "Parrilla Don Tito", "avatar": "perro", "stage": 5, "lifetime": 5_400_000_000, "prestige": 1, "code": "AB3CDE"},
		{"uid": "f2", "company": "Lavadero Burbujas", "avatar": "vecina", "stage": 3, "lifetime": 820_000, "prestige": 0, "code": "ZX9QWE"},
	]
	FriendsModal.open()
	await _shot("21_amigos", 0.6)
	main.modal_host.close_all()
	main.go_to(4)
	await _shot("22_perfil_amigos", 0.6)
	main.modal_host.close_all()
	SettingsModal.open()
	await get_tree().process_frame
	var sc := main.modal_host.find_children("*", "ScrollContainer", true, false)
	if not sc.is_empty():
		(sc[-1] as ScrollContainer).scroll_vertical = 100000
	await _shot("26_ajustes_cuenta_privacidad", 0.5)
	print("BORRAR_CUENTA_BOTON ", "OK" if _find_button(main, "Borrar mi cuenta") else "FALLÓ")
	main.modal_host.close_all()
	DeleteAccountDialog.open()
	await _shot("27_borrar_cuenta", 0.5)
	main.modal_host.close_all()
	Friends.friends = []
	Friends.requests = []
	Friends.gifts = []
	Friends.my_code = ""
	Friends.status = "off"
	Auth.uid = saved[0]
	Auth.email = saved[1]
	Auth.email_verified = saved[2]


## 15.5 — set "anchos": abre cada negocio en IMPERIO (nivel 1 y máximo, con
## stock y sin stock) y avisa si algún control pide más ancho que la pantalla
## (eso estira la columna y deja botones como el de anuncios afuera).
## Imprime "ANCHO <negocio> <estado> <min>/<pantalla> <control>" por cada falla
## y "ANCHOS OK" o "ANCHOS FALLAN n" al final.
func _run_widths() -> void:
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	main.start.enter_game()
	await get_tree().create_timer(0.4).timeout
	main.modal_host.close_all()
	main.tutorial._skip()
	for b in m.data.businesses:
		if not m.biz[b["id"]]["owned"]:
			m._own_business(b["id"], 1.0)
		m.biz[b["id"]]["closed"] = false
	m.businesses_changed.emit()
	var screen: EmpireScreen = main.find_children("*", "EmpireScreen", true, false)[0]
	var vw := get_viewport().get_visible_rect().size.x
	var fails := 0
	for b in m.data.businesses:
		var id: String = b["id"]
		for st in [["nv1", 1, true], ["nv50x10", 50, true], ["nvmax", int(b["max_level"]), true], ["sinstock", 1, false]]:
			m.biz[id]["level"] = int(st[1])
			screen._buy_mode = 1 if st[0] == "nv50x10" else 0
			if not st[2]:
				for k in m.biz[id].get("stock", {}).keys():
					m.biz[id]["stock"][k] = 0.0
			m.invalidate()
			main.select_business(id)
			screen._update()
			await get_tree().process_frame
			await get_tree().process_frame
			var col: Control = screen.get_child(0).get_child(0)
			var need := col.get_combined_minimum_size().x
			if need > vw + 0.5:
				fails += 1
				print("ANCHO %s %s %d/%d %s" % [id, st[0], int(need), int(vw), _widest(col, vw)])
			main.modal_host.close_all()
			await _shot("ancho_%s_%s" % [id, st[0]], 0.1)
	print("ANCHOS OK" if fails == 0 else "ANCHOS FALLAN %d" % fails)
	# Barra de venta: ciclo normal (llenado continuo) y ciclo < 1 s (llena, late).
	var bid0: String = m.data.businesses[0]["id"]
	m.biz[bid0]["level"] = 1
	for k in m.biz[bid0]["stock"].keys():
		m.biz[bid0]["stock"][k] = 1000.0
	m.invalidate()
	main.select_business(bid0)
	for cyc in [3.0, 0.6]:
		m.data.business_by_id[bid0]["cycle"] = cyc * float(m.data.business_by_id[bid0]["cycle"]) / float(m.derive(bid0)["cycle"])
		m.invalidate()
		print("BARRA ciclo=%.2f" % float(m.derive(bid0)["cycle"]))
		for i in 4:
			if not m.biz[bid0]["running"]:
				print("BARRA tap ", m.tap_sell(bid0))
			await _shot("barra_%s_%d" % [str(cyc), i], 0.17)
			print("BARRA valor=%.3f glow=%s a=%.2f" % [screen._cycle_bar.value, screen._cycle_glow.visible, screen._cycle_glow.color.a])
	get_tree().quit()


func _widest(n: Control, vw: float) -> String:
	var out := ""
	for c in n.get_children():
		if c is Control and (c as Control).visible:
			var w := (c as Control).get_combined_minimum_size().x
			if w > vw * 0.6:
				var txt := ""
				if c is Button or c is Label:
					txt = " «%s»" % str(c.text).replace("\n", " | ")
				out += " [%s%s=%d%s]" % [c.get_class(), "" if c.name.begins_with("@") else " " + c.name, int(w), txt]
				out += _widest(c, vw)
	return out


## Set "escenas": los 12 negocios en sus 5 niveles visuales, de frente con el
## colectivo pasando por la calle, y el interior si lo tienen. Sirve para
## revisar carteles, superposiciones y el botón FACHADA/ADENTRO.
func _run_scenes() -> void:
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	main.start.enter_game()
	await get_tree().create_timer(0.4).timeout
	main.modal_host.close_all()
	main.tutorial._skip()
	m.economy.earn(10_000_000_000, "dev")
	for b in m.data.businesses:
		if not m.biz[b["id"]]["owned"]:
			m._own_business(b["id"], 1.0)
		m.biz[b["id"]]["closed"] = false
	m.businesses_changed.emit()
	var scene: BusinessScene = main.find_children("*", "BusinessScene", true, false)[0]
	var tiers: Array = m.data.balance["visual_tiers"]
	for b in m.data.businesses:
		var id: String = b["id"]
		for t in tiers.size():
			m.biz[id]["level"] = int(tiers[t])
			m.invalidate()
			main.select_business(id)
			Settings.set_value("scene_view", "fachada")
			await get_tree().process_frame
			await _shot("esc_%s_%d_fachada" % [id, t], 0.1)
			Settings.set_value("scene_view", "interior")
			await _shot("esc_%s_%d_%s" % [id, t, "interior" if BusinessScene.has_interior(id, t) else "sin_interior"], 0.2)
	get_tree().quit()


func _tap(target: Control) -> void:
	var center := target.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = center
		ev.global_position = center
		get_viewport().push_input(ev)
		await get_tree().process_frame


## Arrastrar empezando encima de un botón scrollea el modal y no lo activa.
func _drag_check() -> void:
	var main := Main.instance
	var m := Game.m
	var hire := _find_button(main.modal_host, "CONTRATAR")
	var sc: Array = main.modal_host.find_children("*", "DragScroll", true, false)
	if hire == null or sc.is_empty():
		print("ARRASTRE_SCROLL FALLÓ (sin botón o scroll)")
		return
	var scroll: DragScroll = sc[-1]
	var team := m.employees_of(B0).size()
	var p := hire.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = p
	press.global_position = p
	get_viewport().push_input(press)
	await get_tree().process_frame
	for i in 12:
		var mv := InputEventMouseMotion.new()
		p.y -= 15
		mv.position = p
		mv.global_position = p
		mv.relative = Vector2(0, -15)
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(mv)
		await get_tree().process_frame
	var rel := press.duplicate() as InputEventMouseButton
	rel.pressed = false
	rel.position = p
	rel.global_position = p
	get_viewport().push_input(rel)
	await get_tree().process_frame
	var ok := scroll.scroll_vertical > 0 and m.employees_of(B0).size() == team
	print("ARRASTRE_SCROLL ", "OK" if ok else "FALLÓ (scroll=%d equipo %d->%d)" % [scroll.scroll_vertical, team, m.employees_of(B0).size()])
	scroll.scroll_vertical = 0


## Las ventas no reinician el colectivo y avanza hacia donde mira (derecha).
func _bus_check() -> void:
	var main := Main.instance
	var m := Game.m
	var scene: BusinessScene = main.find_children("*", "BusinessScene", true, false)[0]
	var prev_view = Settings.get_value("scene_view")
	var prev_anim = Settings.get_value("scene_anim")
	Settings.set_value("scene_view", "fachada")
	Settings.set_value("scene_anim", true)
	await get_tree().process_frame
	scene._traffic.clear()
	scene._traffic.prefill()
	var veh: StreetVehicle = scene._traffic._cars[0]
	var x0 := veh.exact_x()
	for i in 3:
		m.business_changed.emit(scene.bid)
		await get_tree().process_frame
	var ok := is_instance_valid(veh) and veh.exact_x() != x0
	print("TRANSITO_SIGUE ", "OK" if ok else "FALLÓ")
	await _shot("13d_transito", 0.05)
	Settings.set_value("scene_view", prev_view)
	Settings.set_value("scene_anim", prev_anim)


## Tocar el NOA en el mapa del país entra a la región; Volver vuelve al país.
func _map_check() -> void:
	var main := Main.instance
	var ms: MapScreen = main.find_children("*", "MapScreen", true, false)[0]
	ms.open_region("")
	await get_tree().process_frame
	await _shot("05c_mapa_pais", 0.3)
	var holders := ms.find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n.has_meta("pick_button"))
	if holders.is_empty():
		print("MAPA_REGION FALLÓ (sin mapa)")
		return
	var b: Button = holders[0].get_meta("pick_button")
	var c: Array = MapScreen.layout()["country"]["region_centers"]["noa"]
	main.modal_host.close_all()
	UnlockShow.dismiss_all()
	await get_tree().create_timer(0.3).timeout
	await _tap_at(b.get_global_rect().position + Vector2(float(c[0]), float(c[1])))
	var entered := ms.region == "noa"
	await _shot("05d_mapa_region_noa", 0.3)
	ms.open_region("")
	print("MAPA_REGION ", "OK" if entered and ms.region == "" else "FALLÓ (región=%s)" % ms.region)


func _tap_at(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	get_viewport().push_input(mv)
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		get_viewport().push_input(ev)
		await get_tree().process_frame


## Capturas del estilo 11 para el revisor: estados del mapa, zoom ida y
## vuelta, escenas vivas y FPS. Uso: --shots-set=v11
func _run_v11() -> void:
	await get_tree().create_timer(1.0).timeout
	var main := Main.instance
	var m := Game.m
	main.start.enter_game()
	await get_tree().create_timer(0.6).timeout
	main.tutorial._skip()
	m.economy.earn(1_000_000_000, "dev")
	# NOA: 2 conquistadas, 1 abierta, 1 recién desbloqueada (sin ver), resto bloqueado
	for i in 3:
		var b: String = m.data.businesses[i]["id"]
		if not m.biz[b]["owned"]:
			m._own_business(b, 1.0)
		m.biz[b]["level"] = [60, 30, 12][i]
		if i < 2:
			ConquestSystem.conquer(m, m.data.zone_for_business(b))
		else:
			m.zones[m.data.zone_for_business(b)]["share"] = 0.6
	ConquestSystem.conquer(m, m.data.zone_for_business(m.data.businesses[2]["id"]))
	var seen := {}
	for i in 3:
		seen[m.data.zones[i]["id"]] = true
	m.engage["seen_open"] = seen
	m.invalidate()
	main.modal_host.close_all()
	UnlockShow.dismiss_all()
	main.go_to(2)
	var ms: MapScreen = main.find_children("*", "MapScreen", true, false)[0]
	ms.open_region("noa")
	for k in 4:
		await _shot("v11_mapa_region_%d" % k, [0.06, 0.25, 0.45, 1.6][k])
	# tocar un bloqueado (tiembla + toast)
	var locked: BusinessPin = null
	var open_pin: BusinessPin = null
	for p in ms._pins.values():
		if p.state == BusinessPin.State.LOCKED and locked == null:
			locked = p
		if p.state == BusinessPin.State.OPEN and open_pin == null:
			open_pin = p
	if locked:
		await _tap(locked)
		await _shot("v11_bloqueado_toque", 0.12)
		await get_tree().create_timer(0.8).timeout
	# zoom ida
	if open_pin:
		ms._on_pin(open_pin)
		for k in 6:
			await _shot("v11_zoom_ida_%d" % k, 0.11)
		await get_tree().create_timer(0.6).timeout
		Settings.set_value("scene_view", "fachada")
		for k in 4:
			await _shot("v11_fachada_viva_%d" % k, 1.5)
		# zoom vuelta
		main.go_to(2)
		for k in 5:
			await _shot("v11_zoom_vuelta_%d" % k, 0.11)
	# escenas vivas en otras regiones
	for i in [8, 13, 23]:
		var b2: String = m.data.businesses[i]["id"]
		if not m.biz[b2]["owned"]:
			m._own_business(b2, 1.0)
		m.biz[b2]["level"] = 50
		m.invalidate()
		main.select_business(b2)
		Settings.set_value("scene_view", "fachada")
		for k in 2:
			await _shot("v11_viva_%s_%d" % [b2, k], 2.0)
	# FPS en Imperio con todo animándose
	main.go_to(0)
	await get_tree().create_timer(1.0).timeout
	var frames := 0
	var t0 := Time.get_ticks_msec()
	var worst := 0.0
	while Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
		frames += 1
		worst = maxf(worst, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	print("V11_FPS %.1f (peor process %.2f ms, objetos %d)" % [frames / 4.0, worst, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	get_tree().quit()


# ------------------------------------------------------------- minijuegos 11.2

var _frame := 0


func _press(p: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = p
	ev.global_position = p
	if pressed:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(ev)


func _move(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(mv)


## Cuadro de la "película" del minijuego (sólo con ventana).
func _film(prefix: String) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%03d.png" % [out_dir, prefix, _frame])
	_frame += 1


## Juega el asalto con toques y arrastres reales. accuracy: chance de acertar.
func _play_theft(prefix: String, accuracy: float, film: bool) -> TheftView:
	var host := MinigameHost.current
	var view: TheftView = host._view
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var skipped := false
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(view) and not view._dismissed and Time.get_ticks_msec() - t0 < 60000:
		var o := view.get_global_rect().position
		if view.phase == "intro" and view._waiting:
			if film:
				for i in 6:
					await _film(prefix)
			await _tap_at(o + view.size / 2.0)
		elif view.phase == "intro" and view.pt > 1.4 and not skipped and not film:
			skipped = true
			await _tap_at(o + view.size / 2.0)
		elif view.phase == "play":
			var g := view.game
			if g.ammo <= 0 and g.reload_t <= 0.0:
				await _tap_at(o + view._gun_rect().get_center())
			else:
				var floor_l := {}
				for l in g.loot:
					if l["state"] == "floor":
						floor_l = l
						break
				if not floor_l.is_empty():
					var a: Vector2 = o + (floor_l["pos"] as Vector2)
					var b: Vector2 = o + g.bag.get_center()
					_press(a, true)
					await get_tree().process_frame
					for i in 6:
						_move(a.lerp(b, (i + 1) / 6.0))
						await get_tree().process_frame
						if film:
							await _film(prefix)
					_press(b, false)
				else:
					for th in g.thieves:
						if th["state"] in ["enter", "grab", "flee"]:
							var miss := Vector2.ZERO if rng.randf() < accuracy else Vector2(rng.randf_range(-70, 70), rng.randf_range(-50, 50))
							await _tap_at(o + (th["pos"] as Vector2) - Vector2(0, TheftGame.BODY_OFFSET) + miss)
							break
		elif view.phase == "result" and view.pt > 2.2 and view._result_btn:
			await _tap(view._result_btn)
		if film:
			await _film(prefix)
			await get_tree().create_timer(0.06).timeout
		else:
			await get_tree().create_timer(0.08).timeout
	return view


## Juega la coima deslizando de verdad; wrong_at = papel en el que se equivoca (-1: nunca).
func _play_bribe(prefix: String, wrong_at: int, film: bool) -> void:
	var host := MinigameHost.current
	var view: BribeView = host._view
	var t0 := Time.get_ticks_msec()
	var skipped := false
	while is_instance_valid(view) and not view._dismissed and Time.get_ticks_msec() - t0 < 60000:
		var o := view.get_global_rect().position
		if view.phase == "intro" and view._waiting:
			if film:
				for i in 6:
					await _film(prefix)
			await _tap_at(o + view.size / 2.0)
		elif view.phase == "intro" and view.pt > 1.6 and not skipped and not film:
			skipped = true
			await _tap_at(o + view.size / 2.0)
		elif view.phase == "play" and view.game.state == "play" and view.game.reveal_t <= 0.0 and view.game.urgency() < 0.8:
			var d := view.game.current()
			var dir := -1 if d["red"] else 1
			if view.game.idx == wrong_at:
				dir = -dir
			var a := o + view._stack_center()
			_press(a, true)
			await get_tree().process_frame
			for i in 4:
				_move(a + Vector2(dir * 40.0 * (i + 1), 0))
				await get_tree().process_frame
				if film:
					await _film(prefix)
			_press(a + Vector2(dir * 160.0, 0), false)
		elif view.phase == "result" and view.pt > 2.4 and view._result_btn:
			await _tap(view._result_btn)
		if film:
			await _film(prefix)
			await get_tree().create_timer(0.06).timeout
		else:
			await get_tree().create_timer(0.05).timeout


func _prepare_minigames() -> void:
	var main := Main.instance
	var m := Game.m
	main.modal_host.close_all()
	m.economy.earn(1_000_000_000, "dev")
	for i in 3:
		var b: String = m.data.businesses[i]["id"]
		if not m.biz[b]["owned"]:
			m._own_business(b, 1.0)
		m.biz[b]["level"] = 40
		for p in m.data.business_by_id[b]["products"]:
			m.biz[b]["stock"][p["id"]] = 500.0
	m.invalidate()
	main.select_business(B0)


## Robo y coima jugados con toques reales (prueba de humo y capturas).
func _minigame_check(film: bool) -> void:
	var main := Main.instance
	var m := Game.m
	await _prepare_minigames()
	var stock0 := 0.0
	for pid in m.biz[B0]["stock"]:
		stock0 += float(m.biz[B0]["stock"][pid])
	Security.start_theft(m, B0)
	for i in 30:
		await get_tree().process_frame
		if MinigameHost.is_open():
			break
	var opened := MinigameHost.is_open()
	if film:
		_frame = 0
	var view := await _play_theft("mg_robo", 0.8, film)
	for i in 20:
		await get_tree().process_frame
	print("MINIJUEGO_ROBO ", "OK" if opened and Security.pending_theft(m).is_empty() and not MinigameHost.is_open() else "FALLÓ (abierto=%s)" % opened)
	# Coima ganada y coima perdida (multa).
	var zid: String = m.data.zone_for_business(B0)
	var left := Security.bribes_left_today(m)
	MinigameHost.play_bribe(zid)
	await get_tree().process_frame
	if film:
		_frame = 0
	await _play_bribe("mg_coima_ok", -1, film)
	for i in 20:
		await get_tree().process_frame
	var won := Security.protected_left(m, zid) > 0.0
	MinigameHost.play_bribe(zid)
	await get_tree().process_frame
	if film:
		_frame = 0
	await _play_bribe("mg_coima_mal", 4, film)
	for i in 20:
		await get_tree().process_frame
	var fined := Security.fine_left(m) > 0.0
	print("MINIJUEGO_COIMA ", "OK" if won and fined and Security.bribes_left_today(m) == left - 2 else "FALLÓ (ganó=%s multa=%s)" % [won, fined])


## Set "minijuegos": película de los dos minijuegos (un cuadro cada ~0,1 s).
func _run_minigames() -> void:
	await get_tree().create_timer(1.0).timeout
	var main := Main.instance
	main.start.enter_game()
	await get_tree().create_timer(0.6).timeout
	main.modal_host.close_all()
	main.tutorial._skip()
	Game.m.set_company_name("Los Pibes del Norte")
	await _minigame_check(true)
	get_tree().quit()


## 15.0: cuadros seguidos de la calle para revisar el tránsito. Uso: --shots-set=transito
func _run_traffic() -> void:
	var main := Main.instance
	main.start.enter_game()
	await get_tree().create_timer(0.6).timeout
	main.modal_host.close_all()
	Settings.set_value("scene_view", "fachada")
	Settings.set_value("scene_anim", true)
	var scene: BusinessScene = main.find_children("*", "BusinessScene", true, false)[0]
	scene._traffic.clear()
	scene._traffic._bus_t = 0.2
	for i in 16:
		await _shot("tr_%02d" % i, 0.7)
	get_tree().quit()


## 15.0: la postal de inicio: la entrada y cuadros espaciados. Uso: --shots-set=postal
## 15.2: insignias en el perfil (Pionero + logros elegidos). Uso: --shots-set=insignias
func _run_badges() -> void:
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	if main.start.is_open():
		main.start.enter_game()
	m.set_company_name("Mates del Sur")
	await _shot("in_00_sin_insignias", 0.3)
	main.go_to(4)
	await _shot("in_01_perfil_sin_mostrar", 0.6)
	for a in m.data.achievements.slice(0, 9):
		m.achievements[a["id"]] = m.now()
	Badges.grant(m, "pionero")
	Badges.toggle_shown(m, m.data.achievements[0]["id"])
	Badges.toggle_shown(m, m.data.achievements[3]["id"])
	await _shot("in_02_perfil_con_insignias", 0.6)
	var screen: ProfileScreen = main.screens[4]
	var sc := screen.get_child(0) as ScrollContainer
	if sc:
		sc.scroll_vertical = 520
	await _shot("in_03_logros_marcados", 0.6)
	screen._special_info("pionero")
	await _shot("in_04_detalle_pionero", 0.5)
	main.modal_host.close_all()
	screen._achievement_info(m.data.achievements[5])
	await _shot("in_05_detalle_lleno", 0.5)
	main.modal_host.close_all()


func _run_postal() -> void:
	var main := Main.instance
	main.start.open(true)
	for i in 6:
		await _shot("po_in_%d" % i, 0.25)
	for i in 10:
		await _shot("po_%02d" % i, 2.2)
		print("MUSICA t=%d db=%.1f pos=%.2f" % [i, Music._player.volume_db, Music._player.get_playback_position()])
	Music._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var pos := Music._player.get_playback_position()
	await get_tree().create_timer(0.5).timeout
	print("MUSICA pausada ", Music._player.stream_paused, " quieta ", is_equal_approx(pos, Music._player.get_playback_position()))
	Music._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await get_tree().create_timer(0.1).timeout
	print("MUSICA volvio pausada=%s db=%.1f" % [Music._player.stream_paused, Music._player.volume_db])
	await get_tree().create_timer(1.0).timeout
	print("MUSICA luego db=%.1f" % Music._player.volume_db)
	get_tree().quit()


## 15.0: cuadros seguidos para armar un video de la postal y de la calle.
func _run_video() -> void:
	var main := Main.instance
	main.start._play_intro()
	for i in 110:
		await _shot("v_a%03d" % i, 0.05)
	main.start.enter_game()
	await get_tree().create_timer(0.5).timeout
	if main.tutorial:
		main.tutorial.visible = false
	main.modal_host.close_all()
	Settings.set_value("scene_view", "fachada")
	Settings.set_value("scene_anim", true)
	var scene: BusinessScene = main.find_children("*", "BusinessScene", true, false)[0]
	scene._traffic.clear()
	scene._traffic.prefill()
	scene._traffic._bus_t = 0.1
	for i in 150:
		await _shot("v_b%03d" % i, 0.05)
	get_tree().quit()


## 15.2: capturas para la ficha de Google Play. Usar una ventana de 1080x1920
## (escala entera x3 sobre 360x640, como un teléfono real). Uso: --shots-set=tienda
func _run_store() -> void:
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	main.start.open(false)
	await _store_shot("t01_inicio", 2.5)
	main.start.enter_game()
	await get_tree().create_timer(0.6).timeout
	main.modal_host.close_all()
	main.tutorial._skip()
	m.set_company_name("Los Pibes del Norte")
	# Partida avanzada: varias provincias conquistadas y negocios con empleados.
	m.economy.earn(5_000_000_000, "dev")
	for i in 8:
		var b: String = m.data.businesses[i]["id"]
		if not m.biz[b]["owned"]:
			m._own_business(b, 1.0)
		m.biz[b]["level"] = 30 + i * 2
		m.biz[b]["closed"] = false
		for p in m.data.business_by_id[b]["products"]:
			m.biz[b]["stock"][p["id"]] = 500.0
		if i < 6:
			ConquestSystem.conquer(m, m.data.zone_for_business(b))
	for id in [B0, B1, B2]:
		EmployeeSystem.generate_candidates(m, id)
		EmployeeSystem.hire(m, id, 0)
		EmployeeSystem.hire(m, id, 0)
	m.update_progress()
	m.invalidate()
	UnlockShow.dismiss_all()
	main.modal_host.close_all()
	Settings.set_value("scene_anim", true)
	# Imperio: interior con combo y fachada de otras regiones.
	main.select_business(B0)
	Settings.set_value("scene_view", "interior")
	m.engage["combo"] = 2.4
	m.engage["combo_t"] = 30.0
	await get_tree().create_timer(1.5).timeout
	for k in 4:
		await _tap(main.targets["main"])
		await get_tree().create_timer(0.3).timeout
	await _store_shot("t02_imperio_interior", 0.2)
	Settings.set_value("scene_view", "fachada")
	for i in [13, 18, 23]:
		var b: String = m.data.businesses[i]["id"]
		if not m.biz[b]["owned"]:
			m._own_business(b, 1.0)
		m.biz[b]["level"] = 50
		m.biz[b]["closed"] = false
		m.invalidate()
		UnlockShow.dismiss_all()
		main.modal_host.close_all()
		main.select_business(b)
		await get_tree().create_timer(3.0).timeout
		await _tap(main.targets["main"])
		await _store_shot("t03_fachada_%s" % b, 0.4)
	UnlockShow.dismiss_all()
	main.modal_host.close_all()
	main.select_business(B0)
	Settings.set_value("scene_view", "interior")
	# Mapa
	main.go_to(2)
	await _store_shot("t04_mapa", 1.0)
	main.go_to(0)
	# Empleados
	ManageBusinessModal.open(B0, 1)
	await _store_shot("t05_empleados", 0.6)
	main.modal_host.close_all()
	# Minijuego de la chancleta, en plena acción.
	await _prepare_minigames()
	await get_tree().create_timer(1.0).timeout
	Security.start_theft(m, B0)
	for i in 30:
		await get_tree().process_frame
		if MinigameHost.is_open():
			break
	var view: TheftView = MinigameHost.current._view
	var shots_taken := 0
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(view) and shots_taken < 6 and Time.get_ticks_msec() - t0 < 30000:
		var o := view.get_global_rect().position
		if view.phase == "intro":
			await _tap_at(o + view.size / 2.0)
			await get_tree().create_timer(0.5).timeout
		elif view.phase == "play":
			var target := {}
			for th in view.game.thieves:
				if th["state"] in ["enter", "grab", "flee"]:
					target = th
					break
			if target.is_empty():
				await get_tree().create_timer(0.2).timeout
			else:
				await _tap_at(o + (target["pos"] as Vector2) - Vector2(0, TheftGame.BODY_OFFSET))
				await _store_shot("t06_chancleta_%d" % shots_taken, 0.12)
				shots_taken += 1
				await get_tree().create_timer(0.5).timeout
		else:
			break
	if is_instance_valid(view):
		await _play_theft("x", 1.0, false)
	await get_tree().create_timer(0.8).timeout
	UnlockShow.dismiss_all()
	main.modal_host.close_all()
	# Coima
	var zid: String = m.data.zone_for_business(B0)
	MinigameHost.play_bribe(zid)
	await get_tree().process_frame
	var bview: BribeView = MinigameHost.current._view
	await get_tree().create_timer(0.3).timeout
	await _tap_at(bview.get_global_rect().position + bview.size / 2.0)
	await _store_shot("t07_coima", 1.6)
	await _play_bribe("x", -1, false)
	await get_tree().create_timer(0.8).timeout
	main.modal_host.close_all()
	# Amigos y perfil con insignias (datos de ejemplo, sin red).
	Auth.uid = "dev-uid"
	Auth.email = "jugador@ejemplo.com"
	Auth.email_verified = true
	Friends.my_code = "K7M2QX"
	Friends.status = "ok"
	Friends.requests = [{"uid": "r1", "company": "Kiosco La Esquina", "avatar": "gorra", "at": 0.0}]
	Friends.gifts = [{"uid": "f1", "company": "Parrilla Don Tito", "day": 0}]
	Friends.friends = [
		{"uid": "f1", "company": "Parrilla Don Tito", "avatar": "perro", "stage": 5, "lifetime": 5_400_000_000_000, "prestige": 1, "code": "AB3CDE"},
		{"uid": "f2", "company": "Lavadero Burbujas", "avatar": "vecina", "stage": 3, "lifetime": 820_000_000, "prestige": 0, "code": "ZX9QWE"},
	]
	FriendsModal.open()
	await _store_shot("t08_amigos", 0.6)
	main.modal_host.close_all()
	for a in m.data.achievements.slice(0, 14):
		m.achievements[a["id"]] = m.now()
	Badges.grant(m, "pionero")
	Badges.toggle_shown(m, m.data.achievements[0]["id"])
	Badges.toggle_shown(m, m.data.achievements[3]["id"])
	main.go_to(4)
	await _store_shot("t09_perfil", 0.8)
	get_tree().quit()


## Captura de la tienda sin avisos encima (se borran justo antes de sacarla).
func _store_shot(name: String, wait := 0.35) -> void:
	await get_tree().create_timer(wait).timeout
	U.clear(Main.instance.toasts._box)
	await _shot(name, 0.05)


## 15.4: perfil simplificado, prestigio violeta, aviso de CABA, cadenas,
## decisiones y Holding del Plata. Uso: --shots-set=contenido
func _run_content154() -> void:
	var main := Main.instance
	var m := Game.m
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	if main.start.is_open():
		main.start.enter_game()
	await get_tree().create_timer(0.4).timeout
	main.modal_host.close_all()
	main.tutorial._skip()
	m.tutorial["done"] = true
	m.set_company_name("Los Pibes del Norte")
	for i in 23:
		var bid: String = m.data.businesses[i]["id"]
		m._own_business(bid, 1.0)
		m.biz[bid]["level"] = 60
		ConquestSystem.conquer(m, m.data.zone_for_business(bid))
	m.economy.earn(50_000_000_000_000, "dev")
	m.invalidate()
	m.update_progress()
	main.go_to(4)
	await _shot("c01_perfil", 0.6)
	PrestigeModal.open()
	await _shot("c02_prestigio", 0.6)
	main.modal_host.close_all()
	m._own_business("panaderia", 1.0)
	m.invalidate()
	main.select_business("panaderia")
	await _shot("c03_aviso_caba", 0.8)
	main.go_to(1)
	await _shot("c04_negocios", 0.6)
	ChainsModal.open()
	await _shot("c05_cadenas", 0.6)
	main.modal_host.close_all()
	ManageBusinessModal.open("bodega_malbec")
	await _shot("c06_admin_cadenas", 0.6)
	main.modal_host.close_all()
	DilemmaSystem.spawn(m, "ramon_prestamo")
	main.go_to(0)
	await _shot("c07_franja_decision", 0.6)
	DilemmaModal.open()
	await _shot("c08_decision", 0.6)
	main.modal_host.close_all()
	m.story["pending"] = {}
	ConquestSystem.conquer(m, "caba")
	m.update_progress()
	HoldingSystem.advance(m, 0.1)
	HoldingSystem.attack(m, "salta")
	await _shot("c09_franja_ataque", 0.6)
	HoldingModal.open()
	await _shot("c10_holding", 0.6)
	for b in main.modal_host.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Pulseada"):
			(b as Button).pressed.emit()
			break
	await _shot("c11_pulseada", 0.8)
	main.modal_host.close_all()
	m.holding["attack"] = {}
	m.holding["health"] = 0
	EventSystem.end(m, "story_opa")
	HoldingModal.open()
	await _shot("c12_asamblea_final", 0.6)
	main.modal_host.close_all()
	m.prestige["reset_notice"] = true
	PrestigeModal.open()
	await _shot("c13_prestigio_reiniciado", 0.6)
	main.modal_host.close_all()
	# Rivales con cara (magnates)
	Game.reset_everything()
	await get_tree().process_frame
	main.modal_host.close_all()
	main.tutorial._skip()
	m.tutorial["done"] = true
	for i in 2:
		var bid2: String = m.data.businesses[i]["id"]
		m._own_business(bid2, 1.0)
		ConquestSystem.conquer(m, m.data.zone_for_business(bid2))
	m._own_business(m.data.businesses[2]["id"], 1.0)
	m.economy.earn(5_000_000, "dev")
	m.update_progress()
	main.modal_host.close_all()
	ZoneModal.open("catamarca")
	await _shot("c14_rival_con_cara", 0.6)
	main.modal_host.close_all()
	MagnateSystem.make_move(m, "mv_sucursal", "catamarca")
	main.go_to(0)
	await _shot("c15_franja_jugada", 0.6)
	DilemmaModal.open()
	await _shot("c16_jugada_rival", 0.6)
	main.modal_host.close_all()
	m.story["pending"] = {}
	MagnateModal.open_list()
	await _shot("c17_lista_rivales", 0.6)
	main.modal_host.close_all()
	MagnateModal.intro("araoz")
	await _shot("c18_jefe_intro", 0.6)
	main.modal_host.close_all()
	MagnateModal.defeat("araoz")
	await _shot("c19_jefe_vencido", 0.6)
	main.modal_host.close_all()
	main.go_to(1)
	await _shot("c20_negocios_botones", 0.6)
	for i in 14:
		var bid3: String = m.data.businesses[i]["id"]
		m._own_business(bid3, 1.0)
		ConquestSystem.conquer(m, m.data.zone_for_business(bid3))
	m._own_business(m.data.businesses[14]["id"], 1.0)
	m.update_progress()
	m.businesses_changed.emit()
	main.modal_host.close_all()
	await _shot("c21_negocios_por_region", 0.8)
	# Visitas de los jefes (fachada)
	Settings.set_value("scene_view", "fachada")
	await get_tree().create_timer(2.0).timeout
	main.modal_host.close_all()
	var es: EmpireScreen = main.screens[0]
	for pair in [[m.data.businesses[0]["id"], "araoz"], [m.data.businesses[0]["id"], "irigoyen"], [m.data.businesses[0]["id"], "varela"]]:
		main.select_business(pair[0])
		await get_tree().create_timer(0.3).timeout
		es._scene._clear_walkers()
		es._scene.force_boss = pair[1]
		main.modal_host.close_all()
		es._scene._spawn_walker()
		await _shot("c22_visita_%s" % pair[1], 3.2)
	main.modal_host.close_all()
	NewsModal.open()
	await _shot("c23_novedades", 0.6)
	main.modal_host.close_all()
	ChainsModal.open()
	await get_tree().create_timer(0.3).timeout
	await _shot("c24_guia_cadenas", 0.6)
	main.modal_host.close_all()
	print("contenido 15.4 listo")

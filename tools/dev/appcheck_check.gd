extends SceneTree
## Prueba App Check de punta a punta en la PC (sin emuladores):
##   godot --headless --path . -s res://tools/dev/appcheck_check.gd
## Necesita user://appcheck_debug_token.txt con un token de depuración dado de
## alta en Firebase (App Check → app Android → Administrar tokens de depuración).


func _initialize() -> void:
	var ac: Node = load("res://scripts/auth/app_check.gd").new()
	ac.name = "AppCheck"
	root.add_child(ac)
	await process_frame
	if not ac.available():
		print("APPCHECK sin token de depuración en user://appcheck_debug_token.txt")
		quit(1)
		return
	var box := [null]
	ac.get_token(func(t: String) -> void: box[0] = t)
	while box[0] == null:
		await process_frame
	var tok: String = box[0]
	print("APPCHECK token ", "OK (%d caracteres)" % tok.length() if tok != "" else "FALLÓ: " + ac.last_error)
	# Segundo pedido: tiene que salir de la caché, sin red.
	var t0 := Time.get_ticks_msec()
	var box2 := [null]
	ac.get_token(func(t: String) -> void: box2[0] = t)
	print("APPCHECK caché ", "OK" if box2[0] == tok and Time.get_ticks_msec() - t0 < 50 else "FALLÓ")
	quit(0 if tok != "" else 1)

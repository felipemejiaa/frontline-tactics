extends SceneTree
## Prueba automática de los ajustes del jugador: volumen, vibración, sonido, cinemáticas,
## guardado en el teléfono y los botones "Ajustes" del menú principal y de la pausa.
## Ejecutar: godot --headless --path . --script res://tests/prueba_opciones.gd

var fallos := 0


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func borrar_archivo() -> void:
	var ruta := ProjectSettings.globalize_path(Config.ARCHIVO)
	if FileAccess.file_exists(Config.ARCHIVO):
		DirAccess.remove_absolute(ruta)


func _initialize() -> void:
	borrar_archivo()
	Config._cargado = false

	print("Guardar y volver a leer")
	Config.volumen = 0.35
	Config.vibracion = false
	Sonido.activado = false
	Cinematica.activadas = false
	Config.dificultad = "dificil"
	Config.niebla = true
	Config.guardar()
	revisar(FileAccess.file_exists(Config.ARCHIVO), "se crea el archivo de ajustes")
	Config.volumen = 1.0
	Config.vibracion = true
	Sonido.activado = true
	Cinematica.activadas = true
	Config.dificultad = "normal"
	Config.niebla = false
	Config._cargado = false
	Config.cargar()
	revisar(is_equal_approx(Config.volumen, 0.35), "el volumen vuelve a 35%% (%.2f)" % Config.volumen)
	revisar(not Config.vibracion and not Sonido.activado and not Cinematica.activadas, "vibración, sonido y cinemáticas apagados")
	revisar(Config.dificultad == "dificil" and Config.niebla, "dificultad y niebla se recuerdan")

	print("Archivo dañado o con valores raros")
	var f := FileAccess.open(Config.ARCHIVO, FileAccess.WRITE)
	f.store_string("[ajustes]\nvolumen=7.5\n[partida]\ndificultad=\"imposible\"\n")
	f.close()
	Config._cargado = false
	Config.dificultad = "normal"
	Config.cargar()
	revisar(Config.volumen == 1.0, "un volumen fuera de rango se corrige (%.2f)" % Config.volumen)
	revisar(Config.dificultad == "normal", "una dificultad inventada se ignora")

	# Estado limpio para el resto de la prueba
	borrar_archivo()
	Config.volumen = 1.0
	Config.vibracion = true
	Sonido.activado = true
	Cinematica.activadas = true
	Config.dificultad = "normal"
	Config.niebla = false

	print("Volumen en los efectos")
	Sonido.iniciar()
	await process_frame
	Config.volumen = 0.5
	Sonido.reproducir("clic")
	var canal: AudioStreamPlayer = Sonido._yo._canales[(Sonido._yo._siguiente + Sonido.CANALES - 1) % Sonido.CANALES]
	revisar(absf(canal.volume_db - linear_to_db(0.5)) < 0.01, "con volumen 50%% el sonido baja %.1f dB" % canal.volume_db)
	Config.volumen = 0.0
	var antes: int = Sonido._yo._siguiente
	Sonido.reproducir("clic")
	revisar(Sonido._yo._siguiente == antes, "con volumen 0 no suena nada")
	Config.volumen = 1.0

	print("Pantalla de ajustes")
	var panel := PanelAjustes.new()
	root.add_child(panel)
	panel.abrir()
	revisar(panel.visible, "se abre")
	panel.cambiar_volumen(40)
	revisar(is_equal_approx(Config.volumen, 0.4), "el deslizador cambia el volumen")
	panel._alternar_vibracion()
	revisar(not Config.vibracion, "el botón apaga la vibración")
	panel._alternar_sonido()
	revisar(not Sonido.activado, "el botón apaga el sonido")
	panel._alternar_cinematicas()
	revisar(not Cinematica.activadas, "el botón apaga las cinemáticas")
	revisar("No" in panel._boton_vibracion.text and "40" in panel._etiqueta_volumen.text, "los textos se actualizan")
	panel.cerrar()
	revisar(not panel.visible and FileAccess.file_exists(Config.ARCHIVO), "al cerrar queda guardado")
	panel.queue_free()
	borrar_archivo()
	Config.volumen = 1.0
	Config.vibracion = true
	Sonido.activado = true
	Cinematica.activadas = true

	print("Botón Ajustes en el menú principal")
	var menu: Node = load("res://scenes/menu_principal.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var boton: Button = menu.find_child("BotonAjustes", true, false)
	revisar(boton != null, "existe el botón")
	boton.pressed.emit()
	revisar(menu._ajustes.visible, "abre los ajustes")
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	revisar(not menu._ajustes.visible, "el botón atrás de Android los cierra")
	menu.queue_free()
	await process_frame

	print("Botón Ajustes en la pausa")
	Config.tutorial = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	var b2: Button = main.hud.find_child("BotonAjustes", true, false)
	revisar(b2 != null, "existe el botón")
	main.hud.abrir_pausa()
	b2.pressed.emit()
	revisar(main.hud.ajustes.visible and main.hud.hay_menu_abierto(), "abre los ajustes dentro de la partida")
	main.hud.cerrar_pausa()
	revisar(not main.hud.ajustes.visible and main.hud.get_node("%MenuPausa").visible, "atrás cierra solo los ajustes y deja la pausa")
	borrar_archivo()

	print("")
	print("TODO BIEN" if fallos == 0 else "HAY %d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)

extends SceneTree
## Prueba automática del progreso del jugador: estadísticas, logros, guardado en el teléfono,
## avisos durante la partida y la pantalla "Logros y estadísticas".
## Ejecutar: godot --headless --path . --script res://tests/prueba_progreso.gd

var fallos := 0


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func partida(extra := {}) -> Dictionary:
	var d := {"ganador": "azul", "motivo": "aniquilacion", "turnos": 12, "dificultad": "normal",
		"niebla": false, "azul": {"destruidas": 5, "perdidas": 2, "capturadas": 1, "habilidades": 1}}
	d.merge(extra, true)
	return d


func nueva_partida() -> Node:
	Config.tutorial = false
	Config.continuar = false
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 3:
		await process_frame
	return m


func _initialize() -> void:
	Progreso.reiniciar()
	Guardado.borrar()

	print("Primera victoria")
	var nuevos := Progreso.registrar_partida(partida({"motivo": "conquista"}))
	revisar("primera_victoria" in nuevos and "conquistador" in nuevos, "gana logros: %s" % str(nuevos))
	revisar(not ("sin_bajas" in nuevos) and not ("relampago" in nuevos) and not ("general" in nuevos), "no gana los que no cumple")
	revisar(Progreso.estadisticas["victorias"] == 1 and Progreso.estadisticas["racha"] == 1, "cuenta victorias y racha")
	revisar(Progreso.estadisticas["destruidas"] == 5 and Progreso.estadisticas["capturadas"] == 1, "suma las estadísticas")

	print("Partida perfecta en difícil, con niebla")
	nuevos = Progreso.registrar_partida(partida({"motivo": "demolicion", "turnos": 6, "dificultad": "dificil", "niebla": true,
		"azul": {"destruidas": 8, "perdidas": 0, "capturadas": 5, "habilidades": 2}}))
	for id in ["sin_bajas", "demoledor", "relampago", "general", "entre_niebla", "urbanista"]:
		revisar(id in nuevos, "gana '%s'" % Progreso.nombre_de(id))
	revisar(not ("primera_victoria" in nuevos), "un logro no se repite")
	revisar(Progreso.estadisticas["mejor_turnos"] == 6 and Progreso.estadisticas["victorias_dificil"] == 1, "mejor victoria: 6 turnos")

	print("Derrota")
	Progreso.registrar_partida(partida({"ganador": "rojo"}))
	revisar(Progreso.estadisticas["derrotas"] == 1 and Progreso.estadisticas["racha"] == 0 and Progreso.estadisticas["mejor_racha"] == 2,
		"la racha vuelve a 0 y se recuerda la mejor (2)")

	print("Se guarda en el teléfono")
	Progreso.estadisticas = Progreso.ESTADISTICAS_INICIALES.duplicate()
	Progreso.logros = {}
	Progreso._cargado = false
	Progreso.cargar()
	revisar(Progreso.estadisticas["victorias"] == 2 and Progreso.tiene("general"), "al volver a abrir sigue todo (%d logros)" % Progreso.cuantos())
	revisar(not Progreso.desbloquear("general") and not Progreso.desbloquear("no_existe"), "no se repiten ni se inventan logros")

	print("Curtido: 10 victorias")
	for i in 8:
		Progreso.registrar_partida(partida())
	revisar(Progreso.tiene("curtido") and Progreso.estadisticas["victorias"] == 10, "10 victorias dan el logro")

	print("Dentro de una partida normal")
	Progreso.reiniciar()
	var m: Node = await nueva_partida()
	var u1: Unidad = m.mapa.unidades_de("azul")[0]
	var u2: Unidad = m.mapa.unidades_de("rojo")[0]
	m.reglas.unidad_atacada.emit(u1, u2, 3, false)
	revisar(not Progreso.tiene("golpe_critico"), "un golpe normal no da logro")
	m.reglas.unidad_atacada.emit(u1, u2, 3, true)
	revisar(Progreso.tiene("golpe_critico"), "un crítico da 'Golpe de suerte'")
	m.reglas.unidad_atacada.emit(u2, u1, 3, true)
	m.reglas.habilidad_usada.emit("cataclismo", "rojo")
	revisar(not Progreso.tiene("cataclismo"), "lo que hace el rojo no cuenta")
	m.reglas.habilidad_usada.emit("cataclismo", "azul")
	revisar(Progreso.tiene("cataclismo"), "la Cataclismo da 'El botón rojo'")
	u1.rango = 3
	m._revisar_veteranos()
	revisar(Progreso.tiene("veterano"), "3 estrellas dan 'Héroe del reino'")

	print("Motivo de la victoria")
	revisar(m._motivo_victoria("azul") == "aniquilacion", "sin Centro caído: aniquilación")
	m.reglas.vida_centro["rojo"] = 0
	revisar(m._motivo_victoria("azul") == "demolicion", "Centro sin vida: demolición")
	m.reglas.vida_centro["rojo"] = 30
	var centro_rojo: Vector2i = m.reglas._centros_urbanos["rojo"]
	m.mapa.cambiar_dueno(centro_rojo, "azul")
	revisar(m._motivo_victoria("azul") == "conquista", "Centro capturado: conquista")
	m.mapa.cambiar_dueno(centro_rojo, "rojo")

	print("Pantalla final")
	m.terminar_partida("azul")
	var texto: String = m.hud.get_node("%EstadisticasFin").text
	revisar(Progreso.estadisticas["partidas"] == 1 and Progreso.tiene("primera_victoria"), "la partida cuenta en el progreso")
	revisar("logros nuevos" in texto, "la pantalla final avisa de los logros nuevos")
	revisar(texto.count("\n") <= 9, "sin pasarse del espacio de la pantalla (%d líneas)" % (texto.count("\n") + 1))
	revisar(not Guardado.existe(), "y se borra el guardado")

	print("El truco solo vale para la partida donde se activa")
	var mt: Node = await nueva_partida()
	mt._alternar_dinero_infinito()
	revisar(Reglas.dinero_infinito and mt.uso_truco, "el truco se activa y marca la partida")
	mt._alternar_dinero_infinito()
	revisar(not Reglas.dinero_infinito and mt.uso_truco and not mt._cuenta_progreso(), "aunque lo apagues, esa partida ya no da logros")
	mt._alternar_dinero_infinito()  # lo dejamos prendido a propósito
	mt.nuevo_mapa()
	revisar(not Reglas.dinero_infinito and not mt.uso_truco and mt._cuenta_progreso(), "en la partida nueva el truco empieza apagado y sí cuenta")
	mt.queue_free()
	await process_frame

	print("Aviso en la pantalla final")
	var mt2: Node = await nueva_partida()
	mt2._alternar_dinero_infinito()
	mt2.reglas.vida_centro["rojo"] = 0
	mt2.reglas.revisar_victoria()
	await process_frame
	var t2: String = mt2.hud.get_node("%EstadisticasFin").text
	revisar("sin logros (truco)" in t2, "con truco dice por qué no hay logros")
	revisar(Progreso.estadisticas["partidas"] == 1, "y no suma la partida (%d)" % Progreso.estadisticas["partidas"])
	mt2.queue_free()
	await process_frame

	print("Lo que NO cuenta")
	m.queue_free()
	await process_frame
	var antes: int = Progreso.estadisticas["partidas"]
	var m2: Node = await nueva_partida()
	Reglas.dinero_infinito = true
	m2.terminar_partida("azul")
	revisar(Progreso.estadisticas["partidas"] == antes, "con el truco del dinero no cuenta")
	Reglas.dinero_infinito = false
	m2.queue_free()
	await process_frame
	var m3: Node = load("res://scenes/main.tscn").instantiate()
	m3.modo_prueba = true
	root.add_child(m3)
	await process_frame
	m3.terminar_partida("azul")
	revisar(Progreso.estadisticas["partidas"] == antes, "las partidas de prueba no cuentan")
	m3.queue_free()
	await process_frame

	print("Pantalla de logros")
	var menu: Node = load("res://scenes/menu_principal.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var b: Button = menu.find_child("BotonLogros", true, false)
	revisar(b != null and ("/%d" % Progreso.LOGROS.size()) in b.text, "botón en el menú: %s" % (b.text if b else ""))
	b.pressed.emit()
	revisar(menu._logros.visible and menu._logros._lista.get_child_count() == Progreso.LOGROS.size(), "lista los %d logros" % Progreso.LOGROS.size())
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	revisar(not menu._logros.visible, "el botón atrás los cierra")
	revisar(menu.find_child("BotonAjustes", true, false) != null, "el botón Ajustes sigue ahí")

	Progreso.reiniciar()
	Guardado.borrar()
	print("")
	print("TODO BIEN" if fallos == 0 else "HAY %d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)

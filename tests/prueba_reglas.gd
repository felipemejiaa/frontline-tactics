extends SceneTree
## Prueba automática de las reglas: combate, captura, compra, victoria y una partida larga.
## Ejecutar: godot --headless --path . --script res://tests/prueba_reglas.gd

var fallos := 0


func Main_sonido(destruida: bool, critico: bool) -> String:
	return load("res://scripts/main.gd").sonido_de_golpe(destruida, critico)


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func _initialize() -> void:
	Reglas.edad_inicial = 3
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	var mapa: GameMap = main.mapa
	var reglas: Reglas = main.reglas

	print("Créditos")
	revisar(reglas.creditos["azul"] == Reglas.CREDITOS_INICIALES + mapa.ingreso_de("azul"), "el azul cobra al empezar")

	print("Combate (piedra, papel o tijera)")
	var caballeria := mapa.crear_unidad("caballeria", "azul", Vector2i(6, 6))
	var inf := mapa.crear_unidad("infanteria", "rojo", Vector2i(7, 6))
	var d_ventaja := reglas.calcular_dano(caballeria, inf)
	var d_desventaja := reglas.calcular_dano(inf, caballeria)
	revisar(d_ventaja > d_desventaja, "el caballería le pega más a la infantería (%d) que al revés (%d)" % [d_ventaja, d_desventaja])
	reglas.atacar(caballeria, inf)
	revisar(inf.vida < 10, "la infantería recibió daño")
	revisar(caballeria.vida < 10 or inf.vida <= 0, "hubo contraataque (salvo que un crítico la haya matado)")
	revisar(caballeria.ya_ataco, "el caballería queda usado")
	caballeria.reiniciar_turno()
	reglas.atacar(caballeria, inf)
	await process_frame
	revisar(not is_instance_valid(inf) or mapa.unidad_en(Vector2i(7, 6)) == null, "con la vida en 0 la unidad desaparece")
	mapa.eliminar_unidad(caballeria)
	await process_frame

	print("Menú de acciones con toques")
	var mi_inf: Unidad = mapa.unidad_en(Vector2i(2, 4))
	main.tocar_celda(mi_inf.celda)
	main.tocar_celda(Vector2i(3, 5))
	await create_timer(0.6).timeout
	revisar(main.estado == main.Estado.LIBRE and not main.menu.visible and mi_inf.ya_ataco,
		"sin enemigos cerca, la unidad termina sola (sin tener que darle Esperar)")
	mi_inf.reiniciar_turno()
	var vecino := mapa.crear_unidad("catapulta", "rojo", Vector2i(4, 6))
	main.tocar_celda(mi_inf.celda)
	main.tocar_celda(Vector2i(3, 6))
	await create_timer(0.6).timeout
	var textos := []
	for b in main.caja_menu.get_children():
		textos.append(b.text)
	revisar(main.estado == main.Estado.OBJETIVO and "Esperar" in textos and main.resaltado.ataque.has(vecino.celda)
		and main.resaltado.etiquetas.has(vecino.celda),
		"después de moverse, el enemigo al alcance queda marcado con su daño: %s" % [textos])
	main._accion_esperar()
	revisar(main.estado == main.Estado.LIBRE and mi_inf.ya_ataco, "Esperar cierra el menú y la deja usada")

	print("Atacar tocando al enemigo")
	mi_inf.reiniciar_turno()
	main.tocar_celda(mi_inf.celda)
	revisar(main.ataques_posibles.has(vecino.celda), "al seleccionar, el enemigo atacable queda marcado")
	revisar(main.get_node("%PanelInfo").visible, "se muestra el panel de información")
	revisar(main.resaltado.etiquetas.has(vecino.celda), "encima del enemigo se ve el daño que le harías")
	var vida_antes := vecino.vida
	main._toque_largo(main.get_canvas_transform() * mapa.celda_a_pos(vecino.celda))
	var t_prev: String = main.get_node("%TextoInfo").text
	revisar(vecino.vida == vida_antes and ("le quedan" in t_prev or "destruyes" in t_prev),
		"mantener presionado el enemigo muestra la vista previa sin atacar")
	main.tocar_celda(vecino.celda)
	await create_timer(0.3).timeout
	revisar(not is_instance_valid(vecino) or vecino.vida < vida_antes, "tocar al enemigo lo ataca directamente")
	revisar(mi_inf.ya_ataco and main.estado == main.Estado.LIBRE and not main.menu.visible, "después del ataque no queda ningún menú abierto")
	revisar(not main.get_node("%PanelInfo").visible, "el panel de información se cierra")
	var numeros := 0
	for h in mapa.get_children():
		if h is Label and h.text.begins_with("-"):
			numeros += 1
	revisar(numeros >= 1, "aparece el número de daño flotando")
	if is_instance_valid(vecino):
		mapa.eliminar_unidad(vecino)
	await create_timer(1.0).timeout

	print("Artillería")
	var art: Unidad = mapa.unidad_en(Vector2i(1, 6))
	var lejos := mapa.crear_unidad("caballeria", "rojo", Vector2i(3, 6))
	var pegado := mapa.crear_unidad("infanteria", "rojo", Vector2i(1, 7))
	main.tocar_celda(art.celda)
	revisar(main.ataques_posibles.has(lejos.celda) and main.ataques_posibles[lejos.celda] == art.celda, "la catapulta ataca de lejos sin moverse")
	revisar(not main.ataques_posibles.has(pegado.celda), "la catapulta no puede atacar a una unidad pegada")
	main.deseleccionar()
	mapa.eliminar_unidad(lejos)
	mapa.eliminar_unidad(pegado)
	await process_frame

	print("Captura")
	mapa.cargar_desde_texto(["H..c...h", "F......f"])
	var capturadora := mapa.crear_unidad("infanteria", "azul", Vector2i(3, 0))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 1))
	reglas.iniciar(mapa)
	revisar(reglas.puede_capturar(capturadora), "la infantería puede capturar la ciudad")
	reglas.capturar(capturadora)
	revisar(mapa.dueno_en(Vector2i(3, 0)) == "neutral", "con 10 de vida no alcanza en un turno")
	revisar(mapa.progreso_captura.has(Vector2i(3, 0)) and is_equal_approx(mapa.progreso_captura[Vector2i(3, 0)][0], 0.5),
		"la barra de captura muestra la mitad")
	capturadora.reiniciar_turno()
	reglas.capturar(capturadora)
	revisar(mapa.dueno_en(Vector2i(3, 0)) == "azul", "al segundo turno la ciudad es azul")
	revisar(not mapa.progreso_captura.has(Vector2i(3, 0)), "al terminar, la barra desaparece")
	revisar(mapa.ingreso_de("azul") == 3 * Datos.INGRESO_POR_EDIFICIO, "cada edificio da $%d" % Datos.INGRESO_POR_EDIFICIO)

	print("Compra")
	revisar(not reglas.comprar("caballeria", "azul"), "sin créditos suficientes no se puede comprar un caballería")
	reglas.creditos["azul"] = 15000
	var antes: int = reglas.creditos["azul"]
	revisar(reglas.comprar("caballeria", "azul"), "se puede comprar un caballería en la base")
	revisar(mapa.unidad_en(Vector2i(0, 1)) != null and mapa.unidad_en(Vector2i(0, 1)).tipo == "caballeria", "el caballería aparece en la base")
	revisar(reglas.creditos["azul"] == antes - reglas.precio_de("caballeria", "azul"), "se cobró el precio de la edad")
	revisar(not reglas.comprar("infanteria", "azul"), "no se puede comprar con la base ocupada")

	print("Suerte")
	var a := mapa.crear_unidad("caballeria", "azul", Vector2i(5, 0))
	var resultados := {}
	for i in 40:
		var b := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 1))
		a.reiniciar_turno()
		a.vida = 10
		var estimado := reglas.calcular_dano(a, b)
		reglas.atacar(a, b)
		var real := 10 - b.vida if is_instance_valid(b) and b.vida > 0 else -1
		if real > 0:
			resultados[real - estimado] = true
			var maximo_critico := int(ceil((estimado + Reglas.SUERTE) * Reglas.MULT_CRITICO))
			if real < estimado - Reglas.SUERTE or real > maximo_critico:
				revisar(false, "el daño (%d) está fuera de lo posible para el estimado (%d)" % [real, estimado])
		if is_instance_valid(b):
			mapa.eliminar_unidad(b)
		await process_frame
	revisar(resultados.size() >= 2, "el daño varía un poco entre ataques (%s)" % [resultados.keys()])
	var criticos := [0, 0]
	var contar := func(_a, _o, _d, critico):
		criticos[0] += 1
		if critico:
			criticos[1] += 1
	reglas.unidad_atacada.connect(contar)
	for i in 300:
		var b := mapa.crear_unidad("caballeria", "rojo", Vector2i(5, 1))
		a.reiniciar_turno()
		a.vida = 10
		a.rango = 0  # sin estrellas: 10 % de críticos
		reglas.atacar(a, b)
		if is_instance_valid(b):
			mapa.eliminar_unidad(b)
		await process_frame
	reglas.unidad_atacada.disconnect(contar)
	var porcentaje: float = 100.0 * criticos[1] / criticos[0]
	revisar(porcentaje > 4 and porcentaje < 20, "hay golpes críticos de vez en cuando (%.0f%% de los golpes)" % porcentaje)
	revisar(Main_sonido(true, false) == "destruccion" and Main_sonido(false, true) == "critico" and Main_sonido(false, false) == "golpe",
		"tres sonidos: golpe, crítico y destrucción")
	mapa.eliminar_unidad(a)
	await process_frame

	print("Victoria")
	for u in mapa.unidades_de("rojo"):
		mapa.eliminar_unidad(u)
	await process_frame
	reglas.revisar_victoria()
	revisar(not main.juego_terminado, "sin unidades pero con base y dinero, el rojo todavía no pierde")
	reglas.creditos["rojo"] = 0
	reglas.multiplicador_ingreso["rojo"] = 0.0
	reglas.revisar_victoria()
	await process_frame
	revisar(main.juego_terminado and main.get_node("%PantallaFin").visible and main.get_node("%TituloFin").text == "¡VICTORIA!", "sin unidades rojas sale la pantalla de victoria")

	print("Partida larga en mapa aleatorio (30 turnos de la IA)")
	main.modo_prueba = false
	main.nuevo_mapa(99)
	await process_frame
	revisar(not main.juego_terminado and not main.get_node("%PantallaFin").visible, "nuevo mapa reinicia la partida")
	var turnos := 0
	for t in 30:
		if main.juego_terminado:
			break
		main.terminar_turno()
		while main.turno_ia:
			await process_frame
		turnos += 1
	print("    turnos jugados: %d, unidades rojas: %d, edificios rojos: %d, terminó: %s" % [turnos, mapa.unidades_de("rojo").size(), mapa.edificios_de("rojo").size(), main.juego_terminado])
	revisar(mapa.edificios_de("rojo").size() > 2, "la IA capturó ciudades")

	print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
	quit(fallos)

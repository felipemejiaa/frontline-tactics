extends SceneTree
## Prueba automática de las mecánicas de estrategia: curación, población, veteranía, flanqueo,
## unidades nuevas, torre, habilidades, zona de peligro, niebla, dificultades, cámara y estadísticas.
## Ejecutar: godot --headless --path . --script res://tests/prueba_estrategia.gd

var fallos := 0
var main: Node
var mapa: GameMap
var reglas: Reglas


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


## Mapa pequeño de prueba. Leyenda en game_map.gd.
func preparar(lineas: Array) -> void:
	mapa.niebla_activa = false
	mapa.cargar_desde_texto(lineas)
	reglas.iniciar(mapa)
	await process_frame


func _initialize() -> void:
	Reglas.edad_inicial = 3
	main = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	mapa = main.mapa
	reglas = main.reglas

	print("Curación")
	await preparar(["H.c.....h", "F.......f"])
	mapa.cambiar_dueno(Vector2i(2, 0), "azul")
	var herida := mapa.crear_unidad("caballeria", "azul", Vector2i(2, 0))
	var afuera := mapa.crear_unidad("caballeria", "azul", Vector2i(3, 0))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(7, 0))
	herida.vida = 5
	afuera.vida = 5
	reglas.al_empezar_turno("azul")
	revisar(herida.vida == 7, "en un edificio propio se cura +2 (vida %d)" % herida.vida)
	revisar(afuera.vida == 5, "fuera de un edificio no se cura")

	print("Población")
	revisar(reglas.limite_poblacion("azul") == 3 + 3, "límite = 3 + 3 edificios = 6")
	reglas.creditos["azul"] = 99999
	var compradas := 0
	for i in 10:
		var base := reglas.celda_base("azul")
		if reglas.comprar("infanteria", "azul"):
			compradas += 1
			mapa.mover_registro(mapa.unidad_en(base), Vector2i(1 + i % 7, 1) if i < 7 else Vector2i(1, 0))
	revisar(reglas.poblacion("azul") == 6, "no se puede pasar del límite (%d unidades)" % reglas.poblacion("azul"))
	revisar(reglas.motivo_no_compra("infanteria", "azul") == "Población llena", "la tienda dice 'Población llena'")

	print("Veteranía y flanqueo")
	await preparar(["H.......h", "F.......f", "........."])
	var veterano := mapa.crear_unidad("caballeria", "azul", Vector2i(3, 1))
	var novato := mapa.crear_unidad("caballeria", "azul", Vector2i(3, 2))
	var blanco := mapa.crear_unidad("infanteria", "rojo", Vector2i(4, 1))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(8, 2))
	var dano_novato: int = reglas.estimar(veterano, blanco, Vector2i(3, 1))["dano"]
	veterano.rango = 3
	var dano_veterano: int = reglas.estimar(veterano, blanco, Vector2i(3, 1))["dano"]
	revisar(dano_veterano > dano_novato, "con 3 estrellas pega más (%d > %d)" % [dano_veterano, dano_novato])
	veterano.rango = 0
	var sin_flanqueo := reglas.estimar(veterano, blanco, Vector2i(3, 1))
	mapa.mover_registro(novato, Vector2i(4, 2))
	var con_flanqueo := reglas.estimar(veterano, blanco, Vector2i(3, 1))
	revisar(con_flanqueo["flanqueo"] == 1 and con_flanqueo["dano"] >= sin_flanqueo["dano"], "un aliado pegado al enemigo da flanqueo")
	blanco.vida = 1
	reglas.atacar(veterano, blanco)
	await process_frame
	revisar(veterano.rango == 1, "destruir una unidad da una estrella")
	revisar(reglas.estadisticas["azul"]["destruidas"] == 1 and reglas.estadisticas["rojo"]["perdidas"] == 1, "se cuentan en las estadísticas")

	print("Helicóptero y arquera")
	await preparar(["H..~~m...h", "F..~~m...f"])
	var heli := mapa.crear_unidad("dragon", "azul", Vector2i(2, 0))
	mapa.crear_unidad("infanteria", "rojo", Vector2i(9, 1))
	var alc := mapa.calcular_alcance(heli)
	revisar(Vector2i(4, 0) in alc["destinos"] and Vector2i(5, 1) in alc["destinos"], "el dragón vuela sobre agua y montañas")
	var art := mapa.crear_unidad("catapulta", "rojo", Vector2i(2, 1) + Vector2i(2, 0))
	mapa.mover_registro(art, Vector2i(6, 0))
	mapa.mover_registro(heli, Vector2i(6, 1) + Vector2i(-2, 0))
	revisar(not reglas.puede_atacar_desde(art, art.celda, heli), "la catapulta no puede atacar dragóns")
	var aa := mapa.crear_unidad("arquero", "rojo", Vector2i(4, 0))
	var caballeria_r := mapa.crear_unidad("caballeria", "rojo", Vector2i(3, 1))
	revisar(reglas.puede_atacar(aa, heli) and not reglas.puede_atacar(caballeria_r, heli), "al dragón le llega la arquera (Alcance) y no la caballería")
	var e_dc := reglas.estimar(heli, caballeria_r, heli.celda)
	revisar(e_dc["dano"] >= 3 and e_dc["contra"] == 0, "el dragón le pega a la caballería y ella no le contesta")

	print("Torreta")
	await preparar(["....H....h", "F........f", ".........."])
	mapa.crear_unidad("infanteria", "rojo", Vector2i(9, 2))
	reglas.creditos["azul"] = 9000
	var celdas := reglas.celdas_torre("azul")
	var cerca := true
	for c in celdas:
		if mapa.distancia(c, Vector2i(4, 0)) > Datos.DISTANCIA_TORRETA:
			cerca = false
	revisar(not celdas.is_empty() and cerca, "solo se construye cerca del cuartel (%d casillas)" % celdas.size())
	revisar(not reglas.comprar("torre", "azul", Vector2i(9, 1)), "no se puede construir lejos")
	revisar(reglas.comprar("torre", "azul", Vector2i(4, 2)), "sí se puede construir junto al cuartel")
	var torre := mapa.unidad_en(Vector2i(4, 2))
	torre.reiniciar_turno()
	revisar(mapa.calcular_alcance(torre)["destinos"] == [Vector2i(4, 2)], "la torre no se mueve")
	var intruso := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 2))
	revisar(reglas.puede_atacar(torre, intruso), "la torre ataca a 2 casillas")

	print("Muro")
	await preparar(["....H....h", "F........f", ".........."])
	reglas.edad["azul"] = 1
	reglas.creditos["azul"] = 9000
	revisar(reglas.motivo_no_compra("muro", "azul") == "", "el muro se puede construir desde la Edad Medieval")
	var celdas_m := reglas.celdas_construccion("azul", "muro")
	var lejos_m := true
	for c in celdas_m:
		if mapa.distancia(c, Vector2i(4, 0)) > Datos.DISTANCIA_MURO:
			lejos_m = false
	revisar(celdas_m.size() > celdas.size() and lejos_m, "el muro llega hasta %d casillas del Centro Urbano" % Datos.DISTANCIA_MURO)
	var antes_pob := reglas.poblacion("azul")
	revisar(reglas.comprar("muro", "azul", Vector2i(5, 2)), "se construye un muro")
	var muro := mapa.unidad_en(Vector2i(5, 2))
	revisar(muro.vida == Datos.ficha("muro", 1)["vida_max"] and reglas.poblacion("azul") == antes_pob, "la empalizada tiene su vida y no cuenta para la población")
	var vikingo := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 2))
	var catapulta := mapa.crear_unidad("catapulta", "rojo", Vector2i(7, 2))
	revisar(not reglas.puede_atacar(muro, vikingo), "el muro no ataca")
	var d_vik: int = reglas.estimar(vikingo, muro, vikingo.celda)["dano"]
	var d_cat: int = reglas.estimar(catapulta, muro, catapulta.celda)["dano"]
	revisar(d_vik >= 1 and d_vik <= 4 and d_cat >= d_vik * 2, "al muro le cuesta caer: vikingo %d, catapulta %d" % [d_vik, d_cat])
	revisar(reglas.estimar(vikingo, muro, vikingo.celda)["contra"] == 0, "el muro no contraataca")
	vikingo.reiniciar_turno()
	revisar(not Vector2i(5, 2) in mapa.calcular_alcance(vikingo)["destinos"], "nadie puede pararse donde está el muro")

	print("Muros que se unen y línea de muro")
	await preparar(["H.........h", "F.........f", "...........", "...........", "..........."])
	var linea := Hex.linea(Vector2i(2, 4), Vector2i(6, 4))
	revisar(linea.size() == 5 and linea[0] == Vector2i(2, 4) and linea[-1] == Vector2i(6, 4), "la línea de muro va de punta a punta (%d casillas)" % linea.size())
	var linea_v := Hex.linea(Vector2i(3, 0), Vector2i(3, 4))
	var seguida := true
	for i in range(1, linea_v.size()):
		if mapa.distancia(linea_v[i - 1], linea_v[i]) != 1:
			seguida = false
	revisar(seguida, "una línea vertical no deja huecos entre casillas")
	var m1 := mapa.crear_unidad("muro", "azul", Vector2i(3, 2))
	revisar(m1.conexiones.size() == 2, "un muro solo se dibuja como un tramo derecho")
	var m2 := mapa.crear_unidad("muro", "azul", Vector2i(4, 2))
	revisar(0 in m1.conexiones and 3 in m2.conexiones, "dos muros vecinos se unen (derecha e izquierda)")
	var m3 := mapa.crear_unidad("muro", "rojo", Vector2i(2, 2))
	revisar(not 3 in m1.conexiones or m1.conexiones.size() == 2, "no se une con muros del otro reino")
	mapa.eliminar_unidad(m2)
	revisar(not (0 in m1.conexiones and m1.conexiones.size() > 2), "al caer un muro, el vecino deja de apuntarle")

	print("Centro Urbano: sin tregua, no se captura ni se pisa, más vida por edad")
	await preparar(["H.h", "F.f", "..."])
	reglas.edad = {"azul": 1, "rojo": 1}
	reglas.vida_centro = {"azul": reglas.vida_centro_max("azul"), "rojo": reglas.vida_centro_max("rojo")}
	revisar(reglas.vida_centro["rojo"] == 150, "el Centro Urbano empieza con 150 de vida")
	reglas.turno = 1
	var asaltante := mapa.crear_unidad("caballeria", "azul", Vector2i(1, 0))
	revisar(reglas.puede_atacar_centro_desde(asaltante, asaltante.celda), "desde el primer turno se puede golpear (sin tregua)")
	revisar(not Vector2i(2, 0) in mapa.calcular_alcance(asaltante)["destinos"], "no se puede entrar al Centro Urbano enemigo")
	mapa.eliminar_unidad(asaltante)
	var invasor := mapa.crear_unidad("infanteria", "azul", Vector2i(2, 0))
	revisar(not reglas.puede_capturar(invasor), "el Centro Urbano no se captura")
	mapa.eliminar_unidad(invasor)
	reglas.creditos["rojo"] = 99999
	reglas.vida_centro["rojo"] = 100
	reglas.mejorar_centro("rojo")
	revisar(reglas.vida_centro_max("rojo") == 220 and reglas.vida_centro["rojo"] == 170, "al subir de edad: máximo 220 y gana 70 de vida (%d)" % reglas.vida_centro["rojo"])
	reglas.mejorar_centro("rojo")
	revisar(reglas.vida_centro_max("rojo") == 300, "en la Edad Arcana: 300")
	for u in mapa.unidades_de("rojo"):
		mapa.eliminar_unidad(u)
	reglas.creditos["rojo"] = 0
	reglas.revisar_victoria()
	revisar(not reglas.terminada, "quedarse sin ejército ni oro ya no hace perder")
	reglas.vida_centro["rojo"] = 0
	reglas.revisar_victoria()
	revisar(reglas.terminada, "solo se pierde si destruyen el Centro Urbano")
	reglas.terminada = false

	print("Milicia")
	await preparar(["H........h", "F........f", "..........", ".........."])
	reglas.edad = {"azul": 1, "rojo": 1}
	reglas.creditos["azul"] = 5000
	var cu_mil: Vector2i = reglas._centros_urbanos["azul"]
	revisar(reglas.motivo_no_compra("milicia", "azul") == "Inactiva", "al principio no se puede comprar Milicia")
	var lejos := mapa.crear_unidad("caballeria", "rojo", Vector2i(6, 2))
	revisar(not reglas.revisar_milicia("azul"), "con el enemigo lejos no se activa")
	mapa.mover_registro(lejos, Vector2i(3, 2))
	revisar(reglas.revisar_milicia("azul") and reglas.milicia_activa["azul"], "enemigo cerca y nadie defendiendo: se activa")
	revisar(Datos.precio_unidad("milicia", 1) <= 200 and reglas.comprar("milicia", "azul"), "se compra barata")
	var mil := mapa.unidad_en(cu_mil)
	revisar(mil != null and mil.tipo == "milicia", "aparece encima del Centro Urbano")
	mil.reiniciar_turno()
	var lejanas: Array = mapa.calcular_alcance(mil)["destinos"].filter(func(c): return mapa.distancia(c, cu_mil) > Datos.RADIO_MILICIA)
	revisar(lejanas.is_empty(), "la Milicia no se aleja más de %d casillas del Centro" % Datos.RADIO_MILICIA)
	for i in 5:
		reglas.comprar("milicia", "azul")
	revisar(reglas.cuantas_milicias("azul") == Datos.MAX_MILICIA, "máximo %d milicias" % Datos.MAX_MILICIA)
	mapa.eliminar_unidad(lejos)
	reglas.al_empezar_turno("azul")
	revisar(reglas.milicia_activa["azul"], "una vez activa, queda activa")
	for u in mapa.unidades_de("azul"):
		mapa.eliminar_unidad(u)
	var soldado := mapa.crear_unidad("infanteria", "azul", Vector2i(1, 0))
	revisar(not cu_mil in mapa.calcular_alcance(soldado)["destinos"], "las demás unidades no se paran en el Centro propio")
	revisar(not reglas.milicia_activa.get("rojo", false), "el rojo sigue sin Milicia")

	print("Maravilla")
	await preparar(["....H....h", "F........f", ".........."])
	reglas.edad["azul"] = 3
	reglas.creditos["azul"] = 50000
	reglas.modo_maravilla = false
	revisar(reglas.motivo_no_compra("maravilla", "azul") != "", "sin el modo Maravilla no se puede construir")
	reglas.modo_maravilla = true
	var sitios := reglas.celdas_maravilla("azul")
	revisar(not sitios.is_empty() and not Vector2i(4, 2) in sitios, "la Maravilla no se puede pegar al castillo")
	var sitio: Vector2i = sitios[0] if not sitios.is_empty() else Vector2i(-1, -1)
	revisar(mapa.distancia(sitio, Vector2i(4, 0)) < mapa.distancia(sitio, Vector2i(9, 0)), "va en tu mitad")
	revisar(reglas.comprar("maravilla", "azul", sitio), "con el modo activo se construye cerca del centro del mapa")
	revisar(reglas.motivo_no_compra("maravilla", "azul") == "Ya tienes una", "solo una Maravilla por reino")
	for k in Datos.TURNOS_MARAVILLA - 1:
		reglas.al_empezar_turno("azul")
		reglas.revisar_victoria()
	revisar(not reglas.terminada, "todavía no gana (%d/%d turnos)" % [reglas.turnos_maravilla["azul"], Datos.TURNOS_MARAVILLA])
	reglas.al_empezar_turno("azul")
	reglas.revisar_victoria()
	revisar(reglas.terminada and reglas.motivo_victoria == "maravilla", "si la Maravilla resiste %d turnos, gana" % Datos.TURNOS_MARAVILLA)

	print("Reliquias")
	var generado := GeneradorMapa.new().generar(5)
	await preparar(generado["lineas"])
	var cu_azul := mapa.buscar_edificio("centro", "azul")
	var cu_rojo := mapa.buscar_edificio("centro", "rojo")
	reglas.modo_reliquias = true
	reglas.colocar_reliquias()
	revisar(reglas.reliquias.size() == Datos.NUM_RELIQUIAS, "hay %d reliquias en el mapa" % Datos.NUM_RELIQUIAS)
	for c in reglas.reliquias:
		revisar(reglas.reliquias.has(mapa.espejo(c)), "cada reliquia tiene su gemela en el lado espejo")
	var primera: Vector2i = reglas.reliquias.keys()[0]
	revisar(not reglas.reliquia_vista("azul", primera), "las reliquias empiezan escondidas")
	var buscador := mapa.crear_unidad("caballeria", "azul", Vector2i(primera.x - 2 if primera.x >= 2 else primera.x + 2, primera.y))
	revisar(reglas.descubrir_reliquias("azul").has(primera) and not reglas.reliquia_vista("rojo", primera), "al acercarse el azul la encuentra (el rojo todavía no)")
	mapa.eliminar_unidad(buscador)
	var parejas := true
	for c in reglas.reliquias:
		if mapa.distancia(c, cu_azul) != mapa.distancia(mapa.espejo(c), cu_rojo):
			parejas = false
		if mapa.distancia(c, cu_azul) < Datos.DISTANCIA_RELIQUIAS or mapa.distancia(c, cu_rojo) < Datos.DISTANCIA_RELIQUIAS:
			parejas = false
	revisar(parejas, "cada reliquia y su gemela quedan a la misma distancia de su Centro Urbano")
	for c in reglas.reliquias:
		var portador := mapa.crear_unidad("infanteria", "azul", c)
		reglas.tomar_reliquia(portador)
	revisar(reglas.reliquias_de("azul") == Datos.NUM_RELIQUIAS, "parado encima, la reliquia es tuya")
	var guardada := Guardado.capturar(main)
	revisar(guardada["reliquias"].size() == Datos.NUM_RELIQUIAS and guardada["modo_reliquias"], "las reliquias se guardan en la partida")
	for k in Datos.TURNOS_RELIQUIAS:
		reglas.al_empezar_turno("azul")
	reglas.revisar_victoria()
	revisar(reglas.terminada and reglas.motivo_victoria == "reliquias", "con todas las reliquias %d turnos, gana" % Datos.TURNOS_RELIQUIAS)

	print("Habilidades")
	await preparar(["H.......h", "F.......f", "........."])
	reglas.creditos["azul"] = 20000
	var mia := mapa.crear_unidad("caballeria", "azul", Vector2i(2, 2))
	mia.vida = 3
	var precio1 := reglas.precio_habilidad("curacion", "azul")
	var cura := reglas.cura_de(mia)
	revisar(reglas.usar_curacion("azul", mia) and mia.vida == 3 + cura and cura == int(round(mia.datos()["vida_max"] * 0.4)), "curación da el 40 %% de la vida máxima (+%d)" % cura)
	revisar(reglas.precio_habilidad("curacion", "azul") > precio1, "cada uso sube el precio")
	var e1 := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 1))
	var e2 := mapa.crear_unidad("caballeria", "rojo", Vector2i(6, 2))
	e1.vida = 2
	reglas.edad["azul"] = 2   # la lluvia de meteoros es de la Edad Imperial
	var esperado_e2 := reglas.dano_habilidad("meteoros", e2)
	revisar(reglas.usar_meteoros("azul", Vector2i(5, 2)), "la lluvia de meteoros se puede usar")
	revisar(e1.vida == 1 and e2.vida == e2.datos()["vida_max"] - esperado_e2 and mia.vida == 3 + cura, "lluvia de meteoros: 30 %% menos defensa, no destruye y no le pega a lo tuyo")
	revisar(e2.ardiendo > 0, "los meteoros dejan ardiendo")
	var mov_antes := mia.movimiento()
	reglas.usar_marcha("azul")
	revisar(mia.movimiento() == mov_antes + 2, "marcha forzada: +2 de movimiento")
	mia.reiniciar_turno()
	revisar(mia.movimiento() == mov_antes, "y se acaba al siguiente turno")

	print("Cálculo de peligro (aviso en la ficha)")
	await preparar(["H..........h", "F..........f", "............"])
	mapa.crear_unidad("caballeria", "rojo", Vector2i(8, 1))
	mapa.crear_unidad("infanteria", "azul", Vector2i(0, 2))
	var zona: Dictionary = main.calcular_peligro("azul")
	revisar(zona.has(Vector2i(1, 1)) and not zona.has(Vector2i(0, 1)), "marca hasta donde llega la caballería (mov 6 + 1)")

	print("Victoria por cuartel")
	await preparar(["H.......h", "F.......f"])
	mapa.crear_unidad("caballeria", "azul", Vector2i(2, 1))
	mapa.crear_unidad("caballeria", "rojo", Vector2i(6, 1))
	var inf := mapa.crear_unidad("infanteria", "azul", Vector2i(8, 0))
	for turno in 3:  # el Centro Urbano tarda 3 turnos en capturarse
		reglas.capturar(inf)
		inf.reiniciar_turno()
	await process_frame
	revisar(main.juego_terminado and "Unidades destruidas" in main.get_node("%EstadisticasFin").text, "capturar el Centro Urbano gana y muestra estadísticas")
	main.juego_terminado = false
	main.hud.cerrar_todo()

	print("Niebla y emboscada")
	await preparar(["H..........h", "F..........f", "............"])
	var explorador := mapa.crear_unidad("caballeria", "azul", Vector2i(2, 2))
	var escondido := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 2))
	var lejano := mapa.crear_unidad("caballeria", "rojo", Vector2i(10, 2))
	mapa.niebla_activa = true
	mapa.actualizar_vision("azul")
	revisar(escondido.visible == false or mapa.distancia(explorador.celda, escondido.celda) <= 2, "el enemigo fuera de la vista no se ve")
	revisar(not lejano.visible and not mapa.explorado.has(Vector2i(10, 0)), "lo lejano está sin explorar")
	main.equipo_actual = "azul"
	explorador.reiniciar_turno()
	main.seleccionar(explorador)
	revisar(Vector2i(6, 2) in main.alcance["destinos"], "con niebla puedes intentar pasar por donde hay un enemigo escondido")
	main.mover(explorador, Vector2i(6, 2))
	await create_timer(0.6).timeout
	revisar(explorador.celda == Vector2i(4, 2) and explorador.ya_ataco, "emboscada: se detiene antes del enemigo y pierde el turno")
	mapa.actualizar_vision("azul")
	revisar(escondido.visible, "después de la emboscada el enemigo queda a la vista")
	mapa.niebla_activa = false
	mapa.actualizar_vision("azul")

	print("Cámara")
	main.modo_prueba = false
	main.nuevo_mapa(21)
	await create_timer(1.3).timeout
	var cam_antes: Vector2 = main.camara.position
	var vista := root.get_visible_rect().size
	await _arrastrar(Vector2(300, 150), Vector2(200, 150))
	revisar(main.camara.position.x > cam_antes.x, "arrastrar el dedo mueve el mapa")
	var una: Unidad = mapa.unidades_de("azul")[0]
	await main.enfocar(una)
	await _tocar(main.get_canvas_transform() * mapa.celda_a_pos(una.celda))
	revisar(main.seleccionada == una, "un toque corto sigue seleccionando")
	main.deseleccionar()
	revisar(mapa.ancho == GeneradorMapa.ANCHO and mapa.alto == GeneradorMapa.ALTO, "el mapa es de %dx%d" % [GeneradorMapa.ANCHO, GeneradorMapa.ALTO])

	print("Ataque en dos toques y zona de ataque enemiga")
	await preparar(["H..........h", "F..........f", "............", "............"])
	var yo := mapa.crear_unidad("caballeria", "azul", Vector2i(3, 2))
	var r1 := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 2))
	var r2 := mapa.crear_unidad("catapulta", "rojo", Vector2i(10, 3))
	main.equipo_actual = "azul"
	main.deseleccionar()
	main.tocar_celda(yo.celda)
	revisar(main.resaltado.etiquetas.has(r1.celda), "al tocar tu unidad, cada enemigo atacable muestra su daño")
	var vida_r1 := r1.vida
	main.tocar_celda(r1.celda)
	var esperas := 0
	while (main.estado == main.Estado.MOVIENDO or not yo.ya_ataco) and esperas < 600:
		esperas += 1
		await process_frame
	revisar(not is_instance_valid(r1) or r1.vida < vida_r1, "el segundo toque (al enemigo) ya ataca")
	revisar(main.estado == main.Estado.LIBRE and not main.menu.visible, "sin menús ni confirmaciones")
	main.tocar_celda(r2.celda)
	revisar(not main.resaltado.zona_ataque.is_empty() and Vector2i(7, 3) in main.resaltado.zona_ataque,
		"tocar un enemigo muestra su zona de ataque (catapulta: 2-3 casillas)")
	revisar(main.get_node("%TextoInfo").text.count("\n") <= 1, "la ficha al tocar es corta (2 líneas)")
	main._toque_largo(main.get_canvas_transform() * mapa.celda_a_pos(r2.celda))
	revisar("Naranja" in main.get_node("%TextoInfo").text and "Débil contra" in main.get_node("%TextoInfo").text,
		"manteniendo presionado se ve la ficha completa con los colores")
	main.deseleccionar()
	revisar(main.hud.get_node("%BotonTienda").tooltip_text != "", "los botones tienen su explicación")
	revisar(main.hud.get_node_or_null("%BotonPeligro") == null, "ya no está el botón Peligro")
	main.hud._mostrar_ayuda(main.hud.get_node("%BotonTienda"))
	revisar(main.hud._ayuda != null and "unidades" in main.hud._ayuda.get_child(0).text, "mantener presionado un botón muestra un globito con la ayuda")
	for u in mapa.unidades_de("azul"):
		reglas.marcar_lista(u)
	await create_timer(0.4).timeout
	revisar(main.hud._tween_terminar != null, "sin acciones pendientes, Terminar turno brilla")

	print("Animaciones de habilidades")
	await preparar(["H..........h", "F..........f", "............", "............"])
	reglas.edad["azul"] = 2
	main.equipo_actual = "azul"
	reglas.creditos["azul"] = 50000
	var victima := mapa.crear_unidad("caballeria", "rojo", Vector2i(6, 2))
	var propia := mapa.crear_unidad("caballeria", "azul", Vector2i(2, 2))
	propia.vida = 4
	var vio_avion := [false]
	var revisar_avion := func():
		for h in mapa.get_children():
			if not (h is Unidad) and h is Node2D and h.z_index == 26:   # un meteoro cayendo
				vio_avion[0] = true
	var inicio := Time.get_ticks_msec()
	var listo := [false]
	var bombardear := func():
		await main._bombardear(Vector2i(6, 2))
		listo[0] = true
	bombardear.call()
	var vida_al_ver_avion := -1
	while not listo[0]:
		revisar_avion.call()
		if vio_avion[0] and vida_al_ver_avion < 0:
			vida_al_ver_avion = victima.vida
		await process_frame
	revisar(vio_avion[0], "en la lluvia de meteoros caen meteoros")
	revisar(vida_al_ver_avion == victima.datos()["vida_max"], "el daño no llega antes de que caigan los meteoros")
	revisar(victima.vida < victima.datos()["vida_max"], "después de los meteoros, recibe el daño")
	revisar((Time.get_ticks_msec() - inicio) > 1000, "la animación dura más de un segundo")
	await main._reparar(propia.celda)
	revisar(propia.vida == 4 + reglas.cura_de(propia), "curar con animación da +%d" % reglas.cura_de(propia))
	main._usar_habilidad("marcha")
	await create_timer(4.0).timeout
	revisar(propia.bono_mov == 2 and main.estado == main.Estado.LIBRE, "marcha forzada con animación")
	reglas.edad["azul"] = 3
	reglas.creditos["azul"] = 20000
	victima.vida = victima.datos()["vida_max"]
	var rayo := reglas.dano_habilidad("rayo", victima)
	await main._efecto_en_unidad(victima.celda, "rayo")
	revisar(victima.vida == victima.datos()["vida_max"] - rayo and main.estado == main.Estado.LIBRE, "rayo celestial con animación: -%d" % rayo)

	print("Quién le gana a quién (fichas)")
	revisar(Datos.le_gana("caballeria", "arquero"), "el jinete arrolla al arquero")
	revisar(Datos.dano_estimado("catapulta", 2, "dragon", 2) == 0, "la catapulta no le dispara al aire")
	revisar(Datos.dano_estimado("arquero", 1, "dragon", 1, 2) > 0 and Datos.dano_estimado("infanteria", 1, "dragon", 1) == 0, "al dragón solo le llegan las que tienen Alcance o Volar")
	revisar(Datos.le_gana("dragon", "catapulta", 2, 2), "el hipogrifo caza catapultas")
	revisar(Datos.dano_estimado("catapulta", 2, "muro", 2, 2) > Datos.dano_estimado("caballeria", 2, "muro", 2), "Asedio: la catapulta rompe muros mejor que la caballería")

	print("Cataclismo")
	await preparar(["H..........h", "F..........f", "............", "............", "............", "............"])
	main.equipo_actual = "azul"
	reglas.creditos["azul"] = 20000
	var centro_n := Vector2i(6, 3)
	var n1 := mapa.crear_unidad("caballeria", "rojo", centro_n)
	var n2 := mapa.crear_unidad("caballeria", "rojo", centro_n + Vector2i(2, 0))
	var n3 := mapa.crear_unidad("caballeria", "rojo", centro_n + Vector2i(3, 0))
	var mia_n := mapa.crear_unidad("caballeria", "azul", centro_n + Vector2i(-3, 0))
	var lejos_n := mapa.crear_unidad("infanteria", "rojo", Vector2i(11, 5))
	revisar(reglas.area_cataclismo(centro_n).size() > 25, "el área es enorme (%d casillas)" % reglas.area_cataclismo(centro_n).size())
	var vio_destello := [false]
	var listo_n := [false]
	var lanzar := func():
		await main._lanzar_cataclismo(centro_n)
		listo_n[0] = true
	lanzar.call()
	var vida_en_destello := -1
	while not listo_n[0]:
		for h in main.get_children():
			if h is CanvasLayer and h.layer == 9:
				vio_destello[0] = true
				if vida_en_destello < 0:
					vida_en_destello = n2.vida if is_instance_valid(n2) else 0
		await process_frame
	revisar(vio_destello[0], "hay destello blanco")
	revisar(vida_en_destello == Datos.ficha("caballeria", 1)["vida_max"], "el daño llega después de la animación")
	await process_frame
	revisar(not is_instance_valid(n1) or n1.vida <= 0, "en el centro destruye")
	revisar(is_instance_valid(n2) and n2.vida == n2.datos()["vida_max"] - 8, "a 2 casillas hace 8 de daño")
	revisar(is_instance_valid(n3) and n3.vida == n3.datos()["vida_max"] - 5, "en el borde hace 5 de daño")
	revisar(is_instance_valid(mia_n) and mia_n.vida == mia_n.datos()["vida_max"] - 5, "también le pega a tus unidades")
	revisar(is_instance_valid(lejos_n) and lejos_n.vida == lejos_n.datos()["vida_max"], "fuera del área no pasa nada")
	revisar(reglas.creditos["azul"] == 5000, "cuesta $15000")

	print("Truco secreto: dinero infinito")
	var etiqueta: Label = main.hud.get_node("%EtiquetaTurno")
	var centro_et := etiqueta.get_global_rect().get_center()
	for i in 5:
		await _tocar(centro_et)
	revisar(Reglas.dinero_infinito and reglas.creditos["azul"] == Reglas.DINERO_TRUCO, "5 toques en el dinero activan el truco")
	reglas.comprar("infanteria", "azul")
	revisar(reglas.creditos["azul"] == Reglas.DINERO_TRUCO, "comprar no gasta")
	revisar(reglas.limite_poblacion("azul") >= 99, "y no hay límite de población")
	for i in 5:
		await _tocar(centro_et)
	revisar(not Reglas.dinero_infinito, "otros 5 toques lo desactivan")
	await _tocar(centro_et)
	await _tocar(centro_et)
	revisar(not Reglas.dinero_infinito, "pocos toques no hacen nada")

	if OS.get_environment("RAPIDO") != "":
		print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
		quit(fallos)
		return
	print("Partidas completas en cada dificultad (con niebla)")
	for dif in ["facil", "normal", "dificil"]:
		Config.dificultad = dif
		Config.niebla = true
		main.nuevo_mapa(100 + dif.length())
		await create_timer(1.2).timeout
		revisar(is_equal_approx(reglas.multiplicador_ingreso["rojo"], Datos.DIFICULTADES[dif]["ingreso"]), "%s: ingreso de la máquina x%.2f" % [dif, Datos.DIFICULTADES[dif]["ingreso"]])
		var turnos := 0
		for t in 25:
			if main.juego_terminado:
				break
			# El jugador avanza todo lo que puede hacia el enemigo y ataca si puede.
			for u in mapa.unidades_de("azul"):
				if not is_instance_valid(u) or main.juego_terminado:
					continue
				main.seleccionar(u)
				if not main.ataques_posibles.is_empty():
					var c: Vector2i = main.ataques_posibles.keys()[0]
					await main._mover_y_atacar(u, main.ataques_posibles[c], mapa.unidad_en(c))
				else:
					var destinos: Array = main.alcance["destinos"]
					var mejor: Vector2i = u.celda
					for d in destinos:
						if d.x > mejor.x and mapa.unidad_en(d) == null:
							mejor = d
					main.deseleccionar()
					if mejor != u.celda:
						await main.mover(u, mejor)
						main._cerrar_menu()
				main.deseleccionar()
			main.terminar_turno()
			while main.turno_ia or main.estado == main.Estado.MOVIENDO:
				await process_frame
			await create_timer(1.1).timeout
			turnos += 1
		print("    %s: %d turnos, azul %d unidades, rojo %d unidades, terminó: %s" % [dif, turnos,
			mapa.unidades_de("azul").size(), mapa.unidades_de("rojo").size(), main.juego_terminado])
		revisar(turnos >= 3, "%s: la partida corre sin errores" % dif)
		main.juego_terminado = false
		main.hud.cerrar_todo()
	Config.niebla = false
	Config.dificultad = "normal"

	print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
	quit(fallos)


func _tocar(pos_juego: Vector2) -> void:
	var pos: Vector2 = root.get_final_transform() * pos_juego
	for presionado in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = presionado
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev)
		await process_frame


func _arrastrar(desde: Vector2, hasta: Vector2) -> void:
	var t: Transform2D = root.get_final_transform()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = t * desde
	root.push_input(ev)
	await process_frame
	var pasos := 5
	for i in range(1, pasos + 1):
		var m := InputEventMouseMotion.new()
		m.position = t * desde.lerp(hasta, float(i) / pasos)
		m.relative = t.basis_xform((hasta - desde) / pasos)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m)
		await process_frame
	var fin := InputEventMouseButton.new()
	fin.button_index = MOUSE_BUTTON_LEFT
	fin.pressed = false
	fin.position = t * hasta
	root.push_input(fin)
	await process_frame

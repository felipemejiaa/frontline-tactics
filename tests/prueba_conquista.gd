extends SceneTree
## Prueba automática de la conquista del Centro Urbano desde la interfaz:
## la infantería puede ocupar o golpear; las demás unidades solo golpean.
## Ejecutar: godot --headless --path . --script res://tests/prueba_conquista.gd

var fallos := 0
var main: Node
var mapa: GameMap
var reglas: Reglas


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func preparar(lineas: Array) -> void:
	main._cerrar_menu()
	main.deseleccionar()
	mapa.niebla_activa = false
	mapa.cargar_desde_texto(lineas)
	reglas.iniciar(mapa)
	main.equipo_actual = "azul"
	main.juego_terminado = false
	main.hud.cerrar_todo()
	await process_frame


func textos_menu() -> Array:
	var t := []
	for h in main.caja_menu.get_children():
		t.append(h.text)
	return t


func esperar_libre() -> void:
	for i in 600:
		await process_frame
		if main.estado != main.Estado.MOVIENDO:
			return


func _initialize() -> void:
	Reglas.edad_inicial = 3
	Config.tutorial = false
	main = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	mapa = main.mapa
	reglas = main.reglas
	var centro := Vector2i(8, 0)

	print("Infantería junto al Centro Urbano enemigo vacío")
	await preparar(["H.......h", "F.......f", "........."])
	var inf := mapa.crear_unidad("infanteria", "azul", Vector2i(6, 0))
	main.tocar_celda(inf.celda)
	revisar(main.ataques_posibles.has(centro), "el Centro Urbano enemigo aparece como objetivo")
	revisar(centro in main.alcance["destinos"], "y también como casilla a la que se puede entrar")
	main.tocar_celda(centro)
	var t := " ".join(textos_menu())
	revisar(main.estado == main.Estado.MENU, "tocarlo abre un menú en vez de atacar de golpe")
	revisar("Ocupar y capturar" in t and "Golpear" in t and "Cancelar" in t, "el menú ofrece ocupar, golpear o cancelar: %s" % t)
	revisar(reglas.vida_centro["rojo"] == reglas.vida_centro_max("rojo"), "todavía no se le hizo daño")
	revisar(inf.celda == Vector2i(6, 0), "la unidad aún no se movió")

	print("Cancelar")
	main._cerrar_menu()
	revisar(main.estado == main.Estado.LIBRE and not inf.ya_se_movio, "cancelar deja todo como estaba")

	print("Ocupar y capturar")
	main.tocar_celda(inf.celda)
	main.tocar_celda(centro)
	main._accion_ocupar_centro(inf, centro)
	await esperar_libre()
	revisar(inf.celda == centro, "la infantería entró al Centro Urbano enemigo")
	revisar(reglas.vida_centro["rojo"] == reglas.vida_centro_max("rojo"), "sin golpearlo")
	revisar(main.estado == main.Estado.MENU and "Capturar" in " ".join(textos_menu()).replace("(", " "), "al llegar se ofrece capturar: %s" % " ".join(textos_menu()))
	main._accion_capturar()
	revisar(not reglas.terminada, "un turno no alcanza (el Centro necesita %d puntos)" % reglas.puntos_para_capturar(centro))
	var turnos := 1
	while not reglas.terminada and turnos < 8:
		inf.ya_ataco = false
		inf.ya_se_movio = false
		reglas.capturar(inf)
		turnos += 1
	revisar(reglas.terminada and turnos <= 6, "capturar el Centro Urbano gana la partida (en %d turnos)" % turnos)

	print("Golpear desde el menú")
	reglas.terminada = false
	await preparar(["H.......h", "F.......f", "........."])
	var inf2 := mapa.crear_unidad("infanteria", "azul", Vector2i(6, 0))
	main.tocar_celda(inf2.celda)
	main.tocar_celda(centro)
	main._accion_golpear_desde(inf2, main.ataques_posibles.get(centro, Vector2i(7, 0)) if main.ataques_posibles.has(centro) else Vector2i(7, 0), centro)
	await esperar_libre()
	revisar(reglas.vida_centro["rojo"] < reglas.vida_centro_max("rojo"), "golpear baja la vida del Centro (%d/%d)" % [reglas.vida_centro["rojo"], reglas.vida_centro_max("rojo")])
	revisar(inf2.ya_ataco, "la unidad gasta su turno")

	print("Un caballería solo puede golpear (sin menú)")
	await preparar(["H.......h", "F.......f", "........."])
	var caballeria := mapa.crear_unidad("caballeria", "azul", Vector2i(6, 0))
	main.tocar_celda(caballeria.celda)
	main.tocar_celda(centro)
	await esperar_libre()
	revisar(reglas.vida_centro["rojo"] < reglas.vida_centro_max("rojo"), "el caballería lo golpea directo (%d/%d)" % [reglas.vida_centro["rojo"], reglas.vida_centro_max("rojo")])

	print("Centro Urbano ocupado por un enemigo: no se puede ocupar")
	await preparar(["H.......h", "F.......f", "........."])
	mapa.crear_unidad("infanteria", "rojo", centro)
	var inf3 := mapa.crear_unidad("infanteria", "azul", Vector2i(6, 0))
	main.tocar_celda(inf3.celda)
	revisar(not main._puede_ocupar_centro(inf3, centro), "con un defensor encima no hay opción de ocupar")

	print("")
	print("TODO BIEN" if fallos == 0 else "HAY %d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)

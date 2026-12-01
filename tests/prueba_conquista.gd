extends SceneTree
## Prueba automática del asalto al Centro Urbano desde la interfaz (no se entra: se golpea
## desde afuera) y del movimiento sin esperar (se juega mientras otra unidad camina).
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
	revisar(not centro in main.alcance["destinos"], "pero no se puede entrar a él")
	main.tocar_celda(centro)
	await esperar_libre()
	revisar(inf.celda != centro and reglas.vida_centro["rojo"] < reglas.vida_centro_max("rojo"), "tocarlo lo golpea desde afuera (%d/%d)" % [reglas.vida_centro["rojo"], reglas.vida_centro_max("rojo")])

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

	print("Mover sin esperar: mientras una camina, se juega con otra")
	await preparar(["H.......h", "F.......f", "........."])
	main.paralelo_en_prueba = true
	var a := mapa.crear_unidad("infanteria", "azul", Vector2i(1, 1))
	var b := mapa.crear_unidad("infanteria", "azul", Vector2i(1, 2))
	var pasos_antes := Unidad.animar_pasos
	Unidad.animar_pasos = true
	main.tocar_celda(a.celda)
	main.tocar_celda(Vector2i(3, 1))
	await process_frame
	revisar(main.caminando.has(a) and main.estado == main.Estado.LIBRE, "la primera camina y el jugador queda libre")
	main.tocar_celda(b.celda)
	revisar(main.seleccionada == b, "se puede elegir otra unidad mientras tanto")
	main.deseleccionar()
	for i in 300:
		await process_frame
		if not main.caminando.has(a):
			break
	revisar(a.celda == Vector2i(3, 1) and a.ya_se_movio, "la primera llegó")
	main.paralelo_en_prueba = false
	Unidad.animar_pasos = pasos_antes

	print("Ficha del Centro Urbano")
	await preparar(["H.......h", "F.......f", "........."])
	main.tocar_celda(Vector2i(0, 0))
	var textos := []
	var barras := 0
	for h in main.caja_menu.get_children():
		if h is Button or h is Label:
			textos.append(h.text)
		elif h is HBoxContainer:
			barras += 1
	revisar(main.estado == main.Estado.MENU and barras >= 3, "tocar tu Centro abre su ficha con barras (%d)" % barras)
	revisar(" ".join(textos).contains("Milicia"), "la ficha habla de la Milicia")
	main._cerrar_menu()
	reglas.milicia_activa["azul"] = true
	reglas.creditos["azul"] = 1000
	main.abrir_centro(Vector2i(0, 0))
	var reclutar: Button = null
	for h in main.caja_menu.get_children():
		if h is Button and h.text.begins_with("Reclutar Milicia"):
			reclutar = h
	revisar(reclutar != null and not reclutar.disabled, "con la Milicia activa aparece el botón para reclutarla")
	reclutar.pressed.emit()
	revisar(reglas.cuantas_milicias("azul") == 1, "se recluta desde el Centro Urbano")
	main._cerrar_menu()
	main._menu_unidades()
	var en_tienda := false
	for h in main.caja_menu.get_children():
		if h is Button and h.text.begins_with("Milicia"):
			en_tienda = true
	revisar(not en_tienda, "la Milicia ya no sale en la Tienda")
	main._cerrar_menu()
	main.tocar_celda(centro)
	revisar(main.estado == main.Estado.MENU, "tocar el Centro enemigo también muestra su ficha")
	main._cerrar_menu()

	print("")
	print("TODO BIEN" if fallos == 0 else "HAY %d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)

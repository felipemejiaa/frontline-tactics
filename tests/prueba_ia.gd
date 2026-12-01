extends SceneTree
## Prueba automática de la IA.
## Ejecutar: godot --headless --path . --script res://tests/prueba_ia.gd

var fallos := 0
var ataques: Array = []


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	var mapa: GameMap = main.mapa
	var ia: IA = main.ia
	# Se guarda la distancia en el momento del ataque (después alguno puede quedar destruido).
	ia.ataque_elegido.connect(func(a, o): ataques.append([a, o, mapa.distancia(a.celda, o.celda)]))

	print("Acercamiento")
	var antes := {}
	for u in mapa.unidades_de("rojo"):
		antes[u] = _dist_al_azul_mas_cercano(mapa, u.celda)
	main.terminar_turno()
	while main.turno_ia:
		await process_frame
	var se_acercaron := 0
	for u in mapa.unidades_de("rojo"):
		var costo: int = u.datos()["costo_terreno"][mapa.terreno_en(u.celda)]
		revisar(costo >= 0, "%s rojo terminó en terreno válido %s" % [u.tipo, u.celda])
		if antes.has(u) and _dist_al_azul_mas_cercano(mapa, u.celda) < antes[u]:
			se_acercaron += 1
	revisar(se_acercaron >= 2, "las unidades rojas se acercaron al jugador (%d de 3)" % se_acercaron)
	revisar(mapa.unidades_de("rojo").size() == 4, "la IA compró una unidad con sus créditos")
	revisar(main.reglas.creditos["rojo"] < Reglas.CREDITOS_INICIALES + mapa.ingreso_de("rojo"), "la compra le costó créditos")
	revisar(main.equipo_actual == "azul", "el turno volvió al jugador")

	print("Compra justa")
	main.reglas.creditos["rojo"] = 99999
	var rojas_antes := mapa.unidades_de("rojo").size()
	var azules: Array[Unidad] = mapa.unidades_de("azul")
	while mapa.unidades_de("azul").size() >= rojas_antes:
		mapa.eliminar_unidad(mapa.unidades_de("azul")[0])
	ia._comprar_unidades()
	revisar(mapa.unidades_de("rojo").size() == rojas_antes, "con más unidades que el jugador, la IA no compra aunque tenga créditos")
	mapa.crear_unidad("infanteria", "azul", Vector2i(0, 9))
	mapa.crear_unidad("infanteria", "azul", Vector2i(1, 9))
	mapa.crear_unidad("infanteria", "azul", Vector2i(2, 9))
	var base_roja := mapa.buscar_edificio("cuartel", "rojo")
	if mapa.unidad_en(base_roja) != null:
		mapa.mover_registro(mapa.unidad_en(base_roja), Vector2i(15, 9))
	ia._comprar_unidades()
	revisar(mapa.unidades_de("rojo").size() == rojas_antes + 1, "con menos unidades que el jugador, sí compra")

	print("Ataque")
	# Poner una infantería azul justo al lado del caballería rojo: el caballería le gana, debe atacarla.
	var caballeria_rojo: Unidad = null
	for u in mapa.unidades_de("rojo"):
		if u.tipo == "caballeria":
			caballeria_rojo = u
	var celda_victima := Vector2i(-1, -1)
	for c in Hex.vecinos(caballeria_rojo.celda):
		if mapa.en_mapa(c) and mapa.unidad_en(c) == null and mapa.terreno_en(c) in ["llanura", "bosque"]:
			celda_victima = c
			break
	var victima := mapa.crear_unidad("infanteria", "azul", celda_victima)
	# que solo el caballería la tenga al alcance (si no, la catapulta o un dragón la pueden rematar antes)
	for otra in mapa.unidades_de("rojo"):
		if otra != caballeria_rojo and (mapa.distancia(otra.celda, celda_victima) <= 6 or otra.datos()["movimiento"] >= 5):
			mapa.eliminar_unidad(otra)
	for otra in mapa.unidades_de("azul"):   # y que no haya otro blanco más jugoso
		if otra != victima and not otra.datos().get("construccion", false):
			mapa.eliminar_unidad(otra)
	await process_frame
	ataques.clear()
	main.terminar_turno()
	while main.turno_ia:
		await process_frame
	var ataco_al_caballeria := false
	for par in ataques:
		if par[0] == caballeria_rojo and par[1] == victima:
			ataco_al_caballeria = true
			revisar(par[2] == 1, "atacó desde una casilla vecina")
	revisar(ataco_al_caballeria, "el caballería rojo eligió atacar a la infantería")

	print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
	quit(fallos)


func _dist_al_azul_mas_cercano(mapa: GameMap, celda: Vector2i) -> int:
	var mejor := 9999
	for u in mapa.unidades_de("azul"):
		mejor = mini(mejor, mapa.distancia(celda, u.celda))
	return mejor

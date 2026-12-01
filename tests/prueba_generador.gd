extends SceneTree
## Prueba automática del generador de mapas: genera muchos mapas y revisa que todos sirvan.
## Ejecutar: godot --headless --path . --script res://tests/prueba_generador.gd

const CUANTOS := 60
var fallos := 0


func revisar(condicion: bool, mensaje: String) -> void:
	if not condicion:
		print("  FALLA ", mensaje)
		fallos += 1


func _initialize() -> void:
	var distintos := {}
	var total_ciudades := 0
	for semilla in CUANTOS:
		var tamano: String = GeneradorMapa.TAMANOS.keys()[semilla % 3]
		var res := GeneradorMapa.new().generar(semilla, tamano)
		revisar(not res.is_empty(), "semilla %d: se generó" % semilla)
		if res.is_empty():
			continue
		var lineas: Array = res["lineas"]
		distintos["\n".join(lineas)] = true
		revisar(lineas.size() == GeneradorMapa.TAMANOS[tamano][1], "semilla %d: alto" % semilla)
		var mapa := GameMap.new()
		mapa.cargar_desde_texto(lineas)
		revisar(mapa.ancho == GeneradorMapa.TAMANOS[tamano][0], "semilla %d: ancho" % semilla)
		# De esquina a esquina: el azul abajo a la izquierda, el rojo arriba a la derecha.
		var cu_azul := mapa.buscar_edificio("centro", "azul")
		var cu_rojo := mapa.buscar_edificio("centro", "rojo")
		revisar(cu_azul.x < mapa.ancho / 3 and cu_azul.y > mapa.alto * 2 / 3, "semilla %d: el azul empieza abajo a la izquierda" % semilla)
		revisar(cu_rojo.x > mapa.ancho * 2 / 3 and cu_rojo.y < mapa.alto / 3, "semilla %d: el rojo arriba a la derecha" % semilla)
		revisar(mapa.espejo(cu_azul) == cu_rojo, "semilla %d: los Centros Urbanos son gemelos" % semilla)
		for equipo in ["azul", "rojo"]:
			revisar(mapa.buscar_edificio("centro", equipo).x >= 0, "semilla %d: cuartel %s" % [semilla, equipo])
			revisar(mapa.buscar_edificio("cuartel", equipo).x >= 0, "semilla %d: base %s" % [semilla, equipo])
		var ciudades := mapa.edificios_de("neutral").size()
		total_ciudades += ciudades
		revisar(ciudades >= 6, "semilla %d: al menos 6 ciudades (hay %d)" % [semilla, ciudades])

		# Simetría girada: cada casilla y su gemela tienen el mismo terreno (y vecinos gemelos).
		for y in mapa.alto:
			for x in mapa.ancho:
				var c := Vector2i(x, y)
				var e := mapa.espejo(c)
				if not mapa.en_mapa(e):
					revisar(mapa.terreno_en(c) == "montana", "semilla %d: casilla sin pareja (%d,%d) es montaña" % [semilla, x, y])
					continue
				if mapa.terreno_en(c) != mapa.terreno_en(e):
					revisar(false, "semilla %d: no es simétrico en (%d,%d)" % [semilla, x, y])
				for v in Hex.vecinos(c):
					if mapa.en_mapa(v) and mapa.en_mapa(mapa.espejo(v)) and Hex.distancia(mapa.espejo(v), e) != 1:
						revisar(false, "semilla %d: los vecinos no se corresponden en (%d,%d)" % [semilla, x, y])

		# Unidades: 3 por bando, en terreno válido y sin repetir casilla
		var unidades: Array = res["unidades"]
		revisar(unidades.size() == 6, "semilla %d: 6 unidades" % semilla)
		var usadas := {}
		for u in unidades:
			var costo: int = Datos.UNIDADES[u["tipo"]]["costo_terreno"][mapa.terreno_en(u["celda"])]
			revisar(costo >= 0, "semilla %d: %s en terreno válido" % [semilla, u["tipo"]])
			revisar(not usadas.has(u["celda"]), "semilla %d: casilla repetida" % semilla)
			revisar(mapa.dueno_en(u["celda"]) == "", "semilla %d: unidad encima de un edificio" % semilla)
			usadas[u["celda"]] = true

		# Un caballería puede llegar desde la base azul hasta el cuartel rojo
		revisar(_caballeria_llega(mapa, mapa.buscar_edificio("cuartel", "azul"), mapa.buscar_edificio("centro", "rojo")),
			"semilla %d: hay camino al cuartel rojo" % semilla)
		mapa.free()

	print("Mapas distintos: %d de %d   ciudades promedio: %.1f" % [distintos.size(), CUANTOS, float(total_ciudades) / CUANTOS])
	revisar(distintos.size() == CUANTOS, "todos los mapas son distintos")
	var a := GeneradorMapa.new().generar(1234)
	var b := GeneradorMapa.new().generar(1234)
	revisar(a["lineas"] == b["lineas"], "la misma semilla da el mismo mapa")

	print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
	quit(fallos)


func _caballeria_llega(mapa: GameMap, desde: Vector2i, hasta: Vector2i) -> bool:
	var costos: Dictionary = Datos.UNIDADES["caballeria"]["costo_terreno"]
	var vistas := {desde: true}
	var cola: Array[Vector2i] = [desde]
	while not cola.is_empty():
		var c: Vector2i = cola.pop_front()
		if c == hasta:
			return true
		for v in Hex.vecinos(c):
			if mapa.en_mapa(v) and not vistas.has(v) and costos[mapa.terreno_en(v)] >= 0:
				vistas[v] = true
				cola.append(v)
	return false

extends SceneTree
## Prueba automática del guardado de partida: se guarda al empezar el turno, "Continuar" deja
## todo igual, el archivo se borra al terminar y un archivo dañado no rompe nada.
## Ejecutar: godot --headless --path . --script res://tests/prueba_guardado.gd

var fallos := 0


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func nueva_partida(continuar := false) -> Node:
	Config.tutorial = false
	Config.continuar = continuar
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 3:
		await process_frame
	return m


func foto(m: Node) -> Dictionary:
	var unidades := []
	for u in m.mapa.unidades.values():
		unidades.append("%s|%s|%d|%d|%d|%d" % [u.tipo, u.equipo, u.celda.x, u.celda.y, u.vida, u.rango])
	unidades.sort()
	var duenos := []
	for c in m.mapa.duenos:
		duenos.append("%d,%d:%s" % [c.x, c.y, m.mapa.duenos[c]])
	duenos.sort()
	return {"unidades": unidades, "duenos": duenos, "creditos": m.reglas.creditos.duplicate(),
		"vida_centro": m.reglas.vida_centro.duplicate(), "turno": m.numero_turno,
		"usos": m.reglas.usos_habilidad.duplicate(true), "captura": m.reglas._captura.duplicate(),
		"semilla": m.semilla, "estadisticas": m.reglas.estadisticas.duplicate(true)}


func _initialize() -> void:
	Guardado.borrar()

	print("Empezar una partida la guarda")
	var m: Node = await nueva_partida()
	revisar(Guardado.existe(), "al generar el mapa ya hay partida guardada")
	revisar(Guardado.resumen().begins_with("Turno 1"), "el resumen dice: %s" % Guardado.resumen())

	print("Cambiar cosas y guardar")
	m.nuevo_mapa(424242)
	var r: Reglas = m.reglas
	var mapa: GameMap = m.mapa
	r.creditos["azul"] = 1234
	r.creditos["rojo"] = 777
	r.vida_centro["rojo"] = 18
	r.usos_habilidad["azul"]["bombardeo"] = 2
	r.estadisticas["azul"]["destruidas"] = 3
	m.numero_turno = 7
	var ciudad := Vector2i(-1, -1)
	for c in mapa.duenos:
		if mapa.duenos[c] == "neutral":
			ciudad = c
			break
	revisar(mapa.en_mapa(ciudad), "hay una ciudad neutral para probar")
	var vecina := Vector2i(-1, -1)
	for c in mapa.duenos:
		if mapa.duenos[c] == "neutral" and c != ciudad:
			vecina = c
			break
	mapa.cambiar_dueno(vecina, "azul")
	var herida: Unidad = mapa.unidades_de("rojo")[0]
	herida.vida = 4
	herida.rango = 2
	var capturadora := mapa.crear_unidad("infanteria", "azul", ciudad)
	capturadora.vida = 5
	r.capturar(capturadora)
	m._autoguardar()
	var antes := foto(m)
	revisar(antes["captura"].size() == 1, "hay una captura a medias")
	m.queue_free()
	await process_frame

	print("Continuar deja todo igual")
	var m2: Node = await nueva_partida(true)
	var despues := foto(m2)
	revisar(despues["semilla"] == 424242, "mismo mapa (semilla)")
	revisar(despues["turno"] == 7, "mismo turno (%d)" % despues["turno"])
	revisar(despues["creditos"] == antes["creditos"], "mismo dinero: %s" % str(despues["creditos"]))
	revisar(despues["vida_centro"] == antes["vida_centro"], "misma vida de los Centros Urbanos")
	revisar(despues["unidades"] == antes["unidades"], "mismas unidades, posiciones, vida y rango (%d)" % despues["unidades"].size())
	revisar(despues["duenos"] == antes["duenos"], "mismos dueños de edificios")
	revisar(despues["usos"] == antes["usos"], "mismo precio de habilidades")
	revisar(despues["estadisticas"] == antes["estadisticas"], "mismas estadísticas")
	revisar(despues["captura"] == antes["captura"], "misma captura a medias")
	revisar(m2.mapa.progreso_captura.has(ciudad), "la barra de captura se vuelve a ver")
	revisar(m2.equipo_actual == "azul" and not m2.juego_terminado and not m2.turno_ia, "te toca a ti")
	revisar(m2.mapa.unidad_en(ciudad) != null and not m2.mapa.unidad_en(ciudad).ya_se_movio, "las unidades están listas para moverse")
	revisar(not Config.continuar, "la bandera de continuar se apaga")

	print("Truco del dinero infinito no se guarda")
	Reglas.dinero_infinito = true
	m2.reglas.aplicar_dinero_infinito()
	var d := Guardado.capturar(m2)
	revisar(int(d["creditos"]["azul"]) == 1234, "se guarda el dinero real (%d), no el infinito" % int(d["creditos"]["azul"]))
	Reglas.dinero_infinito = false
	m2.reglas.aplicar_dinero_infinito()

	print("Al terminar la partida se borra")
	m2.terminar_partida("azul")
	revisar(not Guardado.existe(), "ya no hay nada que continuar")
	m2.queue_free()
	await process_frame

	print("Archivo dañado")
	var f := FileAccess.open(Guardado.ARCHIVO, FileAccess.WRITE)
	f.store_string("esto no es json {{{")
	f.close()
	revisar(Guardado.leer().is_empty() and Guardado.resumen() == "", "se ignora")
	var m3: Node = await nueva_partida(true)
	revisar(m3.mapa.unidades.size() > 0 and m3.numero_turno == 1, "Continuar con archivo dañado empieza una partida nueva")
	m3.queue_free()
	await process_frame
	f = FileAccess.open(Guardado.ARCHIVO, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 99}))
	f.close()
	revisar(Guardado.leer().is_empty(), "una versión desconocida se ignora")

	print("Botón Continuar en el menú principal")
	Guardado.borrar()
	var menu: Node = load("res://scenes/menu_principal.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	revisar(menu.find_child("BotonContinuar", true, false) == null, "sin partida guardada no aparece")
	menu.queue_free()
	await process_frame
	var m4: Node = await nueva_partida()
	m4.queue_free()
	await process_frame
	menu = load("res://scenes/menu_principal.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var boton: Button = menu.find_child("BotonContinuar", true, false)
	revisar(boton != null and "Turno 1" in boton.text, "con partida guardada aparece: %s" % (boton.text if boton else ""))
	Guardado.borrar()

	print("")
	print("TODO BIEN" if fallos == 0 else "HAY %d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)

extends SceneTree
## Prueba de las edades del Centro Urbano, sus unidades y sus habilidades.
## Ejecutar: godot --headless --path . --script res://tests/prueba_edades.gd

var fallos := 0
var mapa: GameMap
var reglas: Reglas


func revisar(condicion: bool, mensaje: String) -> void:
	print("  OK   " if condicion else "  FALLA ", mensaje)
	if not condicion:
		fallos += 1


func preparar(lineas: Array) -> void:
	mapa.niebla_activa = false
	mapa.cargar_desde_texto(lineas)
	reglas.iniciar(mapa)
	await process_frame


func _initialize() -> void:
	Reglas.edad_inicial = 1
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	mapa = main.mapa
	reglas = main.reglas

	print("Cada edad tiene 4 habilidades propias + 2 comunes")
	for e in [1, 2, 3]:
		var propias := 0
		var comunes := 0
		for n in Datos.habilidades_de_edad(e):
			var h: Dictionary = Datos.HABILIDADES[n]
			if h["edad"] == 0:
				comunes += 1
			elif not h.get("solo_niebla", false):
				propias += 1
		revisar(propias == 4 and comunes == 2, "edad %d: %d propias y %d comunes" % [e, propias, comunes])
	revisar(not ("bombardeo" in Datos.habilidades_de_edad(1)) and not ("nuclear" in Datos.habilidades_de_edad(2)), "bombardeo y bomba nuclear no están antes de la Edad III")
	revisar("bombardeo" in Datos.habilidades_de_edad(3) and "nuclear" in Datos.habilidades_de_edad(3), "bombardeo y bomba nuclear sí en la Edad III")

	print("Unidades por edad")
	await preparar(["H.......h", "F.......f", "........."])
	reglas.creditos["azul"] = 30000
	revisar(reglas.edad["azul"] == 1, "se empieza en la Edad I")
	revisar(reglas.motivo_no_compra("artilleria", "azul") != "" and reglas.motivo_no_compra("helicoptero", "azul") != "", "catapulta y dragón bloqueados en la Edad I")
	revisar(reglas.motivo_no_compra("infanteria", "azul") == "", "el caballero se puede comprar")
	revisar(not reglas.puede_pagar_habilidad("bombardeo", "azul") and not reglas.puede_pagar_habilidad("nuclear", "azul"), "sin bombardeo ni bomba en la Edad I")
	revisar(not reglas.usar_bombardeo("azul", Vector2i(5, 1)), "usar bombardeo en la Edad I falla")

	print("Subir de edad")
	reglas.creditos["azul"] = 1000
	revisar(reglas.motivo_no_mejora("azul") == "Sin créditos" and not reglas.mejorar_centro("azul"), "sin dinero no se sube")
	reglas.creditos["azul"] = 20000
	revisar(reglas.mejorar_centro("azul") and reglas.edad["azul"] == 2, "sube a la Edad II")
	revisar(reglas.creditos["azul"] == 20000 - Datos.COSTO_EDAD[2], "cuesta $%d" % Datos.COSTO_EDAD[2])
	revisar(reglas.motivo_no_compra("artilleria", "azul") == "", "la catapulta se desbloquea en la Edad II")
	revisar(reglas.motivo_no_compra("helicoptero", "azul") == "", "el dragón se desbloquea en la Edad II")
	revisar(reglas.edad["rojo"] == 1, "el otro equipo no cambia")

	print("Edad II: Fuego de asedio, Bendición, Ascenso, Parálisis")
	var mia := mapa.crear_unidad("infanteria", "azul", Vector2i(2, 2))
	var mia2 := mapa.crear_unidad("tanque", "azul", Vector2i(3, 2))
	var enemigo := mapa.crear_unidad("tanque", "rojo", Vector2i(6, 2))
	reglas.creditos["azul"] = 30000
	revisar(not reglas.usar_muralla("azul", mia), "la muralla (Edad I) no se puede en la Edad II")
	revisar(reglas.usar_asedio("azul", enemigo) and enemigo.vida == 5, "asedio: 5 de daño")
	revisar(reglas.usar_asedio("azul", enemigo) and enemigo.vida == 1, "asedio nunca destruye")
	mia.vida = 5
	mia2.vida = 9
	revisar(reglas.usar_bendicion("azul") and mia.vida == 7 and mia2.vida == 10, "bendición: +2 a todas (sin pasar del máximo)")
	revisar(reglas.usar_ascenso("azul", mia) and mia.rango == 1, "ascenso: +1 de rango")
	mia.rango = Unidad.MAX_RANGO
	revisar(not reglas.usar_ascenso("azul", mia), "no se asciende más allá del máximo")
	var antes: int = reglas.creditos["azul"]
	revisar(reglas.usar_paralisis("azul", enemigo) and enemigo.paralizada, "parálisis marca al enemigo")
	enemigo.reiniciar_turno()
	reglas.al_empezar_turno("rojo")
	revisar(enemigo.ya_se_movio and enemigo.ya_ataco and not enemigo.paralizada, "el enemigo pierde su turno y la parálisis se acaba")
	enemigo.reiniciar_turno()
	reglas.al_empezar_turno("rojo")
	revisar(not enemigo.ya_se_movio, "el turno siguiente ya actúa")
	revisar(reglas.creditos["azul"] < antes, "las habilidades cuestan")

	print("Edad I: Lluvia de flechas, Muralla, Grito de guerra, Segundo aliento")
	reglas.edad["azul"] = 1
	reglas.creditos["azul"] = 30000
	var e1 := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 1))
	e1.vida = 2
	var e2 := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 2))
	revisar(reglas.usar_bombardeo("azul", Vector2i(5, 2), "flechas"), "lluvia de flechas")
	revisar(e1.vida == 1 and e2.vida == 8, "flechas: 2 de daño, no destruye")
	mia.rango = 0
	e2.vida = 10
	var d0 := reglas.calcular_dano(mia, e2)
	revisar(reglas.usar_grito("azul"), "grito de guerra")
	revisar(reglas.calcular_dano(mia, e2) > d0, "pega más (%d → %d)" % [d0, reglas.calcular_dano(mia, e2)])
	reglas.al_empezar_turno("azul")
	revisar(reglas.calcular_dano(mia, e2) == d0, "el grito se acaba al próximo turno")
	var def0 := reglas.nivel_defensa(mia, mia.celda)
	revisar(reglas.usar_muralla("azul", mia) and reglas.nivel_defensa(mia, mia.celda) == def0 + 3, "muralla: +3 de defensa")
	reglas.al_empezar_turno("azul")
	revisar(reglas.nivel_defensa(mia, mia.celda) == def0, "la muralla se acaba al próximo turno")
	revisar(not reglas.usar_aliento("azul", mia), "segundo aliento pide una unidad que ya actuó")
	mia.ya_se_movio = true
	mia.ya_ataco = true
	revisar(reglas.usar_aliento("azul", mia) and not mia.ya_se_movio and not mia.ya_ataco, "segundo aliento devuelve la acción")

	print("Edad III: Blindaje, Paracaidistas, Bombardeo, Bomba nuclear")
	reglas.edad["azul"] = 3
	reglas.creditos["azul"] = 40000
	revisar(reglas.usar_blindaje("azul") and mia.bono_def == 2 and mia2.bono_def == 2, "blindaje: +2 de defensa a todos")
	var pob := reglas.poblacion("azul")
	var nuevos := reglas.usar_paracaidistas("azul")
	revisar(nuevos.size() == 2 and reglas.poblacion("azul") == pob + 2, "paracaidistas: 2 soldados gratis")
	revisar(reglas.usar_bombardeo("azul", Vector2i(5, 2)), "bombardeo disponible")
	revisar(reglas.usar_nuclear("azul", Vector2i(7, 0)), "bomba nuclear disponible")
	revisar(reglas.motivo_no_compra("helicoptero", "azul") == "", "dragón desbloqueado")

	print("Economía y niveles de unidad")
	revisar(Reglas.CREDITOS_INICIALES == 1000 and Datos.INGRESO_POR_EDIFICIO == 200, "menos dinero inicial e ingreso por edificio")
	revisar(Datos.COSTO_EDAD[2] >= 6000 and Datos.COSTO_EDAD[3] >= 14000, "las mejoras son caras")
	reglas.edad["azul"] = 1
	reglas.edad["rojo"] = 1
	var p1 := reglas.precio_de("infanteria", "azul")
	reglas.edad["azul"] = 3
	revisar(reglas.precio_de("infanteria", "azul") > p1 * 2 - 100, "una unidad de la Edad III cuesta el doble")
	revisar(Datos.nombre_unidad("helicoptero", 2) == "Dragón" and Datos.nombre_unidad("helicoptero", 3) == "Helicóptero", "la unidad voladora es Dragón y luego Helicóptero")
	reglas.edad["azul"] = 1
	var viejo := mapa.crear_unidad("infanteria", "azul", Vector2i(2, 1))
	var medio := mapa.crear_unidad("infanteria", "azul", Vector2i(3, 1))
	var nuevo := mapa.crear_unidad("infanteria", "azul", Vector2i(4, 1))
	viejo.edad = 1
	medio.edad = 2
	nuevo.edad = 3
	var rival1 := mapa.crear_unidad("infanteria", "rojo", Vector2i(2, 0))
	var rival2 := mapa.crear_unidad("infanteria", "rojo", Vector2i(3, 0))
	var rival3 := mapa.crear_unidad("infanteria", "rojo", Vector2i(4, 0))
	var rojo_viejo := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 0))
	rival1.edad = 1
	rival2.edad = 2
	rival3.edad = 3
	var d_vv := reglas._dano(viejo, 10, Vector2i(7, 2), rojo_viejo, Vector2i(8, 2))
	var d_mv := reglas._dano(medio, 10, Vector2i(7, 2), rojo_viejo, Vector2i(8, 2))
	var d_nv := reglas._dano(nuevo, 10, Vector2i(7, 2), rojo_viejo, Vector2i(8, 2))
	revisar(d_vv < d_mv and d_mv < d_nv, "más edad pega más (%d, %d, %d)" % [d_vv, d_mv, d_nv])
	var r_v := reglas._dano(rojo_viejo, 10, Vector2i(7, 2), viejo, Vector2i(8, 2))
	var r_m := reglas._dano(rojo_viejo, 10, Vector2i(7, 2), medio, Vector2i(8, 2))
	var r_n := reglas._dano(rojo_viejo, 10, Vector2i(7, 2), nuevo, Vector2i(8, 2))
	revisar(r_v > r_m and r_m > r_n, "más edad recibe menos (%d, %d, %d)" % [r_v, r_m, r_n])
	revisar(d_nv >= 3 * r_n, "un soldado Industrial vence con mucha ventaja a uno Medieval")

	print("Aspecto por edad")
	var tex1: Texture2D = Arte.deco_de("cuartel", Vector2i(0, 0), "azul", 1)
	var tex2: Texture2D = Arte.deco_de("cuartel", Vector2i(0, 0), "azul", 2)
	var tex3: Texture2D = Arte.deco_de("cuartel", Vector2i(0, 0), "rojo", 3)
	revisar(tex1 != tex2 and tex2 != tex3 and tex3 != null, "el Centro Urbano cambia de dibujo en cada edad")
	revisar(Arte.cuadros("tanque", "azul", "idle", false, 3)[0] != Arte.cuadros("tanque", "azul", "idle", false, 1)[0], "el tanque de la Edad III no se ve como la caballería")
	revisar(Arte.cuadros("helicoptero", "rojo", "walk", true, 3).size() == 6, "el helicóptero tiene animación de caminar de espaldas")
	for tipo in Datos.UNIDADES:
		for e in [1, 2, 3]:
			for a in Arte.ANIMACIONES:
				if Arte.cuadros(tipo, "azul", a, false, e).is_empty():
					revisar(false, "falta animación %s de %s edad %d" % [a, tipo, e])

	print("Guardar la edad")
	reglas.edad["azul"] = 2
	var f := FileAccess.open("user://prueba_edad.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"edad": reglas.edad}))
	f.close()
	var leido: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://prueba_edad.json"))
	revisar(int(leido["edad"]["azul"]) == 2, "la edad cabe en el archivo")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://prueba_edad.json"))

	print("Tope de población, artillería obsoleta y descuento")
	reglas.edad["azul"] = 1
	revisar(reglas.limite_poblacion("azul") <= Datos.TOPE_POBLACION[0], "Edad I: tope de población %d" % Datos.TOPE_POBLACION[0])
	reglas.edad["azul"] = 3
	revisar(reglas.motivo_no_compra("artilleria", "azul") == "Obsoleta", "la catapulta es obsoleta en la Edad III")
	reglas.edad["azul"] = 1
	reglas.edad["rojo"] = 2
	var c_normal: int = Datos.COSTO_EDAD[2]
	revisar(reglas.costo_mejora("azul") < c_normal, "si el rival va adelante la mejora sale más barata (%d < %d)" % [reglas.costo_mejora("azul"), c_normal])
	reglas.edad["rojo"] = 1

	print("Cámara")
	main.nuevo_mapa(3)
	await create_timer(0.5).timeout
	main.cambiar_zoom(0.01)
	revisar(main.camara.zoom.x <= 0.26, "se puede alejar mucho (zoom %.2f)" % main.camara.zoom.x)
	main.cambiar_zoom(100.0)
	main.camara.position = main._limitar_camara(Vector2(0, -999))
	var arriba: float = main.camara.position.y - 135.0 / main.camara.zoom.x + main.alto_barra / main.camara.zoom.x
	revisar(arriba <= 0.0, "la primera fila queda libre de la barra (%.1f)" % arriba)

	print("Borrar partida")
	var g := FileAccess.open(Guardado.ARCHIVO, FileAccess.WRITE)
	g.store_string(JSON.stringify({"version": Guardado.VERSION, "semilla": 1, "dificultad": "normal", "turno": 4,
		"creditos": {"azul": 1, "rojo": 1}, "unidades": [], "duenos": []}))
	g.close()
	var menu: Node = load("res://scenes/menu_principal.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var b: Button = menu.find_child("BotonBorrarPartida", true, false)
	revisar(b != null and menu.find_child("BotonContinuar", true, false) != null, "con partida guardada aparecen Continuar y Borrar")
	b.pressed.emit()
	revisar(Guardado.existe() and "Seguro" in b.text, "el primer toque pide confirmar")
	b.pressed.emit()
	await process_frame
	revisar(not Guardado.existe(), "el segundo toque borra el guardado")
	revisar(menu.find_child("BotonContinuar", true, false) == null or menu.find_child("BotonContinuar", true, false).is_queued_for_deletion(), "y quita Continuar")

	print("\n%s" % ("TODO BIEN" if fallos == 0 else "%d FALLAS" % fallos))
	quit(fallos)

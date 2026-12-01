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

	print("Cada edad tiene 2 habilidades propias + 2 comunes")
	for e in [1, 2, 3]:
		var propias := 0
		var comunes := 0
		for n in Datos.habilidades_de_edad(e):
			var h: Dictionary = Datos.HABILIDADES[n]
			if h["edad"] == 0:
				comunes += 1
			elif not h.get("solo_niebla", false):
				propias += 1
		revisar(propias == 2 and comunes == 2, "edad %d: %d propias y %d comunes" % [e, propias, comunes])
	revisar(not ("meteoros" in Datos.habilidades_de_edad(1)) and not ("cataclismo" in Datos.habilidades_de_edad(2)), "meteoros no en la Edad I, cataclismo no en la II")
	revisar("meteoros" in Datos.habilidades_de_edad(2) and "rayo" in Datos.habilidades_de_edad(3) and "cataclismo" in Datos.habilidades_de_edad(3), "meteoros en la II; rayo y cataclismo en la III")

	print("Unidades por edad")
	await preparar(["H.......h", "F.......f", "........."])
	reglas.creditos["azul"] = 30000
	revisar(reglas.edad["azul"] == 1, "se empieza en la Edad I")
	revisar(reglas.motivo_no_compra("catapulta", "azul") != "" and reglas.motivo_no_compra("dragon", "azul") == "", "catapulta bloqueada en la Edad I; el Dragón joven sí se compra")
	revisar(reglas.motivo_no_compra("infanteria", "azul") == "", "el caballero se puede comprar")
	revisar(not reglas.puede_pagar_habilidad("meteoros", "azul") and not reglas.puede_pagar_habilidad("cataclismo", "azul"), "sin lluvia de meteoros ni bomba en la Edad I")
	revisar(not reglas.usar_meteoros("azul", Vector2i(5, 1)), "usar lluvia de meteoros en la Edad I falla")

	print("Subir de edad")
	reglas.creditos["azul"] = 1000
	revisar(reglas.motivo_no_mejora("azul") == "Sin oro" and not reglas.mejorar_centro("azul"), "sin dinero no se sube")
	reglas.creditos["azul"] = 20000
	revisar(reglas.mejorar_centro("azul") and reglas.edad["azul"] == 2, "sube a la Edad II")
	revisar(reglas.creditos["azul"] == 20000 - Datos.COSTO_EDAD[2], "cuesta $%d" % Datos.COSTO_EDAD[2])
	revisar(reglas.motivo_no_compra("catapulta", "azul") == "", "la catapulta se desbloquea en la Edad II")
	revisar(reglas.motivo_no_compra("dragon", "azul") == "", "el hipogrifo se desbloquea en la Edad II")
	revisar(reglas.edad["rojo"] == 1, "el otro equipo no cambia")

	print("Edad II: Fuego de asedio y Lluvia de meteoros")
	var mia := mapa.crear_unidad("infanteria", "azul", Vector2i(2, 2))
	var mia2 := mapa.crear_unidad("caballeria", "azul", Vector2i(3, 2))
	var enemigo := mapa.crear_unidad("caballeria", "rojo", Vector2i(6, 2))
	reglas.creditos["azul"] = 30000
	revisar(not reglas.puede_pagar_habilidad("flechas", "azul"), "las flechas (Edad I) no se pueden en la Edad II")
	var vmax: int = enemigo.datos()["vida_max"]
	var defensa: float = 1.0 - (reglas.nivel_defensa(enemigo, enemigo.celda) + enemigo.datos()["defensa"]) * Datos.DEFENSA_POR_PUNTO
	var esperado := maxi(1, int(round(vmax * 0.4 * defensa)))
	revisar(reglas.usar_asedio("azul", enemigo) and enemigo.vida == vmax - esperado, "asedio: 40 %% de la vida máxima menos su defensa (-%d)" % esperado)
	revisar(enemigo.ardiendo > 0, "el asedio deja ardiendo")
	enemigo.vida = 2
	revisar(reglas.usar_asedio("azul", enemigo) and enemigo.vida == 1, "asedio nunca destruye")
	revisar(not reglas.puede_pagar_habilidad("asedio", "azul") and reglas.usos_restantes_turno("asedio", "azul") == 0, "asedio: máximo 2 por turno")
	reglas.al_empezar_turno("azul")
	revisar(reglas.usos_restantes_turno("asedio", "azul") == 2, "al otro turno se puede de nuevo")
	var volador := mapa.crear_unidad("dragon", "rojo", Vector2i(7, 1))
	revisar(not reglas.usar_asedio("azul", volador), "el Fuego de asedio no le llega a lo que vuela")
	var dragon_m := reglas.dano_habilidad("meteoros", volador)
	var tierra_m: int = maxi(1, int(round(volador.datos()["vida_max"] * 0.3 * (1.0 - volador.datos()["defensa"] * Datos.DEFENSA_POR_PUNTO))))
	revisar(dragon_m < tierra_m, "los meteoros le hacen la mitad a lo que vuela (%d contra %d)" % [dragon_m, tierra_m])
	mapa.eliminar_unidad(volador)
	revisar(reglas.puede_pagar_habilidad("meteoros", "azul") and not reglas.puede_pagar_habilidad("rayo", "azul"),
		"los meteoros son de la Edad II y el rayo no")
	var antes: int = reglas.creditos["azul"]
	revisar(reglas.usar_asedio("azul", mia2) == false, "no se puede asediar una unidad propia")
	revisar(reglas.creditos["azul"] == antes, "no cobra si falla")
	enemigo.vida = 10
	revisar(reglas.usar_asedio("azul", enemigo), "asedio otra vez")
	revisar(reglas.creditos["azul"] < antes, "las habilidades cuestan")

	print("Edad I: Lluvia de flechas, Grito de guerra")
	reglas.edad["azul"] = 1
	reglas.creditos["azul"] = 30000
	var e1 := mapa.crear_unidad("infanteria", "rojo", Vector2i(5, 1))
	e1.vida = 2
	var e2 := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 2))
	revisar(reglas.usar_meteoros("azul", Vector2i(5, 2), "flechas"), "lluvia de flechas")
	revisar(e1.vida == 1, "las flechas no destruyen")
	var caballero := mapa.crear_unidad("infanteria", "rojo", Vector2i(7, 2))
	caballero.edad = 2   # tiene Escudo
	var sin_escudo := reglas.dano_habilidad("flechas", e2)
	revisar(e2.vida == e2.datos()["vida_max"] - sin_escudo, "flechas: 20 %% menos la defensa (-%d)" % sin_escudo)
	var con_escudo := reglas.dano_habilidad("flechas", caballero)
	revisar(caballero.tiene("escudo") and con_escudo < sin_escudo, "el Escudo para la mitad (%d)" % con_escudo)
	mapa.eliminar_unidad(caballero)
	revisar(Datos.ficha("arquero", 3)["habilidades"].has("cupula"), "el mago se cubre con su Cúpula mágica")
	mia.rango = 0
	e2.vida = 10
	var d0 := reglas.calcular_dano(mia, e2)
	revisar(reglas.usar_grito("azul"), "grito de guerra")
	revisar(reglas.calcular_dano(mia, e2) > d0, "pega más (%d → %d)" % [d0, reglas.calcular_dano(mia, e2)])
	revisar(not reglas.usar_grito("azul"), "el grito: una vez por turno")
	reglas.al_empezar_turno("azul")
	revisar(reglas.calcular_dano(mia, e2) == d0, "el grito se acaba al próximo turno")

	print("Edad III: Rayo celestial y Cataclismo")
	reglas.edad["azul"] = 3
	reglas.creditos["azul"] = 40000
	revisar(not reglas.usar_meteoros("azul", Vector2i(5, 2)), "los meteoros ya no están en la Edad III")
	var victima := mapa.crear_unidad("caballeria", "rojo", Vector2i(8, 3))
	var vmax_v: int = victima.datos()["vida_max"]
	revisar(reglas.usar_rayo("azul", victima) and victima.vida == vmax_v - int(round(vmax_v * 0.75)), "rayo: 75 %% sin importar la defensa")
	revisar(reglas.usar_rayo("azul", victima) and mapa.unidad_en(Vector2i(8, 3)) == null, "el rayo sí destruye")
	var centro_vida: int = reglas.vida_centro["rojo"]
	revisar(reglas.usar_cataclismo("azul", Vector2i(7, 0)), "cataclismo disponible")
	revisar(reglas.vida_centro["rojo"] < centro_vida and reglas.vida_centro["rojo"] >= centro_vida - reglas.vida_centro_max("rojo") / 2,
		"el Cataclismo le pega al Centro Urbano (hasta la mitad): %d → %d" % [centro_vida, reglas.vida_centro["rojo"]])
	revisar(not reglas.usar_cataclismo("azul", Vector2i(7, 0)), "un Cataclismo por turno")
	revisar(reglas.motivo_no_compra("dragon", "azul") == "", "dragón desbloqueado")

	print("Estados: electrocutado, envenenado y escudo de madera")
	var e3 := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 1))
	e3.edad = 3
	reglas.al_empezar_turno("azul")
	reglas.creditos["azul"] = 40000
	revisar(reglas.usar_rayo("azul", e3) and e3.electrocutado, "el Rayo deja electrocutado")
	var pegador := mapa.crear_unidad("infanteria", "azul", Vector2i(5, 1))
	pegador.edad = 1
	revisar(reglas.estimar(pegador, e3, pegador.celda)["contra"] == 0, "electrocutado no contraataca")
	e3.reiniciar_turno()
	reglas.al_empezar_turno("rojo")
	revisar(not e3.electrocutado and e3.movimiento() == e3.datos()["movimiento"] - Datos.MOV_ELECTROCUTADO, "en su turno se le pasa, pero se mueve 2 menos")
	e3.vida = 2
	reglas.envenenar(e3)
	reglas.al_empezar_turno("rojo")
	revisar(e3.vida == 1 and e3.envenenado == Datos.TURNOS_VENENO - 1, "el veneno quita 1 por turno")
	reglas.al_empezar_turno("rojo")
	revisar(mapa.unidad_en(Vector2i(6, 1)) == null, "el veneno sí puede matar")
	var vik := mapa.crear_unidad("infanteria", "rojo", Vector2i(6, 1))
	vik.edad = 1
	var jinete_r := mapa.crear_unidad("caballeria", "rojo", Vector2i(7, 1))
	revisar(vik.tiene("escudo_madera") and reglas.se_cubre(vik) and reglas.factor_cubierto(vik) == 0.75, "el vikingo para 25 % con su escudo de madera")
	mapa.eliminar_unidad(vik)
	mapa.eliminar_unidad(jinete_r)
	mapa.eliminar_unidad(pegador)

	print("Economía y niveles de unidad")
	revisar(Reglas.CREDITOS_INICIALES == 1000 and Datos.INGRESO_POR_EDIFICIO == 200, "menos dinero inicial e ingreso por edificio")
	revisar(Datos.COSTO_EDAD[2] >= 6000 and Datos.COSTO_EDAD[3] >= 14000, "las mejoras son caras")
	reglas.edad["azul"] = 1
	reglas.edad["rojo"] = 1
	var p1 := reglas.precio_de("infanteria", "azul")
	reglas.edad["azul"] = 3
	revisar(reglas.precio_de("infanteria", "azul") > p1 * 2 - 100, "una unidad de la Edad III cuesta el doble")
	revisar(Datos.nombre_unidad("dragon", 2) == "Hipogrifo" and Datos.nombre_unidad("dragon", 3) == "Dragón ancestral", "la unidad voladora es Hipogrifo y luego Dragón ancestral")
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
	var golpe := func(a: Unidad, b: Unidad) -> int:
		return reglas._golpe(a, a.datos()["vida_max"], Vector2i(7, 2), b, Vector2i(8, 2))["dano"]
	var d_vv: int = golpe.call(viejo, rojo_viejo)
	var d_mv: int = golpe.call(medio, rojo_viejo)
	var d_nv: int = golpe.call(nuevo, rojo_viejo)
	revisar(d_vv < d_mv and d_mv < d_nv, "más edad pega más (%d, %d, %d)" % [d_vv, d_mv, d_nv])
	var r_v: int = golpe.call(rojo_viejo, viejo)
	var r_m: int = golpe.call(rojo_viejo, medio)
	var r_n: int = golpe.call(rojo_viejo, nuevo)
	var aguanta := func(u: Unidad, dano: int) -> float:
		return float(u.datos()["vida_max"]) / dano
	revisar(r_v >= r_m and r_m >= r_n and aguanta.call(viejo, r_v) < aguanta.call(medio, r_m) and aguanta.call(medio, r_m) < aguanta.call(nuevo, r_n),
		"más edad aguanta más golpes (recibe %d, %d, %d)" % [r_v, r_m, r_n])
	revisar(aguanta.call(nuevo, r_n) >= 3.0 * aguanta.call(rojo_viejo, d_nv), "un caballero dorado vence con mucha ventaja a un vikingo")

	print("Aspecto por edad")
	var tex1: Texture2D = Arte.deco_de("centro", Vector2i(0, 0), "azul", 1)
	var tex2: Texture2D = Arte.deco_de("centro", Vector2i(0, 0), "azul", 2)
	var tex3: Texture2D = Arte.deco_de("centro", Vector2i(0, 0), "rojo", 3)
	revisar(tex1 != tex2 and tex2 != tex3 and tex3 != null, "el Centro Urbano cambia de dibujo en cada edad")
	revisar(Arte.cuadros("caballeria", "azul", "idle", false, 3)[0] != Arte.cuadros("caballeria", "azul", "idle", false, 1)[0], "la caballería real no se ve como el jinete")
	revisar(Arte.cuadros("dragon", "rojo", "walk", true, 3).size() == 6, "el dragón tiene animación de caminar de espaldas")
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

	print("Tope de población y descuento")
	reglas.edad["azul"] = 1
	revisar(reglas.limite_poblacion("azul") <= Datos.TOPE_POBLACION[0], "Edad I: tope de población %d" % Datos.TOPE_POBLACION[0])
	reglas.edad["azul"] = 3
	reglas.creditos["azul"] = 30000
	revisar(Datos.edad_de_unidad("catapulta") == 2 and not Datos.EDAD_MAX_UNIDAD.has("catapulta"), "la catapulta sigue disponible en la Edad III")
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

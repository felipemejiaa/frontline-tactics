extends SceneTree
## Simula partidas de IA contra IA para revisar el equilibrio del juego (no es una prueba:
## solo imprime resultados). Argumentos después de "--": cantidad de partidas por caso y semilla inicial.
## Ejecutar: godot --headless --path . --script res://tests/simular_balance.gd -- 10 1
## Casos: A) espejo normal vs normal con el mismo ingreso (¿ventaja de empezar?)
##        B) un jugador "difícil" (azul, ingreso normal) contra rojo fácil / normal / difícil.

const LIMITE_TURNOS := 45

var main: Node
var tiempo_fuera := false


func juego(semilla: int, dif_azul: String, dif_rojo: String, ingreso_azul: float, ingreso_rojo: float) -> Dictionary:
	Config.tutorial = false
	Config.niebla = false
	Config.dificultad = dif_rojo
	main = load("res://scenes/main.tscn").instantiate()
	main.modo_prueba = true
	root.add_child(main)
	await process_frame
	var generado := GeneradorMapa.new().generar(semilla)
	main.mapa.cargar_desde_texto(generado["lineas"])
	for u in generado["unidades"]:
		main.mapa.crear_unidad(u["tipo"], u["equipo"], u["celda"])
	main.ia.dificultad = dif_rojo
	main._empezar_partida()
	main.reglas.multiplicador_ingreso = {"azul": ingreso_azul, "rojo": ingreso_rojo}
	var ia_azul := IA.new()
	ia_azul.equipo = "azul"
	ia_azul.dificultad = dif_azul
	main.add_child(ia_azul)
	var fin := {"ganador": ""}  # (un diccionario, porque una variable suelta no se puede cambiar desde la función anónima)
	main.reglas.partida_terminada.connect(func(g): fin["ganador"] = g)
	while not main.juego_terminado and main.numero_turno <= LIMITE_TURNOS:
		await ia_azul.jugar_turno()
		if main.juego_terminado:
			break
		await main.terminar_turno()
	var ganador: String = fin["ganador"]
	var r := {"ganador": ganador if ganador != "" else "empate", "turnos": main.numero_turno,
		"motivo": main._motivo_victoria(ganador) if ganador != "" else "-",
		"unidades": [main.mapa.unidades_de("azul").size(), main.mapa.unidades_de("rojo").size()],
		"edificios": [main.mapa.edificios_de("azul").size(), main.mapa.edificios_de("rojo").size()],
		"centros": [main.reglas.vida_centro["azul"], main.reglas.vida_centro["rojo"]],
		"azul": main.reglas.estadisticas["azul"].duplicate(), "rojo": main.reglas.estadisticas["rojo"].duplicate()}
	main.queue_free()
	await process_frame
	return r


func caso(nombre: String, n: int, semilla0: int, dif_azul: String, dif_rojo: String, ing_azul: float, ing_rojo: float) -> void:
	var victorias := {"azul": 0, "rojo": 0, "empate": 0}
	var motivos := {}
	var turnos_total := 0
	var compradas := {"azul": 0, "rojo": 0}
	for i in n:
		var r: Dictionary = await juego(semilla0 + i, dif_azul, dif_rojo, ing_azul, ing_rojo)
		victorias[r["ganador"]] += 1
		motivos[r["motivo"]] = motivos.get(r["motivo"], 0) + 1
		turnos_total += r["turnos"]
		compradas["azul"] += r["azul"]["compradas"]
		compradas["rojo"] += r["rojo"]["compradas"]
		print("    semilla %d: gana %s en %d turnos (%s) | al final unidades %s edificios %s vida Centros %s" % [
			semilla0 + i, r["ganador"], r["turnos"], r["motivo"], str(r["unidades"]), str(r["edificios"]), str(r["centros"])])
	print("%s -> azul %d · rojo %d · sin ganador %d | turnos promedio %.1f | motivos %s | compradas por partida azul %.1f rojo %.1f" % [
		nombre, victorias["azul"], victorias["rojo"], victorias["empate"], float(turnos_total) / n, str(motivos),
		float(compradas["azul"]) / n, float(compradas["rojo"]) / n])


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 6
	var s0 := int(args[1]) if args.size() > 1 else 1
	var cual := args[2] if args.size() > 2 else "todo"
	Engine.time_scale = 25.0
	var t0 := Time.get_ticks_msec()
	if cual in ["todo", "A"]:
		await caso("A espejo normal/normal (ingreso igual)", n, s0, "normal", "normal", 1.0, 1.0)
	if cual in ["todo", "B"]:
		await caso("B jugador difícil vs rojo FÁCIL", n, s0, "dificil", "facil", 1.0, Datos.DIFICULTADES["facil"]["ingreso"])
		await caso("B jugador difícil vs rojo NORMAL", n, s0, "dificil", "normal", 1.0, Datos.DIFICULTADES["normal"]["ingreso"])
		await caso("B jugador difícil vs rojo DIFÍCIL", n, s0, "dificil", "dificil", 1.0, Datos.DIFICULTADES["dificil"]["ingreso"])
	print("Tiempo real: %.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()

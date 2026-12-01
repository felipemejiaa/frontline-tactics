class_name Guardado
extends RefCounted
## Guardado de la partida en curso. Se guarda solo al empezar cada turno del jugador y con
## el botón "Guardar y salir" de la pausa (incluso a mitad de turno), y se borra cuando la
## partida termina. Sirve para el botón "Continuar" del menú principal.
##
## Como el mapa sale de una semilla, no se guarda el mapa entero: solo la semilla y lo que
## cambió desde entonces (dueños de edificios, unidades, dinero, vida de los Centros, etc.).

const ARCHIVO := "user://partida.json"
## 2: mapas de esquina a esquina (los guardados de antes ya no se pueden rehacer).
const VERSION := 2


static func existe() -> bool:
	return FileAccess.file_exists(ARCHIVO)


static func borrar() -> void:
	if existe():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVO))


## Foto de la partida actual (al empezar tu turno o cuando eliges "Guardar y salir").
static func capturar(main: Node) -> Dictionary:
	var reglas: Reglas = main.reglas
	var mapa: GameMap = main.mapa
	var datos := {
		"version": VERSION,
		"semilla": main.semilla,
		"tamano": Config.tamano_mapa,
		"dificultad": Config.dificultad,
		"niebla": mapa.niebla_activa,
		"turno": main.numero_turno,
		"uso_truco": main.uso_truco,
		"creditos": reglas.creditos.duplicate(),
		"usos_habilidad": reglas.usos_habilidad.duplicate(true),
		"vida_centro": reglas.vida_centro.duplicate(),
		"edad": reglas.edad.duplicate(),
		"estadisticas": reglas.estadisticas.duplicate(true),
		"duenos": [],
		"unidades": [],
		"captura": [],
		"base_temporal": {},
		"explorado": [],
		"modo_maravilla": reglas.modo_maravilla,
		"modo_reliquias": reglas.modo_reliquias,
		"milicia": reglas.milicia_activa.keys(),
		"reliquias": [],
		"turnos_reliquias": reglas.turnos_reliquias.duplicate(),
		"turnos_maravilla": reglas.turnos_maravilla.duplicate(),
	}
	for c in reglas.reliquias:
		datos["reliquias"].append([c.x, c.y, reglas.reliquias[c],
			reglas.reliquia_vista("azul", c), reglas.reliquia_vista("rojo", c)])
	# El truco del dinero infinito no se guarda: se guarda el dinero de verdad.
	if Reglas._creditos_antes_del_truco >= 0:
		datos["creditos"]["azul"] = Reglas._creditos_antes_del_truco
	for c in mapa.duenos:
		datos["duenos"].append([c.x, c.y, mapa.duenos[c]])
	for u in mapa.unidades.values():
		datos["unidades"].append({"tipo": u.tipo, "equipo": u.equipo, "x": u.celda.x, "y": u.celda.y,
			"vida": u.vida, "rango": u.rango, "movio": u.ya_se_movio, "ataco": u.ya_ataco, "bono": u.bono_mov, "edad": u.edad, "def": u.bono_def, "paral": u.paralizada, "veneno": u.envenenado, "electro": u.electrocutado,
			"fuego": u.ardiendo, "ix": u.celda_inicio.x, "iy": u.celda_inicio.y})
	for c in reglas._captura:
		var u := mapa.unidad_en(c)
		if u != null:
			datos["captura"].append([c.x, c.y, reglas._captura[c], u.equipo])
	for e in reglas._base_temporal:
		var b: Vector2i = reglas._base_temporal[e]
		datos["base_temporal"][e] = [b.x, b.y]
	if mapa.niebla_activa:
		for c in mapa.explorado:
			datos["explorado"].append([c.x, c.y])
	return datos


static func guardar(main: Node) -> void:
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(capturar(main)))
	f.close()


## Lee el archivo. Devuelve {} si no hay partida guardada o el archivo no sirve.
static func leer() -> Dictionary:
	if not existe():
		return {}
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return {}
	var texto := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(texto) != OK:  # archivo dañado: se ignora sin hacer ruido
		return {}
	var datos = json.data
	if not (datos is Dictionary) or int(datos.get("version", 0)) != VERSION:
		return {}
	for clave in ["semilla", "dificultad", "turno", "creditos", "unidades", "duenos"]:
		if not datos.has(clave):
			return {}
	if not Datos.DIFICULTADES.has(str(datos["dificultad"])):
		return {}
	return datos


## Nombres internos viejos (de cuando el juego era de guerra moderna) → nombres actuales,
## para poder seguir partidas guardadas antes del cambio.
const NOMBRES_VIEJOS := {"tanque": "caballeria", "helicoptero": "dragon", "artilleria": "catapulta",
	"antiaerea": "arquero", "torreta": "torre", "bombardeo": "meteoros", "nuclear": "cataclismo",
	"reparacion": "curacion", "radar": "halcon"}


static func nombre_actual(nombre: String) -> String:
	return NOMBRES_VIEJOS.get(nombre, nombre)


## Texto corto para el botón "Continuar".
static func resumen() -> String:
	var d := leer()
	if d.is_empty():
		return ""
	return "Turno %d · %s" % [int(d["turno"]), Datos.DIFICULTADES[str(d["dificultad"])]["nombre"]]


## Pone en el juego lo que cambió desde el inicio del mapa. El mapa y reglas.iniciar()
## ya tienen que estar hechos (con el mismo mapa de la semilla).
static func aplicar(main: Node, datos: Dictionary) -> void:
	var reglas: Reglas = main.reglas
	var mapa: GameMap = main.mapa
	reglas.turno = int(datos.get("turno", 1))
	reglas.modo_maravilla = bool(datos.get("modo_maravilla", false))
	reglas.modo_reliquias = bool(datos.get("modo_reliquias", false))
	reglas.milicia_activa = {}
	for e in datos.get("milicia", []):
		reglas.milicia_activa[str(e)] = true
	reglas.reliquias = {}
	reglas.reliquias_vistas = {"azul": {}, "rojo": {}}
	for r in datos.get("reliquias", []):
		var c := Vector2i(int(r[0]), int(r[1]))
		reglas.reliquias[c] = str(r[2])
		if r.size() > 4:
			if r[3]:
				reglas.reliquias_vistas["azul"][c] = true
			if r[4]:
				reglas.reliquias_vistas["rojo"][c] = true
	mapa.reliquias = reglas.reliquias
	mapa.reliquias_vistas = reglas.reliquias_vistas["azul"]
	for e in Reglas.EQUIPOS:
		reglas.turnos_reliquias[e] = int(datos.get("turnos_reliquias", {}).get(e, 0))
		reglas.turnos_maravilla[e] = int(datos.get("turnos_maravilla", {}).get(e, 0))
	for e in Reglas.EQUIPOS:
		reglas.creditos[e] = int(datos["creditos"].get(e, 0))
		reglas.vida_centro[e] = int(datos.get("vida_centro", {}).get(e, reglas.vida_centro_max(e)))
		reglas.edad[e] = clampi(int(datos.get("edad", {}).get(e, 1)), 1, Datos.EDAD_MAX)
		mapa.poner_edad(e, reglas.edad[e])
		var usos: Dictionary = datos.get("usos_habilidad", {}).get(e, {})
		reglas.usos_habilidad[e] = {}
		for nombre in usos:
			reglas.usos_habilidad[e][nombre_actual(str(nombre))] = int(usos[nombre])
		var est: Dictionary = datos.get("estadisticas", {}).get(e, {})
		for clave in est:
			reglas.estadisticas[e][clave] = int(est[clave])
		if mapa.en_mapa(reglas._centros_urbanos[e]):
			mapa.mostrar_vida_centro(reglas._centros_urbanos[e], float(reglas.vida_centro[e]) / reglas.vida_centro_max(e))
		reglas.creditos_cambiados.emit(e, reglas.creditos[e])
	for d in datos["duenos"]:
		mapa.cambiar_dueno(Vector2i(int(d[0]), int(d[1])), str(d[2]))
	for u in mapa.unidades.values().duplicate():
		mapa.eliminar_unidad(u)
	for d in datos["unidades"]:
		var u := mapa.crear_unidad(nombre_actual(str(d["tipo"])), str(d["equipo"]), Vector2i(int(d["x"]), int(d["y"])))
		u.edad = int(d.get("edad", 1))   # primero la edad: cambia la vida máxima
		u.vida = int(d["vida"])
		u.rango = int(d.get("rango", 0))
		u.ardiendo = int(d.get("fuego", 0))
		u.celda_inicio = Vector2i(int(d.get("ix", d["x"])), int(d.get("iy", d["y"])))
		# Si guardaste a mitad de turno, cada unidad recuerda si ya se movió o atacó.
		u.ya_se_movio = bool(d.get("movio", false))
		u.ya_ataco = bool(d.get("ataco", false))
		u.bono_mov = int(d.get("bono", 0))
		u.bono_def = int(d.get("def", 0))
		u.paralizada = bool(d.get("paral", false))
		u.envenenado = int(d.get("veneno", 0))
		u.electrocutado = bool(d.get("electro", false))
		if u.paralizada:
			u.modulate = Color(0.6, 0.8, 1.0)
		if not u.paralizada:
			u.marcar_usada(u.ya_se_movio and u.ya_ataco)
	for c in datos.get("captura", []):
		var celda := Vector2i(int(c[0]), int(c[1]))
		reglas._captura[celda] = int(c[2])
		mapa.mostrar_progreso(celda, float(c[2]) / reglas.puntos_para_capturar(celda), str(c[3]))
	for e in datos.get("base_temporal", {}):
		var b: Array = datos["base_temporal"][e]
		reglas._base_temporal[e] = Vector2i(int(b[0]), int(b[1]))
	for c in datos.get("explorado", []):
		mapa.explorado[Vector2i(int(c[0]), int(c[1]))] = true

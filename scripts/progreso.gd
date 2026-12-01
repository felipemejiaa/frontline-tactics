class_name Progreso
extends RefCounted
## Progreso del jugador entre partidas: estadísticas totales y logros.
## Se guarda en el teléfono (user://progreso.json). Solo cuentan las partidas normales
## (no el tutorial ni las que usaron el truco del dinero infinito).

const ARCHIVO := "user://progreso.json"

## Cada logro: id, nombre y qué hay que hacer.
const LOGROS := [
	{"id": "primera_victoria", "nombre": "Primera victoria", "texto": "Gana una partida."},
	{"id": "sin_bajas", "nombre": "Sin bajas", "texto": "Gana sin perder ninguna unidad."},
	{"id": "conquistador", "nombre": "Conquistador", "texto": "Gana capturando el Centro Urbano enemigo."},
	{"id": "demoledor", "nombre": "Rompemurallas", "texto": "Gana destruyendo el Centro Urbano enemigo."},
	{"id": "aniquilacion", "nombre": "Aniquilación", "texto": "Gana destruyendo a todo el ejército enemigo."},
	{"id": "relampago", "nombre": "Conquista relámpago", "texto": "Gana en 8 turnos o menos."},
	{"id": "general", "nombre": "Señor de la guerra", "texto": "Gana en dificultad Difícil."},
	{"id": "entre_niebla", "nombre": "Entre la niebla", "texto": "Gana con la niebla de guerra activada."},
	{"id": "urbanista", "nombre": "Señor feudal", "texto": "Captura 5 edificios en una sola partida."},
	{"id": "veterano", "nombre": "Héroe del reino", "texto": "Sube una unidad a 3 estrellas."},
	{"id": "golpe_critico", "nombre": "Embestida", "texto": "Pega un golpe con Carga, Furia o Arrollar."},
	{"id": "cataclismo", "nombre": "El fin del mundo", "texto": "Lanza el Cataclismo."},
	{"id": "curtido", "nombre": "Curtido", "texto": "Gana 10 partidas."},
]

const ESTADISTICAS_INICIALES := {
	"partidas": 0, "victorias": 0, "derrotas": 0, "racha": 0, "mejor_racha": 0,
	"destruidas": 0, "perdidas": 0, "capturadas": 0, "habilidades": 0, "mejor_turnos": 0,
	"victorias_facil": 0, "victorias_normal": 0, "victorias_dificil": 0,
}

static var estadisticas := ESTADISTICAS_INICIALES.duplicate()
static var logros := {}   # id -> true
static var _cargado := false


static func cargar() -> void:
	if _cargado:
		return
	_cargado = true
	if not FileAccess.file_exists(ARCHIVO):
		return
	var f := FileAccess.open(ARCHIVO, FileAccess.READ)
	if f == null:
		return
	var texto := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(texto) != OK or not (json.data is Dictionary):
		return
	var datos: Dictionary = json.data
	var est: Dictionary = datos.get("estadisticas", {})
	for clave in ESTADISTICAS_INICIALES:
		estadisticas[clave] = int(est.get(clave, 0))
	logros.clear()
	for id in datos.get("logros", {}):
		var actual := Guardado.nombre_actual(str(id))
		if _existe(actual):
			logros[actual] = true


static func guardar() -> void:
	var f := FileAccess.open(ARCHIVO, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"estadisticas": estadisticas, "logros": logros}))
	f.close()


## Borra todo el progreso (para las pruebas).
static func reiniciar() -> void:
	estadisticas = ESTADISTICAS_INICIALES.duplicate()
	logros = {}
	_cargado = true
	if FileAccess.file_exists(ARCHIVO):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVO))


static func _existe(id: String) -> bool:
	for l in LOGROS:
		if l["id"] == id:
			return true
	return false


static func nombre_de(id: String) -> String:
	for l in LOGROS:
		if l["id"] == id:
			return l["nombre"]
	return id


static func tiene(id: String) -> bool:
	return logros.has(id)


static func cuantos() -> int:
	return logros.size()


## Desbloquea un logro. Devuelve true solo si era nuevo.
static func desbloquear(id: String) -> bool:
	cargar()
	if logros.has(id) or not _existe(id):
		return false
	logros[id] = true
	guardar()
	return true


## Anota una partida terminada y devuelve los logros nuevos (lista de ids).
## datos: ganador, motivo ("conquista", "demolicion" o "aniquilacion"), turnos, dificultad,
## niebla y las estadísticas del jugador azul (destruidas, perdidas, capturadas, habilidades).
static func registrar_partida(datos: Dictionary) -> Array:
	cargar()
	var gano: bool = datos["ganador"] == "azul"
	var mias: Dictionary = datos.get("azul", {})
	estadisticas["partidas"] += 1
	for clave in ["destruidas", "perdidas", "capturadas", "habilidades"]:
		estadisticas[clave] += int(mias.get(clave, 0))
	var nuevos: Array = []
	if gano:
		estadisticas["victorias"] += 1
		estadisticas["racha"] += 1
		estadisticas["mejor_racha"] = maxi(estadisticas["mejor_racha"], estadisticas["racha"])
		var turnos := int(datos["turnos"])
		if estadisticas["mejor_turnos"] == 0 or turnos < estadisticas["mejor_turnos"]:
			estadisticas["mejor_turnos"] = turnos
		var clave_dif := "victorias_" + str(datos["dificultad"])
		if estadisticas.has(clave_dif):
			estadisticas[clave_dif] += 1
		var ganados := {
			"primera_victoria": true,
			"sin_bajas": int(mias.get("perdidas", 0)) == 0,
			"conquistador": datos.get("motivo", "") == "conquista",
			"demoledor": datos.get("motivo", "") == "demolicion",
			"aniquilacion": datos.get("motivo", "") == "aniquilacion",
			"relampago": turnos <= 8,
			"general": datos["dificultad"] == "dificil",
			"entre_niebla": bool(datos.get("niebla", false)),
			"curtido": estadisticas["victorias"] >= 10,
		}
		for id in ganados:
			if ganados[id] and desbloquear(id):
				nuevos.append(id)
	else:
		estadisticas["derrotas"] += 1
		estadisticas["racha"] = 0
	if int(mias.get("capturadas", 0)) >= 5 and desbloquear("urbanista"):
		nuevos.append("urbanista")
	guardar()
	return nuevos

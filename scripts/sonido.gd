class_name Sonido
extends Node
## Efectos de sonido del juego. Se usa desde cualquier script, por ejemplo:
##     Sonido.reproducir("disparo")
## La primera vez que se usa se crea solo y se queda vivo todo el juego.
## Los sonidos se generaron con herramientas/generar_sonidos.py.

const CARPETA := "res://assets/sonidos/"
const EFECTOS := ["clic", "disparo", "canon", "explosion", "golpe", "paso", "seleccion",
	"compra", "captura", "turno", "victoria", "derrota", "critico", "destruccion", "cuerno", "cataclismo",
	"espada", "flecha", "fuego", "lluvia_flechas", "coro", "tambores", "grito", "meteoro", "trueno", "curacion",
	"ballesta", "choque", "aguila", "relincho", "resoplido", "asedio_lanzar", "asedio_vuelo", "asedio_impacto",
	"aliento", "rugido", "rugido_ancestral", "voz", "arco_tensar", "ballesta_cargar", "madera", "magia", "piedra",
	"chisporroteo", "burbujas"]
## Volumen de la música respecto a los efectos.
const VOLUMEN_MUSICA := -11.0
## La música descargada (más suave y ambiental) suena un poco más fuerte.
const VOLUMEN_MUSICA_DESCARGADA := -6.0
const CANALES := 12  # cuántos sonidos pueden sonar a la vez
## Todos los efectos suenan un poco más bajo para que, al sumarse, no saturen.
const VOLUMEN_EFECTOS := -3.0
## El mismo sonido no se repite antes de estos milisegundos (evita que se amontonen).
const ESPERA_REPETIR := 60

## Se cambia desde la pantalla de ajustes (el volumen está en Config.volumen).
static var activado := true

## Cuántos milisegundos vibra el celular con cada sonido fuerte (si la vibración está activada).
const VIBRACION := {"golpe": 35, "critico": 90, "explosion": 80, "destruccion": 120, "cataclismo": 900, "trueno": 250}

static var _yo: Sonido

var _sonidos := {}
var _canales: Array[AudioStreamPlayer] = []
var _siguiente := 0
var _musica: AudioStreamPlayer
var _musica_pedida := false
var _ultimo := {}  # sonido → cuándo sonó por última vez (ms)


## Crea el reproductor si todavía no existe.
static func iniciar() -> void:
	Config.cargar()
	if is_instance_valid(_yo):
		return
	_yo = Sonido.new()
	var arbol := Engine.get_main_loop() as SceneTree
	arbol.root.add_child.call_deferred(_yo)


## Enciende o apaga la música de fondo (sigue sonando entre escenas).
## modo: "menu" (música tranquila) o "partida" (música con ritmo). Vacío = el que ya estaba.
static func musica(encender: bool, modo := "") -> void:
	iniciar()
	_yo._musica_pedida = encender
	if modo != "" and modo != _yo._modo:
		_yo._cambiar_modo(modo)
	_yo._actualizar_musica()


## Vuelve a aplicar volumen y ajustes a la música (después de cambiar Ajustes).
static func refrescar_musica() -> void:
	if is_instance_valid(_yo):
		_yo._actualizar_musica()


## Cada efecto puede tener variantes (golpe_1.ogg, golpe_2.ogg...): suena una al azar.
## Los grabados son .ogg (herramientas/preparar_sonidos.py) y los sintetizados .wav.
func _cargar_efectos() -> void:
	for nombre in EFECTOS:
		var lista: Array[AudioStream] = []
		for ext in [".ogg", ".wav"]:
			if ResourceLoader.exists(CARPETA + nombre + ext):
				lista.append(load(CARPETA + nombre + ext))
			var i := 1
			while ResourceLoader.exists(CARPETA + "%s_%d%s" % [nombre, i, ext]):
				lista.append(load(CARPETA + "%s_%d%s" % [nombre, i, ext]))
				i += 1
		if not lista.is_empty():
			_sonidos[nombre] = lista


static func reproducir(nombre: String, volumen_db := 0.0) -> void:
	iniciar()
	vibrar(nombre)
	_yo._reproducir(nombre, volumen_db)


## El celular vibra con los sonidos fuertes. No hace nada en el computador.
static func vibrar(nombre: String) -> void:
	if Config.vibracion and VIBRACION.has(nombre):
		Input.vibrate_handheld(VIBRACION[nombre])


func _init() -> void:
	_cargar_efectos()
	for i in CANALES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_canales.append(p)
	_musica = AudioStreamPlayer.new()
	_pistas = _buscar_pistas(_modo)
	if _pistas.is_empty():
		_poner_musica_sintetizada()
	else:
		_siguiente_pista()
	_musica.finished.connect(_al_terminar_pista)
	add_child(_musica)


## Música de fondo: pistas CC0 en assets/musica/menu/ y assets/musica/partida/.
## Suena una tras otra al azar. Si no hay pistas, la melodía sintetizada en bucle.
const CARPETA_MUSICA := "res://assets/musica/"
var _modo := "menu"
var _pistas: Array[String] = []
var _ultima := ""


func _poner_musica_sintetizada() -> void:
	var pista: AudioStreamWAV = load(CARPETA + "musica.wav")
	if pista:
		pista = pista.duplicate()
		pista.loop_mode = AudioStreamWAV.LOOP_FORWARD
		pista.loop_begin = 0
		pista.loop_end = int(pista.get_length() * pista.mix_rate)
		_musica.stream = pista


static func _buscar_pistas(modo: String) -> Array[String]:
	var lista: Array[String] = []
	var carpeta := CARPETA_MUSICA + modo + "/"
	var dir := DirAccess.open(carpeta)
	if dir == null:
		return lista
	for archivo in dir.get_files():
		# En el juego exportado los archivos aparecen como "x.ogg.import" o "x.ogg.remap".
		var nombre := archivo.trim_suffix(".import").trim_suffix(".remap")
		if nombre.ends_with(".ogg") and not lista.has(carpeta + nombre):
			lista.append(carpeta + nombre)
	return lista


## Cambia de música del menú a la de la partida (o al revés) con un fundido corto.
func _cambiar_modo(modo: String) -> void:
	_modo = modo
	var nuevas := _buscar_pistas(modo)
	if nuevas.is_empty():
		return
	_pistas = nuevas
	var sonaba := _musica.playing
	if sonaba and is_inside_tree():
		var tw := create_tween()
		tw.tween_property(_musica, "volume_db", -40.0, 0.8)
		await tw.finished
	_musica.stop()
	_siguiente_pista()
	_actualizar_musica()


func _siguiente_pista() -> void:
	var opciones := _pistas.filter(func(p): return p != _ultima)
	if opciones.is_empty():
		opciones = _pistas
	_ultima = opciones.pick_random()
	var pista: AudioStreamOggVorbis = load(_ultima)
	if pista:
		pista = pista.duplicate()
		pista.loop = false
		_musica.stream = pista


func _al_terminar_pista() -> void:
	if _pistas.is_empty():
		return
	_siguiente_pista()
	_actualizar_musica()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_poner_limitador()
	# Todos los botones hacen "clic": los que ya existen y los que se creen después.
	_conectar_botones(get_tree().root)
	get_tree().node_added.connect(_conectar_boton)
	_actualizar_musica()


func _actualizar_musica() -> void:
	if _musica == null or not is_inside_tree():
		return
	var debe := _musica_pedida and activado and Config.musica and Config.volumen > 0.001
	var base := VOLUMEN_MUSICA if _pistas.is_empty() else VOLUMEN_MUSICA_DESCARGADA
	_musica.volume_db = base + linear_to_db(maxf(Config.volumen, 0.001))
	if debe and not _musica.playing:
		_musica.play()
	elif not debe and _musica.playing:
		_musica.stop()


## Un limitador en la salida: si varios sonidos fuertes coinciden, baja el volumen
## en vez de recortar la onda (eso es lo que suena como un chillido).
func _poner_limitador() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	lim.pre_gain_db = 0.0
	AudioServer.add_bus_effect(0, lim)


func _reproducir(nombre: String, volumen_db: float) -> void:
	if not activado or Config.volumen <= 0.001 or not is_inside_tree() or not _sonidos.has(nombre):
		return
	var ahora := Time.get_ticks_msec()
	if ahora - int(_ultimo.get(nombre, -100000)) < ESPERA_REPETIR:
		return
	_ultimo[nombre] = ahora
	# Primero un canal libre; si todos suenan, se corta el más viejo.
	var p: AudioStreamPlayer = null
	for c in _canales:
		if not c.playing:
			p = c
			break
	if p == null:
		p = _canales[_siguiente]
		_siguiente = (_siguiente + 1) % CANALES
	var variantes: Array = _sonidos[nombre]
	p.stream = variantes.pick_random()
	p.volume_db = VOLUMEN_EFECTOS + volumen_db + linear_to_db(Config.volumen)
	p.pitch_scale = randf_range(0.95, 1.05)  # pequeña variación para que no suene repetitivo
	p.play()


func _conectar_botones(nodo: Node) -> void:
	_conectar_boton(nodo)
	for hijo in nodo.get_children():
		_conectar_botones(hijo)


func _conectar_boton(nodo: Node) -> void:
	if nodo is BaseButton and not nodo.pressed.is_connected(_clic):
		nodo.pressed.connect(_clic)


func _clic() -> void:
	_reproducir("clic", 0.0)

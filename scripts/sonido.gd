class_name Sonido
extends Node
## Efectos de sonido del juego. Se usa desde cualquier script, por ejemplo:
##     Sonido.reproducir("disparo")
## La primera vez que se usa se crea solo y se queda vivo todo el juego.
## Los sonidos se generaron con herramientas/generar_sonidos.py.

const CARPETA := "res://assets/sonidos/"
const EFECTOS := ["clic", "disparo", "canon", "explosion", "golpe", "paso", "seleccion",
	"compra", "captura", "turno", "victoria", "derrota", "critico", "destruccion", "sirena", "nuclear",
	"espada", "flecha", "fuego", "lluvia_flechas", "coro", "tambores", "meteoro", "trueno", "curacion"]
## Volumen de la música respecto a los efectos.
const VOLUMEN_MUSICA := -11.0
const CANALES := 8  # cuántos sonidos pueden sonar a la vez

## Se cambia desde la pantalla de ajustes (el volumen está en Config.volumen).
static var activado := true

## Cuántos milisegundos vibra el celular con cada sonido fuerte (si la vibración está activada).
const VIBRACION := {"golpe": 35, "critico": 90, "explosion": 80, "destruccion": 120, "nuclear": 450, "trueno": 250}

static var _yo: Sonido

var _sonidos := {}
var _canales: Array[AudioStreamPlayer] = []
var _siguiente := 0
var _musica: AudioStreamPlayer
var _musica_pedida := false


## Crea el reproductor si todavía no existe.
static func iniciar() -> void:
	Config.cargar()
	if is_instance_valid(_yo):
		return
	_yo = Sonido.new()
	var arbol := Engine.get_main_loop() as SceneTree
	arbol.root.add_child.call_deferred(_yo)


## Enciende o apaga la música de fondo (sigue sonando entre escenas).
static func musica(encender: bool) -> void:
	iniciar()
	_yo._musica_pedida = encender
	_yo._actualizar_musica()


## Vuelve a aplicar volumen y ajustes a la música (después de cambiar Ajustes).
static func refrescar_musica() -> void:
	if is_instance_valid(_yo):
		_yo._actualizar_musica()


## Vuelve a cargar los efectos (después de cambiar el juego de efectos en Ajustes).
static func recargar() -> void:
	if is_instance_valid(_yo):
		_yo._cargar_efectos()


## Carga los efectos del juego elegido; si a uno nuevo le falta archivo, usa el clásico.
func _cargar_efectos() -> void:
	for nombre in EFECTOS:
		var nuevo: String = CARPETA + "nuevos/" + nombre + ".wav"
		if Config.efectos == "nuevos" and ResourceLoader.exists(nuevo):
			_sonidos[nombre] = load(nuevo)
		else:
			_sonidos[nombre] = load(CARPETA + nombre + ".wav")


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
	var pista: AudioStreamWAV = load(CARPETA + "musica.wav")
	if pista:
		pista = pista.duplicate()
		pista.loop_mode = AudioStreamWAV.LOOP_FORWARD
		pista.loop_begin = 0
		pista.loop_end = int(pista.get_length() * pista.mix_rate)
		_musica.stream = pista
	add_child(_musica)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Todos los botones hacen "clic": los que ya existen y los que se creen después.
	_conectar_botones(get_tree().root)
	get_tree().node_added.connect(_conectar_boton)
	_actualizar_musica()


func _actualizar_musica() -> void:
	if _musica == null or not is_inside_tree():
		return
	var debe := _musica_pedida and activado and Config.musica and Config.volumen > 0.001
	_musica.volume_db = VOLUMEN_MUSICA + linear_to_db(maxf(Config.volumen, 0.001))
	if debe and not _musica.playing:
		_musica.play()
	elif not debe and _musica.playing:
		_musica.stop()


func _reproducir(nombre: String, volumen_db: float) -> void:
	if not activado or Config.volumen <= 0.001 or not is_inside_tree() or not _sonidos.has(nombre):
		return
	var p := _canales[_siguiente]
	_siguiente = (_siguiente + 1) % CANALES
	p.stream = _sonidos[nombre]
	p.volume_db = volumen_db + linear_to_db(Config.volumen)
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

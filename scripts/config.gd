class_name Config
extends RefCounted
## Opciones de la partida y ajustes del jugador.
## Son "static": se guardan mientras el juego esté abierto, aunque se cambie de escena.
## Los ajustes también se guardan en el teléfono (user://ajustes.cfg) y se leen al abrir el juego.

const ARCHIVO := "user://ajustes.cfg"

static var dificultad := "normal"   # "facil", "normal" o "dificil" (ver Datos.DIFICULTADES)
static var niebla := false
static var tutorial := false   # "Cómo jugar" abre la partida guiada
static var continuar := false  # "Continuar" abre la partida guardada
static var volumen := 1.0      # de 0.0 (mudo) a 1.0
static var vibracion := true   # el celular vibra con golpes y explosiones
static var musica := true      # música medieval de fondo
static var maravilla := true   # se puede ganar con una Maravilla
static var reliquias := true   # se puede ganar con las reliquias
static var tamano_mapa := "mediano"   # pequeno, mediano o grande (ver GeneradorMapa.TAMANOS)

static var _cargado := false


## Lee los ajustes guardados. Solo lo hace la primera vez que se llama.
static func cargar() -> void:
	if _cargado:
		return
	_cargado = true
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO) != OK:
		return
	volumen = clampf(float(cfg.get_value("ajustes", "volumen", volumen)), 0.0, 1.0)
	vibracion = bool(cfg.get_value("ajustes", "vibracion", vibracion))
	musica = bool(cfg.get_value("ajustes", "musica", musica))
	maravilla = bool(cfg.get_value("partida", "maravilla", maravilla))
	reliquias = bool(cfg.get_value("partida", "reliquias", reliquias))
	tamano_mapa = str(cfg.get_value("partida", "tamano_mapa", tamano_mapa))
	if not GeneradorMapa.TAMANOS.has(tamano_mapa):
		tamano_mapa = "mediano"
	Sonido.activado = bool(cfg.get_value("ajustes", "sonido", Sonido.activado))
	var d := str(cfg.get_value("partida", "dificultad", dificultad))
	if Datos.DIFICULTADES.has(d):
		dificultad = d
	niebla = bool(cfg.get_value("partida", "niebla", niebla))


static func guardar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ajustes", "volumen", volumen)
	cfg.set_value("ajustes", "vibracion", vibracion)
	cfg.set_value("ajustes", "musica", musica)
	cfg.set_value("partida", "maravilla", maravilla)
	cfg.set_value("partida", "reliquias", reliquias)
	cfg.set_value("partida", "tamano_mapa", tamano_mapa)
	cfg.set_value("ajustes", "sonido", Sonido.activado)
	cfg.set_value("partida", "dificultad", dificultad)
	cfg.set_value("partida", "niebla", niebla)
	cfg.save(ARCHIVO)

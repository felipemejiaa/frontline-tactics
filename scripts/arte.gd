class_name Arte
extends RefCounted
## Imágenes prerrenderizadas (carpeta arte/): casillas, edificios y unidades animadas.
## Todo se dibuja a ESC del tamaño original; el punto de anclaje es el centro de la casilla.

const ESC := 1.0 / 3.0
const ANCLA_TILE := Vector2(96, 248)
const ANCLA_UNIDAD := Vector2(128, 151)
## Cuántos cuadros tiene cada animación y si se repite.
const ANIMACIONES := {
	"idle": [6, true], "walk": [6, true], "attack": [8, false], "hit": [4, false], "death": [6, false],
}
## Qué modelo dibuja cada unidad del juego (el mago ya está renderizado para la siguiente unidad).
const PERSONAJE := {
	"infanteria": "caballero", "tanque": "caballeria", "artilleria": "catapulta",
	"antiaerea": "arquero", "helicoptero": "dragon", "torreta": "torre",
}
## Ajuste de tamaño de algunos modelos (el caballero se veía grande).
const AJUSTE_TAMANO := {"infanteria": 0.78}
const COLOR_EDIFICIO := {"azul": "blue", "rojo": "red", "neutral": "yellow", "verde": "green"}

static var _tiles := {}
static var _frames := {}


static func tile(nombre: String) -> Texture2D:
	if not _tiles.has(nombre):
		_tiles[nombre] = load("res://arte/tiles/%s.png" % nombre)
	return _tiles[nombre]


## Textura base de una casilla (pasto o agua).
static func base_de(terreno: String) -> Texture2D:
	return tile("agua" if terreno == "agua" else "hierba")


## Decoración que va encima (árboles, montañas, edificios) o null.
static func deco_de(terreno: String, celda: Vector2i, dueno: String) -> Texture2D:
	var variante := (celda.x * 7 + celda.y * 13) % 2
	match terreno:
		"bosque": return tile("bosque_a" if variante == 0 else "bosque_b")
		"montana": return tile("montana" if variante == 0 else "montana_b")
		"cuartel": return tile("edif_castle_" + COLOR_EDIFICIO.get(dueno, "yellow"))
		"base": return tile("edif_barracks_" + COLOR_EDIFICIO.get(dueno, "yellow"))
		"ciudad": return tile("edif_%s_%s" % ["home_A" if variante == 0 else "home_B", COLOR_EDIFICIO.get(dueno, "yellow")])
	return null


## Cuadros de una animación de una unidad: Array[Texture2D].
## Si "atras" es true se usa la vista de espaldas (solo existe para idle, walk y attack).
static func cuadros(tipo: String, equipo: String, anim: String, atras := false) -> Array:
	var personaje: String = PERSONAJE.get(tipo, "caballero")
	var sufijo := "_b" if atras and anim in ["idle", "walk", "attack"] else ""
	var clave := "%s_%s_%s%s" % [personaje, equipo, anim, sufijo]
	if not _frames.has(clave):
		var lista := []
		for i in ANIMACIONES[anim][0]:
			lista.append(load("res://arte/unidades/%s_%d.png" % [clave, i]))
		_frames[clave] = lista
	return _frames[clave]


static func escala_de(tipo: String) -> float:
	return ESC * AJUSTE_TAMANO.get(tipo, 1.0)

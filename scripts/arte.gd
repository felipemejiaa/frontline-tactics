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
	# pelea cuerpo a cuerpo con el arma corta de la espalda (arquero y ballestero)
	"melee": [8, false],
	# se cubre con el escudo (caballero y caballero dorado)
	"bloqueo": [4, false],
}
## Qué modelo dibuja cada unidad según su edad (si falta el dibujo de una edad se usa la anterior).
const PERSONAJE_EDAD := {
	"infanteria": ["vikingo", "caballero", "dorado"],
	"caballeria": ["jinete", "jinete2", "jinete3"],
	"catapulta": ["catapulta", "catapulta", "catapulta2"],
	"arquero": ["arquero", "ballestero", "mago"],
	"dragon": ["dragon", "hipogrifo", "dragon2"],
	"torre": ["torre", "torre", "torre3"],
	"muro": ["muro", "muro2", "muro3"],
	"maravilla": ["maravilla", "maravilla", "maravilla"],
	"milicia": ["milicia", "milicia", "milicia"],
}
## Ajuste de tamaño de algunos modelos (el caballero se veía grande).
const AJUSTE_TAMANO := {}
const COLOR_EDIFICIO := {"azul": "blue", "rojo": "red", "neutral": "yellow", "verde": "green"}

static var _tiles := {}
static var _frames := {}


static func tile(nombre: String) -> Texture2D:
	if not _tiles.has(nombre):
		_tiles[nombre] = load("res://arte/tiles/%s.png" % nombre)
	return _tiles[nombre]


## Dibujo de un edificio (Centro Urbano, cuartel o aldea) según su dueño y edad, o null.
static func _con_edad(prefijo: String, respaldo: String, color: String) -> String:
	if ResourceLoader.exists("res://arte/tiles/%s%s.png" % [prefijo, color]):
		return prefijo + color
	return respaldo + color


static func deco_de(terreno: String, celda: Vector2i, dueno: String, edad := 1) -> Texture2D:
	var variante := (celda.x * 7 + celda.y * 13) % 2
	match terreno:
		"centro":
			var color: String = COLOR_EDIFICIO.get(dueno, "yellow")
			var nombre := "edif_castle%s_%s" % ["" if edad <= 1 else str(edad), color]
			if edad > 1 and not ResourceLoader.exists("res://arte/tiles/%s.png" % nombre):
				nombre = "edif_castle_" + color
			return tile(nombre)
		"cuartel":
			var cb: String = COLOR_EDIFICIO.get(dueno, "yellow")
			return tile(_con_edad("edif_barracks%s_" % ("" if edad <= 1 else str(edad)), "edif_barracks_", cb))
		"aldea":
			var cc: String = COLOR_EDIFICIO.get(dueno, "yellow")
			if edad > 1:
				return tile(_con_edad("edif_home%d_" % edad, "edif_home_A_" if variante == 0 else "edif_home_B_", cc))
			return tile("edif_%s_%s" % ["home_A" if variante == 0 else "home_B", cc])
	return null


## Cuadros de una animación de una unidad: Array[Texture2D].
## Si "atras" es true se usa la vista de espaldas (solo existe para idle, walk y attack).
## Modelo de una unidad en una edad; si todavía no tiene dibujo propio, usa el de la edad anterior.
static func _personaje(tipo: String, edad: int) -> String:
	for e in range(clampi(edad, 1, 3), 0, -1):
		var nombre: String = PERSONAJE_EDAD[tipo][e - 1]
		if ResourceLoader.exists("res://arte/unidades/%s_azul_idle_0.png" % nombre):
			return nombre
	return PERSONAJE_EDAD[tipo][0]


static var _piezas := {}


## Pieza del muro que se une (poste o tramo): arte/muros/<nombre>.png
static func pieza_muro(nombre: String) -> Texture2D:
	if not _piezas.has(nombre):
		_piezas[nombre] = load("res://arte/muros/%s.png" % nombre)
	return _piezas[nombre]


static func cuadros(tipo: String, equipo: String, anim: String, atras := false, edad := 1, variante := "") -> Array:
	var personaje: String = _personaje(tipo, edad)
	if variante != "" and ResourceLoader.exists("res://arte/unidades/%s%s_%s_idle_0.png" % [personaje, variante, equipo]):
		personaje += variante
	if anim == "melee" and not ResourceLoader.exists("res://arte/unidades/%s_%s_melee_0.png" % [personaje, equipo]):
		anim = "attack"   # las que no tienen arma corta usan su ataque normal
	if anim == "bloqueo" and not ResourceLoader.exists("res://arte/unidades/%s_%s_bloqueo_0.png" % [personaje, equipo]):
		anim = "hit"
	var sufijo := "_b" if atras and anim in ["idle", "walk", "attack", "melee"] else ""
	var clave := "%s_%s_%s%s" % [personaje, equipo, anim, sufijo]
	if not _frames.has(clave):
		var lista := []
		for i in ANIMACIONES[anim][0]:
			lista.append(load("res://arte/unidades/%s_%d.png" % [clave, i]))
		_frames[clave] = lista
	return _frames[clave]


static func escala_de(tipo: String) -> float:
	return ESC * AJUSTE_TAMANO.get(tipo, 1.0)

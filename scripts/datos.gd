class_name Datos
extends RefCounted
## Datos compartidos del juego: terrenos, unidades, habilidades y dificultades.
## Si necesitan cambiar precios, vida, movimiento, etc., se cambia AQUÍ y nada más.

## Terrenos (el dibujo de cada uno está en arte.gd).
const TERRENOS := {
	"llanura": {"nombre": "Llanura", "defensa": 0},
	"bosque": {"nombre": "Bosque", "defensa": 2},
	"montana": {"nombre": "Montaña", "defensa": 3},
	"agua": {"nombre": "Agua", "defensa": 0},
	"centro": {"nombre": "Centro Urbano", "defensa": 3},
	"cuartel": {"nombre": "Cuartel", "defensa": 2},
	"aldea": {"nombre": "Aldea", "defensa": 2},
}

## Créditos que da cada edificio propio (cuartel, base o ciudad) al empezar el turno.
const INGRESO_POR_EDIFICIO := 200
## Población: máximo de unidades = BASE + 1 por cada edificio propio.
const POBLACION_BASE := 3
## Tope de población según la edad del Centro Urbano: con la Edad I no se puede pasar de 5 unidades,
## así que para tener un ejército grande hay que subir de edad.
const TOPE_POBLACION := [5, 8, 12]
## Descuento al subir de edad si el rival ya va más adelante (para poder alcanzarlo).
const DESCUENTO_ALCANCE := 0.35
## Última edad en la que se puede comprar una unidad (vacío: todas siguen disponibles).
const EDAD_MAX_UNIDAD := {}

## Vida que recupera una unidad que empieza el turno en un edificio propio.
const CURACION := 2

## Defensa extra (niveles, cada uno quita 10 % de daño) de una unidad dentro de un edificio PROPIO.
## Se suma a la defensa normal del terreno. La infantería es la que mejor se atrinchera.
const BONO_DEFENSA_PROPIO := {"infanteria": 2, "caballeria": 1, "catapulta": 1, "arquero": 1,
	"dragon": 0, "torre": 0, "muro": 0, "maravilla": 0}

## Puntos para capturar cada edificio (la infantería suma su vida por turno: 10 con vida completa).
## Aldea y cuartel: 2 turnos. Centro Urbano: 5 turnos.
const PUNTOS_CAPTURA := {"aldea": 20, "cuartel": 20, "centro": 50}

## Tregua: en los primeros turnos nadie puede atacar ni capturar un Centro Urbano
## (sí se puede pelear entre unidades), para que dé tiempo de comprar y subir de edad.
const TURNOS_TREGUA := 6

## El Centro Urbano también se puede destruir a golpes: tiene esta vida en la Edad Medieval...
const VIDA_CENTRO := 60
## ...y gana esta vida extra cada vez que sube de edad.
const VIDA_CENTRO_POR_EDAD := 20

## Maravilla (forma de ganar opcional): si tu Maravilla resiste esta cantidad de turnos, ganas.
const TURNOS_MARAVILLA := 8
## La Maravilla se construye en tu mitad del mapa, cerca del medio: en casillas cuya distancia a
## los dos Centros Urbanos difiere en esto como mucho (fácil de atacar, difícil de defender).
const COLUMNAS_MARAVILLA := 3
## Reliquias (forma de ganar opcional): quien controle todas las reliquias esta cantidad de turnos seguidos, gana.
const TURNOS_RELIQUIAS := 5
## Las reliquias están escondidas por todo el mapa: un reino las ve cuando
## alguna de sus unidades llega a esta distancia.
const DISTANCIA_DESCUBRIR_RELIQUIA := 2
## Cuántas reliquias hay (en pares: cada una tiene su gemela en el lado espejo del mapa).
const NUM_RELIQUIAS := 4
## Distancia mínima de una reliquia a los Centros Urbanos y entre reliquias.
const DISTANCIA_RELIQUIAS := 5
## ...y cada unidad sana le quita esto por ataque (menos si está herida). Unos 6 ataques en total.
const DANO_ESTRUCTURA := {"infanteria": 3, "caballeria": 5, "catapulta": 6, "dragon": 5,
	"arquero": 3, "torre": 0, "muro": 0, "maravilla": 0}

const TERRESTRE := {"llanura": 1, "bosque": -1, "montana": -1, "agua": -1, "centro": 1, "cuartel": 1, "aldea": 1}

## Unidades.
## Movimiento basado en velocidades históricas de marcha: a pie unos 25-30 km por día,
## a caballo el doble, y las máquinas de asedio (tiradas por bueyes) la mitad que a pie.
## Por eso: caballería 6, vikingo y arquero 3, catapulta 2. Las criaturas voladoras, 6.
## "costo_terreno": cuántos puntos de movimiento gasta entrar a cada terreno (-1 = no puede).
## "aerea": vuela (ignora el terreno y no recibe defensa de él).
## "vision": cuántas casillas ve (para la niebla).
const UNIDADES := {
	"infanteria": {
		"nombre": "Caballero", "precio": 1000, "vida_max": 10, "movimiento": 3,
		"rango_min": 1, "rango_max": 1, "vision": 2,
		"costo_terreno": {"llanura": 1, "bosque": 2, "montana": 2, "agua": -1, "centro": 1, "cuartel": 1, "aldea": 1},
	},
	"caballeria": {
		"nombre": "Caballería", "precio": 3000, "vida_max": 10, "movimiento": 6,
		"rango_min": 1, "rango_max": 1, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"catapulta": {
		"nombre": "Catapulta", "precio": 2500, "vida_max": 10, "movimiento": 2,
		"rango_min": 2, "rango_max": 3, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"dragon": {
		"nombre": "Dragón", "precio": 3500, "vida_max": 10, "movimiento": 6,
		"rango_min": 1, "rango_max": 1, "vision": 3, "aerea": true,
		"costo_terreno": {"llanura": 1, "bosque": 1, "montana": 1, "agua": 1, "centro": 1, "cuartel": 1, "aldea": 1},
	},
	"arquero": {
		"nombre": "Arquero", "precio": 2000, "vida_max": 10, "movimiento": 3,
		"rango_min": 1, "rango_max": 2, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"torre": {
		"nombre": "Torre", "precio": 2500, "vida_max": 10, "movimiento": 0,
		"rango_min": 1, "rango_max": 2, "vision": 3, "construccion": true,
		"costo_terreno": TERRESTRE,
	},
	# El muro no se mueve ni ataca: bloquea el paso y aguanta mucho (vida 20).
	# No cuenta para la población. Las catapultas son las que mejor lo rompen.
	"muro": {
		"nombre": "Muro", "precio": 600, "vida_max": 20, "movimiento": 0,
		"rango_min": 1, "rango_max": 0, "vision": 1, "construccion": true, "sin_poblacion": true,
		"costo_terreno": TERRESTRE,
	},
	# Maravilla: solo en la Edad Arcana y si la partida tiene activada la victoria por Maravilla.
	# Una por reino. Si resiste TURNOS_MARAVILLA turnos, su dueño gana.
	"maravilla": {
		"nombre": "Maravilla", "precio": 9000, "vida_max": 40, "movimiento": 0,
		"rango_min": 1, "rango_max": 0, "vision": 2, "construccion": true, "sin_poblacion": true,
		"costo_terreno": TERRESTRE,
	},
}

## El muro se puede construir hasta esta distancia del Centro Urbano.
const DISTANCIA_MURO := 4

## La torre solo se puede construir a esta distancia (o menos) de tu cuartel general.
const DISTANCIA_TORRETA := 2

## Daño base, tomado de la tabla de Advanced Wars (DS): DANO_BASE[atacante][objetivo] = % de la vida
## que le quita una unidad sana a otra en llanura. 0 = no lo puede atacar.
## Ej.: un caballería le quita 75 % a una infantería; la asedio no le puede disparar a un dragón.
## La torre no existe en Advanced Wars: sus valores son nuestros.
const DANO_BASE := {
	"infanteria":  {"infanteria": 55, "caballeria": 5,  "catapulta": 15, "dragon": 7,   "arquero": 5,  "torre": 10, "muro": 15, "maravilla": 12},
	"caballeria":      {"infanteria": 75, "caballeria": 55, "catapulta": 70, "dragon": 10,  "arquero": 65, "torre": 45, "muro": 12, "maravilla": 12},
	"catapulta":  {"infanteria": 90, "caballeria": 70, "catapulta": 75, "dragon": 0,   "arquero": 75, "torre": 70, "muro": 45, "maravilla": 30},
	"dragon": {"infanteria": 75, "caballeria": 55, "catapulta": 65, "dragon": 65,  "arquero": 25, "torre": 40, "muro": 25, "maravilla": 18},
	"arquero":   {"infanteria": 105, "caballeria": 25, "catapulta": 50, "dragon": 120, "arquero": 45, "torre": 20, "muro": 6, "maravilla": 8},
	"torre":     {"infanteria": 80, "caballeria": 60, "catapulta": 60, "dragon": 60,  "arquero": 60, "torre": 0,  "muro": 0, "maravilla": 15},
	# El muro y la Maravilla no atacan.
	"muro":        {},
	"maravilla":   {},
}
## Desde este daño base se considera que una unidad "le gana" a otra.
const UMBRAL_VENTAJA := 65


static func dano_base(tipo: String, contra: String) -> int:
	return DANO_BASE.get(tipo, {}).get(contra, 0)


static func le_gana(tipo: String, contra: String) -> bool:
	return dano_base(tipo, contra) >= UMBRAL_VENTAJA


## Tipos a los que esta unidad le gana.
static func gana_a(tipo: String) -> Array:
	var lista := []
	for t in UNIDADES:
		if t != tipo and le_gana(tipo, t):
			lista.append(t)
	return lista


static func nombres(tipos: Array) -> String:
	var lista := []
	for t in tipos:
		lista.append(UNIDADES[t]["nombre"])
	return ", ".join(lista) if not lista.is_empty() else "—"


## Tipos de unidad que le ganan a este.
static func pierde_contra(tipo: String) -> Array:
	var lista := []
	for t in UNIDADES:
		if t != tipo and le_gana(t, tipo):
			lista.append(t)
	return lista


## Edades del Centro Urbano. Cada edad tiene sus propias unidades y habilidades.
## Las habilidades con "edad": 0 son comunes y se pueden comprar en todas las edades.
const EDADES := [
	{"nombre": "Edad Medieval", "romano": "I", "unidades": ["infanteria", "arquero", "caballeria", "muro"]},
	{"nombre": "Edad Imperial", "romano": "II", "unidades": ["infanteria", "arquero", "caballeria", "catapulta", "torre", "dragon", "muro"]},
	{"nombre": "Edad Arcana", "romano": "III", "unidades": ["infanteria", "arquero", "caballeria", "catapulta", "torre", "dragon", "muro", "maravilla"]},
]

## Cada unidad es de la edad en que se compró y no cambia después (lo viejo no se actualiza solo).
## Daño que hace, daño que recibe (multiplicador) y precio según la edad de la unidad.
const TIER_DANO := [1.0, 1.4, 1.9]
const TIER_RECIBIDO := [1.0, 0.75, 0.55]
const TIER_PRECIO := [1.0, 1.5, 2.2]

## Cómo se llama cada unidad en cada edad (la misma ficha, otro aspecto).
const NOMBRES_POR_EDAD := {
	"infanteria": ["Vikingo", "Caballero", "Caballero dorado"],
	"caballeria": ["Jinete", "Caballería pesada", "Caballería real"],
	"catapulta": ["Catapulta", "Catapulta", "Catapulta de fuego"],
	"arquero": ["Arquero", "Ballestero", "Mago"],
	"dragon": ["Dragón joven", "Hipogrifo", "Dragón ancestral"],
	"torre": ["Torre", "Torre", "Torre arcana"],
	"muro": ["Empalizada", "Muro de piedra", "Muralla arcana"],
	"maravilla": ["Maravilla", "Maravilla", "Maravilla"],
}


static func nombre_unidad(tipo: String, edad: int) -> String:
	return NOMBRES_POR_EDAD[tipo][clampi(edad, 1, EDAD_MAX) - 1]


static func precio_unidad(tipo: String, edad: int) -> int:
	return int(round(UNIDADES[tipo]["precio"] * TIER_PRECIO[clampi(edad, 1, EDAD_MAX) - 1] / 50.0)) * 50
## Cuánto cuesta subir el Centro Urbano a la edad indicada.
const COSTO_EDAD := {2: 6000, 3: 14000}
const EDAD_MAX := 3


## Edad mínima que pide una unidad para poder comprarse.
static func edad_de_unidad(tipo: String) -> int:
	for i in EDADES.size():
		if tipo in EDADES[i]["unidades"]:
			return i + 1
	return 1


## Nombres de las habilidades que se pueden comprar en una edad (comunes primero).
static func habilidades_de_edad(edad: int) -> Array:
	var lista := []
	for nombre in HABILIDADES:
		if HABILIDADES[nombre]["edad"] == 0:
			lista.append(nombre)
	for nombre in HABILIDADES:
		if HABILIDADES[nombre]["edad"] == edad:
			lista.append(nombre)
	return lista


## Habilidades que se compran en la tienda. El precio sube un 50 % cada vez que se usan.
## "edad": 0 = común a todas; 1, 2, 3 = solo en esa edad.
## "objetivo": qué hay que tocar después de comprarla (""= se usa de una vez).
const HABILIDADES := {
	# ---- comunes ----
	"curacion": {"nombre": "Curación", "precio": 1500, "objetivo": "unidad_herida", "edad": 0,
		"texto": "+5 de vida a una unidad tuya"},
	"marcha": {"nombre": "Marcha forzada", "precio": 2000, "objetivo": "", "edad": 0,
		"texto": "+2 de movimiento a todas tus unidades este turno"},
	# ---- Edad Medieval ----
	"flechas": {"nombre": "Lluvia de flechas", "precio": 1200, "objetivo": "casilla", "edad": 1, "dano": 2,
		"texto": "2 de daño en un área de 7 casillas (no destruye)"},
	"grito": {"nombre": "Grito de guerra", "precio": 1500, "objetivo": "", "edad": 1,
		"texto": "Todas tus unidades pegan 25 % más este turno"},
	# ---- Edad Imperial ----
	"asedio": {"nombre": "Fuego de asedio", "precio": 2000, "objetivo": "enemigo", "edad": 2, "dano": 5,
		"texto": "5 de daño a un enemigo que veas (no destruye)"},
	"meteoros": {"nombre": "Lluvia de meteoros", "precio": 3000, "objetivo": "casilla", "edad": 2, "dano": 3,
		"texto": "3 de daño en un área de 7 casillas (no destruye)"},
	"halcon": {"nombre": "Ojo del halcón", "precio": 1000, "objetivo": "", "solo_niebla": true, "edad": 2,
		"texto": "Un halcón vigila: ves todo el mapa durante este turno"},
	# ---- Edad Arcana ----
	"rayo": {"nombre": "Rayo celestial", "precio": 3500, "objetivo": "enemigo", "edad": 3, "dano": 8,
		"texto": "Se cierra el cielo y cae un rayo gigante: 8 de daño a un enemigo que veas (puede destruirlo)"},
	"cataclismo": {"nombre": "Cataclismo", "precio": 15000, "objetivo": "casilla", "edad": 3,
		"texto": "Destrucción total en un radio de 3 (¡también a lo tuyo!)"},
}
## Bomba nuclear: daño según la distancia al centro (en casillas). Sí puede destruir.
const RADIO_NUCLEAR := 3.2
const DANO_NUCLEAR := [[1.0, 10], [2.0, 8], [3.2, 5]]  # [hasta esta distancia, daño]
const DANO_BOMBARDEO := 3
const BONO_GRITO := 0.25
const VIDA_REPARACION := 5

## Dificultades de la máquina.
## "ingreso": multiplicador de lo que gana la máquina por turno.
## "torpeza": probabilidad de que elija un ataque al azar en vez del mejor.
const DIFICULTADES := {
	"facil": {"nombre": "Fácil", "ingreso": 0.6, "torpeza": 0.5, "max_unidades": 4,
		"retirada": false, "habilidades": false},
	"normal": {"nombre": "Normal", "ingreso": 0.85, "torpeza": 0.15, "max_unidades": 6,
		"retirada": false, "habilidades": false},
	"dificil": {"nombre": "Difícil", "ingreso": 1.15, "torpeza": 0.0, "max_unidades": 8,
		"retirada": true, "habilidades": true},
}

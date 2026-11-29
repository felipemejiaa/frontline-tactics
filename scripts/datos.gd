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
	"cuartel": {"nombre": "Centro Urbano", "defensa": 3},
	"base": {"nombre": "Base", "defensa": 2},
	"ciudad": {"nombre": "Ciudad", "defensa": 2},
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
## Última edad en la que se puede comprar una unidad (la catapulta queda obsoleta en la Industrial).
const EDAD_MAX_UNIDAD := {"artilleria": 2}

## Vida que recupera una unidad que empieza el turno en un edificio propio.
const CURACION := 2

## Defensa extra (niveles, cada uno quita 10 % de daño) de una unidad dentro de un edificio PROPIO.
## Se suma a la defensa normal del terreno. La infantería es la que mejor se atrinchera.
const BONO_DEFENSA_PROPIO := {"infanteria": 2, "tanque": 1, "artilleria": 1, "antiaerea": 1,
	"helicoptero": 0, "torreta": 0}

## Puntos para capturar cada edificio (la infantería suma su vida por turno: 10 con vida completa).
## Ciudad y base: 2 turnos. Centro Urbano: 3 turnos.
const PUNTOS_CAPTURA := {"ciudad": 20, "base": 20, "cuartel": 30}

## El Centro Urbano también se puede destruir a golpes: tiene esta vida...
const VIDA_CENTRO := 30
## ...y cada unidad sana le quita esto por ataque (menos si está herida). Unos 6 ataques en total.
const DANO_ESTRUCTURA := {"infanteria": 3, "tanque": 5, "artilleria": 6, "helicoptero": 5,
	"antiaerea": 3, "torreta": 0}

const TERRESTRE := {"llanura": 1, "bosque": -1, "montana": -1, "agua": -1, "cuartel": 1, "base": 1, "ciudad": 1}

## Unidades.
## "costo_terreno": cuántos puntos de movimiento gasta entrar a cada terreno (-1 = no puede).
## "aerea": vuela (ignora el terreno y no recibe defensa de él).
## "vision": cuántas casillas ve (para la niebla).
const UNIDADES := {
	"infanteria": {
		"nombre": "Caballero", "precio": 1000, "vida_max": 10, "movimiento": 3,
		"rango_min": 1, "rango_max": 1, "vision": 2,
		"costo_terreno": {"llanura": 1, "bosque": 2, "montana": 2, "agua": -1, "cuartel": 1, "base": 1, "ciudad": 1},
	},
	"tanque": {
		"nombre": "Caballería", "precio": 3000, "vida_max": 10, "movimiento": 5,
		"rango_min": 1, "rango_max": 1, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"artilleria": {
		"nombre": "Catapulta", "precio": 2500, "vida_max": 10, "movimiento": 4,
		"rango_min": 2, "rango_max": 3, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"helicoptero": {
		"nombre": "Dragón", "precio": 3500, "vida_max": 10, "movimiento": 6,
		"rango_min": 1, "rango_max": 1, "vision": 3, "aerea": true,
		"costo_terreno": {"llanura": 1, "bosque": 1, "montana": 1, "agua": 1, "cuartel": 1, "base": 1, "ciudad": 1},
	},
	"antiaerea": {
		"nombre": "Arquero", "precio": 2000, "vida_max": 10, "movimiento": 5,
		"rango_min": 1, "rango_max": 1, "vision": 2,
		"costo_terreno": TERRESTRE,
	},
	"torreta": {
		"nombre": "Torre", "precio": 2500, "vida_max": 10, "movimiento": 0,
		"rango_min": 1, "rango_max": 2, "vision": 3, "construccion": true,
		"costo_terreno": TERRESTRE,
	},
}

## La torreta solo se puede construir a esta distancia (o menos) de tu cuartel general.
const DISTANCIA_TORRETA := 2

## Daño base, tomado de la tabla de Advanced Wars (DS): DANO_BASE[atacante][objetivo] = % de la vida
## que le quita una unidad sana a otra en llanura. 0 = no lo puede atacar.
## Ej.: un tanque le quita 75 % a una infantería; la artillería no le puede disparar a un helicóptero.
## La torreta no existe en Advanced Wars: sus valores son nuestros.
const DANO_BASE := {
	"infanteria":  {"infanteria": 55, "tanque": 5,  "artilleria": 15, "helicoptero": 7,   "antiaerea": 5,  "torreta": 10},
	"tanque":      {"infanteria": 75, "tanque": 55, "artilleria": 70, "helicoptero": 10,  "antiaerea": 65, "torreta": 45},
	"artilleria":  {"infanteria": 90, "tanque": 70, "artilleria": 75, "helicoptero": 0,   "antiaerea": 75, "torreta": 70},
	"helicoptero": {"infanteria": 75, "tanque": 55, "artilleria": 65, "helicoptero": 65,  "antiaerea": 25, "torreta": 40},
	"antiaerea":   {"infanteria": 105, "tanque": 25, "artilleria": 50, "helicoptero": 120, "antiaerea": 45, "torreta": 20},
	"torreta":     {"infanteria": 80, "tanque": 60, "artilleria": 60, "helicoptero": 60,  "antiaerea": 60, "torreta": 0},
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
	{"nombre": "Edad Medieval", "romano": "I", "unidades": ["infanteria", "antiaerea", "tanque"]},
	{"nombre": "Edad Imperial", "romano": "II", "unidades": ["infanteria", "antiaerea", "tanque", "artilleria", "torreta", "helicoptero"]},
	{"nombre": "Edad Industrial", "romano": "III", "unidades": ["infanteria", "antiaerea", "tanque", "torreta", "helicoptero"]},
]

## Cada unidad es de la edad en que se compró y no cambia después (lo viejo no se actualiza solo).
## Daño que hace, daño que recibe (multiplicador) y precio según la edad de la unidad.
const TIER_DANO := [1.0, 1.4, 1.9]
const TIER_RECIBIDO := [1.0, 0.75, 0.55]
const TIER_PRECIO := [1.0, 1.5, 2.2]

## Cómo se llama cada unidad en cada edad (la misma ficha, otro aspecto).
const NOMBRES_POR_EDAD := {
	"infanteria": ["Caballero", "Caballero de élite", "Soldado"],
	"tanque": ["Caballería", "Caballería pesada", "Tanque"],
	"artilleria": ["Catapulta", "Catapulta", "Catapulta"],
	"antiaerea": ["Arquero", "Ballestero", "Fusilero"],
	"helicoptero": ["Dragón", "Dragón", "Helicóptero"],
	"torreta": ["Torre", "Torre", "Búnker"],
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
	"reparacion": {"nombre": "Reparación", "precio": 1500, "objetivo": "unidad_herida", "edad": 0,
		"texto": "+5 de vida a una unidad tuya"},
	"marcha": {"nombre": "Marcha forzada", "precio": 2000, "objetivo": "", "edad": 0,
		"texto": "+2 de movimiento a todas tus unidades este turno"},
	# ---- Edad Medieval ----
	"flechas": {"nombre": "Lluvia de flechas", "precio": 1200, "objetivo": "casilla", "edad": 1, "dano": 2,
		"texto": "2 de daño en un área de 7 casillas (no destruye)"},
	"muralla": {"nombre": "Muralla", "precio": 1000, "objetivo": "unidad_propia", "edad": 1,
		"texto": "Una unidad tuya gana +3 de defensa hasta tu próximo turno"},
	"grito": {"nombre": "Grito de guerra", "precio": 1500, "objetivo": "", "edad": 1,
		"texto": "Todas tus unidades pegan 25 % más este turno"},
	"aliento": {"nombre": "Segundo aliento", "precio": 1800, "objetivo": "unidad_usada", "edad": 1,
		"texto": "Una unidad que ya actuó puede moverse y atacar otra vez"},
	# ---- Edad Imperial ----
	"asedio": {"nombre": "Fuego de asedio", "precio": 2000, "objetivo": "enemigo", "edad": 2, "dano": 5,
		"texto": "5 de daño a un enemigo que veas (no destruye)"},
	"bendicion": {"nombre": "Bendición", "precio": 2000, "objetivo": "", "edad": 2,
		"texto": "+2 de vida a todas tus unidades"},
	"ascenso": {"nombre": "Ascenso", "precio": 2500, "objetivo": "unidad_ascender", "edad": 2,
		"texto": "Una unidad tuya sube un rango de veteranía"},
	"paralisis": {"nombre": "Parálisis", "precio": 2200, "objetivo": "enemigo", "edad": 2,
		"texto": "Un enemigo no puede moverse ni atacar en su próximo turno"},
	"radar": {"nombre": "Radar", "precio": 1000, "objetivo": "", "solo_niebla": true, "edad": 2,
		"texto": "Ves todo el mapa durante este turno"},
	# ---- Edad Industrial ----
	"bombardeo": {"nombre": "Bombardeo", "precio": 3500, "objetivo": "casilla", "edad": 3, "dano": 3,
		"texto": "3 de daño en un área de 7 casillas (no destruye)"},
	"blindaje": {"nombre": "Blindaje", "precio": 2500, "objetivo": "", "edad": 3,
		"texto": "Todas tus unidades ganan +2 de defensa hasta tu próximo turno"},
	"paracaidistas": {"nombre": "Paracaidistas", "precio": 4000, "objetivo": "", "edad": 3,
		"texto": "Aparecen 2 soldados gratis junto a tu Centro Urbano (si hay población)"},
	"nuclear": {"nombre": "Bomba nuclear", "precio": 15000, "objetivo": "casilla", "edad": 3,
		"texto": "Destrucción total en un radio de 3 (¡también a lo tuyo!)"},
}
## Bomba nuclear: daño según la distancia al centro (en casillas). Sí puede destruir.
const RADIO_NUCLEAR := 3.2
const DANO_NUCLEAR := [[1.0, 10], [2.0, 8], [3.2, 5]]  # [hasta esta distancia, daño]
const DANO_BOMBARDEO := 3
const CANTIDAD_PARACAIDISTAS := 2
const DEFENSA_MURALLA := 3
const DEFENSA_BLINDAJE := 2
const BONO_GRITO := 0.25
const VIDA_BENDICION := 2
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

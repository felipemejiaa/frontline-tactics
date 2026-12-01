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
	"dragon": 0, "torre": 0, "muro": 0, "maravilla": 0, "milicia": 1}

## Puntos para capturar cada edificio (la infantería suma su vida por turno: 10 con vida completa).
## Aldea y cuartel: 2 turnos. Centro Urbano: 5 turnos.
const PUNTOS_CAPTURA := {"aldea": 20, "cuartel": 20, "centro": 50}


## Vida del Centro Urbano en cada edad (destruirlo es la forma principal de ganar).
const VIDA_CENTRO_EDAD := [150, 220, 300]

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
## (A golpes, cada unidad le quita su ataque × FACTOR_ESTRUCTURA; ver reglas.dano_estructura.)

const TERRESTRE := {"llanura": 1, "bosque": -1, "montana": -1, "agua": -1, "centro": 1, "cuartel": 1, "aldea": 1}

## Unidades.
## Escala: una casilla son unos 100 m de campo de batalla. Velocidades relativas históricas: a
## caballo el doble que a pie y las máquinas de asedio más lentas (caballería 6, a pie 3,
## catapulta 2). Alcances según armas reales: arco 1-2, ballesta 1-3, catapulta 2-4.
## "costo_terreno": cuántos puntos de movimiento gasta entrar a cada terreno (-1 = no puede).
## "aerea": vuela (ignora el terreno y no recibe defensa de él).
## "vision": cuántas casillas ve (para la niebla).
## Vida, ataque, defensa, movimiento, alcance y precio dependen de la edad: ver "ficha" más abajo.
const UNIDADES := {
	"infanteria": {"nombre": "Infantería", "vision": 2,
		"costo_terreno": {"llanura": 1, "bosque": 2, "montana": 2, "agua": -1, "centro": 1, "cuartel": 1, "aldea": 1}},
	"caballeria": {"nombre": "Caballería", "vision": 2, "costo_terreno": TERRESTRE},
	"catapulta": {"nombre": "Catapulta", "vision": 2, "costo_terreno": TERRESTRE},
	"dragon": {"nombre": "Dragón", "vision": 3, "aerea": true,
		"costo_terreno": {"llanura": 1, "bosque": 1, "montana": 1, "agua": 1, "centro": 1, "cuartel": 1, "aldea": 1}},
	"arquero": {"nombre": "Arquero", "vision": 2, "costo_terreno": TERRESTRE},
	"torre": {"nombre": "Torre", "vision": 3, "construccion": true, "costo_terreno": TERRESTRE},
	# El muro no se mueve ni ataca: bloquea el paso. No cuenta para la población.
	# Las catapultas (Asedio) son las que mejor lo rompen.
	"muro": {"nombre": "Muro", "vision": 1, "construccion": true, "sin_poblacion": true, "costo_terreno": TERRESTRE},
	# Maravilla: solo en la Edad Arcana y si la partida tiene activada la victoria por Maravilla.
	# Una por reino. Si resiste TURNOS_MARAVILLA turnos, su dueño gana.
	"maravilla": {"nombre": "Maravilla", "vision": 2, "construccion": true, "sin_poblacion": true, "costo_terreno": TERRESTRE},
	# Milicia: la última línea de defensa. Campesinos armados, baratísimos y débiles, que solo
	# se pueden comprar cuando el enemigo llega a tu Centro Urbano (ver MILICIA_* abajo).
	# No se alejan del Centro y son las únicas que se pueden parar encima de él.
	"milicia": {"nombre": "Milicia", "vision": 2, "milicia": true, "sin_poblacion": true, "costo_terreno": TERRESTRE},
}

## Milicia: se activa cuando un enemigo llega a MILICIA_ALERTA casillas de tu Centro Urbano y no
## tienes unidades a MILICIA_DEFENSA casillas de él, o cuando el enemigo ya está a MILICIA_PELIGRO
## casillas. Una vez activa queda así toda la partida.
const MILICIA_ALERTA := 4
const MILICIA_DEFENSA := 2
const MILICIA_PELIGRO := 2
## Hasta cuántas casillas del Centro Urbano se puede mover la milicia.
const RADIO_MILICIA := 2
## Cuántas milicias puede tener un reino al mismo tiempo.
const MAX_MILICIA := 4

## El muro se puede construir hasta esta distancia del Centro Urbano.
const DISTANCIA_MURO := 4

## La torre solo se puede construir a esta distancia (o menos) de tu cuartel general.
const DISTANCIA_TORRETA := 2

## ---------------------------------------------------------------- estadísticas por unidad
## Cada versión de cada unidad (según la edad en que se compró) tiene sus propios números y
## habilidades, al estilo de Age of Empires + Magic. UNIDADES (arriba) guarda lo que no cambia
## con la edad: terreno que pisa, si vuela, si es construcción, visión...
## [vida, ataque, defensa, movimiento, alcance_min, alcance_max, precio, habilidades]
## Una construcción que no ataca tiene ataque 0 y alcance 0.
const _F := {
	"infanteria": [
		[12, 5, 2, 3, 1, 1, 1000, ["furia", "escudo_madera"]],      # Vikingo
		[15, 6, 4, 3, 1, 1, 1800, ["escudo"]],                      # Caballero
		[20, 8, 5, 3, 1, 1, 3000, ["escudo", "inspirar"]],          # Caballero dorado
	],
	"caballeria": [
		[11, 6, 1, 6, 1, 1, 1600, ["carga"]],                       # Jinete
		[15, 8, 3, 5, 1, 1, 2800, ["carga"]],                       # Caballería pesada
		[19, 10, 4, 6, 1, 1, 4200, ["carga", "arrollar"]],          # Caballería real
	],
	"arquero": [
		[8, 5, 0, 3, 1, 2, 1200, ["alcance", "antiaereo", "cuerpo_debil"]],   # Arquero
		[9, 7, 1, 3, 1, 3, 2200, ["alcance", "antiaereo", "perforante", "cuerpo_debil"]],  # Ballestero
		[10, 8, 1, 3, 1, 3, 3500, ["alcance", "fuego", "perforante", "cupula"]],  # Mago
	],
	"catapulta": [
		[10, 9, 1, 2, 2, 4, 2600, ["asedio"]],                      # (no se vende en la Edad I)
		[10, 9, 1, 2, 2, 4, 2600, ["asedio"]],                      # Catapulta (mangonel)
		[13, 13, 2, 2, 2, 4, 3800, ["asedio", "fuego"]],            # Trebuchet de fuego
	],
	"dragon": [
		[10, 4, 1, 6, 1, 1, 2400, ["volar"]],                       # Dragón joven
		[13, 7, 2, 7, 1, 1, 3000, ["volar", "carga"]],              # Hipogrifo
		[28, 12, 4, 7, 1, 1, 7000, ["volar", "arrollar", "fuego"]], # Dragón ancestral
	],
	"torre": [
		[18, 6, 4, 0, 1, 3, 2500, ["alcance", "automatica"]],       # (no se vende en la Edad I)
		[18, 6, 4, 0, 1, 3, 2500, ["alcance", "automatica"]],       # Torre
		[24, 9, 5, 0, 1, 3, 4000, ["alcance", "automatica", "antiaereo"]],  # Torre arcana
	],
	"muro": [
		[12, 0, 2, 0, 1, 0, 400, []],                               # Empalizada
		[22, 0, 4, 0, 1, 0, 800, []],                               # Muro de piedra
		[30, 0, 6, 0, 1, 0, 1500, []],                              # Muralla arcana
	],
	"milicia": [
		[6, 2, 1, 2, 1, 1, 150, ["milicia"]],                       # Milicia
		[7, 3, 1, 2, 1, 1, 200, ["milicia"]],                       # Milicia
		[8, 3, 2, 2, 1, 1, 250, ["milicia"]],                       # Milicia
	],
	"maravilla": [
		[40, 0, 4, 0, 1, 0, 9000, []],
		[40, 0, 4, 0, 1, 0, 9000, []],
		[40, 0, 4, 0, 1, 0, 9000, []],
	],
}

## Qué hace cada habilidad (para las fichas y la tienda).
const HABILIDADES_UNIDAD := {
	"milicia": ["Milicia", "Última defensa: no se aleja más de 2 casillas de tu Centro Urbano y puede pararse encima de él."],
	"volar": ["Volar", "Ignora el terreno. Solo le pegan y le contestan unidades con Volar o Alcance."],
	"alcance": ["Alcance", "Puede atacar y contestar a unidades que vuelan."],
	"arrollar": ["Arrollar", "Siempre pega primero, también cuando lo atacan. Si mata, no recibe daño."],
	"carga": ["Carga", "+3 de ataque si se movió 3 casillas o más antes de atacar."],
	"escudo": ["Escudo", "Se cubre: recibe la mitad del daño de flechas, virotes y magia."],
	"cupula": ["Cúpula mágica", "Levanta una cúpula: recibe la mitad del daño de flechas, virotes y magia."],
	"perforante": ["Perforante", "Ignora la Defensa del objetivo."],
	"asedio": ["Asedio", "Doble daño a edificios, muros y Centro Urbano."],
	"fuego": ["Fuego", "El objetivo arde: pierde 1 de vida al empezar sus 2 próximos turnos (no lo mata)."],
	"furia": ["Furia", "+2 de ataque si está herido."],
	"escudo_madera": ["Escudo de madera", "Se cubre: recibe 25 % menos de flechas, virotes y magia."],
	"inspirar": ["Inspirar", "Los aliados pegados a esta unidad tienen +1 de ataque."],
	"cuerpo_debil": ["Cuerpo a cuerpo débil", "Pegado al enemigo (1 casilla) pelea con su cuchillo: la mitad de su ataque."],
	"automatica": ["Automática", "Al terminar tu turno dispara sola si no la usaste."],
	"antiaereo": ["Antiaéreo", "Doble daño a unidades que vuelan."],
}
## Números de las habilidades.
const BONO_CARGA := 3
const CASILLAS_CARGA := 3
const BONO_FURIA := 2
const BONO_INSPIRAR := 1
## Escudo de madera (vikingo): cuánto para de flechas, virotes y magia (el Escudo para la mitad).
const PARA_ESCUDO_MADERA := 0.25
## Envenenado: turnos que dura (pierde 1 de vida al empezar cada uno; el veneno SÍ puede matar).
const TURNOS_VENENO := 3
## Electrocutado (Rayo celestial): hasta su próximo turno no contraataca, y en ese turno tiene esto menos de movimiento.
const MOV_ELECTROCUTADO := 2
const TURNOS_FUEGO := 2
## Cada punto de Defensa (de la unidad y del terreno) quita este porcentaje del daño...
const DEFENSA_POR_PUNTO := 0.08
## ...hasta este máximo.
const DEFENSA_MAXIMA := 0.8
## Al Centro Urbano se le pega con esta fracción del ataque (Asedio lo duplica).
const FACTOR_ESTRUCTURA := 0.6

static var _fichas := {}


## Todos los datos de una unidad en una edad: lo de UNIDADES más sus estadísticas.
## Claves: vida_max, ataque, defensa, movimiento, rango_min, rango_max, precio, habilidades...
static func ficha(tipo: String, edad: int) -> Dictionary:
	var e := clampi(edad, 1, EDAD_MAX)
	var clave := "%s_%d" % [tipo, e]
	if not _fichas.has(clave):
		var d: Dictionary = UNIDADES[tipo].duplicate()
		var f: Array = _F[tipo][e - 1]
		d["vida_max"] = f[0]
		d["ataque"] = f[1]
		d["defensa"] = f[2]
		d["movimiento"] = f[3]
		d["rango_min"] = f[4]
		d["rango_max"] = f[5]
		d["precio"] = f[6]
		d["habilidades"] = f[7]
		if "volar" in f[7]:
			d["aerea"] = true
		_fichas[clave] = d
	return _fichas[clave]


static func tiene(tipo: String, edad: int, habilidad: String) -> bool:
	return habilidad in ficha(tipo, edad)["habilidades"]


## Daño aproximado que una unidad sana le hace a otra sana en llanura (para la IA y las fichas).
static func dano_estimado(tipo: String, edad: int, contra: String, edad_contra: int, distancia := 1) -> int:
	var a := ficha(tipo, edad)
	var o := ficha(contra, edad_contra)
	if a["ataque"] <= 0:
		return 0
	if o.get("aerea", false) and not ("volar" in a["habilidades"] or "alcance" in a["habilidades"]):
		return 0
	var atk: float = a["ataque"]
	if distancia == 1 and "cuerpo_debil" in a["habilidades"]:
		atk *= 0.5
	if "asedio" in a["habilidades"] and o.get("construccion", false):
		atk *= 2.0
	if "antiaereo" in a["habilidades"] and o.get("aerea", false):
		atk *= 2.0
	var defensa: float = 0.0 if "perforante" in a["habilidades"] else o["defensa"] * DEFENSA_POR_PUNTO
	var dano: float = atk * (1.0 - minf(defensa, DEFENSA_MAXIMA))
	if ("escudo" in o["habilidades"] or "cupula" in o["habilidades"]) and (distancia >= 2 or tipo == "arquero" and edad >= 3):
		dano *= 0.5
	return maxi(1, int(round(dano)))


## ¿"tipo" le gana a "contra"? (le quita al menos un tercio de la vida y recibe menos de lo que hace)
static func le_gana(tipo: String, contra: String, edad := 1, edad_contra := 1) -> bool:
	var ida := dano_estimado(tipo, edad, contra, edad_contra, ficha(tipo, edad)["rango_max"] if ficha(tipo, edad)["rango_min"] > 1 else 1)
	if ida <= 0:
		return false
	var vuelta := dano_estimado(contra, edad_contra, tipo, edad)
	return float(ida) / ficha(contra, edad_contra)["vida_max"] >= 0.34 and \
		float(ida) / ficha(contra, edad_contra)["vida_max"] > float(vuelta) / ficha(tipo, edad)["vida_max"]


## Tipos (que atacan) a los que esta unidad le gana.
static func gana_a(tipo: String, edad := 1) -> Array:
	var lista := []
	for t in UNIDADES:
		if t != tipo and not UNIDADES[t].get("milicia", false) and le_gana(tipo, t, edad, edad):
			lista.append(t)
	return lista


static func nombres(tipos: Array, edad := 1) -> String:
	var lista := []
	for t in tipos:
		lista.append(nombre_unidad(t, edad))
	return ", ".join(lista) if not lista.is_empty() else "—"


## Tipos de unidad que le ganan a este.
static func pierde_contra(tipo: String, edad := 1) -> Array:
	var lista := []
	for t in UNIDADES:
		if t != tipo and not UNIDADES[t].get("milicia", false) and ficha(t, edad)["ataque"] > 0 and le_gana(t, tipo, edad, edad):
			lista.append(t)
	return lista


## Edades del Centro Urbano. Cada edad tiene sus propias unidades y habilidades.
## Las habilidades con "edad": 0 son comunes y se pueden comprar en todas las edades.
const EDADES := [
	{"nombre": "Edad Medieval", "romano": "I", "unidades": ["infanteria", "arquero", "caballeria", "dragon", "muro", "milicia"]},
	{"nombre": "Edad Imperial", "romano": "II", "unidades": ["infanteria", "arquero", "caballeria", "catapulta", "torre", "dragon", "muro", "milicia"]},
	{"nombre": "Edad Arcana", "romano": "III", "unidades": ["infanteria", "arquero", "caballeria", "catapulta", "torre", "dragon", "muro", "maravilla", "milicia"]},
]

## Cada unidad es de la edad en que se compró y no cambia después (lo viejo no se actualiza solo).
## Sus números salen de su ficha (ver "ficha" arriba).

## Cómo se llama cada unidad en cada edad (la misma ficha, otro aspecto).
const NOMBRES_POR_EDAD := {
	"infanteria": ["Vikingo", "Caballero", "Caballero dorado"],
	"caballeria": ["Jinete", "Caballería pesada", "Caballería real"],
	"catapulta": ["Catapulta", "Catapulta", "Trebuchet de fuego"],
	"arquero": ["Arquero", "Ballestero", "Mago"],
	"dragon": ["Dragón joven", "Hipogrifo", "Dragón ancestral"],
	"torre": ["Torre", "Torre", "Torre arcana"],
	"muro": ["Empalizada", "Muro de piedra", "Muralla arcana"],
	"maravilla": ["Maravilla", "Maravilla", "Maravilla"],
	"milicia": ["Milicia", "Milicia", "Milicia"],
}


static func nombre_unidad(tipo: String, edad: int) -> String:
	return NOMBRES_POR_EDAD[tipo][clampi(edad, 1, EDAD_MAX) - 1]


static func precio_unidad(tipo: String, edad: int) -> int:
	return ficha(tipo, edad)["precio"]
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
## "porcentaje": parte de la vida MÁXIMA del objetivo (así pega parejo a unidades chicas y grandes).
## La Defensa de la unidad y del terreno bajan ese daño (menos el Rayo y el Cataclismo).
## "max_turno": cuántas veces se puede usar en un mismo turno.
## Ninguna habilidad le hace daño al Centro Urbano, salvo el Cataclismo.
const HABILIDADES := {
	# ---- comunes ----
	"curacion": {"nombre": "Curación", "precio": 1500, "objetivo": "unidad_herida", "edad": 0, "porcentaje": 0.4,
		"max_turno": 3, "texto": "Cura el 40 % de la vida de una unidad tuya"},
	"marcha": {"nombre": "Marcha forzada", "precio": 2000, "objetivo": "", "edad": 0, "max_turno": 1,
		"texto": "+2 de movimiento a todas tus unidades este turno"},
	# ---- Edad Medieval ----
	"flechas": {"nombre": "Lluvia de flechas", "precio": 1200, "objetivo": "casilla", "edad": 1, "porcentaje": 0.2,
		"max_turno": 2, "texto": "20 % de daño en un área de 7 casillas (no destruye; el Escudo la para a la mitad)"},
	"grito": {"nombre": "Grito de guerra", "precio": 1500, "objetivo": "", "edad": 1, "max_turno": 1,
		"texto": "+2 de ataque a todas tus unidades este turno"},
	# ---- Edad Imperial ----
	"asedio": {"nombre": "Fuego de asedio", "precio": 2000, "objetivo": "enemigo", "edad": 2, "porcentaje": 0.4,
		"max_turno": 2, "texto": "40 % de daño a un enemigo de tierra que veas y lo deja ardiendo (no destruye; doble a torres y muros)"},
	"meteoros": {"nombre": "Lluvia de meteoros", "precio": 3000, "objetivo": "casilla", "edad": 2, "porcentaje": 0.3,
		"max_turno": 1, "texto": "30 % de daño en un área de 7 casillas y deja ardiendo (no destruye; a lo que vuela, la mitad)"},
	"halcon": {"nombre": "Ojo del halcón", "precio": 1000, "objetivo": "", "solo_niebla": true, "edad": 2, "max_turno": 1,
		"texto": "Un halcón vigila: ves todo el mapa durante este turno"},
	# ---- Edad Arcana ----
	"rayo": {"nombre": "Rayo celestial", "precio": 3500, "objetivo": "enemigo", "edad": 3, "porcentaje": 0.75,
		"max_turno": 2, "texto": "Cae un rayo gigante: 75 % de daño a un enemigo que veas, ignora la Defensa (puede destruirlo). Lo deja electrocutado: no contraataca y se mueve 2 menos"},
	"cataclismo": {"nombre": "Cataclismo", "precio": 15000, "objetivo": "casilla", "edad": 3, "max_turno": 1,
		"texto": "Destrucción total en un radio de 3, también al Centro Urbano (¡y a lo tuyo!)"},
}
## Cataclismo: [hasta esta distancia, parte de la vida máxima que quita] (en el centro destruye).
const RADIO_NUCLEAR := 3.2
const DANO_NUCLEAR := [[1.0, 99.0], [2.0, 0.7], [3.2, 0.45]]
## Daño del Cataclismo al Centro Urbano si cae en su área (parte de su vida máxima).
const CATACLISMO_CENTRO := 0.5
## Grito de guerra: ataque extra.
const ATAQUE_GRITO := 2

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

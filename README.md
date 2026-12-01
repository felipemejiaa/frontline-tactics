# Frontline Tactics

Juego de estrategia por turnos para Android, inspirado en Advanced Wars. Hecho en **Godot 4.3**.

![Captura](docs/captura.png)

## Cómo abrirlo

1. Descargar Godot 4.3 (versión estándar, no la .NET): https://godotengine.org/download/archive/4.3-stable/
2. Abrir Godot → **Importar** → escoger el archivo `project.godot` de esta carpeta.
3. Presionar **F5** (o el botón ▶) para jugar. En el PC el clic del mouse funciona como el toque del celular.

## Cómo se juega (por ahora)

- Toca una unidad azul: se resaltan en azul las casillas a donde puede moverse.
- Toca una casilla resaltada: la unidad se mueve. Si tiene algo que hacer (atacar o capturar) aparece el menú; si no, termina sola.
- Los enemigos con borde rojo se pueden atacar: tócalos y tu unidad va hasta ellos y ataca.
- El número sobre una unidad es su vida (solo aparece si está herida). El daño varía ±1 por suerte.
- **Tienda** (o tocar tu base): comprar unidades. La máquina nunca tiene más de una unidad por encima de ti.
- Toca una unidad roja: se ve en rojo hasta dónde puede llegar.
- **Terminar turno**: juega la máquina (rojo) y luego vuelve tu turno.
- **Ataques animados:** la unidad ataca en el mapa (los arqueros lanzan flechas), con daño flotante y explosión al destruir.
- **Menú**: pausa con Continuar, Nuevo mapa, Sonido Sí/No y Menú principal. En Android el botón "atrás" también abre la pausa. En el menú principal, "Borrar partida guardada" (pide confirmar).

### Terreno

| Terreno | Infantería | Tanque / Artillería | Defensa |
|---|---|---|---|
| Llanura, ciudad, base, cuartel | 1 | 1 | 0 a 3 |
| Bosque | 2 | No puede | 2 |
| Montaña | 2 | No puede | 3 |
| Agua | No puede | No puede | — |

El número es cuántos puntos de movimiento gasta entrar a esa casilla.

## Estrategia

- **Nueva partida:** se elige dificultad (Fácil, Normal, Difícil) y niebla de guerra (Sí/No).
- **Mapa de 32×26:** se arrastra con el dedo para moverlo.
- **Unidades:** Infantería, Tanque, Artillería, Helicóptero (vuela), Antiaérea y Torreta (solo junto a tu cuartel, no se mueve).
- **Quién le gana a quién:** tabla de daño de Advanced Wars en `Datos.DANO_BASE`.
- **Población:** máximo 3 unidades + 1 por cada edificio tuyo.
- **Curación:** +2 de vida al empezar el turno en un edificio propio.
- **Veteranía:** cada unidad destruida da una estrella (+10 % de daño, máximo 3).
- **Flanqueo:** +15 % de daño por cada aliado pegado al enemigo.
- **Atacar en 2 toques:** tocas tu unidad y tocas el enemigo marcado en rojo (encima se ve el daño que le harías; ✖ = lo destruyes). Mantener presionado el enemigo muestra la vista previa completa sin atacar.
- **Enemigos:** al tocarlos se ve en naranja a dónde se mueven y en rojo hasta dónde atacan.
- **Botones:** mantenerlos presionados muestra qué hacen. "Terminar turno" brilla cuando ya no te queda nada por hacer.
- **Sin azar:** cada unidad tiene su ficha (vida, ataque, defensa, movimiento, alcance y habilidades tipo Magic: Volar, Alcance, Arrollar, Carga, Escudo, Perforante, Asedio, Fuego, Furia, Inspirar...) y el daño que muestra la vista previa es exactamente el que se hace. Las torres disparan solas al terminar tu turno.
- **Ataques:** los cuerpo a cuerpo dan un espadazo; arquero (flecha en arco), ballestero (virote), mago (bola de fuego), catapulta (roca, de fuego en la Arcana), torre (flecha o rayo arcano) y dragón (aliento de fuego) lanzan su proyectil.
- **Habilidades con animación grande:** primero sale el cartel y después la acción: flechas y bola de fuego que salen del Centro Urbano (la cámara las sigue), círculo mágico de la Curación, lluvia real de flechas que se clavan, nubes negras y rayo gigante del Rayo celestial, el general que grita en la Marcha forzada, cielo oscuro y meteoros, y el Cataclismo.
- **Mapas de esquina a esquina:** cada partida nueva tiene un mapa distinto (pequeño 29×21, mediano 37×29 o grande 45×33, a elegir en Nueva partida). El azul empieza abajo a la izquierda y el rojo arriba a la derecha: el mapa se genera por mitades y se copia girado media vuelta, así es exactamente justo y hay que cruzarlo entero. Puede tener un río a lo ancho con vados o lagos.
- **Mapa limpio:** las reglas siguen siendo de casillas hexagonales, pero el mapa se dibuja como un terreno continuo: pasto con manchas y pinceladas, bosques tupidos, colinas de roca, lagos con orilla de arena y caminos de tierra que unen los edificios. La cuadrícula solo aparece al seleccionar una unidad. Los árboles que tapan una unidad se vuelven transparentes.
- **Movimiento:** cada unidad camina casilla por casilla con un rebote y polvo en cada paso (a pie más lento, a caballo más rápido). Alcance por turno según velocidades históricas de marcha: caballería 6, vikingo y arquero 3, catapulta 2, voladores 6.
- **Sonido medieval:** suenan al azar las pistas CC0 de `assets/musica/menu/` (tranquilas, en el menú) y `assets/musica/partida/` (con ritmo, en la partida), con un fundido al cambiar (ver CREDITOS.md); si la carpeta no está, una melodía de laúd, flauta, tambor y zanfona sintetizada con `herramientas/generar_sonidos.py`. Todos los efectos son grabaciones CC0 preparadas con `herramientas/preparar_sonidos.py`: golpes, espadas, arco, pasos, monedas, fuego, explosiones, rayos, curación, tambores, cuerno de guerra, un grito de guerra de varios guerreros y melodías cortas de turno, victoria y derrota (varias variantes por efecto, sin graves que saturen el parlante del celular).
- **Grito de guerra:** además del +2 de ataque, las unidades del reino llevan un aura roja durante el turno.
- **Escudo y Cúpula mágica:** el caballero se cubre con el escudo (animación propia) y el mago levanta una cúpula: reciben la mitad del daño de flechas, virotes, magia y Lluvia de flechas.
- **Mover sin esperar:** mientras una unidad camina se puede mover otra, comprar o usar habilidades; si se le ordenó atacar, ataca al llegar. Si llega mientras haces otra cosa, queda pendiente (tócala para darle órdenes).
- **Cráteres:** las habilidades de fuego dejan cráteres quemados con tierra levantada que se borran despacio.
- **Fluidez:** el juego va a 40 cuadros por segundo como máximo (más parejo en el celular).
- **Edades del Centro Urbano** (Tienda → Subir de edad: Imperial 6000 de oro, Arcana 14000). Se empieza con 1000 de oro y cada edificio da 200 por turno. Cada edad desbloquea unidades y **cada unidad conserva la edad en que se compró**: la Imperial pega x1.4 y recibe x0.75, la Arcana pega x1.9 y recibe x0.55, y cuestan 1.5x y 2.2x. **Medieval:** vikingo, jinete, arquero. **Imperial:** caballero, caballería pesada, ballestero, catapulta, torre e hipogrifo (caballo alado que patea con los cascos). **Arcana:** caballero dorado, caballería real, mago, catapulta de fuego (negra con herrajes de oro y bola encendida), torre arcana y dragón ancestral (obsidiana con cuernos de oro y ojos de fuego). Los edificios cambian de aspecto con la edad: el Centro Urbano es una torre blanca que crece en 3 fases (Ultimate Fantasy RTS). La moneda es el oro.
- **Formas de ganar** (se eligen en Nueva partida): destruir el Centro Urbano enemigo (150 de vida en la Edad Medieval, 220 en la Imperial y 300 en la Arcana), **Maravilla** (en la Edad Arcana, se construye en tu mitad cerca del medio del mapa; si resiste 8 turnos, ganas) y **Reliquias** (4 reliquias escondidas por el mapa en pares gemelos, igual de lejos para los dos reinos: cada reino las ve cuando una de sus unidades llega a 2 casillas; quien las controle todas 5 turnos seguidos, gana).
- **Muro** (Tienda, desde la Edad Medieval): empalizada, muro de piedra o muralla arcana según la edad. No se mueve ni ataca, tiene 12, 22 o 30 de vida según la edad, bloquea el paso y **se une solo con tus muros vecinos** (poste + tramos), así que cualquier forma queda como una muralla continua. Se construye como en Age of Empires: en la Tienda eliges Muro, tocas dónde empieza y dónde termina, ves la línea y lo que cuesta, y vuelves a tocar para levantarlo y no cuenta para la población. Se construye hasta 4 casillas del Centro Urbano. Las catapultas lo rompen rápido; pon torres detrás para castigar al que lo golpea. La IA (normal y difícil) levanta muros cuando su Centro Urbano está en peligro.
- **Habilidades** (Tienda): 2 comunes (Curación, Marcha forzada) + 2 por edad. **Medieval:** Lluvia de flechas, Grito de guerra. **Imperial:** Fuego de asedio, Lluvia de meteoros, Ojo del halcón. **Arcana:** Rayo celestial, Cataclismo. El daño es un % de la vida máxima del objetivo (Curación +40 %, Flechas 20 %, Asedio 40 % y doble a torres y muros, Meteoros 30 %, Rayo 75 %, Cataclismo destruye en el centro, 70 % y 45 % en los anillos). La Defensa y el terreno lo bajan (menos al Rayo y al Cataclismo); el Fuego de asedio no le llega a lo que vuela y los meteoros le hacen la mitad. Solo el Cataclismo le pega al Centro Urbano (hasta la mitad de su vida). Cada habilidad tiene un máximo por turno (Marcha, Grito, Meteoros, Halcón y Cataclismo 1; Flechas, Asedio y Rayo 2; Curación 3) y su precio sube 50 % con cada uso.
- **Fichas:** tocar una unidad muestra una ficha corta; mantenerla presionada muestra la completa.
- **Niebla:** negro = sin explorar, gris = explorado sin vista. Pasar por donde hay un enemigo escondido es una emboscada.
- **Centro Urbano** (el edificio con estrella dorada): no se captura ni se puede entrar; se destruye a golpes desde afuera (solo si no hay nadie encima). Las aldeas y cuarteles sí se capturan. Solo la **Milicia** se puede parar encima de tu Centro Urbano (y mientras esté ahí, nadie lo golpea).
- **Milicia** (última línea de defensa): se habilita cuando un enemigo llega a 4 casillas de tu Centro Urbano y no tienes a nadie defendiéndolo, o cuando ya está a 2 casillas; desde ahí queda disponible toda la partida. Campesinos con hacha, baratísimos (150/200/250 de oro según la edad) y débiles, que no se alejan más de 2 casillas del Centro. Máximo 4 a la vez y no cuentan para la población. Se recluta tocando tu Centro Urbano.
- **Ficha del Centro Urbano:** tocar un Centro Urbano (o mantenerlo presionado si hay alguien encima) muestra con barras su vida, su edad y, si es tuyo, la población, el oro, subir de edad y reclutar Milicia. Las fichas de la Tienda también muestran vida, ataque, defensa y movimiento con barras.
- **Avisos:** sale un aviso con cuerno cuando el rojo sube de edad.
- **Estados alterados** (al estilo Dark Souls: salta el ícono con su nombre): **Quemado** (llamas alrededor y un «Tssss» cada vez que quita 1 de vida; nunca mata), **Envenenado** (verde con burbujas moradas; −1 por turno durante 3 turnos y sí puede matar; listo para las futuras hechiceras) y **Electrocutado** (lo deja el Rayo celestial: chispazos azules, no contraataca hasta su turno y en ese turno se mueve 2 menos).
- **Escudo de madera** (vikingo): levanta el escudo y recibe 25 % menos de flechas, virotes y magia. La IA ataca de lejos desde su alcance máximo y rodea el Centro con los de cuerpo a cuerpo sin taparse.
- **Defensa en edificios propios:** una unidad dentro de un edificio de su equipo recibe menos daño (infantería +2 niveles, vehículos +1). Dejar una unidad en tu Centro Urbano impide que lo golpeen hasta derrotarla.
- **Base temporal:** si pierdes tu base o el enemigo la está capturando, el juego elige al azar otro edificio tuyo para comprar.
- **Continuar:** la partida se guarda sola al empezar cada turno tuyo y se borra al terminar. En el menú principal aparece "Continuar (Turno N · dificultad)".
- **Ajustes** (menú principal y pausa): sonido, música, volumen, vibración. Todo se guarda en el celular, igual que la dificultad y la niebla.
- **Logros y estadísticas** (menú principal): 13 logros y las estadísticas de todas tus partidas. No cuentan el tutorial ni las partidas con el truco del dinero.
- **Halo:** lo que brilla es lo que todavía puedes usar (unidades y el lugar donde comprar). Antes de pasar turno, el juego avisa si quedan cosas por hacer.
- **Tienda:** cada unidad y habilidad tiene su ficha (ataque, defensa, alcance, qué hace cada habilidad y contra quién es fuerte o débil) antes de comprar.
- **Habilidades de área** (flechas, meteoros y Cataclismo): el primer toque muestra el área y el daño; otro toque en la misma casilla la lanza.
- **Cómo jugar:** tutorial interactivo paso a paso (`scripts/tutorial.gd`).

## Estructura

```
scenes/menu_principal.tscn  Menú de inicio (Jugar, Cómo jugar, Salir)
scenes/main.tscn        La partida (mapa + HUD + menú de pausa + pantalla de fin)
scripts/menu_principal.gd   Lógica del menú de inicio
scripts/hud.gd          Barra de arriba, letrero de turno, menú de pausa y pantalla de victoria/derrota
scripts/efectos.gd      Chispas y explosiones (partículas)
scripts/sonido.gd       Efectos de sonido y música (`Sonido.reproducir("disparo")`, `Sonido.musica(true)`)
scripts/espectaculo.gd  Proyectiles, meteoros, haces de luz, carteles y el general de la Marcha forzada
assets/sonidos/         Música y efectos (.wav sintetizados, .ogg grabados CC0)
ui/tema.tres            Estilo de botones y paneles (se aplica a todo el juego)
scripts/datos.gd        Datos de terrenos, unidades, ventajas, habilidades y dificultades
scripts/config.gd       Opciones de la partida (dificultad, niebla, tutorial)
scripts/tutorial.gd     Tutorial interactivo de "Cómo jugar"
scripts/game_map.gd     Mapa, edificios y dueños, posiciones de las unidades y cálculo de movimiento
scripts/generador_mapa.gd  Mapas aleatorios simétricos (32×26) con aldeas
scripts/unidad.gd       Una unidad: tipo, equipo, vida, si ya se movió
scripts/resaltado.gd    Dibuja las casillas resaltadas y el cursor
scripts/paisaje.gd      Mapa limpio: suelo continuo (suelo.gdshader) y vegetación; árboles transparentes si tapan una unidad
scripts/main.gd         Toques en pantalla, selección y movimiento
scripts/ia.gd           IA del enemigo (ataca, captura y compra)
scripts/reglas.gd       Reglas: créditos, compra, combate, captura y victoria
tests/                  Prueba automática del movimiento
arte/                       Edificios, unidades y vegetación prerrenderizados (ver CREDITOS.md)
ui/                         Tema de madera y pergamino y tipografía (ver CREDITOS.md)
```

- **Cambiar el tamaño o la cantidad de ciudades, bosques, etc.:** editar `scripts/generador_mapa.gd`.
- **Repetir un mapa:** la consola de Godot muestra la semilla de cada mapa; `nuevo_mapa(semilla)` lo vuelve a generar.
- **Cambiar valores de las unidades:** editar `UNIDADES` en `scripts/datos.gd`.

## Estado y tareas

| Parte | Responsable | Estado |
|---|---|---|
| Mapa de cuadrícula y terrenos | Persona 2 | ✅ Listo |
| Mapas aleatorios con ciudades | Persona 2 | ✅ Listo |
| Selección y movimiento táctil | Persona 2 | ✅ Listo |
| IA del enemigo | Persona 2 | 🟡 Base lista (falta compra de unidades) |
| Turnos, combate, créditos, captura y victoria | Persona 1 | ✅ Listo |
| Menú principal, pausa y pantalla de fin | Persona 2 | ✅ Listo |
| Animaciones y sonido | Persona 2 | ✅ Listo |
| Exportar APK | Persona 3 | ⏳ Pendiente |

### Para la persona 1 (reglas)
- `main.gd` emite la señal `unidad_movida(unidad)` cuando una unidad termina de moverse: ahí va el menú *Atacar / Esperar*.
- `Datos._F` tiene la ficha de cada unidad en cada edad (vida, ataque, defensa, movimiento, alcance, precio y habilidades); `Datos.ficha(tipo, edad)` la devuelve completa.
- `mapa.distancia(a, b)`, `mapa.unidades_de(equipo)` y `mapa.eliminar_unidad(u)` sirven para el combate.
- **Créditos:** `mapa.ingreso_de(equipo)` dice cuánto gana un equipo por turno (1000 por cada edificio suyo, se cambia en `Datos.INGRESO_POR_EDIFICIO`).
- **Capturar ciudades:** `mapa.cambiar_dueno(celda, equipo)` cambia el dueño y el color del edificio. La IA ya manda su infantería hacia las ciudades; falta la acción de capturar.
- `mapa.buscar_edificio("base", "azul")` da la casilla donde aparecen las unidades compradas; para crearlas: `mapa.crear_unidad(tipo, equipo, celda)`.
- La IA emite `ataque_elegido(atacante, objetivo)` cuando decide atacar (ya se movió a la casilla): conectarla a la función de combate, por ejemplo `ia.ataque_elegido.connect(atacar)`.
- **Fin de partida:** cuando alguien gane, llamar `terminar_partida("azul")` o `terminar_partida("rojo")` en `main.gd`; eso muestra la pantalla de victoria o derrota.
- `terminar_turno()` en `main.gd` es temporal: reemplazarlo por el sistema de turnos real.

### Para la persona 3 (visual)
- El HUD está en el nodo `HUD` de `main.tscn` (script `hud.gd`). El juego se dibuja a 480×270 y se escala a la pantalla.
- Colores y estilo de botones: `ui/tema.tres` (se puede abrir y editar visualmente en Godot).
- Para exportar: Proyecto → Exportar → Android (hay que instalar las plantillas de exportación y configurar el SDK de Android).

## Prueba automática

```
godot --headless --path . --script res://tests/prueba_movimiento.gd
godot --headless --path . --script res://tests/prueba_ia.gd
godot --headless --path . --script res://tests/prueba_generador.gd
godot --headless --path . --script res://tests/prueba_menus.gd
godot --headless --path . --script res://tests/prueba_reglas.gd
godot --headless --path . --script res://tests/prueba_animaciones.gd
godot --headless --path . --script res://tests/prueba_estrategia.gd
godot --headless --path . --script res://tests/prueba_tutorial.gd
godot --headless --path . --script res://tests/prueba_ajustes.gd
godot --headless --path . --script res://tests/prueba_conquista.gd
godot --headless --path . --script res://tests/prueba_opciones.gd
godot --headless --path . --script res://tests/prueba_guardado.gd
godot --headless --path . --script res://tests/prueba_progreso.gd
godot --headless --path . --script res://tests/prueba_edades.gd
```

Para revisar el equilibrio hay un simulador de partidas de IA contra IA (imprime resultados, no es una prueba):

```
godot --headless --path . --script res://tests/simular_balance.gd -- 10 1
```

## Créditos

Gráficos y créditos completos: ver [CREDITOS.md](CREDITOS.md) (KayKit, Quaternius y Kenney, todo CC0; tipografías OFL).

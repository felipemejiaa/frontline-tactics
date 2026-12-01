"""Prepara los efectos de sonido grabados (paquetes CC0) para el juego.

Uso:
    python herramientas/preparar_sonidos.py <carpeta_combat> <carpeta_impact> <carpeta_rpg> <carpeta_jingles> <carpeta_voces> <war_horns.wav>
        <carpeta_medieval> <carpeta_choques> <aguila.wav> <relinchos.wav> <resoplidos.wav>
        <catapulta.wav> <fuego_whoosh.flac> <dragon_fuego.wav> <ciclope.wav> <calls_beyond_earth.wav>
        <boom.wav> <cannon_shots.wav> <muffled_explosion.wav> <sizzle.wav> <bubbling.wav>

  carpeta_combat: "Combat Sound Effects Pack" (OpenGameArt, 150gameeffectsounds.zip)
  carpeta_impact: Kenney Impact Sounds (kenney_impact-sounds.zip)
  carpeta_rpg:    Kenney RPG Audio (kenney_rpg-audio.zip)
  carpeta_jingles: Kenney Music Jingles (kenney_music-jingles.zip)
  carpeta_voces:  Warrior Voice Pack de John Carroll (Warrior_Voice_Pack.zip, CC0)
  war_horns.wav:  War Horns de Eldritch Grim (OpenGameArt, CC0)
  carpeta_medieval: "Medieval sound effects - Weapon Textures" de Ben Jaszczak y Brian Nelson
                  (OpenGameArt node 146862, CC0): arcos, flechas, espadas
  carpeta_choques: "Medieval sound effects - Weapon on Weapon" de los mismos autores (CC0)
  aguila.wav:     "Eagle Cry" de kaydinhamby (Freesound 381200, CC0)
  relinchos.wav:  "G38-07-Horse Whinnies" de craigsmith (Freesound 437100, CC0)
  resoplidos.wav: "G38-16-Four Horse Snorts" de craigsmith (Freesound 437111, CC0)
  catapulta.wav:  "R01-03-Catapult Launch and Hit Target" de craigsmith (Freesound 479921, CC0)
  fuego_whoosh:   "Basic Fire whoosh" de LookIMadeAThing (Freesound 260554, CC0)
  dragon_fuego:   "S42-03 Dragon spits fire; breathy roar" de craigsmith (Freesound 675519, CC0)
  ciclope.wav:    "Cyclops Monster" de jonccox (Freesound 191809, CC0)
  calls_beyond_earth.wav: "Calls Beyond Earth" de Resaural (Freesound 466871, CC0)
  boom.wav:       "Cinematic Boom" de rhapsodize (Freesound 255111, CC0)
  cannon_shots:   "Cannon shots" de Andykub (Freesound 415293, CC0)
  muffled:        "Muffled Distant Explosion" de NenadSimic (OpenGameArt, CC0)
  sizzle.wav:     "Sizzle" de roboroo (Freesound 436791, CC0): el «Tssss» del quemado
  bubbling.wav:   "Bubbling" de pillwave (Freesound 423959, CC0): burbujas del envenenado

Las explosiones NO se comprimen ni se saturan (eso hacía la estática del final): solo se
mezclan y se baja todo si el pico pasa de 0.95.

Ojo: las grabaciones de craigsmith empiezan con la voz del archivista que dice el número de la
toma; esa parte se salta siempre.

Para cada efecto toma uno o varios archivos (variantes: el juego elige una al azar),
los pasa a mono, quita los graves que el parlante del celular no puede dar (se distorsionan
y suenan como un chillido), recorta, iguala el volumen y los guarda como OGG en
assets/sonidos/<nombre>.ogg o <nombre>_1.ogg, <nombre>_2.ogg...

Algunos efectos se arman mezclando varias grabaciones (arco, lluvia de flechas,
tambores de guerra, Cataclismo). La música sigue saliendo de generar_sonidos.py.
Necesita ffmpeg, numpy y scipy.
"""
import os
import subprocess
import sys

import numpy as np
from scipy.signal import butter, resample, sosfilt

SR = 44100
DEST = os.path.join(os.path.dirname(__file__), "..", "assets", "sonidos")

# nombre: (lista de (paquete, archivo, desde_seg), volumen RMS objetivo, duración máxima)
C = "combat"
I = "impact"
R = "rpg"
J = "jingles"
V = "voces"
H = "cuerno"
M = "medieval"
W = "choques"
A = "aguila"
RL = "relinchos"
RS = "resoplidos"
CA = "catapulta"
FW = "fuego_whoosh"
DF = "dragon_fuego"
CI = "ciclope"
CB = "calls"
BO = "boom"
CN = "canon_real"
MU = "muffled"
SZ = "sizzle"
BU = "bubbling"
SELECCION = {
    # Interfaz
    "clic": ([(I, "Audio/impactWood_light_000.ogg", 0), (I, "Audio/impactWood_light_001.ogg", 0)], 0.06, 0.3),
    "seleccion": ([(R, "Audio/beltHandle1.ogg", 0), (R, "Audio/beltHandle2.ogg", 0)], 0.07, 0.5),
    "compra": ([(R, "Audio/handleCoins.ogg", 0)], 0.09, 0.9),
    # Movimiento
    "paso": ([(I, f"Audio/footstep_grass_00{i}.ogg", 0) for i in range(5)], 0.07, 0.5),
    # Combate cuerpo a cuerpo
    "golpe": ([(I, f"Audio/impactPlate_medium_00{i}.ogg", 0) for i in range(5)], 0.12, 0.6),
    "critico": ([(I, f"Audio/impactPlate_heavy_00{i}.ogg", 0) for i in range(5)], 0.15, 0.6),
    "destruccion": ([(C, "03_explosions_destruction/explosion_crunch_002_48kHz_16bit_1.26s_e0852ce0_s04.wav", 0)], 0.14, 1.0),
    # Asedio y fuego
    "canon": ([(C, "04_magic_spells/Earth Spell Impact 4_s07.wav", 0.15),
               (C, "04_magic_spells/Earth Spell Impact 2_s07.wav", 0.35)], 0.15, 0.9),
    "fuego": ([(C, "04_magic_spells/Fire Spell Impact 4_s06.wav", 0),
               (C, "04_magic_spells/Fire Spell Impact 5_s06.wav", 0.2)], 0.13, 1.3),
    # Habilidades
    "meteoro": ([(C, "04_magic_spells/Fire Spell Impact 1_s06.wav", 0),
                 (C, "04_magic_spells/Fire Spell Impact 3_s06.wav", 0.15)], 0.14, 1.6),
    "trueno": ([(C, "04_magic_spells/Lightning Spell Impact 1_s06.wav", 0),
                (C, "04_magic_spells/Lightning Spell Impact 3_s06.wav", 0)], 0.13, 3.0),
    "curacion": ([(C, "04_magic_spells/Healing Spell Impact 1_s08.wav", 0)], 0.10, 3.3),
    # Melodías cortas (pizzicato): suben si es bueno, bajan si es malo.
    "turno": ([(J, "Audio/Pizzicato jingles/jingles_PIZZI16.ogg", 0)], 0.10, 1.0),
    "captura": ([(J, "Audio/Pizzicato jingles/jingles_PIZZI10.ogg", 0)], 0.11, 1.2),
    "victoria": ([(J, "Audio/Pizzicato jingles/jingles_PIZZI02.ogg", 0)], 0.13, 1.5),
    "derrota": ([(J, "Audio/Pizzicato jingles/jingles_PIZZI01.ogg", 0)], 0.12, 1.5),
}
def cargar(ruta):
    r = subprocess.run(["ffmpeg", "-v", "quiet", "-i", ruta, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, dtype=np.float32).astype(float)


def limpiar(x, desde, maximo, corte=90):
    x = x[int(desde * SR):]
    # sin graves de menos de 90 Hz: el parlante del celular no los da y se satura
    x = sosfilt(butter(4, corte, "high", fs=SR, output="sos"), x)
    # quitar el silencio del principio y del final
    umbral = np.max(np.abs(x)) * 0.02
    fuertes = np.nonzero(np.abs(x) > umbral)[0]
    if len(fuertes):
        x = x[max(0, fuertes[0] - int(SR * 0.005)):fuertes[-1] + 1]
    x = x[:int(SR * maximo)]
    # bordes suaves para que no haga clic
    a = min(len(x), int(SR * 0.004))
    f = min(len(x), int(SR * 0.04))
    x[:a] *= np.linspace(0, 1, a)
    x[-f:] *= np.linspace(1, 0, f)
    return x


def nivelar(x, rms):
    actual = np.sqrt(np.mean(x ** 2))
    if actual > 0:
        x = x * (rms / actual)
    pico = np.max(np.abs(x))
    if pico > 0.95:  # nunca recortar: si el pico pasa, se baja todo
        x = x * (0.95 / pico)
    return x


def guardar(nombre, x):
    ruta = os.path.join(DEST, nombre + ".ogg")
    subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", ruta],
                   input=x.astype(np.float32).tobytes(), check=True)


def tono(x, factor):
    """Cambia el tono (y la duración): factor > 1 más agudo, < 1 más grave."""
    n = int(len(x) / factor)
    return resample(x, n) if n > 0 else x


def mezclar(largo, capas):
    """capas: lista de (señal, inicio_seg, volumen)."""
    out = np.zeros(int(SR * largo))
    for x, t, v in capas:
        i = int(SR * t)
        if i >= len(out):
            continue
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n] * v
    return out


def fiu(dur, f0, f1, ancho=0.35, silbido=0.25, seed=0):
    """Silbido de una flecha que pasa: ruido filtrado cuya frecuencia baja (efecto Doppler)
    con un tono suave encima, que sube rápido y se apaga."""
    from scipy.signal import butter as _b, sosfilt as _f
    r = np.random.default_rng(seed)
    n = int(SR * dur)
    ruido = r.uniform(-1, 1, n + 2048)
    out = np.zeros(n)
    trozo = 256
    for i in range(0, n, trozo // 2):
        t = i / n
        fc = f0 * (f1 / f0) ** t
        sos = _b(2, [max(80, fc * (1 - ancho)), min(SR / 2 - 200, fc * (1 + ancho))], "band", fs=SR, output="sos")
        seg = _f(sos, ruido[i:i + trozo + 1024])[1024 - (0):][:trozo] if False else _f(sos, ruido[i:i + trozo + 512])[512:512 + trozo]
        seg = seg[: max(0, min(trozo, n - i))]
        out[i:i + len(seg)] += seg * np.hanning(trozo)[: len(seg)]
    tt = np.arange(n) / SR
    frec = f0 * 0.5 * (f1 / f0) ** (tt / dur)
    tono = np.sin(2 * np.pi * np.cumsum(frec) / SR)
    out = out / (np.max(np.abs(out)) + 1e-9) + tono * silbido
    env = np.minimum(1, tt / (dur * 0.35)) ** 1.5 * np.clip((dur - tt) / (dur * 0.65), 0, 1) ** 1.2
    return out * env


def segmentos(x, umbral=0.08, pausa=0.12):
    """Partes con sonido de una grabación con varias tomas: lista de (inicio, fin) en segundos."""
    w = int(SR * 0.01)
    e = np.sqrt(np.convolve(x ** 2, np.ones(w) / w, "same"))[::w]
    on = e > e.max() * umbral
    hueco = int(pausa / 0.01)
    out, i = [], 0
    while i < len(on):
        if on[i]:
            j = i
            while j < len(on) and on[j:j + hueco].any():
                j += 1
            out.append((i * 0.01, j * 0.01))
            i = j
        else:
            i += 1
    return out


def toma(x, n, antes=0.01, despues=0.08, umbral=0.08):
    """La toma número n de una grabación con varias tomas."""
    a, b = segmentos(x, umbral)[n]
    return x[max(0, int((a - antes) * SR)):int((b + despues) * SR)]


def recortar(x, desde, largo, entrada=0.004, salida=0.05):
    x = x[int(desde * SR):int((desde + largo) * SR)].copy()
    a, f = min(len(x), int(SR * entrada)), min(len(x), int(SR * salida))
    x[:a] *= np.linspace(0, 1, a)
    x[-f:] *= np.linspace(1, 0, f)
    return x


def eco(x, retrasos=((0.06, 0.3), (0.13, 0.2), (0.22, 0.12))):
    out = np.concatenate([x, np.zeros(int(SR * 0.3))])
    for r, v in retrasos:
        i = int(SR * r)
        out[i:i + len(x)] += x * v
    return out


def temblor(dur=0.28, f=170.0, seed=0):
    """La varilla de la flecha que vibra después de clavarse (un "bzzz" corto que se apaga)."""
    r = np.random.default_rng(seed)
    t = np.arange(int(SR * dur)) / SR
    x = np.sin(2 * np.pi * f * t) * (0.6 + 0.4 * np.sin(2 * np.pi * 38 * t)) + r.uniform(-0.15, 0.15, len(t))
    return x * np.exp(-t * 14)


def mezclas_nuevas(paquetes):
    """Arco y flechas grabados de verdad, flechas de fuego, águila, hipogrifo y espadas."""
    rng = np.random.default_rng(9)
    def m(archivo, corte=110):
        x = cargar(os.path.join(paquetes[M], archivo))
        return sosfilt(butter(4, corte, "high", fs=SR, output="sos"), x)
    def g(paq, archivo, desde=0.0, maximo=4.0, corte=90):
        return limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo, corte)
    tiro = [recortar(m("English Longbow Shoot.wav"), 0.10, 0.55), recortar(m("English Longbow Shoot.wav"), 1.24, 0.55),
            recortar(m("Scythian Recurve Shoot.wav"), 0.21, 0.5)]
    paso = m("Scythian Recurve Arrow Pass.wav")
    paso2 = m("Scythian Recurve Arrow Passby.wav")
    pesada = m("Scythian Recurve Heavy Arrow Pass.wav")
    # el silbido de la flecha que se aleja / que llega (hasta su punto más fuerte)
    se_va = [recortar(paso, 1.1, 0.45, 0.01, 0.3), recortar(paso2, 3.58, 0.3, 0.01, 0.2), recortar(paso, 1.92, 0.5, 0.01, 0.35)]
    llega = [recortar(paso, 0.8, 0.38, 0.12, 0.02), recortar(paso2, 3.3, 0.33, 0.12, 0.02), recortar(pesada, 2.6, 0.35, 0.12, 0.02)]
    madera = [g(I, f"Audio/impactWood_medium_00{i}.ogg") for i in range(5)]
    sordo = [g(I, f"Audio/impactSoft_medium_00{i}.ogg") for i in range(3)]
    # Disparo: suelta la cuerda y la flecha sale cortando el aire.
    for i in range(3):
        x = mezclar(0.75, [(tiro[i], 0.0, 1.0), (se_va[i], 0.04, 0.8)])
        guardar(f"disparo_{i + 1}", nivelar(x, 0.11))
    # Flecha que llega silbando y se clava ("tunk" de madera, golpe sordo y la varilla vibrando).
    for i in range(3):
        n = len(llega[i]) / SR
        x = mezclar(n + 0.45, [(llega[i], 0.0, 0.9), (madera[i], n - 0.01, 1.0), (sordo[i], n - 0.01, 0.7),
                               (temblor(seed=i, f=150 + 25 * i), n + 0.02, 0.18)])
        guardar(f"flecha_{i + 1}", nivelar(x, 0.12))
    # Ballesta: el mecanismo suelta el virote.
    x = m("Crossbow Shoot.wav")
    a, b = segmentos(x, 0.1)[-1]
    guardar("ballesta", nivelar(mezclar(0.7, [(recortar(x, a - 0.01, 0.45), 0.0, 1.0), (se_va[1], 0.03, 0.6)]), 0.11))
    # Lluvia de flechas de fuego: se encienden, sale la andanada silbando, caen y arden.
    capas = [(g(C, "04_magic_spells/Fire Spell Impact 1_s06.wav", 0, 0.9), 0.0, 0.55)]
    for k in range(3):
        capas.append((tiro[k], 0.25 + k * 0.05, 0.6))
    for k in range(10):
        s_ = [se_va, llega][k % 2][k % 3]
        capas.append((tono(s_, rng.uniform(0.85, 1.2)), rng.uniform(0.3, 1.0), rng.uniform(0.3, 0.6)))
    for k in range(12):
        capas.append((madera[k % 5], rng.uniform(1.1, 1.8), rng.uniform(0.3, 0.7)))
    capas.append((g(C, "04_magic_spells/Fire Spell Impact 2_s06.wav", 0, 1.5), 1.2, 0.5))
    capas.append((g(C, "04_magic_spells/Fire Spell Impact 5_s06.wav", 0, 1.5), 1.45, 0.45))
    x = mezclar(3.0, capas)
    f = int(SR * 0.8)
    x[-f:] *= np.linspace(1, 0, f)
    guardar("lluvia_flechas", nivelar(x, 0.15))
    # Águila (Ojo del halcón): el chillido con eco de montaña.
    guardar("aguila", nivelar(eco(limpiar(cargar(paquetes[A]), 0, 2.2, 150)), 0.12))
    # Hipogrifo: relinchos y un resoplido.
    rel = cargar(paquetes[RL])
    for i, (desde, largo) in enumerate([(18.2, 1.2), (20.4, 0.9), (2.72, 0.75)]):
        x = sosfilt(butter(4, 140, "high", fs=SR, output="sos"), recortar(rel, desde, largo, 0.01, 0.15))
        guardar(f"relincho_{i + 1}", nivelar(x, 0.12))
    x = sosfilt(butter(4, 140, "high", fs=SR, output="sos"), cargar(paquetes[RS]))
    # los primeros 2 segundos son la voz del archivista ("sixteen"): se saltan
    for i, (desde, largo) in enumerate([(4.35, 0.8), (6.15, 0.9), (8.4, 0.85)]):
        guardar(f"resoplido_{i + 1}", nivelar(recortar(x, desde, largo, 0.01, 0.25), 0.10))
    # Espadas: el tajo en el aire y el choque de hojas.
    for i, archivo in enumerate(["Sabre Swing.wav", "Katana Swing.wav", "Spear Swing.wav"]):
        guardar(f"espada_{i + 1}", nivelar(toma(m(archivo), 0), 0.11))
    for i, archivo in enumerate(["Sabre Norse Sword Blade on Blade.wav", "Spear Sabre Blade on Blade.wav",
                                 "Axe Norse Sword Blade on Blade.wav"]):
        x = cargar(os.path.join(paquetes[W], archivo))
        x = sosfilt(butter(4, 120, "high", fs=SR, output="sos"), x)
        y = toma(x, 0, despues=0.25)[:int(SR * 0.7)]
        f = min(len(y), int(SR * 0.15))
        y[-f:] *= np.linspace(1, 0, f)
        guardar(f"choque_{i + 1}", nivelar(y, 0.12))


def mezclas_seleccion(paquetes):
    """Fuego de asedio, dragones y lo que suena al elegir cada unidad."""
    def m(archivo, corte=110):
        return sosfilt(butter(4, corte, "high", fs=SR, output="sos"), cargar(os.path.join(paquetes[M], archivo)))
    def hp(x, corte=90):
        return sosfilt(butter(4, corte, "high", fs=SR, output="sos"), x)
    def g(paq, archivo, desde=0.0, maximo=4.0, corte=90):
        return limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo, corte)
    # Fuego de asedio: la catapulta suelta (crujido y golpe del brazo), la bola ruge en el aire
    # y al final el impacto contra el suelo con la explosión.
    cat = hp(cargar(paquetes[CA]), 70)
    whoosh = hp(cargar(paquetes[FW]), 80)
    guardar("asedio_lanzar", nivelar(mezclar(1.6, [(recortar(cat, 0.05, 1.1, 0.005, 0.4), 0.0, 1.0),
                                                   (recortar(whoosh, 0.0, 1.4, 0.01, 0.5), 0.25, 0.7)]), 0.15))
    guardar("asedio_vuelo", nivelar(recortar(tono(whoosh, 0.8), 0.0, 1.6, 0.05, 0.6), 0.12))
    boom = hp(cargar(paquetes[BO]), 45)
    canon = hp(cargar(paquetes[CN]), 50)
    lejos = hp(cargar(paquetes[MU]), 45)
    disparos = [recortar(canon, a, 1.3, 0.002, 0.5) for a in (3.28, 53.78, 69.58)]
    golpe = recortar(cat, 1.95, 0.8, 0.005, 0.3)
    x = mezclar(3.2, [(disparos[0], 0.0, 1.0), (recortar(boom, 0.0, 3.0, 0.002, 1.2), 0.02, 0.9),
                      (recortar(lejos, 0.0, 3.0, 0.01, 1.2), 0.15, 0.7), (golpe, 0.0, 0.5),
                      (g(C, "04_magic_spells/Fire Spell Impact 2_s06.wav", 0, 1.5), 0.15, 0.35)])
    guardar("asedio_impacto", nivelar(x, 0.17))
    # Explosión común (catapulta, meteoros, bola del mago): un cañonazo real con algo de boom.
    for i in range(3):
        x = mezclar(1.8, [(disparos[i], 0.0, 1.0), (recortar(boom, 0.0, 1.8, 0.002, 0.9), 0.01, 0.45)])
        guardar(f"explosion_{i + 1}", nivelar(x, 0.15))
    # Aliento del dragón: rugido con chorro de fuego.
    df = hp(cargar(paquetes[DF]), 80)
    for i, (desde, largo) in enumerate([(3.9, 1.6), (9.1, 1.6), (25.1, 1.6)]):
        guardar(f"aliento_{i + 1}", nivelar(recortar(df, desde, largo, 0.02, 0.5), 0.13))
    # Rugidos: el dragón joven (cíclope) y el ancestral (Calls Beyond Earth).
    ci = hp(cargar(paquetes[CI]), 70)
    for i, (a, b) in enumerate([(1.6, 3.95), (6.35, 8.3), (13.3, 16.0)]):
        guardar(f"rugido_{i + 1}", nivelar(recortar(ci, a, min(b - a + 0.15, 2.2), 0.01, 0.4), 0.13))
    cb = hp(cargar(paquetes[CB]), 70)
    for i, (a, b) in enumerate([(0.0, 2.6), (5.45, 8.35), (10.85, 13.7)]):
        guardar(f"rugido_ancestral_{i + 1}", nivelar(recortar(cb, a, min(b - a + 0.15, 2.4), 0.01, 0.5), 0.13))
    # Al elegir una unidad: el guerrero contesta, el arco cruje, la ballesta se carga...
    voces = ["yes1", "yes2", "yes3", "yesconfirm1", "yesconfirm2", "here1", "here2", "hut1"]
    for i, n in enumerate(voces):
        guardar(f"voz_{i + 1}", nivelar(g(V, f"Warrior Pack/{n}.wav", 0, 1.0), 0.11))
    arco = m("English Longbow Draw.wav")
    for i, desde in enumerate([0.6, 3.2]):
        guardar(f"arco_tensar_{i + 1}", nivelar(recortar(arco, desde, 0.7, 0.05, 0.25), 0.09))
    guardar("ballesta_cargar", nivelar(recortar(m("Crossbow Place Bolt.wav"), 0.24, 0.45, 0.005, 0.15), 0.10))
    guardar("madera", nivelar(recortar(tono(m("Crossbow Set Nut Against Sear.wav"), 0.75), 0.25, 0.9, 0.01, 0.3), 0.10))
    guardar("magia", nivelar(g(C, "04_magic_spells/Healing Spell Impact 3_s08.wav", 0, 1.2), 0.09))
    guardar("piedra", nivelar(g(I, "Audio/impactMining_002.ogg", 0, 0.6), 0.09))


def mezclas(paquetes):
    """Efectos armados con varias grabaciones."""
    rng = np.random.default_rng(5)
    def g(paq, archivo, desde=0.0, maximo=4.0, corte=90):
        return limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo, corte)
    madera_l = [g(I, f"Audio/impactWood_light_00{i}.ogg") for i in range(5)]
    madera_m = [g(I, f"Audio/impactWood_medium_00{i}.ogg") for i in range(5)]
    # Brillo mágico (reliquia encontrada).
    guardar("coro_1", nivelar(g(C, "04_magic_spells/Healing Spell Impact 14_s08.wav", 0, 2.5), 0.11))
    guardar("coro_2", nivelar(g(C, "04_magic_spells/Healing Spell Impact 15_s08.wav", 0, 2.5), 0.11))
    # Tambores de guerra: golpes sordos con ritmo de marcha.
    bombo = [tono(g(I, f"Audio/impactSoft_heavy_00{i}.ogg", corte=70), 1.3) for i in range(5)]
    golpe = [g(I, f"Audio/impactPunch_heavy_00{i}.ogg", corte=70) for i in range(3)]
    ritmo = [(0.0, 1.0), (0.3, 0.6), (0.45, 0.6), (0.75, 1.0), (1.2, 1.0), (1.5, 0.6), (1.65, 0.6), (1.95, 1.0), (2.25, 0.8), (2.4, 1.1)]
    capas = []
    for k, (t, v) in enumerate(ritmo):
        capas.append((bombo[k % 5], t, v))
        capas.append((golpe[k % 3], t, v * 0.6))
    guardar("tambores", nivelar(mezclar(3.0, capas), 0.17))
    # Cataclismo: boom de película, cañonazos encima, un estruendo lejano y escombros que caen.
    # Sin saturar (la compresión fuerte era la que hacía la estática del final).
    boom = sosfilt(butter(4, 45, "high", fs=SR, output="sos"), cargar(paquetes[BO]))
    canon = sosfilt(butter(4, 50, "high", fs=SR, output="sos"), cargar(paquetes[CN]))
    lejos = sosfilt(butter(4, 45, "high", fs=SR, output="sos"), cargar(paquetes[MU]))
    capas = [
        (recortar(boom, 0.0, 4.0, 0.002, 1.5), 0.0, 1.0),
        (recortar(canon, 69.58, 1.4, 0.002, 0.6), 0.0, 0.9),
        (recortar(canon, 3.28, 1.4, 0.002, 0.6), 0.35, 0.7),
        (recortar(canon, 53.78, 1.4, 0.002, 0.6), 0.8, 0.6),
        (recortar(lejos, 0.0, 3.5, 0.01, 1.5), 0.4, 0.9),
        (g(C, "04_magic_spells/Fire Spell Impact 2_s06.wav", 0.7), 1.1, 0.4),
    ]
    for i in range(8):
        capas.append((madera_l[i % 5], rng.uniform(1.2, 2.8), rng.uniform(0.1, 0.25)))
    x = mezclar(4.2, capas)
    f = int(SR * 1.0)
    x[-f:] *= np.linspace(1, 0, f) ** 1.5
    guardar("cataclismo", nivelar(x, 0.24))
    # Cuerno de guerra: la primera llamada de "War Horns".
    x = limpiar(cargar(paquetes[H]), 0.4, 4.2)
    f = int(SR * 0.8)
    x[-f:] *= np.linspace(1, 0, f)
    guardar("cuerno", nivelar(x, 0.14))
    # Grito de guerra: varios guerreros gritando a la vez (voces con tonos y tiempos distintos).
    voz = lambda n: g(V, "Warrior Pack/" + n, 0, 2.0)
    capas = [(voz("heavyattack2.wav"), 0.0, 1.0), (tono(voz("heavyattack3.wav"), 0.9), 0.06, 0.8),
             (tono(voz("angry4.wav"), 1.07), 0.12, 0.6), (tono(voz("heavyattack2.wav"), 0.82), 0.18, 0.55),
             (tono(voz("attack3.wav"), 1.12), 0.1, 0.5), (tono(voz("heavyattack3.wav"), 1.15), 0.22, 0.45)]
    x = mezclar(2.0, capas)
    eco = np.zeros_like(x)
    for retraso, v in [(0.07, 0.35), (0.13, 0.25), (0.21, 0.15)]:
        i = int(SR * retraso)
        eco[i:] += x[:-i] * v
    x = x + eco
    f = int(SR * 0.5)
    x[-f:] *= np.linspace(1, 0, f)
    guardar("grito", nivelar(x, 0.16))


def mezclas_estados(paquetes):
    """Estados alterados: el chisporroteo del quemado y las burbujas espesas del veneno."""
    def hp(x, corte=90):
        return sosfilt(butter(4, corte, "high", fs=SR, output="sos"), x)
    sz = hp(cargar(paquetes[SZ]), 150)
    for i, f in enumerate([1.0, 0.85, 1.15]):
        guardar(f"chisporroteo_{i + 1}", nivelar(recortar(tono(sz, f), 0.0, 0.7, 0.003, 0.2), 0.11))
    # burbujas: más graves y lentas, para que suenen a veneno espeso y no a vaso de agua
    bu = hp(cargar(paquetes[BU]), 100)
    for i, desde in enumerate([0.1, 1.9, 4.8]):
        x = tono(recortar(bu, desde, 0.9, 0.02, 0.25), 0.7)
        x = sosfilt(butter(2, 2500, "low", fs=SR, output="sos"), x)
        guardar(f"burbujas_{i + 1}", nivelar(x, 0.10))


def main():
    if len(sys.argv) != 22:
        print(__doc__)
        sys.exit(1)
    paquetes = {C: sys.argv[1], I: sys.argv[2], R: sys.argv[3], J: sys.argv[4], V: sys.argv[5], H: sys.argv[6],
                M: sys.argv[7], W: sys.argv[8], A: sys.argv[9], RL: sys.argv[10], RS: sys.argv[11],
                CA: sys.argv[12], FW: sys.argv[13], DF: sys.argv[14], CI: sys.argv[15], CB: sys.argv[16],
                BO: sys.argv[17], CN: sys.argv[18], MU: sys.argv[19], SZ: sys.argv[20], BU: sys.argv[21]}
    for nombre, (fuentes, rms, maximo) in SELECCION.items():
        for i, (paq, archivo, desde) in enumerate(fuentes):
            x = nivelar(limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo), rms)
            guardar(nombre if len(fuentes) == 1 else f"{nombre}_{i + 1}", x)
    mezclas(paquetes)
    mezclas_nuevas(paquetes)
    mezclas_seleccion(paquetes)
    mezclas_estados(paquetes)
    print("listo")


if __name__ == "__main__":
    main()

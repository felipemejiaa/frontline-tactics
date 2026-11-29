"""Prepara los efectos de sonido grabados (paquetes CC0) para el juego.

Uso:
    python herramientas/preparar_sonidos.py <carpeta_combat> <carpeta_impact> <carpeta_rpg> <carpeta_jingles> <carpeta_voces> <war_horns.wav>

  carpeta_combat: "Combat Sound Effects Pack" (OpenGameArt, 150gameeffectsounds.zip)
  carpeta_impact: Kenney Impact Sounds (kenney_impact-sounds.zip)
  carpeta_rpg:    Kenney RPG Audio (kenney_rpg-audio.zip)
  carpeta_jingles: Kenney Music Jingles (kenney_music-jingles.zip)
  carpeta_voces:  Warrior Voice Pack de John Carroll (Warrior_Voice_Pack.zip, CC0)
  war_horns.wav:  War Horns de Eldritch Grim (OpenGameArt, CC0)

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
SELECCION = {
    # Interfaz
    "clic": ([(I, "Audio/impactWood_light_000.ogg", 0), (I, "Audio/impactWood_light_001.ogg", 0)], 0.06, 0.3),
    "seleccion": ([(R, "Audio/beltHandle1.ogg", 0), (R, "Audio/beltHandle2.ogg", 0)], 0.07, 0.5),
    "compra": ([(R, "Audio/handleCoins.ogg", 0)], 0.09, 0.9),
    # Movimiento
    "paso": ([(I, f"Audio/footstep_grass_00{i}.ogg", 0) for i in range(5)], 0.07, 0.5),
    # Combate cuerpo a cuerpo
    "espada": ([(R, "Audio/knifeSlice.ogg", 0), (R, "Audio/knifeSlice2.ogg", 0)], 0.11, 0.6),
    "golpe": ([(I, f"Audio/impactPlate_medium_00{i}.ogg", 0) for i in range(5)], 0.12, 0.6),
    "critico": ([(I, f"Audio/impactPlate_heavy_00{i}.ogg", 0) for i in range(5)], 0.15, 0.6),
    "destruccion": ([(C, "03_explosions_destruction/explosion_crunch_002_48kHz_16bit_1.26s_e0852ce0_s04.wav", 0)], 0.14, 1.0),
    # Asedio y fuego
    "canon": ([(C, "04_magic_spells/Earth Spell Impact 4_s07.wav", 0.15),
               (C, "04_magic_spells/Earth Spell Impact 2_s07.wav", 0.35)], 0.15, 0.9),
    "explosion": ([(C, "03_explosions_destruction/explosion_crunch_000_48kHz_16bit_0.78s_e875be4e_s04.wav", 0),
                   (C, "03_explosions_destruction/explosion_crunch_001_48kHz_16bit_1.36s_5803a7f0_s04.wav", 0),
                   (C, "03_explosions_destruction/explosion_crunch_003_48kHz_16bit_1.55s_4b973e9c_s04.wav", 0)], 0.16, 1.4),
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


def mezclas(paquetes):
    """Efectos armados con varias grabaciones."""
    rng = np.random.default_rng(5)
    def g(paq, archivo, desde=0.0, maximo=4.0, corte=90):
        return limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo, corte)
    silbidos = [g(R, "Audio/knifeSlice.ogg"), g(R, "Audio/knifeSlice2.ogg")]
    madera_l = [g(I, f"Audio/impactWood_light_00{i}.ogg") for i in range(5)]
    madera_m = [g(I, f"Audio/impactWood_medium_00{i}.ogg") for i in range(5)]
    # Arco: la cuerda golpea y la flecha sale silbando ("fiu").
    for i in range(2):
        x = mezclar(0.55, [(madera_l[i], 0.0, 0.45), (fiu(0.32, 3400 - i * 300, 1100, seed=i), 0.02, 1.0),
                           (tono(silbidos[i], 1.2), 0.03, 0.1)])
        guardar(f"disparo_{i + 1}", nivelar(x, 0.11))
    # Flecha que llega silbando y se clava.
    for i in range(3):
        x = mezclar(0.55, [(fiu(0.22, 3000 + i * 250, 1300, seed=10 + i), 0.0, 0.8), (madera_m[i], 0.17, 1.0)])
        guardar(f"flecha_{i + 1}", nivelar(x, 0.11))
    # Lluvia de flechas: muchos "fiu" que se cruzan y después muchos golpes.
    capas = []
    for i in range(16):
        capas.append((fiu(rng.uniform(0.22, 0.4), rng.uniform(2600, 4200), rng.uniform(800, 1400), seed=20 + i),
                      rng.uniform(0.0, 0.8), rng.uniform(0.35, 0.75)))
    for i in range(14):
        capas.append(((madera_m + madera_l)[i % 10], rng.uniform(0.6, 1.7), rng.uniform(0.35, 0.8)))
    guardar("lluvia_flechas", nivelar(mezclar(2.0, capas), 0.15))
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
    # Cataclismo: varias explosiones encima, un estruendo grave y escombros que caen.
    ex = "03_explosions_destruction/"
    capas = [
        (g(C, ex + "explosion_crunch_004_48kHz_16bit_1.98s_b6838d5c_s04.wav", corte=55), 0.0, 1.0),
        (g(C, ex + "explosion_crunch_001_48kHz_16bit_1.36s_5803a7f0_s04.wav", corte=55), 0.0, 0.9),
        (g(C, ex + "explosion_crunch_000_48kHz_16bit_0.78s_e875be4e_s04.wav", corte=55), 0.05, 0.8),
        (g(C, ex + "low_frequency_explosion_000_48kHz_16bit_2s_84586419_s04.wav", corte=50), 0.0, 1.2),
        (g(C, "04_magic_spells/Earth Spell Impact 2_s07.wav", 0.4, corte=60), 0.0, 0.8),
        (g(C, ex + "explosion_crunch_003_48kHz_16bit_1.55s_4b973e9c_s04.wav", corte=55), 0.55, 0.7),
        (g(C, "04_magic_spells/Earth Spell Impact 5_s07.wav", 0.7, corte=60), 0.6, 0.6),
        (g(C, "04_magic_spells/Fire Spell Impact 2_s06.wav", 0.7), 1.1, 0.5),
    ]
    for i in range(8):
        capas.append((madera_l[i % 5], rng.uniform(1.2, 2.8), rng.uniform(0.15, 0.35)))
    x = mezclar(4.0, capas)
    x = np.tanh(x / np.max(np.abs(x)) * 2.2)   # comprimido: suena fuerte todo el tiempo
    f = int(SR * 1.2)
    x[-f:] *= np.linspace(1, 0, f) ** 1.5
    guardar("cataclismo", nivelar(x, 0.30))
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


def main():
    if len(sys.argv) != 7:
        print(__doc__)
        sys.exit(1)
    paquetes = {C: sys.argv[1], I: sys.argv[2], R: sys.argv[3], J: sys.argv[4], V: sys.argv[5], H: sys.argv[6]}
    for nombre, (fuentes, rms, maximo) in SELECCION.items():
        for i, (paq, archivo, desde) in enumerate(fuentes):
            x = nivelar(limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo), rms)
            guardar(nombre if len(fuentes) == 1 else f"{nombre}_{i + 1}", x)
    mezclas(paquetes)
    print("listo")


if __name__ == "__main__":
    main()

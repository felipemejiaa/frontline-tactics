"""Prepara los efectos de sonido grabados (paquetes CC0) para el juego.

Uso:
    python herramientas/preparar_sonidos.py <carpeta_combat> <carpeta_impact> <carpeta_rpg>

  carpeta_combat: "Combat Sound Effects Pack" (OpenGameArt, 150gameeffectsounds.zip)
  carpeta_impact: Kenney Impact Sounds (kenney_impact-sounds.zip)
  carpeta_rpg:    Kenney RPG Audio (kenney_rpg-audio.zip)

Para cada efecto toma uno o varios archivos (variantes: el juego elige una al azar),
los pasa a mono, quita los graves que el parlante del celular no puede dar (se distorsionan
y suenan como un chillido), recorta, iguala el volumen y los guarda como OGG en
assets/sonidos/<nombre>.ogg o <nombre>_1.ogg, <nombre>_2.ogg...

Los efectos musicales (cuernos, tambores, coro, jingles) y los del arco siguen saliendo
de generar_sonidos.py porque en estos paquetes no hay equivalentes medievales.
Necesita ffmpeg, numpy y scipy.
"""
import os
import subprocess
import sys

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
DEST = os.path.join(os.path.dirname(__file__), "..", "assets", "sonidos")

# nombre: (lista de (paquete, archivo, desde_seg), volumen RMS objetivo, duración máxima)
C = "combat"
I = "impact"
R = "rpg"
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
}
# Cataclismo: una explosión larga con un golpe de tierra encima.
NUCLEAR = [(C, "03_explosions_destruction/explosion_crunch_004_48kHz_16bit_1.98s_b6838d5c_s04.wav", 0, 1.0),
           (C, "04_magic_spells/Earth Spell Impact 4_s07.wav", 0.2, 0.7),
           (C, "03_explosions_destruction/explosion_crunch_001_48kHz_16bit_1.36s_5803a7f0_s04.wav", 0, 0.5)]


def cargar(ruta):
    r = subprocess.run(["ffmpeg", "-v", "quiet", "-i", ruta, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, dtype=np.float32).astype(float)


def limpiar(x, desde, maximo):
    x = x[int(desde * SR):]
    # sin graves de menos de 90 Hz: el parlante del celular no los da y se satura
    x = sosfilt(butter(4, 90, "high", fs=SR, output="sos"), x)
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
    if pico > 0.9:  # nunca recortar: si el pico pasa, se baja todo
        x = x * (0.9 / pico)
    return x


def guardar(nombre, x):
    ruta = os.path.join(DEST, nombre + ".ogg")
    subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", ruta],
                   input=x.astype(np.float32).tobytes(), check=True)


def main():
    if len(sys.argv) != 4:
        print(__doc__)
        sys.exit(1)
    paquetes = {C: sys.argv[1], I: sys.argv[2], R: sys.argv[3]}
    for nombre, (fuentes, rms, maximo) in SELECCION.items():
        for i, (paq, archivo, desde) in enumerate(fuentes):
            x = nivelar(limpiar(cargar(os.path.join(paquetes[paq], archivo)), desde, maximo), rms)
            guardar(nombre if len(fuentes) == 1 else f"{nombre}_{i + 1}", x)
    capas = [limpiar(cargar(os.path.join(paquetes[p], a)), d, 3.0) * v for p, a, d, v in NUCLEAR]
    mezcla = np.zeros(max(len(c) for c in capas))
    for c in capas:
        mezcla[:len(c)] += c
    guardar("cataclismo", nivelar(mezcla, 0.17))
    print("listo")


if __name__ == "__main__":
    main()

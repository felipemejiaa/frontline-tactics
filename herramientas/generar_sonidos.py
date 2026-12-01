"""Genera los efectos de sonido y la música medieval del juego (síntesis, sin muestras ajenas).
Uso: python generar_sonidos.py carpeta_destino
Instrumentos: laúd (Karplus-Strong), flauta, cuerno, tambor de marco, pandereta,
zanfona (bordón), espadas (metal inarmónico), arcos y fuego (ruido filtrado)."""
import sys, wave
import numpy as np
from scipy.signal import lfilter, butter

SR = 22050
rng = np.random.default_rng(11)
dest = sys.argv[1] if len(sys.argv) > 1 else "."


def t(dur):
    return np.arange(int(SR * dur)) / SR


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def ruido(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def filtro(x, f, tipo="low", orden=2):
    if isinstance(f, (list, tuple)):
        f = [v / (SR / 2) for v in f]
    else:
        f = min(0.99, f / (SR / 2))
    b, a = butter(orden, f, btype=tipo)
    return lfilter(b, a, x)


def env(n, ataque=0.005, caida=None, sostener=None):
    e = np.ones(n)
    a = max(1, min(n, int(SR * ataque)))
    e[:a] = np.linspace(0, 1, a)
    if caida is not None:
        e *= np.exp(-np.arange(n) / (SR * caida))
    if sostener is not None:  # suelta al final
        r = max(1, min(n, int(SR * sostener)))
        e[-r:] *= np.linspace(1, 0, r)
    return e


def mezclar(*capas):
    n = max(int(SR * inicio) + len(c) for c, inicio in capas)
    out = np.zeros(n)
    for c, inicio in capas:
        i = int(SR * inicio)
        if i >= n:
            continue
        fin = min(n, i + len(c))
        out[i:fin] += c[:fin - i]
    return out


def largo(x, dur):
    n = int(SR * dur)
    return np.pad(x, (0, max(0, n - len(x))))[:n] if len(x) < n else x


# ------------------------------------------------------------------ instrumentos

def laud(f, dur, brillo=0.5, vol=1.0):
    """Cuerda pulsada (Karplus-Strong) con un poco de cuerpo de madera."""
    n = int(SR * dur)
    N = max(2, int(SR / f))
    exc = np.zeros(n)
    k = min(N, n)
    exc[:k] = filtro(rng.uniform(-1, 1, k), 1500 + 5000 * brillo)
    g = 0.996
    a = np.zeros(N + 2)
    a[0] = 1.0
    a[N] = -0.5 * g
    a[N + 1] = -0.5 * g
    y = lfilter([1.0], a, exc)
    y = filtro(y, [180, 4500], "band")
    return y * env(n, 0.002, None, 0.03) * vol


def flauta(f, dur, vol=1.0):
    x = t(dur)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * x) * np.clip(x / 0.25, 0, 1)
    fase = 2 * np.pi * f * np.cumsum(vib) / SR
    tono = np.sin(fase) + 0.25 * np.sin(2 * fase) + 0.08 * np.sin(3 * fase)
    aire = filtro(ruido(dur), [f * 0.8, f * 3], "band") * 0.25
    return (tono + aire) * env(len(x), 0.04, None, 0.06) * vol


def cuerno(f, dur, vol=1.0, brillo=1.0):
    """Cuerno / trompa natural: diente de sierra filtrado que se abre con el soplo."""
    x = t(dur)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 4.5 * x)
    sube = 1 - 0.03 * np.exp(-x / 0.05)  # el tono entra un poco bajo
    fase = np.cumsum(f * vib * sube) / SR
    saw = 2 * (fase % 1.0) - 1
    a = env(len(x), 0.06, None, 0.12)
    # filtro que se abre: mezcla de dos cortes
    oscuro = filtro(saw, f * 2.2)
    claro = filtro(saw, f * 6 * brillo)
    apertura = np.clip(x / 0.15, 0, 1)
    return (oscuro * (1 - apertura * 0.7) + claro * apertura * 0.7) * a * vol


def zanfona(f, dur, vol=1.0):
    """Bordón grave con zumbido (zanfona / gaita)."""
    x = t(dur)
    fase = f * x
    saw = 2 * (fase % 1.0) - 1
    saw2 = 2 * ((fase * 1.5 * 1.002) % 1.0) - 1
    zumbido = 1 + 0.15 * np.sin(2 * np.pi * 7 * x)
    return filtro(saw + 0.6 * saw2, f * 4) * zumbido * vol


def tambor(dur=0.5, f0=120, f1=55, vol=1.0, piel=0.4):
    x = t(dur)
    f = f1 + (f0 - f1) * np.exp(-x / 0.04)
    cuerpo = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-x / 0.18)
    golpe = filtro(ruido(dur), 900) * np.exp(-x / 0.02) * piel
    return (cuerpo + golpe) * vol


def pandereta(dur=0.25, vol=1.0):
    x = t(dur)
    sonajas = filtro(ruido(dur), 6000, "high") * np.exp(-x / 0.06)
    return sonajas * vol


def metal(f, dur, vol=1.0, caida=0.35):
    """Golpe metálico inarmónico (espadas, campanas)."""
    x = t(dur)
    s = np.zeros(len(x))
    for r, a, d in [(1, 1, 1), (2.76, 0.6, 0.7), (5.4, 0.4, 0.5), (8.93, 0.25, 0.3), (13.3, 0.15, 0.2)]:
        s += a * np.sin(2 * np.pi * f * r * x + rng.uniform(0, 6)) * np.exp(-x / (caida * d))
    return s * vol


def silbido(dur, f_ini, f_fin, ancho=0.5, vol=1.0):
    """Ruido de banda que barre (flechas, espadazos, viento)."""
    n = int(SR * dur)
    r = ruido(dur)
    out = np.zeros(n)
    trozos = 24
    for i in range(trozos):
        a, b = i * n // trozos, (i + 1) * n // trozos
        fc = f_ini + (f_fin - f_ini) * i / trozos
        seg = filtro(r[max(0, a - 400):b], [max(60, fc * (1 - ancho)), min(SR / 2 - 100, fc * (1 + ancho))], "band")
        out[a:b] = seg[-(b - a):]
    campana = np.sin(np.pi * np.linspace(0, 1, n)) ** 1.5
    return out * campana * vol


def fuego(dur, vol=1.0):
    x = t(dur)
    rugido = filtro(ruido(dur), 700) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * x + rng.uniform(0, 3)))
    chisporroteo = filtro(ruido(dur), 3000, "high") * (rng.uniform(0, 1, len(x)) > 0.995) * 3
    return (rugido + chisporroteo) * vol


def retumbo(dur, vol=1.0, corte=120):
    x = t(dur)
    return filtro(ruido(dur), corte, orden=3) * 6 * vol


def coro(notas, dur, vol=1.0):
    """Acorde vocal (aaah) con varias voces desafinadas."""
    x = t(dur)
    s = np.zeros(len(x))
    for n in notas:
        for d in (-0.004, 0.0, 0.005):
            f = midi(n) * (1 + d)
            vib = 1 + 0.005 * np.sin(2 * np.pi * (5 + d * 300) * x)
            fase = np.cumsum(f * vib) / SR
            s += 2 * (fase % 1.0) - 1
    voz = filtro(s, [600, 1300], "band") * 1.5 + filtro(s, [250, 800], "band")
    return voz * env(len(x), 0.4, None, 0.5) * vol


def reverb(x, mezcla=0.25, cola=1.2):
    """Eco de salón de castillo (retardos simples con filtro)."""
    out = np.pad(x, (0, int(SR * cola)))
    seco = out.copy()
    for d, g in [(0.047, 0.5), (0.071, 0.42), (0.113, 0.35), (0.163, 0.28), (0.241, 0.2), (0.337, 0.14)]:
        i = int(SR * d)
        eco = np.zeros_like(out)
        eco[i:] = seco[:-i] * g
        out += filtro(eco, 3500) * mezcla * 2
    return out


def norm(x, pico=0.9):
    m = np.max(np.abs(x))
    return x / m * pico if m > 0 else x


# Estos ya no se sintetizan: son grabaciones CC0 (ver preparar_sonidos.py).
GRABADOS = {"turno", "captura", "victoria", "derrota", "sirena", "coro", "disparo", "flecha", "lluvia_flechas", "coro", "tambores", "clic", "seleccion", "compra", "paso", "espada", "golpe", "critico", "destruccion",
            "canon", "explosion", "fuego", "meteoro", "trueno", "curacion", "cataclismo"}


def guardar(nombre, x, pico=0.9, bordes=True, comp=0.0):
    if nombre in GRABADOS:
        return
    x = norm(np.asarray(x, dtype=float), 1.0)
    if comp > 0:  # compresor suave: sube lo bajo sin pasar el pico
        x = np.tanh(x * comp) / np.tanh(comp)
    x = x * pico
    # quitar silencio final y suavizar los bordes
    n_f = min(len(x), int(SR * 0.004)) if bordes else 0
    if n_f:
        x[:n_f] *= np.linspace(0, 1, n_f)
        x[-n_f:] *= np.linspace(1, 0, n_f)
    datos = (x * 32767).astype(np.int16)
    with wave.open(f"{dest}/{nombre}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(datos.tobytes())


# ------------------------------------------------------------------ efectos

def efectos():
    # Toque de madera (botones)
    x = t(0.06)
    guardar("clic", (np.sin(2 * np.pi * 900 * x) + 0.5 * filtro(ruido(0.06), [1500, 4000], "band")) * np.exp(-x / 0.012), 0.6)
    # Selección: pulsación de laúd
    guardar("seleccion", reverb(laud(midi(69), 0.5) + 0.6 * laud(midi(76), 0.5), 0.2, 0.3), 0.6)
    # Pasos: cascos / botas sobre tierra
    pasos = [tambor(0.12, 260, 90, 1.0, 0.9) + filtro(ruido(0.12), 1200) * np.exp(-t(0.12) / 0.02) for _ in range(4)]
    guardar("paso", mezclar((pasos[0], 0), (pasos[1] * 0.8, 0.13), (pasos[2], 0.27), (pasos[3] * 0.8, 0.4)), 0.7)
    # Monedas: tintineo
    m = mezclar(*[(metal(rng.uniform(2200, 3200), 0.35, 1, 0.12), i * 0.06 + rng.uniform(0, 0.02)) for i in range(5)])
    guardar("compra", reverb(m, 0.15, 0.3), 0.7)
    # Espadazo al aire
    guardar("espada", silbido(0.28, 900, 2600, 0.6), 0.8)
    # Arco: cuerda + flecha que silba
    cuerda = laud(midi(45), 0.25, 0.2) * 1.5
    guardar("disparo", mezclar((cuerda, 0), (silbido(0.35, 2500, 1200, 0.3) * 0.7, 0.03)), 0.8)
    guardar("flecha", silbido(0.3, 3000, 1500, 0.3), 0.7)
    # Golpe de espada contra escudo / armadura
    choque = metal(520, 0.6, 1, 0.25) + filtro(ruido(0.6), 2500, "high") * np.exp(-t(0.6) / 0.03) * 1.5
    guardar("golpe", reverb(mezclar((silbido(0.12, 1200, 2500) * 0.5, 0), (choque, 0.08)), 0.2, 0.4), 0.9, comp=4.0)
    # Crítico: choque más grande y grave
    grande = metal(380, 0.9, 1, 0.4) + metal(610, 0.9, 0.7, 0.3) + largo(tambor(0.5, 150, 50, 1.2), 0.9)
    guardar("critico", reverb(mezclar((silbido(0.15, 800, 3000) * 0.6, 0), (grande, 0.1)), 0.3, 0.6), 0.95)
    # Unidad destruida: golpe sordo, metal que cae y polvo
    caida = mezclar((tambor(0.6, 110, 40, 1.5), 0), (metal(300, 0.6, 0.6, 0.2), 0.05),
                    (metal(450, 0.4, 0.4, 0.15), 0.25), (filtro(ruido(0.8), 600) * np.exp(-t(0.8) / 0.25), 0.05))
    guardar("destruccion", reverb(caida, 0.3, 0.6), 0.95)
    # Catapulta: crujido de madera y lanzamiento
    cruje = filtro(ruido(0.25), [300, 1200], "band") * (np.sin(2 * np.pi * 40 * t(0.25)) > 0.6)
    guardar("canon", mezclar((cruje, 0), (tambor(0.4, 90, 45, 1.4, 0.8), 0.18), (silbido(0.5, 400, 900) * 0.6, 0.2)), 0.9)
    # Explosión de fuego
    guardar("explosion", reverb(mezclar((retumbo(1.0) * np.exp(-t(1.0) / 0.3), 0), (fuego(0.8) * np.exp(-t(0.8) / 0.25), 0)), 0.2, 0.5), 0.95, comp=5.0)
    # Bola de fuego / aliento de dragón
    guardar("fuego", fuego(0.7) * env(int(SR * 0.7), 0.05, None, 0.3), 0.8, comp=4.0)
    # Captura: fanfarria corta de cuerno
    fan = mezclar((cuerno(midi(62), 0.18), 0), (cuerno(midi(66), 0.18), 0.18), (cuerno(midi(69), 0.6), 0.36))
    guardar("captura", reverb(fan, 0.3, 0.8), 0.8)
    # Turno: llamada de cuerno de dos notas
    guardar("turno", reverb(mezclar((cuerno(midi(57), 0.35, 1, 0.7), 0), (cuerno(midi(62), 0.7, 1, 0.7), 0.35)), 0.35, 1.0), 0.75)
    # Cuerno de guerra grave (alarma del cataclismo, marcha)
    guerra = cuerno(midi(38), 1.6, 1, 0.6) + 0.6 * cuerno(midi(45), 1.6, 1, 0.5)
    guardar("sirena", reverb(guerra, 0.4, 1.5), 0.9)
    # Tambores de guerra
    tam = mezclar(*[(tambor(0.5, 130, 55, 1.0 if i % 4 == 0 else 0.6), i * 0.15) for i in range(8)],
                  (tambor(0.8, 110, 40, 1.6), 1.2))
    guardar("tambores", reverb(tam, 0.25, 0.6), 0.9)
    # Lluvia de flechas: una andanada de silbidos
    lluvia = mezclar(*[(silbido(rng.uniform(0.3, 0.5), rng.uniform(2500, 3800), rng.uniform(900, 1500), 0.25) * rng.uniform(0.4, 1), rng.uniform(0, 0.9)) for _ in range(28)])
    golpes = mezclar(*[(filtro(ruido(0.05), 2000) * np.exp(-t(0.05) / 0.01) * rng.uniform(0.3, 0.8), 0.5 + rng.uniform(0, 0.9)) for _ in range(20)])
    guardar("lluvia_flechas", mezclar((laud(midi(40), 0.5, 0.1) * 2, 0), (lluvia, 0.05), (golpes, 0)), 0.9)
    # Coro celestial (bendición)
    guardar("coro", reverb(coro([62, 66, 69, 74], 2.4) + 0.3 * metal(1760, 2.4, 0.3, 0.8), 0.4, 1.5), 0.85)
    # Curación: arpa que sube, coro suave y campanitas
    arpa = mezclar(*[(laud(midi(n), 1.2, 0.6, 0.8), i * 0.07) for i, n in enumerate([62, 66, 69, 74, 78, 81, 86])])
    campanas = mezclar(*[(metal(midi(n) , 1.0, 0.25, 0.4), 0.55 + i * 0.12) for i, n in enumerate([86, 90, 93])])
    guardar("curacion", reverb(mezclar((arpa, 0), (coro([62, 69, 74, 78], 2.0, 0.5), 0.3), (campanas, 0)), 0.4, 1.2), 0.85)
    # Meteoro cayendo: silbido grave que baja + retumbo
    met = mezclar((silbido(1.1, 1800, 300, 0.4), 0), (fuego(1.1) * np.linspace(0.2, 1, int(SR * 1.1)) * 0.5, 0))
    guardar("meteoro", met, 0.85, comp=4.0)
    # Trueno / temblor (cielo que se oscurece)
    tr = retumbo(2.5, 1, 90) * env(int(SR * 2.5), 0.4, None, 1.2) + filtro(ruido(2.5), 400) * np.exp(-t(2.5) / 0.4) * 0.5
    guardar("trueno", reverb(tr, 0.3, 1.0), 0.95)
    # Cataclismo: impacto enorme
    cat = mezclar((retumbo(3.0, 1.5, 80) * np.exp(-t(3.0) / 1.0), 0), (fuego(2.0) * np.exp(-t(2.0) / 0.6), 0),
                  (tambor(1.2, 80, 30, 2.0), 0), (metal(150, 2.0, 0.4, 0.8), 0.05))
    guardar("cataclismo", reverb(cat, 0.4, 1.5), 0.98, comp=4.0)
    # Victoria: fanfarria de cuernos y tambor
    v = mezclar((cuerno(midi(62), 0.25), 0), (cuerno(midi(62), 0.12), 0.25), (cuerno(midi(66), 0.12), 0.37),
                (cuerno(midi(69), 0.5), 0.5), (cuerno(midi(66), 0.25), 1.0), (cuerno(midi(69), 0.25), 1.25),
                (cuerno(midi(74), 1.2), 1.5), (cuerno(midi(66), 1.2, 0.6), 1.5), (cuerno(midi(69), 1.2, 0.6), 1.5),
                *[(tambor(0.4, 140, 60, 0.7), i * 0.25) for i in range(6)], (tambor(1.0, 120, 40, 1.5), 1.5))
    guardar("victoria", reverb(v, 0.35, 1.5), 0.9)
    # Derrota: laúd triste que baja y bordón grave
    d = mezclar(*[(laud(midi(n), 1.2, 0.3), i * 0.45) for i, n in enumerate([69, 67, 65, 64, 62])],
                (zanfona(midi(38), 3.0, 0.25) * env(int(SR * 3.0), 0.5, None, 1.0), 0))
    guardar("derrota", reverb(d, 0.35, 1.5), 0.8)


# ------------------------------------------------------------------ efectos B ("nuevos")
# Más "foley": golpes secos, cuero, madera y tierra, casi sin timbre metálico.

def golpe_seco(dur=0.25, corte=900, cuerpo=110, vol=1.0):
    x = t(dur)
    sordo = np.sin(2 * np.pi * np.cumsum(cuerpo * (1 + 1.5 * np.exp(-x / 0.02))) / SR) * np.exp(-x / 0.07)
    crack = filtro(ruido(dur), corte) * np.exp(-x / 0.015)
    return (sordo * 1.2 + crack) * vol


def cuero(dur=0.12, vol=1.0):
    x = t(dur)
    return filtro(ruido(dur), [700, 2500], "band") * np.exp(-x / 0.03) * vol


def tierra(dur=0.1, vol=1.0):
    x = t(dur)
    granos = ruido(dur) * (rng.uniform(0, 1, len(x)) > 0.7)
    return filtro(granos, [300, 3000], "band") * np.exp(-x / 0.03) * vol


def efectos_b(carpeta):
    global dest
    viejo = dest
    dest = carpeta
    # clic: pergamino que se pasa
    guardar("clic", filtro(ruido(0.05), [2000, 6000], "band") * np.exp(-t(0.05) / 0.01), 0.45)
    # selección: golpecito en un escudo de madera
    guardar("seleccion", reverb(golpe_seco(0.18, 1500, 220, 0.8), 0.15, 0.2), 0.55)
    # pasos: tierra crujiendo
    guardar("paso", mezclar((tierra(0.1), 0), (tierra(0.1, 0.7), 0.16), (tierra(0.1, 0.9), 0.32)), 0.55)
    # compra: bolsa de monedas que cae
    bolsa = mezclar((golpe_seco(0.2, 1200, 140, 0.8), 0), *[(metal(rng.uniform(3000, 4200), 0.12, 0.35, 0.05), 0.01 + i * 0.025) for i in range(6)])
    guardar("compra", bolsa, 0.7)
    # espadazo: aire cortado, corto y seco
    guardar("espada", silbido(0.2, 1500, 3500, 0.5) * np.linspace(0.4, 1, int(SR * 0.2)), 0.75)
    # arco: chasquido de cuerda grave + aire
    cuerda = golpe_seco(0.15, 2500, 80, 1.0)
    guardar("disparo", mezclar((cuerda, 0), (silbido(0.25, 1800, 900, 0.3) * 0.5, 0.02)), 0.8)
    guardar("flecha", mezclar((silbido(0.2, 2200, 1200, 0.3) * 0.6, 0), (golpe_seco(0.1, 1800, 160, 0.5), 0.18)), 0.7)
    # golpe: impacto sordo en escudo/cuero, con un toque de metal muy corto
    imp = mezclar((golpe_seco(0.3, 1200, 95, 1.2), 0), (cuero(0.12, 0.8), 0), (metal(700, 0.08, 0.25, 0.03), 0))
    guardar("golpe", reverb(imp, 0.15, 0.3), 0.9, comp=3.0)
    # crítico: golpe grande con crujido
    crit = mezclar((golpe_seco(0.45, 1500, 70, 1.6), 0), (cuero(0.2, 1.0), 0), (filtro(ruido(0.2), 3000, "high") * np.exp(-t(0.2) / 0.02), 0.01))
    guardar("critico", reverb(crit, 0.25, 0.5), 0.95, comp=3.0)
    # destrucción: crujido y caída de escombros
    escombros = mezclar(*[(golpe_seco(0.2, 800, rng.uniform(70, 140), rng.uniform(0.4, 0.9)), rng.uniform(0, 0.5)) for _ in range(7)])
    guardar("destruccion", reverb(mezclar((golpe_seco(0.6, 600, 55, 1.6), 0), (escombros, 0.08)), 0.3, 0.6), 0.95, comp=3.0)
    # catapulta: madera que cruje y golpe del brazo
    cr = filtro(ruido(0.3), [200, 900], "band") * (0.5 + 0.5 * np.sin(2 * np.pi * 25 * t(0.3)))
    guardar("canon", mezclar((cr * 0.6, 0), (golpe_seco(0.4, 700, 60, 1.6), 0.25), (silbido(0.45, 300, 700) * 0.5, 0.28)), 0.9, comp=2.0)
    # explosión: estallido grave y fuego
    guardar("explosion", reverb(mezclar((golpe_seco(1.0, 300, 45, 2.0), 0), (fuego(0.8) * np.exp(-t(0.8) / 0.3), 0.02)), 0.25, 0.6), 0.95, comp=4.0)
    # captura: redoble corto y golpe de tambor
    redoble = mezclar(*[(tambor(0.15, 220, 120, 0.4 + 0.05 * i, 0.9), i * 0.05) for i in range(10)], (tambor(0.7, 140, 50, 1.4), 0.55))
    guardar("captura", reverb(redoble, 0.3, 0.6), 0.85)
    # turno: gran tambor y gong grave
    guardar("turno", reverb(mezclar((tambor(1.0, 110, 40, 1.5), 0), (metal(95, 1.6, 0.4, 0.9), 0.02)), 0.35, 1.0), 0.8)
    dest = viejo


# ------------------------------------------------------------------ música

BPM = 104
NEGRA = 60 / BPM

# Melodía en Re dórico: (nota MIDI, tiempos); -1 = silencio
A = [[(69, 1), (67, .5), (65, .5), (64, 1), (62, 1)],
     [(64, .5), (65, .5), (67, 1), (69, 2)],
     [(72, 1), (71, .5), (69, .5), (67, 1), (65, 1)],
     [(64, 1), (65, .5), (64, .5), (62, 2)],
     [(69, 1), (72, 1), (74, 1.5), (72, .5)],
     [(71, 1), (69, 1), (67, 2)],
     [(65, 1), (67, .5), (69, .5), (67, 1), (64, 1)],
     [(62, 3), (-1, 1)]]
B = [[(74, 1), (76, .5), (77, .5), (76, 1), (74, 1)],
     [(72, 1), (74, 1), (69, 2)],
     [(72, .5), (71, .5), (69, .5), (67, .5), (65, 1), (67, 1)],
     [(69, 3), (-1, 1)],
     [(74, 1), (72, .5), (71, .5), (69, 1), (67, 1)],
     [(65, 1), (67, 1), (69, 1), (72, 1)],
     [(71, 1), (69, .5), (67, .5), (64, 1), (65, 1)],
     [(62, 3), (-1, 1)]]
ACORDES_A = ["Dm", "C", "F", "Dm", "F", "C", "G", "Dm"]
ACORDES_B = ["Dm", "Am", "G", "Am", "G", "F", "C", "Dm"]
TRIADA = {"Dm": [50, 57, 62, 65], "C": [48, 55, 60, 64], "F": [41, 53, 60, 65], "G": [43, 55, 59, 62], "Am": [45, 52, 57, 60]}


def musica():
    secciones = [(A, ACORDES_A, False), (B, ACORDES_B, True), (A, ACORDES_A, True)]
    compas = 4 * NEGRA
    total = compas * 8 * len(secciones)
    n_total = int(SR * total)
    mel = np.zeros(n_total + SR * 3)
    lau = np.zeros_like(mel)
    per = np.zeros_like(mel)
    bor = np.zeros_like(mel)

    def poner(buf, x, seg):
        i = int(SR * seg)
        fin = min(len(buf), i + len(x))
        buf[i:fin] += x[:fin - i]

    c = 0
    for melodia, acordes, completo in secciones:
        for b in range(8):
            t0 = c * compas
            # melodía (flauta)
            pos = 0.0
            for nota, dur in melodia[b]:
                if nota > 0:
                    poner(mel, flauta(midi(nota), dur * NEGRA * 0.95, 0.5), t0 + pos * NEGRA)
                pos += dur
            # laúd: arpegio en corcheas
            notas = TRIADA[acordes[b]]
            patron = [0, 2, 1, 3, 2, 1, 3, 2]
            for k, p in enumerate(patron):
                vol = 0.55 if k % 2 == 0 else 0.4
                poner(lau, laud(midi(notas[p] + 12), NEGRA * 1.2, 0.35, vol), t0 + k * NEGRA / 2)
            poner(lau, laud(midi(notas[0]), compas, 0.2, 0.6), t0)
            # percusión: tambor de marco + pandereta
            poner(per, tambor(0.4, 140, 60, 0.7), t0)
            poner(per, tambor(0.3, 160, 80, 0.35), t0 + 2.5 * NEGRA)
            poner(per, tambor(0.4, 140, 60, 0.5), t0 + 3 * NEGRA)
            if completo:
                for k in range(4):
                    poner(per, pandereta(0.2, 0.25), t0 + (k + 0.5) * NEGRA)
            c += 1
    # bordón continuo (Re + La graves)
    bor[:n_total] = zanfona(midi(38), total, 0.12)[:n_total] + zanfona(midi(45), total, 0.06)[:n_total]
    mezcla = mel * 0.9 + lau * 0.8 + per * 0.6 + bor
    mezcla = reverb(mezcla, 0.3, 1.5)
    # loop sin cortes: la cola del final se suma al principio
    cola = mezcla[n_total:].copy()
    loop = mezcla[:n_total].copy()
    loop[:len(cola)] += cola[:n_total]
    guardar("musica", loop, 0.7, False)


if __name__ == "__main__":
    import os
    efectos()
    musica()  # la música va antes de los efectos "foley" para que no cambie
    efectos_b(dest)  # los efectos foley reemplazan a los primeros (son los que se quedaron)
    print("listo")

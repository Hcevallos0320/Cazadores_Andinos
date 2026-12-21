"""
generate_soundtrack.py — Compositor y sintetizador DSP de la Banda Sonora Andina Original (59.0 s, 48 kHz Estéreo)
para CAZADORES ANDINOS: LA BASÍLICA (QUITO). 100% original, libre de copyright, sincronizada al segundo con las 8 escenas:
  - Escena 1 (00:00–00:06): El Pacto — Quena solitaria melancólica + viento helado andino + sub-drone en Re menor
  - Escena 2 (00:06–00:14): Plaza Colonial & La Basílica — Campana de iglesia (07.0s) + Charango en arpegios + Quena expresiva
  - Escena 3 (00:14–00:21): Nave Interior y 3 Pisos — Charango rasgueo suave + Quena en registro alto + pad gótico
  - Escena 4 (00:21–00:29): Aya Huma & Bella Aurora — Destello metálico de Parry (23.0s) + Susurro espectral (26.0s) + pulso tenso
  - Escena 5 (00:29–00:36): Torre Dorada (La Tunda) — Puerta pesada de piedra (29.5s) + Zampoña/Rondador + Bombo Legüero solemne
  - Escena 6 (00:36–00:43): Catacumbas y Trono Azul — Zampoña cavernosa en 5tas + Bombo profundo + atmósfera gélida
  - Escena 7 (00:43–00:51): Forja y Ciudad Subterránea — Crescendo épico de Bombos + Charango + Quena + Zampoña en clímax
  - Escena 8 (00:51–00:59): Clímax y Cierre — Impacto masivo de Bombo + estallido de piedra/fuego (51.8s) + eco solitario de Quena
"""

import math
import os
import wave
import numpy as np

SR = 48000
DUR = 59.0
N = int(SR * DUR)

rng = np.random.default_rng(202604)

# Frecuencias en escala pentatónica / menor andina de Re (D minor: D, E, F, G, A, Bb, C)
NOTES = {
    "D2": 73.42, "A2": 110.00, "C3": 130.81, "D3": 146.83, "F3": 174.61,
    "G3": 196.00, "A3": 220.00, "Bb3": 233.08, "C4": 261.63,
    "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.00, "A4": 440.00,
    "Bb4": 466.16, "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46,
    "G5": 783.99, "A5": 880.00,
}


def add_stereo(buf_l: np.ndarray, buf_r: np.ndarray, sig: np.ndarray, t0: float, pan: float = 0.0, gain: float = 1.0):
    i0 = int(t0 * SR)
    if i0 >= N:
        return
    ln = min(len(sig), N - i0)
    if ln <= 0:
        return
    ang = (pan + 1.0) * 0.25 * math.pi
    gl = math.cos(ang) * gain
    gr = math.sin(ang) * gain
    buf_l[i0:i0 + ln] += sig[:ln] * gl
    buf_r[i0:i0 + ln] += sig[:ln] * gr


def lowpass_1pole(x: np.ndarray, cutoff: float) -> np.ndarray:
    rc = 1.0 / (2.0 * math.pi * max(20.0, cutoff))
    dt = 1.0 / SR
    a = dt / (rc + dt)
    out = np.empty_like(x)
    y = 0.0
    for i in range(len(x)):
        y += a * (x[i] - y)
        out[i] = y
    return out


def bandpass_simple(x: np.ndarray, fc: float, bw: float) -> np.ndarray:
    # Fast FFT bandpass for smooth air/wind/breath shaping
    X = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1.0 / SR)
    resp = np.exp(-0.5 * ((freqs - fc) / max(10.0, bw)) ** 2)
    return np.fft.irfft(X * resp, n=len(x))


def synth_quena_note(freq: float, dur: float, amp: float = 0.35, scoop: float = -0.025, vib_hz: float = 5.1) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Smooth pitch scoop at attack + delayed organic vibrato
    vib_env = np.clip((t - 0.14) / 0.30, 0.0, 1.0)
    scoop_curve = 1.0 + scoop * np.exp(-t / 0.075)
    inst_freq = freq * scoop_curve * (1.0 + 0.0085 * vib_env * np.sin(2.0 * math.pi * vib_hz * t))
    phase = 2.0 * math.pi * np.cumsum(inst_freq) / SR

    # Warm wooden quena harmonics (strong fundamental + soft 2nd/3rd + subtle airy 4th)
    tone = (
        1.00 * np.sin(phase)
        + 0.34 * np.sin(2.0 * phase + 0.2)
        + 0.13 * np.sin(3.0 * phase + 0.5)
        + 0.04 * np.sin(4.0 * phase)
    )
    # Breathy chiff + continuous wooden air noise centered around 1.8x freq
    noise = rng.standard_normal(n)
    breath = bandpass_simple(noise, min(freq * 1.9, 2800.0), 650.0)
    chiff = bandpass_simple(noise, min(freq * 2.6, 3600.0), 900.0) * np.exp(-t / 0.055)

    # Expressive breath envelope
    att = min(0.12, dur * 0.22)
    rel = min(0.24, dur * 0.32)
    env = np.ones(n, dtype=np.float64)
    na = max(1, int(att * SR))
    nr = max(1, int(rel * SR))
    env[:na] = np.sin(np.linspace(0, math.pi * 0.5, na)) ** 1.4
    env[-nr:] = np.cos(np.linspace(0, math.pi * 0.5, nr)) ** 1.6
    # Subtle phrasing swell
    env *= 0.86 + 0.14 * np.sin(np.linspace(0, math.pi, n))

    sig = (tone * 0.85 + breath * 0.16 + chiff * 0.28) * env * amp
    return sig


def synth_zampona_note(freq: float, dur: float, amp: float = 0.22) -> np.ndarray:
    # Breathy panpipe (odd harmonics stronger + hollow air resonance)
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    vib = 1.0 + 0.005 * np.clip((t - 0.2) / 0.4, 0, 1) * np.sin(2 * math.pi * 4.4 * t)
    phase = 2.0 * math.pi * np.cumsum(freq * vib) / SR
    tone = 1.0 * np.sin(phase) + 0.16 * np.sin(2 * phase) + 0.26 * np.sin(3 * phase) + 0.07 * np.sin(5 * phase)
    air = bandpass_simple(rng.standard_normal(n), min(freq * 2.2, 3200.0), 800.0)
    na = max(1, int(min(0.18, dur * 0.28) * SR))
    nr = max(1, int(min(0.32, dur * 0.35) * SR))
    env = np.ones(n, dtype=np.float64)
    env[:na] = np.linspace(0, 1, na) ** 1.5
    env[-nr:] = np.linspace(1, 0, nr) ** 1.8
    return (tone * 0.78 + air * 0.24) * env * amp


def synth_charango_pluck(freq: float, dur: float = 1.4, amp: float = 0.18) -> np.ndarray:
    # Karplus-Strong double-course Andean charango string (slightly detuned pair for shimmer!)
    n = int(dur * SR)
    out = np.zeros(n, dtype=np.float64)
    for detune in (0.9985, 1.0018):
        f = freq * detune
        period = max(4, int(round(SR / f)))
        buf = rng.uniform(-1.0, 1.0, period)
        # Mild brightness shaping on excitation
        buf = 0.65 * buf + 0.35 * np.roll(buf, 1)
        y = np.empty(n, dtype=np.float64)
        idx = 0
        decay = 0.9952 if f < 500 else 0.9935
        for i in range(n):
            v = buf[idx]
            y[i] = v
            nxt = (idx + 1) % period
            buf[idx] = decay * 0.5 * (v + buf[nxt])
            idx = nxt
        out += y * 0.5
    # Crisp nylon pluck fade-out at end
    tail = min(n, int(0.08 * SR))
    out[-tail:] *= np.linspace(1.0, 0.0, tail)
    return out * amp


def synth_bombo(amp: float = 0.65, pitch_hz: float = 64.0, rim: bool = False) -> np.ndarray:
    # Bombo Legüero: resonant hide membrane with natural pitch drop + optional wooden rim click
    dur = 0.95
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    f_curve = pitch_hz * (1.0 + 1.45 * np.exp(-t / 0.032))
    phase = 2.0 * math.pi * np.cumsum(f_curve) / SR
    body = np.sin(phase) * np.exp(-t / 0.24) + 0.38 * np.sin(1.58 * phase) * np.exp(-t / 0.11)
    thump = bandpass_simple(rng.standard_normal(n), 140.0, 90.0) * np.exp(-t / 0.035) * 0.45
    sig = (body + thump) * amp
    if rim:
        click = bandpass_simple(rng.standard_normal(n), 920.0, 260.0) * np.exp(-t / 0.014) * amp * 0.55
        sig += click
    return sig


def synth_church_bell(amp: float = 0.32) -> np.ndarray:
    dur = 4.6
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Classic gothic church bell inharmonic partials (D3 fundamental)
    partials = [(146.83, 1.0, 2.2), (293.66, 0.72, 1.8), (351.8, 0.48, 1.4), (440.0, 0.36, 1.2), (587.3, 0.26, 0.9), (812.0, 0.16, 0.6)]
    sig = np.zeros(n, dtype=np.float64)
    for f, a, dec in partials:
        sig += a * np.sin(2 * math.pi * f * t) * np.exp(-t / dec)
    att = int(0.008 * SR)
    sig[:att] *= np.linspace(0, 1, att)
    return sig * amp


def synth_parry_clang(amp: float = 0.42) -> np.ndarray:
    dur = 1.4
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    partials = [(1320.0, 0.9, 0.45), (2180.0, 0.75, 0.35), (3460.0, 0.55, 0.24), (5120.0, 0.35, 0.14)]
    sig = np.zeros(n, dtype=np.float64)
    for f, a, dec in partials:
        sig += a * np.sin(2 * math.pi * f * t) * np.exp(-t / dec)
    spark = bandpass_simple(rng.standard_normal(n), 4200.0, 1400.0) * np.exp(-t / 0.04) * 0.4
    return (sig + spark) * amp


def synth_spectral_whisper(amp: float = 0.34) -> np.ndarray:
    dur = 2.2
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    noise = rng.standard_normal(n)
    w1 = bandpass_simple(noise, 780.0, 220.0)
    w2 = bandpass_simple(noise, 1650.0, 380.0)
    env = np.sin(np.linspace(0, math.pi, n)) ** 1.6
    # Subtle haunting harmonic
    shimmer = np.sin(2 * math.pi * 587.33 * t) * 0.12 + np.sin(2 * math.pi * 698.46 * t) * 0.08
    return (w1 * 0.55 + w2 * 0.45 + shimmer) * env * amp


def synth_stone_door(amp: float = 0.45) -> np.ndarray:
    dur = 2.3
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    noise = rng.standard_normal(n)
    rumble = bandpass_simple(noise, 95.0, 65.0)
    grind = bandpass_simple(noise, 310.0, 140.0) * (0.6 + 0.4 * np.sin(2 * math.pi * 7.5 * t))
    env = np.sin(np.linspace(0, math.pi, n)) ** 1.1
    lock = synth_parry_clang(0.32)
    sig = (rumble * 0.8 + grind * 0.45) * env * amp
    sig[:len(lock)] += lock * 0.45
    return sig


def synth_climax_impact(amp: float = 0.92) -> np.ndarray:
    dur = 3.8
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Sub drop + massive bombo + stone/fire crackle burst
    sub_f = 92.0 * np.exp(-t / 0.42) + 34.0
    sub = np.sin(2 * math.pi * np.cumsum(sub_f) / SR) * np.exp(-t / 1.15)
    burst = bandpass_simple(rng.standard_normal(n), 320.0, 260.0) * np.exp(-t / 0.32) * 0.65
    fire = bandpass_simple(rng.standard_normal(n), 1850.0, 950.0) * np.exp(-t / 0.45) * 0.42
    sig = (sub * 0.95 + burst + fire) * amp
    return np.tanh(sig * 1.25)


def apply_cathedral_reverb(dry_l: np.ndarray, dry_r: np.ndarray, wet: float = 0.34) -> tuple[np.ndarray, np.ndarray]:
    # Multi-tap stereo FDN/comb cathedral reverb (vectorized & crisp)
    out_l = dry_l.copy()
    out_r = dry_r.copy()
    taps = [
        (0.037, 0.42, 0.36), (0.061, 0.34, 0.40), (0.093, 0.30, 0.28),
        (0.137, 0.25, 0.27), (0.191, 0.22, 0.19), (0.263, 0.17, 0.20),
        (0.359, 0.14, 0.13), (0.487, 0.11, 0.12), (0.641, 0.08, 0.09),
        (0.853, 0.06, 0.06), (1.12, 0.04, 0.045),
    ]
    rev_l = np.zeros(N, dtype=np.float64)
    rev_r = np.zeros(N, dtype=np.float64)
    for d_sec, gl, gr in taps:
        d = int(d_sec * SR)
        if d < N:
            rev_l[d:] += dry_l[:-d] * gl + dry_r[:-d] * (gr * 0.35)
            rev_r[d:] += dry_r[:-d] * gr + dry_l[:-d] * (gl * 0.35)
    # Soften reverb highs like stone cathedral walls
    rev_l = lowpass_1pole(rev_l, 3200.0)
    rev_r = lowpass_1pole(rev_r, 3200.0)
    return out_l + rev_l * wet, out_r + rev_r * wet


def build_soundtrack(out_wav_path: str):
    L = np.zeros(N, dtype=np.float64)
    R = np.zeros(N, dtype=np.float64)
    t_all = np.arange(N, dtype=np.float64) / SR

    # 1. ATMÓSFERA BASE: Viento helado de páramo + Dark Cinematic Drone (Re menor: D2 + A2 + F3)
    wind_raw = rng.standard_normal(N)
    wind_l = bandpass_simple(wind_raw, 340.0, 170.0) * (0.055 + 0.025 * np.sin(2 * math.pi * 0.14 * t_all))
    wind_r = bandpass_simple(rng.standard_normal(N), 390.0, 190.0) * (0.055 + 0.025 * np.cos(2 * math.pi * 0.11 * t_all))
    wind_env = np.clip(t_all / 1.5, 0, 1) * np.clip((DUR - t_all) / 2.2, 0, 1)
    L += wind_l * wind_env
    R += wind_r * wind_env

    # Dark harmonic pad (swells softly in Scenes 1-7, drops right after climax 52s)
    pad_env = np.clip(t_all / 2.5, 0, 1) * (0.65 + 0.55 * np.clip((t_all - 34.0) / 14.0, 0, 1))
    pad_env *= np.where(t_all > 52.0, np.exp(-(t_all - 52.0) / 2.2), 1.0)
    pad = (
        0.11 * np.sin(2 * math.pi * NOTES["D2"] * t_all)
        + 0.08 * np.sin(2 * math.pi * NOTES["A2"] * t_all + 0.3)
        + 0.045 * np.sin(2 * math.pi * NOTES["D3"] * t_all + 0.7)
        + 0.032 * np.sin(2 * math.pi * NOTES["F3"] * t_all + 1.1)
    ) * pad_env
    L += pad
    R += pad * 0.96

    # 2. QUENA PRINCIPAL EXPRESIVA (Melodía andina original en Re menor)
    quena_melody = [
        # Escena 1 (00:00–00:06): El Pacto — frases solitarias melancólicas
        (0.6, "A4", 1.7, 0.30), (2.4, "F4", 1.1, 0.28), (3.6, "G4", 0.9, 0.29), (4.6, "D4", 1.8, 0.32),
        # Escena 2 (00:06–00:14): Plaza Colonial y La Basílica
        (7.2, "A4", 1.3, 0.34), (8.6, "C5", 1.1, 0.35), (9.8, "D5", 1.6, 0.38),
        (11.5, "C5", 0.8, 0.33), (12.4, "A4", 1.4, 0.34),
        # Escena 3 (00:14–00:21): Nave Interior y 3 Pisos
        (14.3, "D5", 1.2, 0.36), (15.6, "F5", 1.4, 0.38), (17.1, "D5", 0.9, 0.34),
        (18.1, "C5", 0.9, 0.33), (19.1, "A4", 1.7, 0.34),
        # Escena 4 (00:21–00:29): Aya Huma & Bella Aurora (motivo más tenso)
        (21.4, "A4", 0.9, 0.32), (22.4, "Bb4", 0.8, 0.34), (23.3, "A4", 1.1, 0.34),
        (24.8, "G4", 1.0, 0.31), (26.2, "F4", 1.2, 0.32), (27.5, "E4", 1.2, 0.30),
        # Escena 5 (00:29–00:36): Torre Dorada (La Tunda)
        (30.4, "D5", 1.4, 0.36), (32.0, "C5", 1.0, 0.34), (33.1, "A4", 1.3, 0.35), (34.6, "F4", 1.3, 0.33),
        # Escena 6 (00:36–00:43): Catacumbas (notas largas graves y misteriosas)
        (37.2, "D4", 2.0, 0.31), (39.6, "F4", 1.6, 0.32), (41.4, "G4", 1.5, 0.33),
        # Escena 7 (00:43–00:51): Forja & Ciudad Subterránea — Crescendo épico ascendente!
        (43.4, "A4", 1.0, 0.38), (44.5, "C5", 1.0, 0.40), (45.6, "D5", 1.3, 0.44),
        (47.0, "F5", 1.4, 0.48), (48.5, "G5", 1.1, 0.50), (49.7, "A5", 1.9, 0.54),
        # Escena 8 (00:51–00:59): Eco solitario de Quena tras el impacto masivo (51.8s)
        (53.4, "A4", 1.7, 0.28), (55.3, "F4", 1.3, 0.24), (56.8, "D4", 2.0, 0.22),
    ]
    for t0, note, dur, amp in quena_melody:
        sig = synth_quena_note(NOTES[note], dur, amp)
        add_stereo(L, R, sig, t0, pan=-0.12, gain=1.0)

    # 3. CHARANGO ANDINO (Arpegios cálidos en Escenas 2–4 y crescendo en Escena 7)
    # Progresión andina clásica: Dm -> C -> Bb -> A7 / Dm
    chords = [
        ["D4", "F4", "A4", "D5"],
        ["C4", "E4", "G4", "C5"],
        ["Bb3", "D4", "F4", "Bb4"],
        ["A3", "E4", "A4", "C5"],
    ]
    # Escenas 2, 3, 4 (06.4s -> 28.8s)
    step = 0.24
    t_cur = 6.4
    idx = 0
    while t_cur < 28.8:
        ch = chords[(idx // 8) % len(chords)]
        note = ch[idx % 4]
        pan = 0.28 if (idx % 2 == 0) else 0.18
        amp = 0.14 if t_cur < 21.0 else 0.11
        add_stereo(L, R, synth_charango_pluck(NOTES[note], 1.15, amp), t_cur, pan=pan)
        t_cur += step
        idx += 1

    # Charango épico rápido en Escena 7 (43.2s -> 51.6s)
    t_cur = 43.2
    idx = 0
    while t_cur < 51.5:
        ch = chords[(idx // 8) % len(chords)]
        note = ch[idx % 4]
        amp = 0.15 + 0.08 * ((t_cur - 43.2) / 8.3)
        add_stereo(L, R, synth_charango_pluck(NOTES[note], 0.95, amp), t_cur, pan=0.30)
        t_cur += 0.18
        idx += 1

    # 4. ZAMPOÑA / RONDADOR EN ARMONÍA (Escenas 5, 6 y 7)
    zampona_notes = [
        (30.0, "D4", "A4", 2.8, 0.18), (33.0, "C4", "G4", 2.6, 0.18),
        (36.4, "Bb3", "F4", 3.1, 0.20), (39.8, "A3", "E4", 3.0, 0.20),
        (43.6, "D4", "A4", 2.4, 0.24), (46.2, "F4", "C5", 2.4, 0.26),
        (48.8, "A4", "D5", 2.8, 0.30),
    ]
    for t0, n1, n2, dur, amp in zampona_notes:
        add_stereo(L, R, synth_zampona_note(NOTES[n1], dur, amp), t0, pan=-0.38)
        add_stereo(L, R, synth_zampona_note(NOTES[n2], dur, amp * 0.85), t0 + 0.08, pan=0.38)

    # 5. BOMBO LEGÜERO PROFUNDO (Entra solemne en Escena 5, acelera en crescendo en Escena 7, remata en 51.8s)
    # Escena 5 & 6 (29.6s -> 43.0s): pulso solemne cada 1.10s con contratiempo suave
    t_b = 29.8
    beat = 0
    while t_b < 43.0:
        is_accent = (beat % 2 == 0)
        add_stereo(L, R, synth_bombo(0.46 if is_accent else 0.30, 62.0 if is_accent else 68.0, rim=not is_accent), t_b, pan=0.0)
        t_b += 0.95
        beat += 1

    # Escena 7 (43.2s -> 51.4s): crescendo épico acelerando de 0.65s hasta 0.22s antes del clímax!
    t_b = 43.2
    while t_b < 51.45:
        prog = (t_b - 43.2) / (51.45 - 43.2)
        amp = 0.42 + 0.42 * prog
        interval = 0.64 * (1.0 - 0.66 * prog)
        add_stereo(L, R, synth_bombo(amp, 60.0 + 6.0 * (prog > 0.7), rim=(prog > 0.35)), t_b, pan=0.0)
        t_b += max(0.18, interval)

    # 6. EFECTOS DE SONIDO SINCRONIZADOS AL SEGUNDO
    add_stereo(L, R, synth_church_bell(0.32), 7.0, pan=0.22)           # Escena 2: Campana lejana de iglesia
    add_stereo(L, R, synth_parry_clang(0.42), 23.0, pan=-0.18)        # Escena 4: Destello metálico de Parry
    add_stereo(L, R, synth_spectral_whisper(0.36), 25.8, pan=0.22)    # Escena 4: Susurro espectral (Bella Aurora)
    add_stereo(L, R, synth_stone_door(0.48), 29.4, pan=0.0)           # Escena 5: Puerta pesada de piedra
    add_stereo(L, R, synth_climax_impact(0.95), 51.8, pan=0.0)        # Escena 8: Impacto masivo de clímax!

    # 7. REVERB DE CATEDRAL + MASTERIZACIÓN LIMPIA (soft limiter + fade-in/fade-out)
    L, R = apply_cathedral_reverb(L, R, wet=0.35)

    # Smooth fade-in (1.0s) and fade-out (2.0s)
    fade_in = np.clip(t_all / 1.0, 0.0, 1.0)
    fade_out = np.clip((DUR - t_all) / 2.0, 0.0, 1.0)
    L *= fade_in * fade_out
    R *= fade_in * fade_out

    # Soft mastering limiter to -1 dBFS
    peak = max(np.max(np.abs(L)), np.max(np.abs(R)), 1e-6)
    norm = 0.92 / peak
    L = np.tanh(L * norm * 1.08) * 0.94
    R = np.tanh(R * norm * 1.08) * 0.94

    os.makedirs(os.path.dirname(out_wav_path), exist_ok=True)
    stereo = np.empty((N, 2), dtype=np.int16)
    stereo[:, 0] = np.clip(L * 32767.0, -32768, 32767).astype(np.int16)
    stereo[:, 1] = np.clip(R * 32767.0, -32768, 32767).astype(np.int16)

    with wave.open(out_wav_path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(stereo.tobytes())

    size_mb = os.path.getsize(out_wav_path) / (1024 * 1024)
    print(f"[Soundtrack] Generated {out_wav_path} ({DUR:.1f}s, 48kHz stereo, {size_mb:.2f} MB)")


if __name__ == "__main__":
    out_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "soundtrack_quito.wav")
    build_soundtrack(out_path)

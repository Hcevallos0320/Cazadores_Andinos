"""
Genera la voz en off en español latinoamericano (edge-tts, es-MX-JorgeNeural)
sincronizada exactamente a los 5 segmentos del tráiler de 30 segundos,
+ música épica cinematográfica con flauta andina, percusión moderna, bajo potente
(subida en 0:04, drop épico en 0:12) y SFX de espada, parry, dash, cofre y check 100.
"""
import asyncio
import math
import os
import subprocess
import numpy as np
import wave
import edge_tts
import imageio_ffmpeg

OUT_DIR = r"c:\Users\Henry\Documents\Cazadores\tools\trailer\launch_30s"
os.makedirs(OUT_DIR, exist_ok=True)

SR = 48000
DURATION = 30.0
FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()

# 5 líneas exactas del guion con ventanas de tiempo (start_s, end_s, texto)
SEGMENTS = [
    (0.15,  3.85, "¡Al fin salió! Ya puedes jugar Cazadores Andinos: La Basílica en Roblox."),
    (4.15, 11.75, "Recorre el Quito colonial de noche, domina el parry y enfrenta leyendas de Ecuador como La Dama Tapada y el temible Supay Chamán."),
    (12.25, 18.75, "Entra hoy mismo y canjea el código QUITO 2026 en el menú del juego para llevarte tu recompensa gratis de lanzamiento."),
    (19.20, 25.75, "Y necesitamos tu apoyo: ayúdanos jugando hoy a llegar a los 100 jugadores activos para que Roblox libere el juego para todas las edades."),
    (26.15, 29.75, "Búscalo ya en Roblox... ¡nos vemos en La Basílica!"),
]

VOICE = "es-MX-JorgeNeural"

async def synthesize_voiceover():
    mp3_paths = []
    for i, (st, en, text) in enumerate(SEGMENTS, start=1):
        mp3_p = os.path.join(OUT_DIR, f"vo_{i}.mp3")
        comm = edge_tts.Communicate(text, voice=VOICE, rate="+14%", pitch="+3Hz")
        await comm.save(mp3_p)
        mp3_paths.append((i, st, en, mp3_p))
    return mp3_paths

def decode_wav_mono(path, target_dur):
    """Decodes MP3 to 48kHz mono float32 and fits cleanly inside target_dur if slightly longer."""
    wav_p = path + ".wav"
    # Probe duration
    raw_p = path + ".raw.wav"
    subprocess.run([FFMPEG, "-y", "-i", path, "-ar", str(SR), "-ac", "1", raw_p],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    with wave.open(raw_p, "rb") as wf:
        dur = wf.getnframes() / wf.getframerate()
    atempo = 1.0
    if dur > target_dur:
        atempo = min(1.45, dur / target_dur)
    af = f"atempo={atempo:.4f},highpass=f=85,acompressor=threshold=-16dB:ratio=3:attack=5:release=60"
    subprocess.run([FFMPEG, "-y", "-i", raw_p, "-af", af, "-ar", str(SR), "-ac", "1", wav_p],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    with wave.open(wav_p, "rb") as wf:
        raw = wf.readframes(wf.getnframes())
    samples = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    return samples

def make_epic_soundtrack_and_sfx():
    N = int(SR * DURATION)
    t = np.linspace(0, DURATION, N, endpoint=False, dtype=np.float32)
    L = np.zeros(N, dtype=np.float32)
    R = np.zeros(N, dtype=np.float32)

    # 1. Dark Andean cinematic sub-bass & drone (D minor: D2=73.42, Bb1=58.27, C2=65.41, A1=55.0)
    chords = [
        (0.0,  4.0,  73.42, 146.83, 220.00, 0.35),  # Intro tension
        (4.0,  8.0,  73.42, 174.61, 220.00, 0.65),  # Action rise
        (8.0,  12.0, 58.27, 174.61, 233.08, 0.80),  # Build to drop
        (12.0, 16.0, 73.42, 146.83, 220.00, 0.95),  # EPIC DROP!
        (16.0, 19.0, 65.41, 155.56, 196.00, 0.90),  # Promo bright lift
        (19.0, 23.0, 58.27, 146.83, 220.00, 0.95),  # 100 players anthem
        (23.0, 26.0, 65.41, 164.81, 220.00, 1.00),  # Climax
        (26.0, 30.0, 73.42, 146.83, 220.00, 0.92),  # Finale resolve
    ]
    for st, en, f_sub, f_mid, f_hi, gain in chords:
        i0, i1 = int(st * SR), int(en * SR)
        seg_t = t[i0:i1] - st
        env = np.minimum(1.0, seg_t / 0.15) * np.minimum(1.0, (en - st - seg_t) / 0.25)
        pulse = 0.78 + 0.22 * np.sin(2 * np.pi * (2.0 if st >= 4.0 else 1.0) * seg_t)
        bass = np.sin(2 * np.pi * f_sub * seg_t) * 0.55 + np.tanh(np.sin(2 * np.pi * f_sub * 2 * seg_t) * 1.4) * 0.20
        pad_l = (np.sin(2 * np.pi * f_mid * seg_t) + 0.5 * np.sin(2 * np.pi * (f_hi * 1.003) * seg_t)) * 0.18
        pad_r = (np.sin(2 * np.pi * (f_mid * 0.997) * seg_t) + 0.5 * np.sin(2 * np.pi * f_hi * seg_t)) * 0.18
        L[i0:i1] += (bass + pad_l) * env * pulse * gain * 0.42
        R[i0:i1] += (bass + pad_r) * env * pulse * gain * 0.42

    # 2. Subtle Andean Quena flute motif (breathy D minor pentatonic: D5=587.3, F5=698.5, G5=784.0, A5=880.0, C6=1046.5)
    flute_notes = [
        (0.5, 1.4, 587.33), (2.0, 0.9, 698.46), (2.9, 0.9, 659.25),
        (4.5, 0.8, 587.33), (5.4, 0.6, 783.99), (6.1, 1.1, 880.00),
        (8.5, 0.7, 783.99), (9.3, 0.7, 698.46), (10.1, 1.2, 880.00),
        (12.5, 0.9, 1046.50), (13.6, 0.8, 880.00), (14.6, 1.1, 783.99),
        (19.5, 0.9, 880.00), (20.6, 0.8, 1046.50), (21.6, 1.2, 1174.66),
        (26.3, 2.8, 880.00),
    ]
    rng = np.random.default_rng(42)
    for st, dur, freq in flute_notes:
        i0, i1 = int(st * SR), min(N, int((st + dur) * SR))
        nt = np.linspace(0, (i1 - i0) / SR, i1 - i0, endpoint=False, dtype=np.float32)
        env = np.minimum(1.0, nt / 0.08) * np.exp(-nt * 1.15) * np.minimum(1.0, (dur - nt) / 0.12)
        vib = 1.0 + 0.008 * np.sin(2 * np.pi * 5.2 * nt)
        tone = np.sin(2 * np.pi * freq * vib * nt) + 0.22 * np.sin(2 * np.pi * 2 * freq * nt)
        breath = rng.normal(0, 0.04, len(nt)).astype(np.float32)
        fl = (tone * 0.14 + breath) * env
        L[i0:i1] += fl * 0.85
        R[i0:i1] += fl * 1.05

    # 3. Modern cinematic taiko / trailer drums (accelerates at 4s, HUGE drop at 12s)
    def add_boom(time_s, amp=0.95, dur=0.85):
        i0 = int(time_s * SR)
        i1 = min(N, i0 + int(dur * SR))
        if i0 >= N: return
        nt = np.linspace(0, (i1 - i0) / SR, i1 - i0, endpoint=False, dtype=np.float32)
        f = 125.0 * np.exp(-nt * 7.0) + 34.0
        phase = 2 * np.pi * np.cumsum(f) / SR
        hit = np.tanh(np.sin(phase) * 2.2) * np.exp(-nt * 4.5) * amp
        click = rng.normal(0, 0.25, len(nt)).astype(np.float32) * np.exp(-nt * 45.0) * amp
        L[i0:i1] += hit + click
        R[i0:i1] += hit + click

    # Intro booms
    for bt in [0.05, 2.0, 3.85]:
        add_boom(bt, 0.72, 0.9)
    # Action driving beat (4.0 -> 11.5)
    bt = 4.0
    while bt < 11.75:
        add_boom(bt, 0.58 if int(bt * 2) % 2 == 0 else 0.36, 0.45)
        bt += 0.5
    # EPIC DROP at 12.0s + heroic rhythm 12.0 -> 29.5
    add_boom(12.0, 1.15, 1.4)
    bt = 12.5
    while bt < 29.0:
        add_boom(bt, 0.65 if abs((bt * 2) % 2) < 0.01 else 0.38, 0.48)
        bt += 0.5
    add_boom(19.0, 1.05, 1.2)
    add_boom(26.0, 1.15, 1.5)

    # 4. SFX: Sword unsheathe / clash (1.6s, 5.2s), Electric Parry Clang (6.8s), Dash Whoosh (9.6s),
    #         Golden Chest Reward Chime (12.4s), Counter 100 Green Check Ding (24.4s)
    def add_clang(time_s, base_f=1480.0, amp=0.55):
        i0 = int(time_s * SR)
        i1 = min(N, i0 + int(0.65 * SR))
        nt = np.linspace(0, (i1 - i0) / SR, i1 - i0, endpoint=False, dtype=np.float32)
        s = (np.sin(2 * np.pi * base_f * nt) +
             0.7 * np.sin(2 * np.pi * (base_f * 1.41) * nt) +
             0.5 * np.sin(2 * np.pi * (base_f * 2.13) * nt)) * np.exp(-nt * 8.5) * amp
        L[i0:i1] += s * 1.05
        R[i0:i1] += s * 0.95

    def add_whoosh(time_s, amp=0.50):
        i0 = int(time_s * SR)
        i1 = min(N, i0 + int(0.42 * SR))
        nt = np.linspace(0, (i1 - i0) / SR, i1 - i0, endpoint=False, dtype=np.float32)
        noise = rng.normal(0, 1.0, len(nt)).astype(np.float32)
        env = np.sin(np.pi * nt / 0.42) ** 1.5 * amp
        # Simple lowpass moving average
        kernel = np.ones(14, dtype=np.float32) / 14.0
        w = np.convolve(noise, kernel, mode="same") * env
        L[i0:i1] += w
        R[i0:i1] += w

    def add_chime(time_s, freqs=(880.0, 1174.66, 1318.51, 1760.0), amp=0.45):
        for k, f in enumerate(freqs):
            i0 = int((time_s + k * 0.08) * SR)
            i1 = min(N, i0 + int(0.75 * SR))
            nt = np.linspace(0, (i1 - i0) / SR, i1 - i0, endpoint=False, dtype=np.float32)
            s = (np.sin(2 * np.pi * f * nt) + 0.3 * np.sin(2 * np.pi * 2 * f * nt)) * np.exp(-nt * 5.2) * amp
            L[i0:i1] += s
            R[i0:i1] += s

    add_clang(1.6, 1650.0, 0.42)
    add_clang(5.2, 1320.0, 0.46)
    add_clang(6.8, 2120.0, 0.62)  # Perfect Parry metallic spark!
    add_whoosh(9.6, 0.55)         # Dash whoosh!
    add_chime(12.3, (784.0, 987.77, 1174.66, 1567.98), 0.45)  # Chest reward sparkle
    add_chime(24.2, (880.0, 1108.73, 1318.51, 1760.0), 0.48)  # 100 players green check!

    # Smooth fade out last 0.7s
    fo = int(0.7 * SR)
    L[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32)
    R[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32)
    return L, R

def main():
    mp3s = asyncio.run(synthesize_voiceover())
    L, R = make_epic_soundtrack_and_sfx()
    N = len(L)

    # Mix voiceover with smooth music ducking (music dips to 38% while voice speaks)
    vo_track = np.zeros(N, dtype=np.float32)
    duck = np.ones(N, dtype=np.float32)

    for idx, st, en, mp3_p in mp3s:
        max_dur = en - st
        samples = decode_wav_mono(mp3_p, max_dur)
        i0 = int(st * SR)
        i1 = min(N, i0 + len(samples))
        vo_track[i0:i1] += samples[: i1 - i0] * 1.15
        d0 = max(0, i0 - int(0.12 * SR))
        d1 = min(N, i1 + int(0.15 * SR))
        duck[d0:d1] = 0.36
        print(f"[VO {idx}] {st:.2f}s -> {i1/SR:.2f}s (ok)")

    # Smooth ducking curve
    k = np.ones(int(0.08 * SR), dtype=np.float32) / int(0.08 * SR)
    duck_smooth = np.convolve(duck, k, mode="same")

    mix_l = np.tanh((L * duck_smooth * 0.78 + vo_track) * 0.95)
    mix_r = np.tanh((R * duck_smooth * 0.78 + vo_track) * 0.95)
    stereo = np.stack([mix_l, mix_r], axis=1)
    pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)

    out_wav = os.path.join(OUT_DIR, "trailer_30s_mix.wav")
    with wave.open(out_wav, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print("AUDIO_READY:", out_wav)

if __name__ == "__main__":
    main()

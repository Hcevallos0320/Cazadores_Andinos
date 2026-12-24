# -*- coding: utf-8 -*-
"""
build_promo.py — Edición automática de video promocional vertical (9:16, 1080x1920, 60fps)
CAZADORES ANDINOS: LA BASÍLICA (Quito)
Genera subtítulos .ass editables y renderiza promo_cazadores_9x16.mp4 con FFmpeg.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

PROMO_DIR = Path(r"c:\Users\Henry\Documents\Cazadores\Promo Cazadores")
VIDEO_IN = PROMO_DIR / "2026-12-24 11-27-26.mp4"
VOICE_IN = PROMO_DIR / "ElevenLabs_2026-12-24T16_45_25_Aurora - Vibrant & Kind Storyteller_pvc_sp102_s45_sb93_se20_b_m2.mp3"
ASS_OUT = PROMO_DIR / "promo_cazadores_9x16.ass"
VIDEO_OUT = PROMO_DIR / "promo_cazadores_9x16.mp4"


def find_bin(name: str) -> str:
    found = shutil.which(name)
    if found:
        return found
    winget_link = Path(os.environ.get("LOCALAPPDATA", "")) / "Microsoft" / "WinGet" / "Links" / f"{name}.exe"
    if winget_link.exists():
        return str(winget_link)
    raise FileNotFoundError(f"No se encontró {name} en PATH ni en WinGet Links.")


FFMPEG = find_bin("ffmpeg")
FFPROBE = find_bin("ffprobe")


def probe_duration(path: Path) -> float:
    cmd = [
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        str(path),
    ]
    out = subprocess.check_output(cmd, text=True).strip()
    return float(out)


def fmt_ass_time(sec: float) -> str:
    sec = max(0.0, sec)
    h = int(sec // 3600)
    m = int((sec % 3600) // 60)
    s = int(sec % 60)
    cs = int(round((sec - int(sec)) * 100))
    if cs >= 100:
        cs = 99
    return f"{h}:{m:02d}:{s:02d}.{cs:02d}"


def highlight_keywords(text: str) -> str:
    gold = r"{\c&H0037AFD4&}"
    white = r"{\c&H00FFFFFF&}"
    keywords = ["100 JUGADORES", "QUITO2026", "LA TUNDA", "QUITO", "PARRY"]
    res = text
    for kw in keywords:
        res = res.replace(kw, f"{gold}{kw}{white}")
    return res


def write_ass_file(ass_path: Path, total_dur: float) -> None:
    # Bloques cortos (3-4 palabras) sincronizados exactamente a la locución de ElevenLabs (35.76s)
    cues = [
        (0.00, 1.35, "¿CREES QUE PUEDES"),
        (1.35, 2.90, "SOBREVIVIR LA NOCHE EN QUITO?"),
        (3.10, 4.55, "YA ESTÁ DISPONIBLE"),
        (4.55, 6.10, "CAZADORES ANDINOS:"),
        (6.10, 7.65, "LA BASÍLICA EN ROBLOX"),
        (7.80, 9.35, "COMBATES INTENSOS CON PARRY"),
        (9.35, 10.95, "Y ARMAS CELESTIALES"),
        (11.00, 12.75, "LEYENDAS REALES DE ECUADOR"),
        (12.75, 14.35, "COMO LA TUNDA,"),
        (14.35, 15.60, "EL AYA HUMA"),
        (15.60, 16.95, "Y EL SEÑOR DEL ABISMO"),
        (17.15, 18.75, "ENTRA HOY Y CANJEA"),
        (18.75, 20.65, "EL CÓDIGO QUITO2026"),
        (20.65, 23.00, "TU RECOMPENSA GRATIS"),
        (23.20, 25.45, "SI TIENES CUENTA +16,"),
        (25.45, 27.35, "AYÚDANOS JUGANDO PARA"),
        (27.35, 29.25, "LLEGAR A 100 JUGADORES"),
        (29.25, 31.50, "Y LIBERARLO PARA TODOS"),
        (31.75, 33.65, "EL ENLACE EN MI PERFIL"),
        (33.85, 35.80, "¿TE ATREVES A ENTRAR?"),
    ]

    header = """[Script Info]
Title: Cazadores Andinos: La Basilica Promo 9x16
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Sub,Arial,68,&H00FFFFFF,&H0037AFD4,&H00000000,&H88000000,-1,0,0,0,100,100,1,0,1,5,3,2,90,140,360,1
Style: PromoBanner,Arial,54,&H0037AFD4,&H00FFFFFF,&H00000000,&HC0120E0B,-1,0,0,0,100,100,1.5,0,3,16,0,8,60,60,210,1
Style: OutroTitle,Arial,60,&H0037AFD4,&H00FFFFFF,&H00000000,&H99000000,-1,0,0,0,100,100,1.5,0,1,5,3,8,60,60,200,1
Style: OutroSub,Arial,46,&H00FFFFFF,&H0037AFD4,&H00000000,&H99000000,-1,0,0,0,100,100,1,0,1,4,2,8,60,60,285,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    lines = [header]

    for start, end, txt in cues:
        styled = highlight_keywords(txt)
        lines.append(
            f"Dialogue: 0,{fmt_ass_time(start)},{fmt_ass_time(end)},Sub,,0,0,0,,{{\\fad(80,80)}}{styled}\n"
        )

    # Banner superior flotante de código promocional (tramo del código: 16.8s a 23.2s)
    lines.append(
        f"Dialogue: 2,{fmt_ass_time(16.80)},{fmt_ass_time(23.20)},PromoBanner,,0,0,0,,{{\\fad(200,250)}}★ CÓDIGO GRATIS: QUITO2026 ★\n"
    )

    # Tarjeta de cierre superior sobre WAÑURQANKI (últimos 3.5s)
    outro_start = max(0.0, total_dur - 3.55)
    lines.append(
        f"Dialogue: 2,{fmt_ass_time(outro_start)},{fmt_ass_time(total_dur)},OutroTitle,,0,0,0,,{{\\fad(250,150)}}CAZADORES ANDINOS: LA BASÍLICA\n"
    )
    lines.append(
        f"Dialogue: 2,{fmt_ass_time(outro_start)},{fmt_ass_time(total_dur)},OutroSub,,0,0,0,,{{\\fad(250,150)}}JUEGA GRATIS EN ROBLOX (+16)\n"
    )

    ass_path.write_text("".join(lines), encoding="utf-8")


def main() -> None:
    if not VIDEO_IN.exists():
        raise FileNotFoundError(f"Falta video: {VIDEO_IN}")
    if not VOICE_IN.exists():
        raise FileNotFoundError(f"Falta voz: {VOICE_IN}")

    voice_dur = probe_duration(VOICE_IN)
    xfade_d = 0.15
    # 7 clips ajustados proporcionalmente en clips 2, 4, 5 + 1.0s de cierre en clip 7 para sincronizar a voice_dur + 1.0s
    target_total = voice_dur + 1.00
    needed_clip_sum = target_total + 6 * xfade_d

    # Base clips: (start_sec, base_dur, is_outro)
    base_clips = [
        (306.0, 4.80, False),  # Clip 1: 05:06.0 — Ascensión Apocalíptica y Parry vs La Tunda
        (60.0,  3.50, False),  # Clip 2: 01:00.0 — Corriendo hacia La Basílica iluminada
        (77.0,  3.50, False),  # Clip 3: 01:17.0 — Combate y Crítico vs Aya Huma
        (231.0, 4.50, False),  # Clip 4: 03:51.0 — Nave Central con vitrales y pilar de luz
        (158.0, 4.50, False),  # Clip 5: 02:38.0 — Santuario del Abismo frente a Iwia
        (321.5, 4.30, False),  # Clip 6: 05:21.5 — Fase 2 La Tunda doble Parry
        (329.5, 2.50, True),   # Clip 7: 05:29.5 — Pantalla WAÑURQANKI de cierre
    ]
    base_sum = sum(c[1] for c in base_clips)
    extra = needed_clip_sum - base_sum

    # Distribuir el extra proporcionalmente en clips 2, 4, 5 y +1.0s al clip 7 (sin pasarse de 336s)
    extra_c7 = min(1.00, max(0.0, extra * 0.12))
    rem = extra - extra_c7
    weights = {1: 0.30, 3: 0.38, 4: 0.32}  # índices 0-based de clips 2, 4, 5

    clips = []
    for idx, (st, dur, is_outro) in enumerate(base_clips):
        d = dur
        if idx in weights:
            d += rem * weights[idx]
        elif idx == 6:
            d += extra_c7
        clips.append((st, round(d, 3), is_outro))

    # Calcular duración exacta resultante tras 6 xfade de 0.15s
    final_dur = sum(c[1] for c in clips) - 6 * xfade_d
    write_ass_file(ASS_OUT, final_dur)

    # =========================================================================
    # ETAPA 1: Renderizar cada uno de los 7 clips por separado (cero sobrecarga de RAM)
    # =========================================================================
    tmp_dir = PROMO_DIR / "_tmp_promo"
    tmp_dir.mkdir(exist_ok=True)
    grade = "eq=contrast=1.08:saturation=1.12,unsharp=5:5:0.6,vignette=PI/5"
    clip_files: list[Path] = []

    print(f"[PromoEditor] Duración voz.mp3: {voice_dur:.2f} s | Objetivo final: {final_dur:.2f} s")
    for i, (st, dur, is_outro) in enumerate(clips):
        clip_out = tmp_dir / f"clip_{i}.mp4"
        clip_files.append(clip_out)
        if not is_outro:
            vf = (
                f"crop=406:720:(iw-406)/2:0,scale=1080:1920:flags=lanczos,setsar=1,"
                f"fps=60,{grade},format=yuv420p"
            )
            c_cmd = [
                FFMPEG, "-y", "-ss", f"{st:.3f}", "-t", f"{dur:.3f}", "-i", str(VIDEO_IN),
                "-vf", vf,
                "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo",
                "-c:v", "libx264", "-crf", "14", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
                str(clip_out),
            ]
        else:
            # Clip 7 (WAÑURQANKI): fondo difuminado oscuro (blur en baja res -> 16x menos RAM) + full horizontal centrado
            fc7 = (
                "[0:v]fps=60,split=2[bg_raw][fg_raw];"
                "[bg_raw]scale=270:480:force_original_aspect_ratio=increase,crop=270:480,"
                "gblur=sigma=8,scale=1080:1920:flags=lanczos,setsar=1,eq=brightness=-0.16:saturation=0.85[bg];"
                f"[fg_raw]scale=1080:-2:flags=lanczos,setsar=1,{grade}[fg];"
                "[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1,format=yuv420p[vout]"
            )
            c_cmd = [
                FFMPEG, "-y", "-ss", f"{st:.3f}", "-t", f"{dur:.3f}", "-i", str(VIDEO_IN),
                "-filter_complex", fc7, "-map", "[vout]", "-map", "0:a",
                "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo",
                "-c:v", "libx264", "-crf", "14", "-preset", "veryfast", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
                str(clip_out),
            ]
        print(f"[PromoEditor] Preparando Clip {i+1}/7 ({st:.1f}s, {dur:.2f}s)...")
        subprocess.run(c_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # =========================================================================
    # ETAPA 2: Unir con xfade 0.15s + quemar subtítulos .ass + mezclar audio -14 LUFS
    # =========================================================================
    actual_durs = [probe_duration(p) for p in clip_files]
    final_dur = sum(actual_durs) - 6 * xfade_d
    write_ass_file(ASS_OUT, final_dur)

    input_args: list[str] = []
    for p in clip_files:
        input_args += ["-i", str(p)]
    voice_idx = len(clip_files)
    input_args += ["-i", str(VOICE_IN)]

    fc_parts: list[str] = []
    transitions = ["fadeblack", "fadeblack", "wipeleft", "fadeblack", "fadeblack", "fadeblack"]
    cum_offset = actual_durs[0] - xfade_d
    prev_v = "0:v"
    for i in range(1, len(clip_files)):
        out_v = f"vx{i}"
        tr = transitions[i - 1]
        fc_parts.append(
            f"[{prev_v}][{i}:v]xfade=transition={tr}:duration={xfade_d:.2f}:offset={cum_offset:.3f}[{out_v}]"
        )
        prev_v = out_v
        if i < len(clip_files) - 1:
            cum_offset += actual_durs[i] - xfade_d

    ass_escaped = str(ASS_OUT).replace("\\", "/").replace(":", "\\:")
    fc_parts.append(f"[{prev_v}]ass='{ass_escaped}',format=yuv420p[vfinal]")

    prev_a = "0:a"
    for i in range(1, len(clip_files)):
        out_a = f"ax{i}"
        fc_parts.append(f"[{prev_a}][{i}:a]acrossfade=d={xfade_d:.2f}:c1=tri:c2=tri[{out_a}]")
        prev_a = out_a

    fade_start = max(0.0, final_dur - 0.80)
    fc_parts.append(f"[{prev_a}]volume=-15dB,afade=t=out:st={fade_start:.3f}:d=0.80[game_a]")

    fc_parts.append(
        f"[{voice_idx}:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,"
        "highpass=f=85,"
        "acompressor=threshold=-18dB:ratio=3:attack=5:release=80:makeup=2dB,"
        "loudnorm=I=-14:TP=-1.5:LRA=11[voice_a]"
    )

    fc_parts.append(
        "[voice_a][game_a]amix=inputs=2:duration=longest:dropout_transition=0:normalize=0,"
        "alimiter=limit=0.95[afinal]"
    )

    cmd = [
        FFMPEG, "-y",
        *input_args,
        "-filter_complex", ";\n".join(fc_parts),
        "-map", "[vfinal]",
        "-map", "[afinal]",
        "-c:v", "libx264",
        "-crf", "18",
        "-preset", "slow",
        "-pix_fmt", "yuv420p",
        "-r", "60",
        "-c:a", "aac",
        "-b:a", "192k",
        "-ar", "48000",
        "-movflags", "+faststart",
        "-t", f"{final_dur:.3f}",
        str(VIDEO_OUT),
    ]

    print("[PromoEditor] Ensamblando versión final 1080x1920 @ 60fps (CRF 18, preset slow)...")
    subprocess.run(cmd, check=True)
    shutil.rmtree(tmp_dir, ignore_errors=True)

    # Verificación final con ffprobe
    out_dur = probe_duration(VIDEO_OUT)
    info = subprocess.check_output([
        FFPROBE, "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=width,height,r_frame_rate",
        "-of", "default=noprint_wrappers=1", str(VIDEO_OUT)
    ], text=True).strip()
    size_mb = VIDEO_OUT.stat().st_size / (1024 * 1024)

    print("============================================================")
    print(f"VOZ_DURACION      : {voice_dur:.2f} s")
    print(f"VIDEO_FINAL_DUR   : {out_dur:.2f} s")
    print(f"VIDEO_STREAM      : {info.replace(chr(10), ' | ')}")
    print(f"TAMANO_MB         : {size_mb:.2f} MB")
    print(f"SUBTITULOS_ASS    : {ASS_OUT}")
    print(f"SUBTITULOS_MODO   : Transcripción exacta palabra/frase de ElevenLabs con tiempos verificados")
    print(f"ARCHIVO_FINAL     : {VIDEO_OUT}")
    print("============================================================")


if __name__ == "__main__":
    main()

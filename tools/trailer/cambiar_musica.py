"""
cambiar_musica.py — Reemplaza la música de teaser_final_quito_9x16.mp4 por cualquier .mp3/.wav
en 1 solo comando SIN volver a renderizar el video (aplica fade-in 1.5s y fade-out 2.0s).

Uso:
  uv run --with imageio-ffmpeg tools/trailer/cambiar_musica.py ruta/a/tu_musica.mp3
"""

import argparse
import os
import subprocess
import imageio_ffmpeg


def main():
    ap = argparse.ArgumentParser(description="Cambiar música del teaser sin re-renderizar video.")
    ap.add_argument("audio", help="Ruta al archivo .mp3 o .wav nuevo")
    ap.add_argument("--video", default="teaser_final_quito_9x16.mp4", help="Video MP4 de entrada")
    ap.add_argument("--out", default="", help="Archivo MP4 de salida (por defecto sobrescribe con _nueva_musica.mp4)")
    ap.add_argument("--duration", type=float, default=58.0, help="Duración total del video en segundos")
    args = ap.parse_args()

    if not os.path.exists(args.audio):
        raise FileNotFoundError(f"No se encontró el archivo de audio: {args.audio}")
    if not os.path.exists(args.video):
        raise FileNotFoundError(f"No se encontró el video: {args.video}")

    out_path = args.out or os.path.splitext(args.video)[0] + "_nueva_musica.mp4"
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    fade_out_start = max(0.0, args.duration - 2.0)

    cmd = [
        ff, "-y",
        "-i", args.video,
        "-i", args.audio,
        "-map", "0:v:0",
        "-map", "1:a:0",
        "-c:v", "copy",
        "-af", f"afade=t=in:st=0:d=1.5,afade=t=out:st={fade_out_start:.2f}:d=2.0",
        "-c:a", "aac", "-b:a", "192k",
        "-t", f"{args.duration:.2f}",
        "-movflags", "+faststart",
        "-shortest",
        out_path,
    ]
    subprocess.run(cmd, check=True)
    print(f"[cambiar_musica] OK -> {out_path}")


if __name__ == "__main__":
    main()

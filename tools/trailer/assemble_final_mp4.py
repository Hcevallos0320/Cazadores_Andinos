"""
Assembles the 8 rendered Blender EEVEE scene frame sequences + 8 RGBA Cinzel overlays
+ original Andean soundtrack into teaser_final_quito_9x16.mp4 (1080x1920, 30 FPS, H.264/AAC).
"""
import os
import subprocess
import sys

import imageio_ffmpeg

ROOT_DIR = r"c:\Users\Henry\Documents\Cazadores"
TRAILER_DIR = os.path.join(ROOT_DIR, "tools", "trailer")
FRAMES_DIR = os.path.join(TRAILER_DIR, "frames")
OVERLAYS_DIR = os.path.join(TRAILER_DIR, "overlays")
CLIPS_DIR = os.path.join(TRAILER_DIR, "clips")
AUDIO_WAV = os.path.join(TRAILER_DIR, "soundtrack_quito.wav")
OUTPUT_MP4 = os.path.join(ROOT_DIR, "teaser_final_quito_9x16.mp4")

FPS = 30
XFADE = 0.35
SCENE_DURS = [6.0, 7.0, 7.0, 7.0, 7.0, 7.0, 10.0, 7.0]


def run_ff(cmd, label):
    print(f"[FFMPEG] {label}...", flush=True)
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if res.returncode != 0:
        print(res.stdout[-2000:], file=sys.stderr)
        raise RuntimeError(f"FFmpeg failed on {label} (code {res.returncode})")


def main():
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    os.makedirs(CLIPS_DIR, exist_ok=True)

    # Step 1: Composite each scene's PNG sequence with its smooth-faded Cinzel RGBA overlay
    clip_paths = []
    for idx, dur in enumerate(SCENE_DURS, start=1):
        seq = os.path.join(FRAMES_DIR, f"scene_{idx}", "frame_%04d.jpg")
        ov = os.path.join(OVERLAYS_DIR, f"scene_{idx}.png")
        clip = os.path.join(CLIPS_DIR, f"scene_{idx}.mp4")
        clip_paths.append(clip)

        fade_in_st = 0.35 if idx > 1 else 0.45
        fade_out_st = max(fade_in_st + 0.5, dur - 0.55)
        fc = (
            f"[1:v]format=rgba,"
            f"fade=t=in:st={fade_in_st:.2f}:d=0.45:alpha=1,"
            f"fade=t=out:st={fade_out_st:.2f}:d=0.40:alpha=1[ov];"
            f"[0:v][ov]overlay=0:0:shortest=1,format=yuv420p[out]"
        )
        cmd = [
            ffmpeg, "-y",
            "-framerate", str(FPS),
            "-i", seq,
            "-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.2f}", "-i", ov,
            "-filter_complex", fc,
            "-map", "[out]",
            "-c:v", "libx264", "-preset", "medium", "-crf", "15",
            "-pix_fmt", "yuv420p", "-r", str(FPS),
            clip,
        ]
        run_ff(cmd, f"Scene {idx} overlay composite")

    # Step 2: Chain all 8 clips with 0.35s smooth cross-fades + mux Andean soundtrack
    inputs = []
    for cp in clip_paths:
        inputs += ["-i", cp]
    inputs += ["-i", AUDIO_WAV]
    audio_idx = len(clip_paths)

    xf_filters = []
    prev_lbl = "[0:v]"
    acc_dur = SCENE_DURS[0]
    for i in range(1, len(SCENE_DURS)):
        offset = acc_dur - XFADE
        out_lbl = f"[v{i}]" if i < len(SCENE_DURS) - 1 else "[vfinal]"
        xf_filters.append(f"{prev_lbl}[{i}:v]xfade=transition=fade:duration={XFADE:.2f}:offset={offset:.2f}{out_lbl}")
        prev_lbl = out_lbl
        acc_dur = offset + SCENE_DURS[i]

    total_dur = acc_dur
    afade_out_st = max(0.0, total_dur - 2.0)
    xf_filters.append(
        f"[{audio_idx}:a]atrim=0:{total_dur:.2f},asetpts=PTS-STARTPTS,"
        f"afade=t=in:st=0:d=1.5,afade=t=out:st={afade_out_st:.2f}:d=2.0[afinal]"
    )

    cmd = [
        ffmpeg, "-y",
        *inputs,
        "-filter_complex", ";".join(xf_filters),
        "-map", "[vfinal]", "-map", "[afinal]",
        "-c:v", "libx264", "-preset", "slow", "-crf", "16",
        "-pix_fmt", "yuv420p", "-r", str(FPS),
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000",
        "-movflags", "+faststart",
        OUTPUT_MP4,
    ]
    run_ff(cmd, f"Final 9:16 MP4 mux ({total_dur:.2f}s)")

    sz_mb = os.path.getsize(OUTPUT_MP4) / (1024 * 1024)
    print(f"[SUCCESS] {OUTPUT_MP4} ({sz_mb:.2f} MB, {total_dur:.2f}s, 1080x1920 @ {FPS} FPS)", flush=True)


if __name__ == "__main__":
    main()

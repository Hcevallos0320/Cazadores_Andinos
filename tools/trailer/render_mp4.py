"""
render_mp4.py — Renderizador determinista cuadro a cuadro (1080x1920, H.264 + AAC)
para Cazadores Andinos: La Basílica (Quito).
Usa Microsoft Edge local (WebGL2 + fuentes Cinzel/Cormorant/Montserrat) y muxea
directamente tools/trailer/soundtrack_quito.wav hacia assets/trailer/CazadoresAndinos_Quito_9x16.mp4.

Uso:
  uv run --with playwright --with imageio-ffmpeg tools/trailer/render_mp4.py --fps 30
  uv run --with playwright --with imageio-ffmpeg tools/trailer/render_mp4.py --fps 60
"""

import argparse
import base64
import functools
import http.server
import os
import socketserver
import subprocess
import threading
import time

import imageio_ffmpeg
from playwright.sync_api import sync_playwright

EDGE_PATH = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
WIDTH = 1080
HEIGHT = 1920
DURATION = 59.0


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format, *args):
        pass


def start_local_server(directory: str):
    handler = functools.partial(QuietHandler, directory=directory)
    httpd = socketserver.TCPServer(("127.0.0.1", 0), handler)
    port = httpd.server_address[1]
    th = threading.Thread(target=httpd.serve_forever, daemon=True)
    th.start()
    return httpd, port


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fps", type=int, default=30, help="Capture FPS (30 or 60)")
    ap.add_argument("--out-fps", type=int, default=60, help="Output MP4 FPS (default 60)")
    ap.add_argument("--seconds", type=float, default=DURATION, help="Duration to render (default 59.0)")
    ap.add_argument("--out", type=str, default="", help="Output MP4 path")
    ap.add_argument("--preview-dir", type=str, default="", help="Optional dir to save keyframe JPEGs")
    args = ap.parse_args()

    trailer_dir = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.abspath(os.path.join(trailer_dir, "..", ".."))
    wav_path = os.path.join(trailer_dir, "soundtrack_quito.wav")
    out_mp4 = args.out or os.path.join(repo_root, "assets", "trailer", "CazadoresAndinos_Quito_9x16.mp4")
    os.makedirs(os.path.dirname(out_mp4), exist_ok=True)
    if args.preview_dir:
        os.makedirs(args.preview_dir, exist_ok=True)

    ffmpeg_exe = imageio_ffmpeg.get_ffmpeg_exe()
    httpd, port = start_local_server(trailer_dir)
    url = f"http://127.0.0.1:{port}/index.html?headless=1"

    total_frames = int(round(args.seconds * args.fps))
    print(f"[RenderMP4] URL={url} | {WIDTH}x{HEIGHT} | capture={args.fps}fps -> out={args.out_fps}fps | frames={total_frames}")

    ff_cmd = [
        ffmpeg_exe,
        "-y",
        "-f", "image2pipe",
        "-vcodec", "mjpeg",
        "-framerate", str(args.fps),
        "-i", "-",
        "-i", wav_path,
        "-t", f"{args.seconds:.3f}",
        "-map", "0:v:0",
        "-map", "1:a:0",
        "-r", str(args.out_fps),
        "-c:v", "libx264",
        "-preset", "medium",
        "-crf", "18",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac",
        "-b:a", "192k",
        "-movflags", "+faststart",
        "-shortest",
        out_mp4,
    ]

    t_start = time.perf_counter()
    err_log_path = os.path.join(os.path.dirname(out_mp4), "_ffmpeg_last.log")
    err_file = open(err_log_path, "wb")
    ff_proc = subprocess.Popen(ff_cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=err_file)

    with sync_playwright() as p:
        launch_args = [
            "--enable-webgl",
            "--ignore-gpu-blocklist",
            "--use-gl=angle",
            "--disable-blink-features=AutomationControlled",
        ]
        if os.path.exists(EDGE_PATH):
            browser = p.chromium.launch(executable_path=EDGE_PATH, headless=True, args=launch_args)
        else:
            browser = p.chromium.launch(channel="msedge", headless=True, args=launch_args)

        context = browser.new_context(viewport={"width": WIDTH, "height": HEIGHT}, device_scale_factor=1)
        page = context.new_page()
        page.on("console", lambda msg: print(f"[Browser:{msg.type}] {msg.text}") if msg.type == "error" else None)
        page.goto(url, wait_until="networkidle", timeout=60000)
        page.wait_for_function("window.__TRAILER_READY === true", timeout=30000)
        page.evaluate("document.fonts.ready")
        # Warm-up frame
        page.evaluate("window.__TRAILER_RENDER_AT(0.0)")

        cdp = context.new_cdp_session(page)
        key_times = {2.5, 9.5, 17.5, 23.0, 26.5, 32.5, 39.5, 45.0, 49.0, 55.0}

        for i in range(total_frames):
            t = i / args.fps
            page.evaluate("(t) => window.__TRAILER_RENDER_AT(t)", t)
            shot = cdp.send("Page.captureScreenshot", {"format": "jpeg", "quality": 92})
            raw = base64.b64decode(shot["data"])
            assert ff_proc.stdin is not None
            ff_proc.stdin.write(raw)

            if args.preview_dir:
                for kt in list(key_times):
                    if abs(t - kt) < (0.6 / args.fps):
                        with open(os.path.join(args.preview_dir, f"frame_{kt:04.1f}s.jpg"), "wb") as kf:
                            kf.write(raw)
                        key_times.discard(kt)

            if (i + 1) % max(1, args.fps * 10) == 0 or i == total_frames - 1:
                elapsed = time.perf_counter() - t_start
                ms_f = (elapsed / (i + 1)) * 1000.0
                print(f"[RenderMP4] {i + 1}/{total_frames} frames ({t:.1f}s) | {ms_f:.1f} ms/frame | elapsed {elapsed:.1f}s", flush=True)

        browser.close()

    assert ff_proc.stdin is not None
    ff_proc.stdin.close()
    ff_proc.wait()
    err_file.close()
    httpd.shutdown()

    if ff_proc.returncode != 0:
        with open(err_log_path, "r", encoding="utf-8", errors="ignore") as rf:
            err_tail = rf.read()[-800:]
        raise RuntimeError(f"FFmpeg failed ({ff_proc.returncode}): {err_tail}")
    if os.path.exists(err_log_path):
        os.remove(err_log_path)

    mb = os.path.getsize(out_mp4) / (1024 * 1024)
    print(f"[RenderMP4] DONE -> {out_mp4} ({mb:.2f} MB) in {time.perf_counter() - t_start:.1f}s")


if __name__ == "__main__":
    main()

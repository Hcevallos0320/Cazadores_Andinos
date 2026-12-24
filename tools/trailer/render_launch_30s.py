"""
render_launch_30s.py — Renderiza CazadoresAndinos_Lanzamiento_30s_9x16.mp4
(1080x1920, 30 FPS, 30.0s exactos, H.264 yuv420p + AAC 192k)
con transiciones de impacto, partículas doradas, estallido de Parry,
monedas volando, recuadro gigante QUITO2026 y contador animado 0 -> 100 + check verde.
"""
import math
import os
import subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont
import imageio_ffmpeg

ROOT = r"c:\Users\Henry\Documents\Cazadores"
ART = r"C:\Users\Henry\.gemini\antigravity\brain\06e876d9-3ac0-45a0-bf3b-b31b25c8ce79"
PREV = os.path.join(ROOT, "tools", "trailer", "previews")
AUDIO = os.path.join(ROOT, "tools", "trailer", "launch_30s", "trailer_30s_mix.wav")
OUT_MP4 = os.path.join(ROOT, "CazadoresAndinos_Lanzamiento_30s_9x16.mp4")

W, H = 1080, 1920
FPS = 30
DURATION = 30.0
TOTAL_FRAMES = int(DURATION * FPS)  # 900 frames

def load_cover(path, w=W, h=H):
    im = Image.open(path).convert("RGB")
    iw, ih = im.size
    scale = max(w / iw, h / ih)
    nw, nh = int(iw * scale + 0.5), int(ih * scale + 0.5)
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x0 = (nw - w) // 2
    y0 = (nh - h) // 2
    return im.crop((x0, y0, x0 + w, y0 + h))

def load_font(size):
    for fp in [
        r"C:\Windows\Fonts\georgiab.ttf",
        r"C:\Windows\Fonts\impact.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
    ]:
        if os.path.exists(fp):
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()

def load_sans(size):
    for fp in [
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
    ]:
        if os.path.exists(fp):
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()

F_HUGE = load_font(96)
F_BIG = load_font(74)
F_MED = load_font(52)
F_CODE = load_sans(104)
F_SUB = load_sans(40)
F_COUNT = load_sans(136)

def draw_gold_text(draw, cx, cy, text, font, fill=(255, 218, 86), stroke_w=8, stroke_col=(10, 8, 14)):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    x = cx - tw // 2 - bbox[0]
    y = cy - th // 2 - bbox[1]
    # Drop shadow
    draw.text((x, y + 6), text, font=font, fill=(0, 0, 0, 215))
    draw.text((x, y), text, font=font, fill=fill, stroke_width=stroke_w, stroke_fill=stroke_col)

def zoom_crop(base_im, zoom, dx=0.0, dy=0.0):
    cw = int(W / zoom)
    ch = int(H / zoom)
    cx = W // 2 + int(dx)
    cy = H // 2 + int(dy)
    x0 = max(0, min(W - cw, cx - cw // 2))
    y0 = max(0, min(H - ch, cy - ch // 2))
    return base_im.crop((x0, y0, x0 + cw, y0 + ch)).resize((W, H), Image.Resampling.BILINEAR)

def main():
    # Preload oversized base frames (1.28x for smooth Ken Burns & impact zooms)
    BW, BH = int(W * 1.25), int(H * 1.25)
    s1 = load_cover(os.path.join(ART, "cazadores_scene1_hook_1798121154520.jpg"), W, H)
    s2a = load_cover(os.path.join(PREV, "preview_escena_3.png"), W, H)
    s2b = load_cover(os.path.join(PREV, "preview_escena_4.png"), W, H)
    s2c = load_cover(os.path.join(PREV, "preview_escena_5.png"), W, H)
    s4 = load_cover(os.path.join(ART, "cazadores_scene4_100_players_v2_1798121199756.jpg"), W, H)
    s5 = load_cover(os.path.join(ART, "cazadores_scene5_epic_finale_1798121174477.jpg"), W, H)

    # Scene 3: Composite dramatic colonial gold chest onto dark Quito night backdrop
    chest_icon = Image.open(os.path.join(ROOT, "robux_icons", "10_prod_monedas_8500.png")).convert("RGBA")
    s3 = ImageEnhance.Brightness(s1).enhance(0.32).filter(ImageFilter.GaussianBlur(14)).convert("RGBA")
    chest_big = chest_icon.resize((780, 780), Image.Resampling.LANCZOS)
    # Soft circular feather on chest
    cmask = Image.new("L", (780, 780), 0)
    cd = ImageDraw.Draw(cmask)
    cd.ellipse([30, 30, 750, 750], fill=255)
    cmask = cmask.filter(ImageFilter.GaussianBlur(28))
    s3.paste(chest_big, ((W - 780) // 2, 230), cmask)
    s3 = s3.convert("RGB")

    # Deterministic floating golden embers / coins particles
    rng = np.random.default_rng(2026)
    embers = [(rng.uniform(0, W), rng.uniform(0, H), rng.uniform(3, 10), rng.uniform(90, 260), rng.uniform(0, 6.28)) for _ in range(42)]
    coins = [(rng.uniform(-1.0, 1.0), rng.uniform(-1.0, 1.0), rng.uniform(0.0, 1.0), rng.uniform(0.5, 1.4)) for _ in range(28)]

    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    cmd = [
        ffmpeg, "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo",
        "-s", f"{W}x{H}", "-pix_fmt", "rgb24", "-r", str(FPS),
        "-i", "-",
        "-i", AUDIO,
        "-c:v", "libx264", "-preset", "medium", "-crf", "19",
        "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k",
        "-shortest", "-movflags", "+faststart",
        OUT_MP4,
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)

    # Cut flash timestamps (golden impact transitions)
    cut_times = [0.0, 4.0, 6.8, 9.5, 12.0, 19.0, 26.0]

    for f in range(TOTAL_FRAMES):
        t = f / FPS

        # Select scene + dynamic Ken Burns / impact zoom
        if t < 4.0:
            u = t / 4.0
            zoom = 1.0 + 0.16 * (u ** 0.75)
            shake_x = int(math.sin(t * 48) * 10) if 1.5 < t < 1.9 else 0
            frame = zoom_crop(s1, zoom, shake_x, -int(u * 24)).convert("RGBA")
        elif t < 12.0:
            u = (t - 4.0) / 8.0
            if t < 6.5:
                sub = (t - 4.0) / 2.5
                frame = zoom_crop(s2a, 1.04 + 0.14 * sub, int(math.sin(t * 40) * 6), 0).convert("RGBA")
            elif t < 9.4:
                sub = (t - 6.5) / 2.9
                sh = int(math.sin(t * 70) * 18) if 6.75 < t < 7.2 else 0
                frame = zoom_crop(s2b, 1.02 + 0.18 * sub, sh, 0).convert("RGBA")
            else:
                sub = (t - 9.4) / 2.6
                # Fast dash lateral sweep
                frame = zoom_crop(s2c, 1.12 + 0.10 * sub, int((sub - 0.5) * 90), 0).convert("RGBA")
        elif t < 19.0:
            u = (t - 12.0) / 7.0
            zoom = 1.02 + 0.10 * math.sin(u * math.pi * 0.65)
            frame = zoom_crop(s3, zoom, 0, -int(u * 18)).convert("RGBA")
        elif t < 26.0:
            u = (t - 19.0) / 7.0
            zoom = 1.0 + 0.14 * u
            frame = zoom_crop(s4, zoom, 0, -int(u * 28)).convert("RGBA")
        else:
            u = (t - 26.0) / 4.0
            zoom = 1.0 + 0.12 * u
            frame = zoom_crop(s5, zoom, 0, -int(u * 20)).convert("RGBA")

        overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        od = ImageDraw.Draw(overlay)

        # Subtle dark cinema letterbox bars & top/bottom gradient vignette for crisp readability
        od.rectangle([0, 0, W, 240], fill=(8, 8, 14, 105))
        od.rectangle([0, H - 360, W, H], fill=(8, 8, 14, 125))

        # Floating golden combat sparks / embers across all scenes
        for ex, ey, er, spd, ph in embers:
            px = (ex + math.sin(t * 2.2 + ph) * 28) % W
            py = (ey - t * spd) % H
            alpha = int(135 + 95 * math.sin(t * 5.0 + ph))
            od.ellipse([px - er, py - er, px + er, py + er], fill=(255, 210, 78, alpha))

        # Scene-specific VFX + exact script typography
        if t < 4.0:
            # Scene 1: "¡YA ESTÁ LISTO!"
            pop = min(1.0, (t / 0.35))
            y_pos = int(310 + (1.0 - pop) * 40)
            od.rounded_rectangle([140, y_pos - 76, W - 140, y_pos + 76], radius=22, fill=(14, 11, 20, 185), outline=(248, 198, 62, 235), width=5)
            draw_gold_text(od, W // 2, y_pos, "¡YA ESTÁ LISTO!", F_HUGE, fill=(255, 224, 96))
            draw_gold_text(od, W // 2, H - 240, "CAZADORES ANDINOS: LA BASÍLICA", F_MED, fill=(255, 244, 212), stroke_w=6)

        elif t < 12.0:
            # Scene 2: Parry yellow-gold burst at 6.8s + Dash turquoise streaks at 9.6s
            if 6.75 <= t <= 7.55:
                pu = (t - 6.75) / 0.80
                rad = int(60 + pu * 460)
                a_ring = int(235 * (1.0 - pu))
                od.ellipse([W // 2 - rad, H // 2 - rad, W // 2 + rad, H // 2 + rad], outline=(255, 232, 92, a_ring), width=18)
                draw_gold_text(od, W // 2, H // 2 - 40, "¡PARRY PERFECTO!", F_BIG, fill=(255, 236, 98))
            if 9.50 <= t <= 10.25:
                du = (t - 9.50) / 0.75
                a_dash = int(200 * (1.0 - du))
                for k in range(6):
                    ly = 560 + k * 115
                    od.line([(80 + int(du * 300), ly), (W - 80, ly - 30)], fill=(112, 238, 224, a_dash), width=8)
            od.rounded_rectangle([70, 210, W - 70, 355], radius=20, fill=(14, 11, 20, 190), outline=(248, 198, 62, 230), width=4)
            draw_gold_text(od, W // 2, 258, "LEYENDAS DE ECUADOR", F_MED, fill=(255, 220, 88))
            draw_gold_text(od, W // 2, 318, "• PARRY & JEFES •", F_SUB, fill=(255, 245, 220), stroke_w=5)
            # Boss tags
            if t < 9.4:
                draw_gold_text(od, W // 2, H - 230, "SUPAY CHAMÁN  •  LA DAMA TAPADA", F_SUB, fill=(255, 196, 96), stroke_w=5)
            else:
                draw_gold_text(od, W // 2, H - 230, "QUITO COLONIAL NOCTURNO", F_SUB, fill=(145, 228, 255), stroke_w=5)

        elif t < 19.0:
            # Scene 3: Flying gold coins + GIANT QUITO2026 promo box
            u = (t - 12.0) / 7.0
            for vx, vy, phase, spd in coins:
                cu = (u * spd + phase) % 1.0
                cx = W // 2 + int(vx * cu * 620)
                cy = 620 + int(vy * cu * 720)
                cr = int(12 + cu * 26)
                ca = int(235 * (1.0 - max(0.0, (cu - 0.75) / 0.25)))
                od.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=(255, 212, 68, ca), outline=(146, 96, 18, ca), width=4)

            pulse = 1.0 + 0.03 * math.sin(t * 9.0)
            bx0, by0, bx1, by1 = 95, 1020, W - 95, 1370
            od.rounded_rectangle([bx0, by0, bx1, by1], radius=28, fill=(16, 12, 24, 225), outline=(255, 208, 62, 255), width=8)
            od.rounded_rectangle([bx0 + 14, by0 + 14, bx1 - 14, by1 - 14], radius=20, outline=(255, 236, 148, 165), width=3)
            draw_gold_text(od, W // 2, by0 + 78, "CÓDIGO GRATIS:", F_MED, fill=(255, 242, 196), stroke_w=6)
            draw_gold_text(od, W // 2, by0 + 195, "QUITO2026", F_CODE, fill=(255, 218, 68), stroke_w=10)
            draw_gold_text(od, W // 2, by0 + 298, "RECOMPENSA GRATIS DE LANZAMIENTO", F_SUB, fill=(132, 250, 174), stroke_w=5)

        elif t < 26.0:
            # Scene 4: Animated 0 -> 100 counter + green check!
            u = (t - 19.0) / 7.0
            cnt_u = min(1.0, u / 0.74)  # Reaches 100 at 24.2s!
            count_val = int(round(100 * (1.0 - (1.0 - cnt_u) ** 2.2)))
            od.rounded_rectangle([85, 200, W - 85, 370], radius=22, fill=(14, 12, 22, 200), outline=(255, 198, 56, 235), width=5)
            draw_gold_text(od, W // 2, 258, "META: 100 JUGADORES", F_BIG, fill=(255, 214, 72))
            draw_gold_text(od, W // 2, 330, "PARA TODAS LAS EDADES", F_SUB, fill=(148, 250, 182), stroke_w=5)

            # Giant animated counter card in center-lower
            cb0, cb1 = 150, W - 150
            cy0, cy1 = 1090, 1420
            border_c = (72, 240, 132, 255) if count_val >= 100 else (248, 196, 62, 245)
            od.rounded_rectangle([cb0, cy0, cb1, cy1], radius=28, fill=(14, 14, 24, 220), outline=border_c, width=7)
            val_txt = f"{count_val} / 100" if count_val < 100 else "100 / 100 ✓"
            val_col = (102, 255, 152) if count_val >= 100 else (255, 226, 98)
            draw_gold_text(od, W // 2, cy0 + 125, val_txt, F_COUNT, fill=val_col, stroke_w=9)

            # Progress bar
            pb_x0, pb_x1 = cb0 + 48, cb1 - 48
            pb_y0, pb_y1 = cy0 + 235, cy0 + 278
            od.rounded_rectangle([pb_x0, pb_y0, pb_x1, pb_y1], radius=16, fill=(32, 30, 46, 230))
            fill_w = max(24, int((pb_x1 - pb_x0) * (count_val / 100.0)))
            bar_col = (68, 236, 126, 255) if count_val >= 100 else (248, 194, 52, 255)
            od.rounded_rectangle([pb_x0, pb_y0, pb_x0 + fill_w, pb_y1], radius=16, fill=bar_col)

        else:
            # Scene 5: Epic Finale (0:26 - 0:30)
            od.rounded_rectangle([75, 260, W - 75, 510], radius=26, fill=(14, 11, 20, 195), outline=(255, 206, 66, 245), width=6)
            draw_gold_text(od, W // 2, 345, "CAZADORES ANDINOS", F_BIG, fill=(255, 222, 86))
            draw_gold_text(od, W // 2, 438, "LA BASÍLICA", F_HUGE, fill=(255, 246, 208))

            # Call-to-action pill at bottom
            od.rounded_rectangle([140, H - 350, W - 140, H - 220], radius=26, fill=(192, 36, 46, 235), outline=(255, 218, 92, 255), width=6)
            draw_gold_text(od, W // 2, H - 285, "¡JUEGA YA EN ROBLOX!", F_MED, fill=(255, 250, 232), stroke_w=6)

        # Impact golden flash on scene cuts
        for ct in cut_times:
            dt = t - ct
            if 0.0 <= dt < 0.28:
                fa = int(175 * (1.0 - dt / 0.28) ** 2)
                od.rectangle([0, 0, W, H], fill=(255, 224, 128, fa))

        comp = Image.alpha_composite(frame, overlay).convert("RGB")
        proc.stdin.write(comp.tobytes())

    proc.stdin.close()
    ret = proc.wait()
    if ret != 0:
        raise RuntimeError(f"FFmpeg exited with code {ret}")
    size_mb = os.path.getsize(OUT_MP4) / (1024 * 1024)
    print(f"VIDEO_READY: {OUT_MP4} ({size_mb:.2f} MB)")

if __name__ == "__main__":
    main()

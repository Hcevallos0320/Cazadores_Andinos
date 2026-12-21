"""
generate_overlays.py — Genera los 8 overlays tipográficos transparentes RGBA (1080x1920)
con fuentes Cinzel / Cormorant Garamond / Montserrat y Zonas Seguras de TikTok (15% arriba, 22% abajo, 14% derecha).
"""

import os
from playwright.sync_api import sync_playwright

EDGE_PATH = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
RELEASE_LABEL = "PRÓXIMAMENTE EN ROBLOX"

SCENES = [
    {
        "idx": 1,
        "kicker": "QUITO · LA NOCHE DEL PACTO",
        "title": "LA PIEDRA QUE FALTÓ",
        "subtitle": "«En el corazón de Quito... una sola piedra selló el abismo.»",
        "pills": ["Leyenda de Quito", "Misión de Cantuña"],
    },
    {
        "idx": 2,
        "kicker": "QUITO COLONIAL",
        "title": "LA BASÍLICA",
        "subtitle": "«Acepta contratos, domina el Parry y entra a la noche.»",
        "pills": ["Misiones de Cantuña", "Plaza Nvl 1–3"],
    },
    {
        "idx": 3,
        "kicker": "INTERIOR DEL TEMPLO",
        "title": "TRES NIVELES DE PELIGRO",
        "subtitle": "«Cada pasillo y bóveda esconde ánimas más letales.»",
        "pills": ["Enemigos Nvl 10–20", "Ataques Telegrafiados"],
    },
    {
        "idx": 4,
        "kicker": "ESPÍRITUS DE LA BASÍLICA",
        "title": "AYA HUMA & BELLA AURORA",
        "subtitle": "«Lee el destello: Parry al oro, esquiva el carmesí.»",
        "pills": ["Invocaciones", "Botín: Plata"],
    },
    {
        "idx": 5,
        "kicker": "TORRE DE LA LINTERNA",
        "title": "LA TUNDA · NVL 22",
        "subtitle": "«Rompe el sello de la Basílica para desafiarla.»",
        "pills": ["Minijefe", "Constelaciones del Abismo"],
    },
    {
        "idx": 6,
        "kicker": "ENTRAÑAS DE QUITO",
        "title": "LAS CATACUMBAS · NVL 25",
        "subtitle": "«Donde el agua oscura susurra y despierta el guardián final.»",
        "pills": ["Jefe Final", "Constelaciones del Abismo"],
    },
    {
        "idx": 7,
        "kicker": "FORJA Y PROFUNDIDADES",
        "title": "FORJA TU LEYENDA",
        "subtitle": "«Consigue Constelaciones, sube tu equipo a 5.0 y desciende bajo Quito.»",
        "pills": ["Nuevas Armaduras", "Forja 1.0 → 5.0"],
    },
    {
        "idx": 8,
        "closing": True,
    },
]

HTML_TPL = """<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8" />
<link rel="preconnect" href="https://fonts.googleapis.com" />
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
<link href="https://fonts.googleapis.com/css2?family=Cinzel:wght@600;700;900&family=Cormorant+Garamond:ital,wght@0,500;0,600;1,500;1,600&family=Montserrat:wght@500;600;700&display=swap" rel="stylesheet" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body { width: 1080px; height: 1920px; background: transparent; overflow: hidden; }
  .scrim {
    position: absolute; inset: 0;
    background: linear-gradient(to top, rgba(6,5,10,0.88) 0%, rgba(6,5,10,0.52) 27%, rgba(6,5,10,0.0) 48%);
  }
  .scrim.closing {
    background: radial-gradient(ellipse at center, rgba(8,6,14,0.45) 0%, rgba(4,3,7,0.85) 100%);
  }
  /* Zonas seguras TikTok: 15% top, 22% bottom, 14% right */
  .safe {
    position: absolute; top: 15%; bottom: 22%; left: 6%; right: 14%;
    display: flex; flex-direction: column; justify-content: flex-end;
  }
  .card {
    padding: 28px 34px 30px 38px;
    border-left: 4px solid #e0b14d;
    background: linear-gradient(90deg, rgba(7,6,12,0.82) 0%, rgba(7,6,12,0.52) 74%, rgba(7,6,12,0.0) 100%);
  }
  .kicker {
    font-family: 'Montserrat', sans-serif; font-size: 22px; font-weight: 700;
    letter-spacing: 0.28em; color: #f6dc94; text-transform: uppercase;
    text-shadow: 0 3px 12px rgba(0,0,0,0.95); margin-bottom: 12px;
  }
  .rule {
    width: 240px; height: 2px;
    background: linear-gradient(90deg, #f6dc94, rgba(216,171,76,0));
    margin-bottom: 16px;
  }
  .title {
    font-family: 'Cinzel', Georgia, serif; font-size: 56px; font-weight: 700;
    line-height: 1.08; letter-spacing: 0.05em; color: #f7f1e3;
    text-shadow: 0 4px 22px rgba(0,0,0,0.98), 0 1px 3px #000; margin-bottom: 16px;
  }
  .sub {
    font-family: 'Cormorant Garamond', Georgia, serif; font-style: italic;
    font-size: 35px; line-height: 1.24; color: #e8e1d2;
    text-shadow: 0 2px 14px rgba(0,0,0,0.98); margin-bottom: 22px;
  }
  .pills { display: flex; flex-wrap: wrap; gap: 12px; }
  .pill {
    font-family: 'Montserrat', sans-serif; font-size: 19px; font-weight: 600;
    letter-spacing: 0.06em; color: #f6e1ae;
    padding: 9px 20px; border-radius: 999px;
    border: 1.5px solid rgba(224,177,77,0.65);
    background: rgba(12,10,18,0.82);
    text-shadow: 0 1px 4px #000;
  }
  .closing-wrap {
    position: absolute; top: 15%; bottom: 22%; left: 6%; right: 14%;
    display: flex; flex-direction: column; align-items: center; justify-content: center;
    text-align: center;
  }
  .c-kicker {
    font-family: 'Montserrat', sans-serif; font-size: 22px; font-weight: 700;
    letter-spacing: 0.30em; color: #f6dc94; margin-bottom: 18px;
    text-shadow: 0 3px 14px #000;
  }
  .c-rule {
    width: 320px; height: 2px;
    background: linear-gradient(90deg, transparent, #f6dc94, transparent);
    margin-bottom: 34px;
  }
  .c-title {
    font-family: 'Cinzel', Georgia, serif; font-size: 90px; font-weight: 900;
    line-height: 1.04; letter-spacing: 0.09em;
    background: linear-gradient(180deg, #fff6da 0%, #e8ba50 55%, #a16e1b 100%);
    -webkit-background-clip: text; background-clip: text; color: transparent;
    filter: drop-shadow(0 6px 22px rgba(0,0,0,0.98)); margin-bottom: 18px;
  }
  .c-sub {
    font-family: 'Cinzel', Georgia, serif; font-size: 38px; font-weight: 600;
    letter-spacing: 0.28em; color: #f5efe2; text-shadow: 0 3px 16px #000; margin-bottom: 48px;
  }
  .c-rel {
    font-family: 'Montserrat', sans-serif; font-size: 25px; font-weight: 700;
    letter-spacing: 0.24em; color: #fff6dc;
    padding: 16px 36px; border: 2px solid rgba(235,190,86,0.78);
    background: rgba(18,13,6,0.78); margin-bottom: 44px;
  }
  .c-quote {
    font-family: 'Cormorant Garamond', Georgia, serif; font-style: italic;
    font-size: 35px; color: #dfd4c2; text-shadow: 0 3px 14px #000;
  }
</style>
</head>
<body>__BODY__</body>
</html>
"""


def main():
    out_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "overlays")
    os.makedirs(out_dir, exist_ok=True)
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=EDGE_PATH, headless=True)
        page = browser.new_page(viewport={"width": 1080, "height": 1920}, device_scale_factor=1)
        for sc in SCENES:
            if sc.get("closing"):
                body = f"""
                <div class="scrim closing"></div>
                <div class="closing-wrap">
                  <div class="c-kicker">QUITO · FANTASÍA OSCURA ANDINA</div>
                  <div class="c-rule"></div>
                  <div class="c-title">CAZADORES<br/>ANDINOS</div>
                  <div class="c-sub">— LA BASÍLICA —</div>
                  <div class="c-rel">{RELEASE_LABEL}</div>
                  <div class="c-quote">« Wañunqanki... o cazarás en las sombras »</div>
                </div>"""
            else:
                pills_html = "".join(f'<span class="pill">{t}</span>' for t in sc["pills"])
                body = f"""
                <div class="scrim"></div>
                <div class="safe">
                  <div class="card">
                    <div class="kicker">{sc["kicker"]}</div>
                    <div class="rule"></div>
                    <div class="title">{sc["title"]}</div>
                    <div class="sub">{sc["subtitle"]}</div>
                    <div class="pills">{pills_html}</div>
                  </div>
                </div>"""
            page.set_content(HTML_TPL.replace("__BODY__", body), wait_until="networkidle")
            page.evaluate("document.fonts.ready")
            out_png = os.path.join(out_dir, f"scene_{sc['idx']}.png")
            page.screenshot(path=out_png, omit_background=True)
            print(f"[Overlay] Saved {out_png}")
        browser.close()


if __name__ == "__main__":
    main()

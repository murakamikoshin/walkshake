"""Build an offline walkthrough with the same demo assets as index.html."""

import base64
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def data_uri(path):
    mime = "image/svg+xml" if path.suffix == ".svg" else "image/webp"
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    return f"data:{mime};base64,{encoded}"


def build():
    catalog = {p.stem: data_uri(p) for p in sorted((ROOT / "assets").glob("*.webp"))}
    js = (ROOT / "ui.js").read_text(encoding="utf-8")
    css = (ROOT / "style.css").read_text(encoding="utf-8")
    html = (ROOT / "index.html").read_text(encoding="utf-8")
    if js.count('`assets/${id}.webp`') != 1:
        raise ValueError("Expected one imageURL template in ui.js")
    js = js.replace('`assets/${id}.webp`', f"({json.dumps(catalog)})[id]")
    html = html.replace('<link rel="stylesheet" href="style.css">', f"<style>{css}</style>")
    for script in ('looks.js', 'editor.js'):
        html = html.replace(f'<script src="{script}"></script>', f'<script>{(ROOT / script).read_text(encoding="utf-8")}</script>')
    html = html.replace('<script src="ui.js"></script>', f"<script>{js}</script>")
    for relative in ("brand/walkshake.svg", "brand/walkshake-ink.svg", "assets/sample.svg"):
        html = html.replace(relative, data_uri(ROOT / relative))
    for key, value in catalog.items():
        html = html.replace(f"assets/{key}.webp", value)
    if "assets/" in html or "brand/" in html or 'src="ui.js"' in html or 'href="style.css"' in html:
        raise ValueError("Unexpected local reference in export")
    return html


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 pack.py /tmp/Walkshake_UI.html")
    Path(sys.argv[1]).write_text(build(), encoding="utf-8")

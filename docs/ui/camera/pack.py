"""Bundle the camera study with its existing Walkshake assets for offline testing."""
import base64
import json
from pathlib import Path
import sys

root=Path(__file__).resolve().parent
ui=root.parent if (root.parent/'looks.js').exists() else root

def data(path,mime):
    return "data:"+mime+";base64,"+base64.b64encode((ui/path).read_bytes()).decode()

html=(root/'index.html').read_text()
css=(root/'camera.css').read_text()
js=(root/'camera.js').read_text()
photos=[data(f'assets/{name}.webp','image/webp') for name in ('sky','smile','coffee','tail','night','street')]
start=js.index('const samples ')
js=js[:start]+'const samples='+json.dumps(photos)+';'+js[js.index(';',start)+1:]
html=html.replace('<link rel="stylesheet" href="camera.css" />',f'<style>{css}</style>').replace('src="../brand/walkshake-ink.svg"','src="'+data('brand/walkshake-ink.svg','image/svg+xml')+'"')
html=html.replace('<script src="../looks.js"></script>','<script>'+(ui/'looks.js').read_text()+'</script>').replace('<script src="camera.js"></script>','<script>'+js+'</script>')
Path(sys.argv[1]).write_text(html)

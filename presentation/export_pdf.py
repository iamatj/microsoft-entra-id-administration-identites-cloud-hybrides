"""Exporte la présentation HTML en PDF, une page par slide.

Usage (depuis presentation/) :
    python export_pdf.py                       # index.html -> slides.pdf
    python export_pdf.py index.html cours.pdf  # autres chemins
    python export_pdf.py --taille 1280x720     # pages plus légères

Prérequis, une fois par poste :
    pip install playwright pillow
    python -m playwright install chromium

Le script ouvre la présentation dans Chromium sans interface, fait une capture par slide et assemble
les captures en PDF. Le compteur de slides et le panneau des notes sont masqués.
Avec un deck assemblé par construire.py, le nombre de slides est lu dans la page ; sinon, le script
avance jusqu'à ce que deux captures successives soient identiques.
"""
import argparse
import io
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

MAX_SLIDES = 300
TOUCHE_SUIVANTE = "ArrowRight"

parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
parser.add_argument("entree", nargs="?", default="index.html", help="la présentation (index.html)")
parser.add_argument("sortie", nargs="?", default="slides.pdf", help="le PDF produit (slides.pdf)")
parser.add_argument("--taille", default="1920x1080", help="taille des pages en pixels (1920x1080)")
args = parser.parse_args()

largeur, hauteur = (int(v) for v in args.taille.lower().split("x"))
url = Path(args.entree).resolve().as_uri()

captures = []
with sync_playwright() as p:
    navigateur = p.chromium.launch()
    page = navigateur.new_page(viewport={"width": largeur, "height": hauteur})
    page.goto(url)
    page.evaluate("document.fonts.ready")
    # Pas de compteur ni de notes dans le PDF
    page.add_style_tag(content="#compteur, #notes { display: none !important; }")
    page.wait_for_timeout(1000)

    # construire.py : une <section> par slide, navigation au clavier
    nombre = page.evaluate("document.querySelectorAll('#scene > section').length")
    if nombre:
        for i in range(nombre):
            captures.append(page.screenshot())
            if i < nombre - 1:
                page.keyboard.press(TOUCHE_SUIVANTE)
                page.wait_for_timeout(400)
    else:
        precedente = None
        for _ in range(MAX_SLIDES):
            png = page.screenshot()
            if png == precedente:  # plus rien ne bouge : dernière slide atteinte
                break
            captures.append(png)
            precedente = png
            page.keyboard.press(TOUCHE_SUIVANTE)
            page.wait_for_timeout(600)
    navigateur.close()

images = [Image.open(io.BytesIO(c)).convert("RGB") for c in captures]
# 144 ppp : une page de 1920 px fait 13,33 pouces, le format 16:9 des logiciels de présentation
resolution = 144 * largeur / 1920
images[0].save(args.sortie, save_all=True, append_images=images[1:], resolution=resolution)
print(f"{args.sortie} : {len(images)} pages")

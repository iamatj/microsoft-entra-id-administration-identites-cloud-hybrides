# Les slides

Ouvrez `index.html` dans un navigateur (Edge ou Chrome) :

| Touche | Effet |
|--------|-------|
| flèche droite, espace, Page suivante, clic | slide suivante |
| flèche gauche, Page précédente | slide précédente |
| Début / Fin | première / dernière slide |
| `N` | affiche ou masque les notes du formateur |
| `F` | plein écran |

Le lien `index.html#c8-architecture` ouvre directement une slide (l'identifiant est le nom du fichier dans `slides/`). L'adresse se met à jour à chaque slide : un marque-page garde votre position.

| Fichier | Rôle |
|---------|------|
| `slides/<id>.html` | une slide par fichier, 1920 × 1080, styles en ligne, notes du formateur dans `<aside>` |
| `deck.json` | titre, ordre des slides, sections (une par chapitre), polices |
| `construire.py` | assemble `index.html`, page autonome |
| `index.html` | généré : ne pas modifier à la main |
| `export_pdf.py` | exporte `index.html` en `slides.pdf`, une page par slide |

## Après une modification

Depuis `presentation/` :

```bash
python construire.py        # slides/ + deck.json -> index.html
python export_pdf.py        # index.html -> slides.pdf (sans compteur ni notes)
```

Prérequis de l'export, une fois par poste : `pip install playwright pillow`, puis `python -m playwright install chromium`.

## Organisation

Introduction (`cover` à `lab`), puis pour chaque jour : `jN-debut`, les chapitres (`cK-incident`, `cK-solution`, les concepts `cK-<sujet>`, `cK-tp`), les pauses et déjeuners à l'heure du programme, `qcm-jN` et `fin-jN`. Le jour 4 se termine par `epilogue`, `qcm-j4` (clôture, 16h30) et `fin`. Les horaires et durées viennent de `programme-4-jours.md` : s'il change, cherchez les heures (`10h45`, `15h15`…) et les durées de TP dans `slides/`.

## Charte Brumea

Ardoise `#22313F` (couverture, incidents, QCM, fins de journée), sable `#F4F1EA` (fond clair), cartes `#FBFAF6` et `#E9E3D6`, goémon `#3A7D7C` (« Le concept », cadres techniques), granit `#2C4A52` (TP, déjeuners), brique `#D9633B` (pauses, alertes), ajonc `#F0C75E` (accents sur fond sombre). Code sur `#16222C`. Polices : Fraunces (titres), DM Sans (texte), JetBrains Mono (code).

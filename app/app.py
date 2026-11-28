r"""Brumea Dossiers : l'intranet où les comptables consultent les dossiers clients.

Deux modes :
- « avant » : CLIENT_ID vide -> connexion par mot de passe local (comptes-locaux.json), comme en 2019 ;
- « Entra ID » : CLIENT_ID renseigné -> connexion OpenID Connect (flux code d'autorisation, MSAL),
  autorisation par les rôles d'application Dossiers.Lecture et Dossiers.Admin.

Configuration : variables d'environnement, ou fichier désigné par BRUMEA_CONFIG
(par défaut C:\Brumea\dossiers\config.env), lignes CLE=valeur.
"""
import json
import os
import pathlib
import socket
import uuid
from functools import wraps

from flask import Flask, abort, redirect, render_template, request, session, url_for

VERSION = "1.0.0"
ICI = pathlib.Path(__file__).resolve().parent


def lire_config():
    conf = {}
    fichier = pathlib.Path(os.environ.get("BRUMEA_CONFIG", r"C:\Brumea\dossiers\config.env"))
    if fichier.exists():
        for ligne in fichier.read_text(encoding="utf-8-sig").splitlines():
            ligne = ligne.strip()
            if ligne and not ligne.startswith("#") and "=" in ligne:
                cle, valeur = ligne.split("=", 1)
                conf[cle.strip()] = valeur.strip()
    for cle in ("TENANT_ID", "CLIENT_ID", "CLIENT_SECRET", "REDIRECT_URI", "SECRET_KEY"):
        if os.environ.get(cle):
            conf[cle] = os.environ[cle]
    return conf


CONF = lire_config()
MODE_ENTRA = bool(CONF.get("CLIENT_ID"))
AUTORITE = f"https://login.microsoftonline.com/{CONF.get('TENANT_ID', 'organizations')}"

app = Flask(__name__)
app.secret_key = CONF.get("SECRET_KEY") or uuid.uuid4().hex
# Derrière le proxy d'application, l'URL vue par le navigateur est en https
app.config.update(SESSION_COOKIE_SECURE=CONF.get("REDIRECT_URI", "").startswith("https"),
                  SESSION_COOKIE_SAMESITE="Lax")

DOSSIERS = json.loads((ICI / "dossiers.json").read_text(encoding="utf-8"))


def msal_app():
    import msal
    return msal.ConfidentialClientApplication(
        CONF["CLIENT_ID"], authority=AUTORITE, client_credential=CONF.get("CLIENT_SECRET"))


def utilisateur():
    return session.get("utilisateur")


def exige_role(role):
    def deco(vue):
        @wraps(vue)
        def enveloppe(*a, **k):
            u = utilisateur()
            if not u:
                return redirect(url_for("connexion", suivant=request.path))
            if role not in u.get("roles", []):
                return render_template("refuse.html", role=role, u=u, version=VERSION, mode_entra=MODE_ENTRA), 403
            return vue(*a, **k)
        return enveloppe
    return deco


@app.context_processor
def contexte():
    return {"version": VERSION, "serveur": socket.gethostname(), "mode_entra": MODE_ENTRA, "u": utilisateur()}


@app.route("/")
def accueil():
    return render_template("accueil.html")


@app.route("/healthz")
def healthz():
    return {"etat": "ok", "version": VERSION, "mode": "entra" if MODE_ENTRA else "local"}


@app.route("/connexion", methods=["GET", "POST"])
def connexion():
    suivant = request.args.get("suivant", "/")
    if MODE_ENTRA:
        flux = msal_app().initiate_auth_code_flow(
            scopes=[], redirect_uri=CONF.get("REDIRECT_URI") or url_for("callback", _external=True))
        session["flux"] = flux
        session["suivant"] = suivant
        return redirect(flux["auth_uri"])
    # Mode « avant » : un mot de passe de plus pour chaque comptable
    erreur = None
    if request.method == "POST":
        comptes = json.loads((ICI / "comptes-locaux.json").read_text(encoding="utf-8"))
        c = comptes.get(request.form.get("identifiant", "").lower())
        if c and c["mot_de_passe"] == request.form.get("mot_de_passe"):
            session["utilisateur"] = {"nom": c["nom"], "upn": request.form["identifiant"], "roles": c["roles"],
                                      "revendications": {"source": "comptes-locaux.json"}}
            return redirect(suivant)
        erreur = "Identifiant ou mot de passe incorrect."
    return render_template("connexion-locale.html", erreur=erreur)


@app.route("/auth/callback")
def callback():
    if not MODE_ENTRA:
        abort(404)
    try:
        resultat = msal_app().acquire_token_by_auth_code_flow(session.pop("flux", {}), request.args)
    except ValueError:
        return redirect(url_for("accueil"))
    if "error" in resultat:
        return render_template("erreur.html", resultat=resultat), 400
    rev = resultat.get("id_token_claims", {})
    session["utilisateur"] = {"nom": rev.get("name"), "upn": rev.get("preferred_username"),
                              "roles": rev.get("roles", []), "revendications": rev}
    return redirect(session.pop("suivant", "/"))


@app.route("/deconnexion")
def deconnexion():
    session.clear()
    if MODE_ENTRA:
        retour = (CONF.get("REDIRECT_URI") or url_for("accueil", _external=True)).replace("/auth/callback", "/")
        return redirect(f"{AUTORITE}/oauth2/v2.0/logout?post_logout_redirect_uri={retour}")
    return redirect(url_for("accueil"))


@app.route("/moi")
def moi():
    u = utilisateur()
    if not u:
        return redirect(url_for("connexion", suivant="/moi"))
    return app.response_class(json.dumps(u["revendications"], ensure_ascii=False, indent=2),
                              mimetype="application/json")


@app.route("/dossiers")
@exige_role("Dossiers.Lecture")
def dossiers():
    return render_template("dossiers.html", dossiers=DOSSIERS)


@app.route("/admin")
@exige_role("Dossiers.Admin")
def admin():
    return render_template("admin.html", conf={k: ("***" if "SECRET" in k else v) for k, v in CONF.items()})


if __name__ == "__main__":
    from waitress import serve
    port = int(os.environ.get("PORT", "8080"))
    print(f"Brumea Dossiers {VERSION} sur le port {port}, mode {'Entra ID' if MODE_ENTRA else 'local'}")
    serve(app, host="0.0.0.0", port=port)

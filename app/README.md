# Brumea Dossiers

L'intranet où les comptables de Brumea consultent les dossiers clients. Il tourne sur `SRV01`, port 8080, en tâche planifiée `BrumeaDossiers` (installée par `lab/preparer-srv01.ps1`).

| Route | Rôle |
|-------|------|
| `/` | accueil : utilisateur connecté, rôles, version, mode de connexion |
| `/connexion` | mot de passe local (mode « avant ») ou redirection vers Microsoft Entra ID |
| `/auth/callback` | retour OpenID Connect (code d'autorisation) |
| `/dossiers` | exige le rôle d'application `Dossiers.Lecture` |
| `/admin` | exige le rôle d'application `Dossiers.Admin` |
| `/moi` | les revendications du jeton d'ID, en JSON |
| `/healthz` | état, version, mode |

Configuration : `C:\Brumea\dossiers\config.env` (modèle : `config.env.exemple`). `CLIENT_ID` vide = mode « avant », avec les comptes de `comptes-locaux.json`. Après une modification :

```powershell
Stop-ScheduledTask BrumeaDossiers; Start-ScheduledTask BrumeaDossiers
Invoke-RestMethod http://srv01.brumea.local:8080/healthz
```

Lancer à la main (dépannage) :

```powershell
cd C:\formation\app
C:\Brumea\python\python.exe -m pip install -r requirements.txt
C:\Brumea\python\python.exe app.py
```

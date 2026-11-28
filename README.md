# Microsoft Entra ID, administration des identités cloud et hybrides

Formation de 4 jours (28 h), **72 % de pratique** : 14 chapitres, 14 TP, un QCM par jour.

Le fil rouge : **Brumea**, réseau de 28 cabinets d'expertise comptable, passe de son vieil Active Directory à Microsoft Entra ID avant la saison fiscale, sous la pression de son assureur cyber. Gwenaëlle (opérations), Yannick (administrateur systèmes) et Inès (RSSI) vivent un incident au début de chaque chapitre ; le TP le résout.

| Document | Contenu |
|----------|---------|
| [programme-4-jours.md](programme-4-jours.md) | programme jour par jour, horaires, correspondance avec les modules officiels |
| [guide-installation-lab.md](guide-installation-lab.md) | machines, prérequis à demander, préparation en une commande, vérifications, dépannage |
| [presentation/](presentation/) | les slides (`presentation/index.html`, sur `main` uniquement) |
| [qcm/](https://iamatj.github.io/microsoft-entra-id-administration-identites-cloud-hybrides/qcm/) | un QCM autocorrigé de 10 questions par jour |
| [app/](app/) | Brumea Dossiers, l'intranet de l'histoire (Flask, connexion OpenID Connect) |
| [lab/](lab/) | scripts de préparation et de vérification du lab |
| [donnees/](donnees/) | l'annuaire AD de départ et les recrues de la saison |
| [scripts/](scripts/) | les scripts PowerShell de Brumea, qui s'enrichissent de TP en TP |

## Le lab

| Machine | Rôle | IP |
|---------|------|----|
| `DC01` | contrôleur de domaine `brumea.local` | 10.10.0.10 |
| `SRV01` | Entra Connect, Cloud Sync, proxy d'application, Brumea Dossiers, poste d'administration | 10.10.0.20 |
| `PC01` | poste Windows 11 joint au domaine | 10.10.0.30 |

Les VM sont hébergées par **Hexceos**. Le tenant `brumeaNN.onmicrosoft.com` de chaque participant, avec Microsoft Entra ID P2 et un abonnement Azure, est créé par **le client**. Qui fournit quoi : [guide d'installation du lab](guide-installation-lab.md#3-qui-fournit-quoi-à-lancer-au-moins-trois-semaines-avant).

## Les branches

Une branche par TP. Chaque branche contient l'énoncé du TP (`tp/NN-…/README.md`), les corrections des TP précédents et la sienne (`solutions/NN-…/`), et les scripts de Brumea dans l'état du début du TP. Les slides ne sont que sur `main`.

| Jour | Branche | TP |
|------|---------|----|
| 1 | `tp-00-tour-du-tenant` | Tour du tenant, licences, outils |
| 1 | `tp-01-configuration-tenant` | Domaine, paramètres, collaboration externe |
| 1 | `tp-02-utilisateurs-groupes` | Utilisateurs, groupes, licences, SSPR |
| 2 | `tp-03-ad-ds-gpo` | Active Directory et stratégies de groupe |
| 2 | `tp-04-identite-hybride` | Entra Connect Sync et Cloud Sync |
| 2 | `tp-05-appareils` | Jonction hybride et gestion des appareils |
| 3 | `tp-06-mfa` | MFA et méthodes d'authentification |
| 3 | `tp-07-acces-conditionnel` | Accès conditionnel |
| 3 | `tp-08-id-protection` | Entra ID Protection |
| 3 | `tp-09-roles` | Rôles et délégation |
| 4 | `tp-10-applications-sso` | Applications, SSO, proxy d'application |
| 4 | `tp-11-pim` | Privileged Identity Management |
| 4 | `tp-12-supervision` | Journaux, rapports, récupération |
| 4 | `tp-13-atelier-synthese` | Atelier : le cabinet de Saint-Malo |
| | `solution-finale` | état après le dernier TP |

Sur SRV01, une fois :

```powershell
git clone https://github.com/iamatj/microsoft-entra-id-administration-identites-cloud-hybrides.git C:\formation
cd C:\formation
git checkout tp-00-tour-du-tenant
```

Au début de chaque TP :

```powershell
cd C:\formation
git fetch
git stash -u                       # met de côté le travail du TP précédent
git checkout tp-NN-sujet
```

## Avant la formation (formateur)

1. Demander le lab à l'organisme (section 3 du guide) et lancer `lab\verifier-lab.ps1 -Tenant` sur chaque lab la veille.
2. Activer GitHub Pages sur `main` (racine) pour publier les QCM.
3. Relire les TP du jour sur un vrai lab : les libellés des portails Microsoft changent souvent.

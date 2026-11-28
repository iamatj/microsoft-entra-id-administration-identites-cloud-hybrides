# Microsoft Entra ID, administration des identités cloud et hybrides : programme détaillé (4 jours, 28 h)

Ce document est la source de vérité de la formation : les slides, les TP et les QCM en découlent.

## Rythme d'une journée

| Créneau | Horaires |
|---------|----------|
| Matin | 9h00 – 12h30, pause de 10h45 à 11h00 |
| Déjeuner | 12h30 – 13h30 |
| Après-midi | 13h30 – 17h00, pause de 15h15 à 15h30 |

Une journée de 7 h compte 30 min de pauses, soit **390 min de contenu**.

| Jour | Pratique (TP) | Théorie | Autre (accueil, récapitulatif, QCM, clôture) | Part de pratique |
|------|---------------|---------|----------------------------------------------|------------------|
| 1 | 280 min | 80 min | 30 min | 71,8 % |
| 2 | 290 min | 70 min | 30 min | 74,4 % |
| 3 | 280 min | 80 min | 30 min | 71,8 % |
| 4 | 275 min | 70 min | 45 min | 70,5 % |
| **Total** | **1 125 min (18 h 45)** | **300 min** | **135 min** | **72,1 %** |

La théorie d'un chapitre tient en 5 à 35 min : l'incident chez Brumea, le concept, puis le TP. Les QCM et la clôture sont comptés dans « autre ».

## Le fil rouge : Brumea

**Brumea** (entreprise fictive) est un réseau de 28 cabinets d'expertise comptable en Bretagne et Pays de la Loire : 450 salariés, un siège à Rennes, un Active Directory `brumea.local` vieux de quinze ans. Brumea passe à Microsoft 365 avant la saison fiscale, et son assureur cyber vient de poser un ultimatum : MFA partout, inventaire des accès, administrateurs maîtrisés, sinon pas de renouvellement du contrat.

Ce qui existe au début de la formation :

- l'Active Directory `brumea.local` sur `DC01`, avec ses OU (`Siege`, `Cabinets`, `Postes`), ses comptes et quelques GPO historiques ;
- un tenant Microsoft Entra ID tout neuf, monté « vite fait » par un prestataire : domaine `onmicrosoft.com`, paramètres par défaut, sécurité par défaut désactivée ;
- **Brumea Dossiers** (`app/`), l'intranet où les comptables consultent les dossiers clients, qui tourne sur `SRV01` (port 8080) et n'est accessible qu'en VPN, avec son propre mot de passe ;
- un fichier RH des recrues de la saison (`donnees/recrues-saison.csv`).

Les personnages :

| Personnage | Rôle | Ce qu'elle ou il attend de la formation |
|------------|------|-----------------------------------------|
| **Gwenaëlle Le Bihan** | directrice des opérations, ancienne cheffe de mission | que les 450 comptables travaillent pendant la saison fiscale, sans blocage ni appel au support |
| **Yannick Morvan** | administrateur systèmes, quinze ans d'AD derrière lui | comprendre ce qu'Entra ID change à son métier, garder la main sur l'AD |
| **Inès Haddad** | RSSI, arrivée il y a trois mois | répondre à l'assureur : MFA, accès conditionnel, administrateurs juste-à-temps, journaux |

## Les chapitres

| Ch. | Incident chez Brumea | Concept | Module officiel | TP et branche |
|-----|----------------------|---------|-----------------|---------------|
| 1 | L'assureur cyber exige un inventaire des identités : personne ne sait ce que contient le tenant ni quelle licence il a | AD DS vs Entra ID, éditions Free / P1 / P2, Zero Trust, écosystème | 1 – Positionnement | TP 00 `tp-00-tour-du-tenant` |
| 2 | Tous les comptes sont en `@….onmicrosoft.com`, un stagiaire a invité un « consultant » externe et créé une application | domaines, paramètres du tenant, sécurité par défaut, collaboration externe, outils d'administration | 2 – Tenant | TP 01 `tp-01-configuration-tenant` |
| 3 | 12 recrues arrivent lundi : licences oubliées, 40 appels par semaine pour des mots de passe | utilisateurs, groupes de sécurité / Microsoft 365 / dynamiques, licences par groupe, identités managées, SSPR | 3 – Utilisateurs et groupes | TP 02 `tp-02-utilisateurs-groupes` |
| 4 | Le verrouillage d'écran ne s'applique pas aux postes du cabinet de Lorient, et les modèles Edge manquent | AD DS, GPO (liaison, filtrage, héritage), magasin central ADMX | 4 – AD DS et GPO | TP 03 `tp-03-ad-ds-gpo` |
| 5 | Deux mots de passe par salarié, un compte en double, et Brumea rachète le cabinet de Quimper | synchronisation, PHS / PTA / fédération, Entra Connect, Cloud Sync, Connect Health, conflits | 5 – Identité hybride | TP 04 `tp-04-identite-hybride` |
| 6 | Un portable oublié dans le train Rennes – Paris : était-il géré ? | inscription, jonction, jonction hybride, gestion des appareils, Intune (évocation) | 6 – Appareils | TP 05 `tp-05-appareils` |
| 7 | Un comptable a validé 14 notifications MFA à 3h du matin ; un mot de passe `Brumea2026!` | méthodes d'authentification, sans mot de passe, MFA par utilisateur vs par accès conditionnel, protection par mot de passe | 7 – MFA | TP 06 `tp-06-mfa` |
| 8 | Une connexion réussie depuis un pays où Brumea n'a aucun client, et l'administrateur qui s'était enfermé dehors | signaux, décisions, contrôles, report-only, compte de secours | 8 – Accès conditionnel | TP 07 `tp-07-acces-conditionnel` |
| 9 | Les identifiants d'une assistante apparaissent dans une fuite de données ; connexion depuis Tor | détection des risques, politiques de risque, rapports | 9 – Entra ID Protection | TP 08 `tp-08-id-protection` |
| 10 | Le stagiaire de l'informatique est administrateur global « pour aller plus vite » | rôles Entra ID vs RBAC Azure, rôles intégrés, unités administratives, rôles personnalisés | 10 – RBAC et rôles | TP 09 `tp-09-roles` |
| 11 | Chaque application a son mot de passe, l'intranet Brumea Dossiers n'est accessible qu'en VPN | inscriptions d'applications vs applications d'entreprise, SAML / OIDC / OAuth 2.0, galerie, proxy d'application | 11 – Applications et SSO | TP 10 `tp-10-applications-sso` |
| 12 | Sept administrateurs globaux permanents, dont un vient d'être hameçonné | PIM, juste-à-temps, éligible vs actif, révisions d'accès, alertes | 12 – PIM | TP 11 `tp-11-pim` |
| 13 | « Qui a supprimé le groupe Paie ? », et le compte d'une associée effacé par erreur | journaux de connexion / d'audit / de provisionnement, rapports, workbooks, corbeille 30 jours | 13 – Supervision | TP 12 `tp-12-supervision` |
| 14 | Brumea rachète le cabinet de Saint-Malo : tout doit être prêt lundi | scénario complet | 14 – Atelier de synthèse | TP 13 `tp-13-atelier-synthese` |

Ce qui est volontairement « faux » au départ, dans le tenant ou dans le dépôt : la sécurité par défaut désactivée, n'importe qui peut inviter et inscrire des applications (TP 01) ; un compte `j.martin` créé à la main dans le cloud qui entre en conflit avec celui de l'AD (TP 04) ; un mot de passe interdit encore accepté (TP 06) ; le compte `stagiaire.it` administrateur global permanent (TP 09 et 11) ; le script `scripts/creer-recrues.ps1` qui attribue les licences à la main et oublie le pays d'utilisation (TP 02).

## Jour 1 – Entra ID, le tenant et les identités cloud

| Heure | Type | Contenu |
|-------|------|---------|
| 9h00 – 9h15 | Autre | Accueil, tour de table, présentation du lab et des comptes |
| 9h15 – 9h50 | Théorie | Chapitre 1 : AD DS vs Entra ID (Kerberos/LDAP vs OIDC/SAML/OAuth), renommage 2023, éditions Free / P1 / P2, M365 / Azure / Intune / Defender, Zero Trust, la suite Entra (évocation) |
| 9h50 – 10h45 | Pratique | **TP 00** : tour du tenant, licences, première connexion Graph PowerShell et Azure CLI (55 min) |
| 10h45 – 11h00 | Pause | |
| 11h00 – 11h20 | Théorie | Chapitre 2 : création d'un tenant, domaines personnalisés et DNS, sécurité par défaut, paramètres utilisateur, collaboration externe, outils |
| 11h20 – 12h30 | Pratique | **TP 01** : configuration du tenant (1/2) |
| 12h30 – 13h30 | Déjeuner | |
| 13h30 – 13h45 | Pratique | **TP 01** (2/2) – 85 min au total |
| 13h45 – 14h10 | Théorie | Chapitre 3 : comptes, groupes de sécurité / Microsoft 365 / dynamiques, comptes de service et identités managées, licences par groupe, SSPR |
| 14h10 – 15h15 | Pratique | **TP 02** : utilisateurs, groupes, licences et SSPR (1/2) |
| 15h15 – 15h30 | Pause | |
| 15h30 – 16h45 | Pratique | **TP 02** (2/2) – 140 min au total |
| 16h45 – 17h00 | Autre | **QCM du jour 1** (10 questions) |

Jour 1 : pratique 55 + 85 + 140 = 280 min ; théorie 35 + 20 + 25 = 80 min ; autre 15 + 15 = 30 min. Total 390 min.

## Jour 2 – Active Directory, identité hybride, appareils

| Heure | Type | Contenu |
|-------|------|---------|
| 9h00 – 9h15 | Autre | Récapitulatif à partir des questions les plus ratées du QCM 1 |
| 9h15 – 9h40 | Théorie | Chapitre 4 : forêts, domaines, DC, sites ; GPO (création, liaison, filtrage, héritage, ordre LSDOU) ; magasin central ADMX ; GPO et identité hybride |
| 9h40 – 10h45 | Pratique | **TP 03** : AD DS et stratégies de groupe (1/2) |
| 10h45 – 11h00 | Pause | |
| 11h00 – 11h30 | Pratique | **TP 03** (2/2) – 95 min au total |
| 11h30 – 12h00 | Théorie | Chapitre 5 : options de synchronisation et d'authentification, PHS / PTA / ADFS, Entra Connect Sync, Cloud Sync, Connect Health, soft match / hard match, conflits |
| 12h00 – 12h30 | Pratique | **TP 04** : identité hybride (1/3) |
| 12h30 – 13h30 | Déjeuner | |
| 13h30 – 15h15 | Pratique | **TP 04** (2/3) |
| 15h15 – 15h30 | Pause | |
| 15h30 – 15h45 | Pratique | **TP 04** (3/3) – 150 min au total |
| 15h45 – 16h00 | Théorie | Chapitre 6 : inscrit / joint / joint hybride, gestion des appareils, Intune et conformité (évocation) |
| 16h00 – 16h45 | Pratique | **TP 05** : appareils (45 min) |
| 16h45 – 17h00 | Autre | **QCM du jour 2** |

Jour 2 : pratique 95 + 150 + 45 = 290 min ; théorie 25 + 30 + 15 = 70 min ; autre 30 min. Total 390 min.

## Jour 3 – Sécuriser les accès

| Heure | Type | Contenu |
|-------|------|---------|
| 9h00 – 9h15 | Autre | Récapitulatif QCM 2 |
| 9h15 – 9h40 | Théorie | Chapitre 7 : méthodes (Authenticator, FIDO2, SMS, appel), sans mot de passe (Windows Hello, FIDO2, passkeys), stratégie des méthodes, MFA par utilisateur vs accès conditionnel, mots de passe interdits, verrouillage intelligent |
| 9h40 – 10h45 | Pratique | **TP 06** : MFA et méthodes d'authentification (1/2) |
| 10h45 – 11h00 | Pause | |
| 11h00 – 11h30 | Pratique | **TP 06** (2/2) – 95 min au total |
| 11h30 – 11h55 | Théorie | Chapitre 8 : signaux → décision → contrôles, attributions, emplacements nommés, report-only, compte de secours, nommage, accès conditionnel basé sur le risque (évocation) |
| 11h55 – 12h30 | Pratique | **TP 07** : accès conditionnel (1/2) |
| 12h30 – 13h30 | Déjeuner | |
| 13h30 – 14h30 | Pratique | **TP 07** (2/2) – 95 min au total |
| 14h30 – 14h45 | Théorie | Chapitre 9 : risque utilisateur vs risque de connexion, détections, politiques de risque, rapports, Log Analytics (démonstration) |
| 14h45 – 15h15 | Pratique | **TP 08** : Entra ID Protection (1/2) |
| 15h15 – 15h30 | Pause | |
| 15h30 – 15h45 | Pratique | **TP 08** (2/2) – 45 min au total |
| 15h45 – 16h00 | Théorie | Chapitre 10 : rôles Entra ID vs RBAC Azure, rôles intégrés, unités administratives, rôles personnalisés |
| 16h00 – 16h45 | Pratique | **TP 09** : rôles et délégation (45 min) |
| 16h45 – 17h00 | Autre | **QCM du jour 3** |

Jour 3 : pratique 95 + 95 + 45 + 45 = 280 min ; théorie 25 + 25 + 15 + 15 = 80 min ; autre 30 min. Total 390 min.

## Jour 4 – Applications, privilèges, supervision

| Heure | Type | Contenu |
|-------|------|---------|
| 9h00 – 9h15 | Autre | Récapitulatif QCM 3 |
| 9h15 – 9h40 | Théorie | Chapitre 11 : inscriptions d'applications vs applications d'entreprise, SAML / OIDC / OAuth 2.0, galerie, proxy d'application, accès en libre-service |
| 9h40 – 10h45 | Pratique | **TP 10** : applications et SSO (1/2) |
| 10h45 – 11h00 | Pause | |
| 11h00 – 11h30 | Pratique | **TP 10** (2/2) – 95 min au total |
| 11h30 – 11h50 | Théorie | Chapitre 12 : moindre privilège, juste-à-temps, éligible vs actif, paramètres d'activation, révisions d'accès (démonstration), alertes, PIM pour Azure (évocation) |
| 11h50 – 12h30 | Pratique | **TP 11** : Privileged Identity Management (1/2) |
| 12h30 – 13h30 | Déjeuner | |
| 13h30 – 14h00 | Pratique | **TP 11** (2/2) – 70 min au total |
| 14h00 – 14h20 | Théorie | Chapitre 13 : journaux, rapports, workbooks (démonstration), Sentinel (évocation), corbeille et récupération, Entra ID Governance (évocation) |
| 14h20 – 15h15 | Pratique | **TP 12** : supervision et récupération (55 min) |
| 15h15 – 15h30 | Pause | |
| 15h30 – 15h35 | Théorie | Chapitre 14 : le brief de l'atelier |
| 15h35 – 16h30 | Pratique | **TP 13** : atelier de synthèse (55 min) |
| 16h30 – 17h00 | Autre | **Clôture** : QCM du jour 4, formulaires de satisfaction, tour de table |

Jour 4 : pratique 95 + 70 + 55 + 55 = 275 min ; théorie 25 + 20 + 20 + 5 = 70 min ; autre 15 + 30 = 45 min. Total 390 min.

## QCM

Un QCM de 10 questions par jour, page autocorrigée dans `qcm/`, publiée par GitHub Pages : `https://iamatj.github.io/microsoft-entra-id-administration-identites-cloud-hybrides/qcm/`.

- Jours 1 à 3 : 16h45 – 17h00, puis récapitulatif le lendemain à 9h00 à partir des questions les plus ratées (scores à main levée).
- Jour 4 : dans la clôture, à 16h30.

## Correspondance avec le programme officiel

| Module officiel | Durée officielle | Durée prévue | dont TP | Jour |
|-----------------|------------------|--------------|---------|------|
| 1 – Positionnement de Microsoft Entra ID | 1h30 | 1h30 | 55 min | 1 |
| 2 – Mise en œuvre et configuration du tenant | 1h30 | 1h45 | 85 min | 1 |
| 3 – Gestion des utilisateurs et des groupes | 2h | 2h45 | 140 min | 1 |
| 4 – Active Directory on-premise et GPO | 2h | 2h | 95 min | 2 |
| 5 – Identité hybride (Entra Connect et Cloud Sync) | 2h30 | 3h | 150 min | 2 |
| 6 – Gestion des appareils | 1h | 1h | 45 min | 2 |
| 7 – MFA et méthodes d'authentification | 2h | 2h | 95 min | 3 |
| 8 – Accès conditionnel | 2h | 2h | 95 min | 3 |
| 9 – Entra ID Protection | 1h | 1h | 45 min | 3 |
| 10 – RBAC et rôles Entra ID | 1h | 1h | 45 min | 3 |
| 11 – Intégration des applications et SSO | 2h | 2h | 95 min | 4 |
| 12 – Privileged Identity Management | 1h30 | 1h30 | 70 min | 4 |
| 13 – Supervision, rapports et exploitation | 1h30 | 1h15 | 55 min | 4 |
| 14 – Atelier de synthèse | 1h | 1h | 55 min | 4 |
| **Total** | **22h30** | **23h45** | **18h45** | |

Les 5h15 restantes des 28 h sont les pauses (2h), l'accueil, les récapitulatifs, les QCM et la clôture (2h15), et le temps gagné sur les modules 2, 3 et 5 (1h15 de plus que l'officiel), au profit des manipulations les plus longues (création des comptes, installation d'Entra Connect). Le module 13 perd 15 min : les workbooks et Sentinel sont en démonstration, la corbeille et les journaux en TP.

Les points que le programme officiel annonce « en évocation » ou « en démonstration » le restent : suite Entra, Intune, accès conditionnel basé sur le risque (traité en bonus du TP 08 si les licences P2 sont là), intégration SIEM, révisions d'accès, PIM pour les ressources Azure, workbooks, Sentinel, Entra ID Governance. Le TP sans mot de passe (FIDO2, Windows Hello) est conditionné au matériel : sans clé FIDO2, on fait la passkey dans Microsoft Authenticator.

## Correspondance détaillée

| Module officiel | Contenu | Chapitre et horaires | Slides | TP et branche |
|-----------------|---------|----------------------|--------|---------------|
| 1 | AD vs Entra, renommage, éditions, écosystème, Zero Trust, suite Entra | Ch. 1, J1 9h15 – 10h45 | `c1-*` | TP 00 `tp-00-tour-du-tenant` |
| 2 | tenant, domaines, paramètres, outils | Ch. 2, J1 11h00 – 13h45 | `c2-*` | TP 01 `tp-01-configuration-tenant` |
| 3 | comptes, groupes, identités managées, licences, SSPR | Ch. 3, J1 13h45 – 16h45 | `c3-*` | TP 02 `tp-02-utilisateurs-groupes` |
| 4 | AD DS, GPO, ADMX, GPO en hybride | Ch. 4, J2 9h15 – 11h30 | `c4-*` | TP 03 `tp-03-ad-ds-gpo` |
| 5 | synchronisation, Connect, Cloud Sync, PHS / PTA / ADFS, Health, conflits | Ch. 5, J2 11h30 – 15h45 | `c5-*` | TP 04 `tp-04-identite-hybride` |
| 6 | jonctions, gestion, Intune | Ch. 6, J2 15h45 – 16h45 | `c6-*` | TP 05 `tp-05-appareils` |
| 7 | méthodes, passwordless, stratégie des méthodes, MFA par utilisateur vs AC, protection par mot de passe | Ch. 7, J3 9h15 – 11h30 | `c7-*` | TP 06 `tp-06-mfa` |
| 8 | architecture AC, politiques, cas d'usage, report-only, breakglass | Ch. 8, J3 11h30 – 14h30 | `c8-*` | TP 07 `tp-07-acces-conditionnel` |
| 9 | détections, politiques de risque, rapports, SIEM | Ch. 9, J3 14h30 – 15h45 | `c9-*` | TP 08 `tp-08-id-protection` |
| 10 | RBAC Azure vs rôles Entra, rôles intégrés, UA, rôles personnalisés | Ch. 10, J3 15h45 – 16h45 | `c10-*` | TP 09 `tp-09-roles` |
| 11 | inscriptions vs applications d'entreprise, SSO, galerie, proxy, libre-service | Ch. 11, J4 9h15 – 11h30 | `c11-*` | TP 10 `tp-10-applications-sso` |
| 12 | PIM, éligible / actif, révisions, alertes | Ch. 12, J4 11h30 – 14h00 | `c12-*` | TP 11 `tp-11-pim` |
| 13 | journaux, rapports, workbooks, Sentinel, corbeille, Governance | Ch. 13, J4 14h00 – 15h15 | `c13-*` | TP 12 `tp-12-supervision` |
| 14 | atelier de synthèse | Ch. 14, J4 15h30 – 16h30 | `c14-*` | TP 13 `tp-13-atelier-synthese` |

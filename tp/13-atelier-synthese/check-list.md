# Check-list : ouverture du cabinet de Saint-Malo

Cabinet : Saint-Malo (OU `SaintMalo`, bureau `Saint-Malo`). Responsable : Tiphaine Le Moal (`t.lemoal`).
Premier jour : lundi, 8h30. Remplacez `[ ]` par `[x]` à chaque point terminé ; notez « reste à faire : … » sinon.

## 1. Active Directory (DC01)

- [ ] OU `OU=SaintMalo,OU=Cabinets,OU=Brumea,DC=brumea,DC=local` créée, protégée contre la suppression accidentelle
- [ ] 3 comptes créés depuis `saint-malo.csv` : `t.lemoal`, `g.briand`, `c.rolland`
- [ ] UPN sur `brumeaNN.<domaine-du-lab>` (pas `@brumea.local`), attribut **Bureau** = `Saint-Malo`, service et fonction renseignés
- [ ] Comptes activés ; mot de passe initial communiqué à chacun par un canal séparé

## 2. Synchronisation (SRV01)

- [ ] `SaintMalo` incluse dans le filtrage par OU d'Entra Connect
- [ ] Synchronisation delta lancée, `Result : Success`
- [ ] Les 3 comptes visibles dans Entra ID, `OnPremisesSyncEnabled` = `True`, sans erreur d'export (Connect Health ou **Synchronization Service Manager**)

## 3. Groupes et licences

- [ ] Groupe dynamique `DYN-Cabinet-SaintMalo`, règle `(user.physicalDeliveryOfficeName -eq "Saint-Malo")`, 3 membres
- [ ] Licence Microsoft Entra ID P2 reçue par les 3 comptes via `LIC-Entra-P2` (rien à faire à la main)
- [ ] Clémence Rolland membre de `DYN-Paie`, Goulven Briand membre de `DYN-Tous-Comptables` (automatique)

## 4. Authentification et accès conditionnel

- [ ] Tiphaine Le Moal : Microsoft Authenticator inscrit (premier passage avec un TAP d'une heure)
- [ ] Goulven Briand et Clémence Rolland : un TAP prévu pour lundi 8h30, à leur remettre en main propre
- [ ] What If : `CA002-Tous-MFA-Utilisateurs` s'applique aux 3 comptes (aucune modification de stratégie nécessaire)
- [ ] What If : `CA005-Appareil-Conforme-ou-Joint-Hybride-Paie` s'applique à Clémence (rapport uniquement)
- [ ] Les comptes de secours restent exclus de toutes les stratégies (rien n'a été modifié)

## 5. Délégation et privilèges

- [ ] Unité administrative dynamique `UA-Cabinet-SaintMalo`, 3 membres
- [ ] Tiphaine Le Moal **éligible** (PIM) au rôle Administrateur d'utilisateurs, étendue `UA-Cabinet-SaintMalo`, 90 jours
- [ ] Aucune attribution **active permanente** nouvelle (vérifié avec `scripts/attributions-pim.ps1`)

## 6. Applications

- [ ] `DYN-Cabinet-SaintMalo` affecté au **Microsoft Entra SAML Toolkit**
- [ ] (si besoin métier) accès à Brumea Dossiers : demande en libre-service par My Apps, approbation de Sophie Daniel

## 7. Vérification et traces

- [ ] `scripts/verifier-cabinet.ps1` : tous les points `[OK]`
- [ ] `scripts/exporter-politiques-ac.ps1` relancé : `ac/` à jour
- [ ] `scripts/journal-audit-24h.ps1` : les créations du jour apparaissent, aucun événement sensible inattendu

## Reste à faire (notes)

- 

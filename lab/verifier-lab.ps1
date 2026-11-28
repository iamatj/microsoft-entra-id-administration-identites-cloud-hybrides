<#
verifier-lab.ps1 - vérifie un lab avant la formation. À lancer sur SRV01 dans PowerShell 7 (pwsh),
en BRUMEA\Administrateur. Ne modifie rien. Affiche un bilan OK / ÉCHEC avec la piste à suivre.

  pwsh -File C:\formation\lab\verifier-lab.ps1 -NN 01
  pwsh -File C:\formation\lab\verifier-lab.ps1 -NN 01 -Tenant   # ajoute les vérifications du tenant (connexion Graph)
  pwsh -File C:\formation\lab\verifier-lab.ps1 -NN 01 -Tenant -NomTenant client-formation01.onmicrosoft.com
#>
param(
    [string] $NN = "01",
    [switch] $Tenant,
    [string] $NomTenant = ""
)
$resultats = [System.Collections.Generic.List[object]]::new()
function Verifier($nom, [scriptblock] $test, $piste) {
    try { $ok = [bool](& $test) } catch { $ok = $false }
    $resultats.Add([pscustomobject]@{ Verification = $nom; Etat = $(if ($ok) { "OK" } else { "ÉCHEC" }); Piste = $(if ($ok) { "" } else { $piste }) })
}

Verifier "DC01 répond (10.10.0.10)" { Test-Connection 10.10.0.10 -Count 1 -Quiet } "VM DC01 démarrée ? même réseau ?"
Verifier "PC01 répond (10.10.0.30)" { Test-Connection 10.10.0.30 -Count 1 -Quiet } "VM PC01 démarrée ? pare-feu ICMP ?"
Verifier "DNS brumea.local" { Resolve-DnsName dc01.brumea.local -ErrorAction Stop } "DNS de SRV01 = 10.10.0.10 (lab\preparer-srv01.ps1)"
Verifier "SRV01 membre du domaine" { (Get-CimInstance Win32_ComputerSystem).Domain -eq "brumea.local" } "relancer lab\preparer-srv01.ps1"
Verifier "Comptes AD (12 + service)" { (Get-ADUser -Filter * -SearchBase "OU=Brumea,DC=brumea,DC=local").Count -ge 13 } "relancer lab\preparer-dc01.ps1 sur DC01"
Verifier "PC01 dans l'AD" { Get-ADComputer PC01 } "lancer lab\preparer-pc01.ps1 sur PC01"
Verifier "GPO-Verrouillage-Ecran" { Get-GPO -Name GPO-Verrouillage-Ecran } "relancer lab\preparer-dc01.ps1 sur DC01"
Verifier "Modèles ADMX Edge sur DC01" { Test-Path \\dc01\c$\lab\admx\MicrosoftEdgePolicyTemplates.zip } "télécharger « Microsoft Edge policy templates » dans C:\lab\admx sur DC01"
Verifier "Git" { Get-Command git } "relancer lab\preparer-srv01.ps1"
Verifier "Dépôt C:\formation" { Test-Path C:\formation\.git } "git clone <dépôt> C:\formation"
Verifier "Azure CLI" { Get-Command az } "relancer lab\preparer-srv01.ps1"
Verifier "Module Microsoft.Graph" { Get-Module -ListAvailable Microsoft.Graph.Authentication } "Install-Module Microsoft.Graph -Scope AllUsers"
Verifier "Brumea Dossiers (8080)" { (Invoke-RestMethod -TimeoutSec 5 http://srv01.brumea.local:8080/healthz).etat -eq "ok" } "Start-ScheduledTask BrumeaDossiers ; sinon lancer app.py à la main"
Verifier "Accès login.microsoftonline.com:443" { (Test-NetConnection login.microsoftonline.com -Port 443 -WarningAction SilentlyContinue).TcpTestSucceeded } "proxy ou pare-feu sortant de l'organisme"
Verifier "TLS 1.2 .NET (Entra Connect)" { (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\.NETFramework\v4.0.30319").SchUseStrongCrypto -eq 1 } "relancer lab\preparer-srv01.ps1"

if ($Tenant) {
    $t = if ($NomTenant) { $NomTenant } else { "brumea$NN.onmicrosoft.com" }
    Connect-MgGraph -TenantId $t -NoWelcome -Scopes "Directory.Read.All", "Policy.Read.All", "RoleManagement.Read.Directory" | Out-Null
    Verifier "Tenant $t joignable" { Get-MgOrganization } "compte admin@$t, mot de passe, MFA de l'admin"
    Verifier "Licence Entra ID P2" { Get-MgSubscribedSku | Where-Object { $_.ServicePlans.ServicePlanName -contains "AAD_PREMIUM_P2" } } "demander au client d'activer Microsoft Entra ID P2 (Facturation > Licences)"
    Verifier "stagiaire.it présent" { Get-MgUser -Filter "startswith(userPrincipalName,'stagiaire.it')" } "lancer lab\initialiser-tenant.ps1 -NN $NN"
    Verifier "Abonnement Azure" { (az account list --query "length(@)" -o tsv 2>$null) -ge 1 } "az login, puis vérifier l'abonnement Azure fourni par le client"
}

$resultats | Format-Table -AutoSize -Wrap
$echecs = @($resultats | Where-Object Etat -eq "ÉCHEC").Count
if ($echecs) { Write-Host "$echecs vérification(s) en échec : suivre la piste indiquée." -ForegroundColor Red; exit 1 }
Write-Host "Lab prêt." -ForegroundColor Green

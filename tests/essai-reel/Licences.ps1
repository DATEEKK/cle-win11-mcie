# Cles de licence par le service de Windows, comparees a slmgr.vbs, avant et apres avoir retire VBScript. Cles generiques publiques de Microsoft : elles n'activent rien.
$ErrorActionPreference = 'Continue'
$ast = [Management.Automation.Language.Parser]::ParseFile("$PWD\MCIE\Scripts\Common.ps1", [ref]$null, [ref]$null)
foreach ($f in 'Test-McieVbs', 'Get-McieLicences', 'Set-McieLicence', 'Test-McieOfficeActive', 'Set-McieCleOffice', 'Get-McieOspp', 'Invoke-McieOspp') { . ([scriptblock]::Create($ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $f }, $true).Extent.Text)) }
$McieLicenceWindows = '55c92734-d682-4d71-983e-d6ec3f16059f'; $McieLicenceOffice = '0ff1ce15-a989-479d-af46-f275c6370663'
(Get-CimInstance Win32_OperatingSystem).Caption
"VBScript present : $(Test-McieVbs)"
"Avant : $(Get-McieLicences $McieLicenceWindows | ForEach-Object { "$($_.Name) ...$($_.PartialProductKey) etat $($_.LicenseStatus)" })"
'--- fausse cle, slmgr'; cscript //nologo C:\Windows\System32\slmgr.vbs /ipk AAAAA-BBBBB-CCCCC-DDDDD-EEEEE
'--- fausse cle, service'; Set-McieLicence $McieLicenceWindows 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE' -SansActiver
'--- cle d''une autre edition (Windows 11 Pro), slmgr'; cscript //nologo C:\Windows\System32\slmgr.vbs /ipk VK7JG-NPHTM-C97JM-9MPGT-3V66T
'--- cle d''une autre edition (Windows 11 Pro), service'; Set-McieLicence $McieLicenceWindows 'VK7JG-NPHTM-C97JM-9MPGT-3V66T' -SansActiver
# Cle generique de l'edition du serveur (publiee par Microsoft)
$gvlk = switch -Regex ((Get-CimInstance Win32_OperatingSystem).Caption) { '2025 Datacenter' { 'D764K-2NDRG-47T6Q-P8T8W-YP6DF' } '2022 Datacenter' { 'WX4NM-KYWYW-QJJR4-XV3QB-6VM33' } default { '' } }
if ($gvlk) { '--- cle generique de cette edition, service'; "resultat : '$(Set-McieLicence $McieLicenceWindows $gvlk -SansActiver)'"; "Apres : $(Get-McieLicences $McieLicenceWindows | ForEach-Object { "$($_.Name) ...$($_.PartialProductKey) etat $($_.LicenseStatus)" })"
    '--- activation, service (aucun serveur ici : un echec est attendu)'; $t = Get-Date; "resultat : '$(Set-McieLicence $McieLicenceWindows '')' en $([int]((Get-Date) - $t).TotalSeconds) s" }
'--- Office absent, service'; "resultat : '$(Set-McieLicence $McieLicenceOffice 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE')'"
'--- VBScript retire'
$c = Get-WindowsCapability -Online -Name 'VBSCRIPT*'; "$($c.Name) $($c.State)"
if ($c.State -eq 'Installed') { Remove-WindowsCapability -Online -Name $c.Name | Out-String }
"VBScript present : $(Test-McieVbs)"
cscript //nologo C:\Windows\System32\slmgr.vbs /dlv 2>&1 | Out-String
if (-not (Test-McieVbs)) { "Office : actif $(Test-McieOfficeActive), cle '$(Set-McieCleOffice 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE')'"; if ($gvlk) { "Windows : '$(Set-McieLicence $McieLicenceWindows $gvlk -SansActiver)'" } }
exit 0

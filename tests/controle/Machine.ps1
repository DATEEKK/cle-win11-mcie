# Machine virtuelle Hyper-V de l'essai complet (Essai.ps1) : reseau, creation, captures, clavier et souris. Variables attendues : $vm, $etat.
Add-Type -AssemblyName System.Drawing
$ns = 'root\virtualization\v2'
function New-Reseau {
    New-VMSwitch -Name MCIE-NAT -SwitchType Internal | Out-Null
    $carte = Get-NetAdapter | Where-Object Name -like '*MCIE-NAT*'
    New-NetIPAddress -IPAddress 192.168.77.1 -PrefixLength 24 -InterfaceIndex $carte.ifIndex | Out-Null
    New-NetNat -Name MCIE-NAT -InternalIPInterfaceAddressPrefix 192.168.77.0/24 | Out-Null
    Install-WindowsFeature DHCP -IncludeManagementTools | Out-Null
    Add-DhcpServerv4Scope -Name essai -StartRange 192.168.77.50 -EndRange 192.168.77.99 -SubnetMask 255.255.255.0
    Set-DhcpServerv4OptionValue -Router 192.168.77.1 -DnsServer 8.8.8.8, 1.1.1.1 -Force
    Restart-Service DHCPServer
}
# PC courant : 8 Go de memoire, disque de 64 Go vide, sans TPM ni demarrage securise, la cle en second
# -Existant : disque deja prepare (Windows 10 du client, Essai-Niveau.ps1). -Tpm : PC compatible Windows 11 (TPM et demarrage securise)
function New-Machine([string]$Cle, [string]$Disque, [switch]$Existant, [switch]$Tpm) {
    if (-not $Existant) { New-VHD $Disque -SizeBytes 64GB -Dynamic | Out-Null }
    New-VM -Name $vm -Generation 2 -MemoryStartupBytes 8GB -Path (Split-Path $Disque) -NoVHD -SwitchName MCIE-NAT | Out-Null
    Set-VMMemory $vm -DynamicMemoryEnabled $false; Set-VMProcessor $vm -Count 4
    Set-VM $vm -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
    if ($Tpm) { try { Set-VMKeyProtector -VMName $vm -NewLocalKeyProtector; Enable-VMTPM -VMName $vm } catch { Dire "TPM : $_" } }
    Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 0 -Path $Disque
    Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path $Cle
    if ($Tpm) { Set-VMFirmware $vm -BootOrder (Get-VMHardDiskDrive $vm -ControllerLocation 0), (Get-VMHardDiskDrive $vm -ControllerLocation 1) -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows }
    else { Set-VMFirmware $vm -BootOrder (Get-VMHardDiskDrive $vm -ControllerLocation 0), (Get-VMHardDiskDrive $vm -ControllerLocation 1) -EnableSecureBoot Off }
    Set-VMVideo $vm -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single -ErrorAction SilentlyContinue
    Start-VM $vm
}
function Get-Vmw { Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "ElementName='$vm'" }
function Souris([int]$X, [int]$Y) {
    $m = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_SyntheticMouse
    Invoke-CimMethod $m -MethodName SetAbsolutePosition -Arguments @{ horizontalPosition = $X; verticalPosition = $Y } | Out-Null; Start-Sleep -Milliseconds 400
    [void](Invoke-CimMethod $m -MethodName ClickButton -Arguments @{ buttonIndex = [uint32]1 }); Start-Sleep 1
}
function Clavier { Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_Keyboard }
function Texte([string]$T) { Invoke-CimMethod (Clavier) -MethodName TypeText -Arguments @{ asciiText = $T } | Out-Null; Start-Sleep -Milliseconds 500 }
function Vider([int]$Fois = 24) { $c = Clavier; Invoke-CimMethod $c -MethodName TypeKey -Arguments @{ keyCode = [uint32]0x23 } | Out-Null; for ($i = 0; $i -lt $Fois; $i++) { Invoke-CimMethod $c -MethodName TypeKey -Arguments @{ keyCode = [uint32]8 } | Out-Null; Start-Sleep -Milliseconds 60 } }
# Capture de l'ecran de la machine (1280 x 800). Rend la part de pixels qui ne sont pas noirs, de 0 a 1 ; $script:blancs = la part de pixels presque blancs.
function Save-Ecran([string]$Fichier) {
    $vsd = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VirtualSystemSettingData | Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
    $ms = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService; $w = 1280; $h = 800
    $r = Invoke-CimMethod $ms -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $vsd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
    if (-not $r.ImageData) { return 0.0 }
    $octets = [byte[]]$r.ImageData
    $bmp = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format16bppRgb565)
    $bd = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, $w, $h), 'WriteOnly', $bmp.PixelFormat)
    [Runtime.InteropServices.Marshal]::Copy($octets, 0, $bd.Scan0, [Math]::Min($octets.Length, $bd.Stride * $h)); $bmp.UnlockBits($bd)
    $bmp.Save("$Fichier.tmp", [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); Move-Item "$Fichier.tmp" $Fichier -Force
    $clairs = 0; $vus = 0; $b = 0
    for ($i = 0; $i -lt $octets.Length - 1; $i += 1998) { $vus++; if ($octets[$i] -or $octets[$i + 1]) { $clairs++ }; $v = [int]$octets[$i] + 256 * $octets[$i + 1]; if (($v -shr 11) -gt 26 -and (($v -shr 5) -band 63) -gt 52 -and ($v -band 31) -gt 26) { $b++ } }
    $script:blancs = $b / [Math]::Max(1, $vus)
    return $clairs / [Math]::Max(1, $vus)
}
# Commande executee dans le Windows installe, avec le compte de secours de l'essai (ou $compteVm, le compte du client de Essai-Niveau.ps1)
function Dans-Vm([scriptblock]$Bloc) {
    $id = New-Object Management.Automation.PSCredential $(if ($compteVm) { $compteVm } else { 'MCIE07' }), (ConvertTo-SecureString $motSecours -AsPlainText -Force)
    Invoke-Command -VMName $vm -Credential $id -ScriptBlock $Bloc -ErrorAction Stop
}
# Bilan lisible sans telecharger l'artefact (les journaux et artefacts de GitHub ne sont pas toujours joignables) : annotations du job, lues par
# l'API GitHub (check-runs/<job>/annotations). Une pour le resultat et les lignes du rapport, puis la fin du journal de l'essai en morceaux
# (GitHub garde 10 annotations de chaque sorte par etape).
function Write-Bilan([string]$Titre, [bool]$Ok) {
    if (-not $env:GITHUB_ACTIONS) { return }
    try {
        $code = { param($t) "$t" -replace '%', '%25' -replace "`r", '%0D' -replace "`n", '%0A' }
        $rapport = Get-ChildItem "$etat\pc-Rapport*.html", "$etat\Rapport*.html" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
        $compte = if ($rapport) { $h = [IO.File]::ReadAllText($rapport.FullName); ' ; rapport : ' + (@('OK', 'ATTENTION', 'ERREUR' | ForEach-Object { "$([regex]::Matches($h, "<tr class='$_'>").Count) $_" }) -join ', ') } else { ' ; pas de rapport' }
        # Duree des etapes, tableau du rapport : ce qui a pris du temps (Defender, point de restauration, mises a jour...)
        if ($rapport) { $t = [regex]::Match($h, "(?s)<table class='durees'>(.*?)</table>").Groups[1].Value; $compte += "`nDurees : " + (@([regex]::Matches($t, '(?s)<tr><td>(.*?)</td><td>(.*?)</td></tr>') | ForEach-Object { [Net.WebUtility]::HtmlDecode("$($_.Groups[1].Value) $($_.Groups[2].Value)") }) -join ' ; ') }
        $titreCode = (& $code $Titre) -replace ':', '%3A' -replace ',', '%2C'
        Write-Host "::$(if ($Ok) { 'notice' } else { 'error' }) title=$titreCode::$(& $code "$Titre$compte $(if ($chrono) { " ; $([int]$chrono.Elapsed.TotalMinutes) min en tout" })")"
        $journal = "$(Get-Content "$etat\essai.txt" -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)"
        if ($journal.Length -gt 34000) { $journal = $journal.Substring($journal.Length - 34000) }
        $n = [Math]::Ceiling($journal.Length / 3800)
        for ($i = 0; $i -lt $n; $i++) { Write-Host "::notice title=Journal $($i + 1) sur $n::$(& $code $journal.Substring(3800 * $i, [Math]::Min(3800, $journal.Length - 3800 * $i)))" }
    } catch { Write-Host "Bilan pour GitHub non ecrit : $_" }   # jamais une raison d'echouer
}
# Signature Secure Boot du demarrage de la cle (certificat Microsoft de 2011 ou de 2023) et jeux gardes dans efi\mcie : dit ce que contient le Windows du moment
function Get-DemarrageCle([string]$Racine) {
    try {
        $annee = { param($f) try { $e = [Security.Cryptography.X509Certificates.X509Certificate]::CreateFromSignedFile($f).Issuer; if ($e -match 'UEFI CA 2023') { '2023' } elseif ($e -match 'PCA 2011') { '2011' } else { "autre ($e)" } } catch { 'illisible' } }
        $jeux = @(Get-ChildItem -LiteralPath (Join-Path $Racine 'efi\mcie') -ErrorAction SilentlyContinue | Where-Object PSIsContainer | ForEach-Object { "$($_.Name) = $(& $annee (Join-Path $_.FullName 'bootx64.efi'))" })
        "efi\boot\bootx64.efi signe $(& $annee (Join-Path $Racine 'efi\boot\bootx64.efi')) ; jeux efi\mcie : $(if ($jeux) { $jeux -join ', ' } else { 'aucun' })"
    } catch { "non lu : $_" }
}
# Texte d'une capture d'ecran, lu par la reconnaissance de caracteres de Windows (Windows.Media.Ocr) : dit dans le journal ce que la machine
# affichait (message d'erreur d'un logiciel...), sans telecharger les captures. '' si Windows n'a pas cette reconnaissance.
function Read-TexteEcran([string]$Fichier) {
    try {
        Add-Type -AssemblyName System.Runtime.WindowsRuntime
        $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
        $null = [Windows.Storage.Streams.IRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
        $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
        $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
        $null = [Windows.Globalization.Language, Windows.Globalization, ContentType = WindowsRuntime]
        $asTask = @([WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
        $attendre = { param($Op, [Type]$Type) $t = $asTask.MakeGenericMethod($Type).Invoke($null, @($Op)); [void]$t.Wait(10000); $t.Result }
        $f = & $attendre ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Resolve-Path -LiteralPath $Fichier).ProviderPath)) ([Windows.Storage.StorageFile])
        $s = & $attendre ($f.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
        $d = & $attendre ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($s)) ([Windows.Graphics.Imaging.BitmapDecoder])
        $b = & $attendre ($d.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
        $moteur = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
        if (-not $moteur) { $moteur = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage([Windows.Globalization.Language]::new('en-US')) }
        if (-not $moteur) { return '' }
        $r = & $attendre ($moteur.RecognizeAsync($b)) ([Windows.Media.Ocr.OcrResult])
        $s.Dispose()
        (@($r.Lines | ForEach-Object { $_.Text }) -join ' / ')
    } catch { "texte non lu : $($_.Exception.Message)" }
}

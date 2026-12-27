# Machine virtuelle de l'essai : reseau, creation, captures et commandes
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
function New-Machine([string]$Cle) {
    New-VM -Name $vm -Generation 2 -MemoryStartupBytes 8GB -Path D:\vm -NewVHDPath D:\vm\disque.vhdx -NewVHDSizeBytes 100GB -SwitchName MCIE-NAT | Out-Null
    Set-VMMemory $vm -DynamicMemoryEnabled $false; Set-VMProcessor $vm -Count 4
    Set-VM $vm -CheckpointType Disabled -AutomaticCheckpointsEnabled $false
    try { Set-VMKeyProtector -VMName $vm -NewLocalKeyProtector; Enable-VMTPM -VMName $vm } catch { Dire "TPM : $_" }
    Add-VMHardDiskDrive -VMName $vm -ControllerType SCSI -ControllerNumber 0 -ControllerLocation 1 -Path $Cle
    $h0 = Get-VMHardDiskDrive $vm -ControllerLocation 0; $h1 = Get-VMHardDiskDrive $vm -ControllerLocation 1
    Set-VMFirmware $vm -BootOrder $h0, $h1 -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows
    Set-VMVideo $vm -HorizontalResolution 1280 -VerticalResolution 800 -ResolutionType Single -ErrorAction SilentlyContinue
    Start-VM $vm
}
function Get-Vmw { Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "ElementName='$vm'" }
function Save-Ecran([string]$Fichier) {
    $vsd = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_VirtualSystemSettingData | Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'
    $ms = Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService; $w = 1280; $h = 800
    $r = Invoke-CimMethod $ms -MethodName GetVirtualSystemThumbnailImage -Arguments @{ TargetSystem = $vsd; WidthPixels = [uint16]$w; HeightPixels = [uint16]$h }
    if (-not $r.ImageData) { return }
    $bmp = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format16bppRgb565)
    $bd = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, $w, $h), 'WriteOnly', $bmp.PixelFormat)
    [Runtime.InteropServices.Marshal]::Copy([byte[]]$r.ImageData, 0, $bd.Scan0, [Math]::Min($r.ImageData.Length, $bd.Stride * $h)); $bmp.UnlockBits($bd)
    $bmp.Save("$Fichier.tmp", [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); Move-Item "$Fichier.tmp" $Fichier -Force
}
function Souris([int]$X, [int]$Y) {
    $m = Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_SyntheticMouse
    Invoke-CimMethod $m -MethodName SetAbsolutePosition -Arguments @{ horizontalPosition = $X; verticalPosition = $Y } | Out-Null; Start-Sleep -Milliseconds 400
    [void](Invoke-CimMethod $m -MethodName ClickButton -Arguments @{ buttonIndex = [uint32]1 }); Start-Sleep 1
}
function Clavier { Get-CimAssociatedInstance (Get-Vmw) -ResultClassName Msvm_Keyboard }
function Touche([int]$Code, [int]$Fois = 1) { for ($i = 0; $i -lt $Fois; $i++) { Invoke-CimMethod (Clavier) -MethodName TypeKey -Arguments @{ keyCode = [uint32]$Code } | Out-Null; Start-Sleep -Milliseconds 350 } }
function Texte([string]$T) { Invoke-CimMethod (Clavier) -MethodName TypeText -Arguments @{ asciiText = $T } | Out-Null; Start-Sleep -Milliseconds 500 }
# Commande executee dans le Windows installe, avec le compte de secours de l'essai
function Dans-Vm([scriptblock]$Bloc) {
    $id = New-Object Management.Automation.PSCredential 'MCIE07', (ConvertTo-SecureString 'Essai-Mcie-2026!' -AsPlainText -Force)
    Invoke-Command -VMName $vm -Credential $id -ScriptBlock $Bloc
}
# Commandes numerotees, une par ligne : "12|Texte 'Paul'". Chacune n'est executee qu'une fois. Une capture par changement d'ecran.
function Invoke-Commandes([datetime]$Fin) {
    $faites = 0; $n = 0; $avant = ''
    while ((Get-Date) -lt $Fin) {
        try {
            if ((Get-VM $vm -ErrorAction SilentlyContinue).State -eq 'Running') {
                Save-Ecran "$etat\ecran.jpg"
                $e = (Get-FileHash "$etat\ecran.jpg").Hash
                if ($e -ne $avant) { $avant = $e; $n++; Copy-Item "$etat\ecran.jpg" ("$etat\ecran-{0:000}.jpg" -f ($n % 60)) -Force; "$n $(Get-Date -Format 'HH:mm:ss')" | Set-Content "$etat\ecran-numero.txt" }
            }
        } catch { }
        if (Test-Path "$etat\commandes.txt") {
            foreach ($l in Get-Content "$etat\commandes.txt" -Encoding UTF8) {
                $num, $code = $l.Split('|', 2); if (-not $code -or [int]$num -le $faites) { continue }
                $faites = [int]$num; Dire "commande $num : $code"
                if ($code -eq 'FIN') { return }
                try { $r = . ([scriptblock]::Create($code)) 2>&1 | Out-String -Width 220; if ($r.Trim()) { Set-Content ("$etat\sortie-{0:000}.txt" -f $faites) $r -Encoding UTF8 } } catch { Dire "   erreur : $_" }
            }
        }
        Start-Sleep 6
    }
}

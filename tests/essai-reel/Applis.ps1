# Installe et ouvre les logiciels sur un vrai Windows, avec une capture de chaque ecran
$ErrorActionPreference = 'Continue'; $repo = $env:GITHUB_WORKSPACE; $s = 'D:\shots'; New-Item -ItemType Directory -Force $s | Out-Null
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type 'using System; using System.Runtime.InteropServices; public static class S { [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,int x,int y,uint d,IntPtr e); [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out R r); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); public struct R{public int L,T,Ri,B;} [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
function Vue([string]$n) { $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i); try { $g.CopyFromScreen(0, 0, 0, 0, $i.Size) } catch { "capture : $_" }; $i.Save("$s\$n.jpg", [Drawing.Imaging.ImageFormat]::Jpeg); "$n : $($b.Width)x$($b.Height)" }
function Clic($p, [int]$x, [int]$y) { $r = New-Object S+R; [void][S]::GetWindowRect($p.MainWindowHandle, [ref]$r); [void][S]::SetCursorPos($r.L + $x, $r.T + $y); Start-Sleep -Milliseconds 300; [S]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero); [S]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero); Start-Sleep -Milliseconds 1200 }
function Etat($p, [string]$n) { $p.Refresh(); "$n : ouvert=$(-not $p.HasExited) titre='$($p.MainWindowTitle)' repond=$($p.Responding) memoire=$([int]($p.WorkingSet64/1MB)) Mo" }
"session interactive : $([Environment]::UserInteractive), session $((Get-Process -Id $PID).SessionId)"
# Installation comme chez le technicien
$c = [Diagnostics.Stopwatch]::StartNew(); $p = Start-Process "$repo\appli\MCIE-CLE-Setup.exe" '/S' -PassThru; $p.WaitForExit(60000) | Out-Null; "installateur MCIE-CLE : code $($p.ExitCode) en $([int]$c.Elapsed.TotalSeconds) s"
$exe = "$env:LOCALAPPDATA\Programs\MCIE-CLE\MCIE-CLE.exe"; "installe : $(Test-Path $exe) $((Get-Item $exe -ErrorAction SilentlyContinue).VersionInfo.FileVersion)"
Get-ChildItem "$env:USERPROFILE\Desktop\*.lnk", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\*MCIE*" -Recurse -ErrorAction SilentlyContinue | ForEach-Object { "raccourci $($_.FullName)" }
Get-Process MCIE-CLE -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 1
git clone -q "https://github.com/$env:GITHUB_REPOSITORY.git" "$env:USERPROFILE\MCIE-CLE"
$env:MCIE_DISQUES_TEST = '1|SanDisk Ultra|61530439680|E:;2|Samsung T7|1000204886016|F:'; $env:MCIE_TOKEN_TEST = ''
$p = Start-Process $exe -PassThru; Start-Sleep 12; Etat $p 'MCIE-CLE'; $r = New-Object S+R; [void][S]::GetWindowRect($p.MainWindowHandle, [ref]$r); "place : $($r.L),$($r.T) a $($r.Ri),$($r.B)"; Vue 'cle-accueil'
[void][S]::SetForegroundWindow($p.MainWindowHandle)
Clic $p 284 168; Start-Sleep 1; Vue 'cle-historique'; [Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep 1
Clic $p 580 77; Start-Sleep 2; Vue 'cle-fichiers'; Clic $p 420 77; Start-Sleep 1
Clic $p 180 324; Start-Sleep 3; Vue 'cle-creer'; Etat $p 'MCIE-CLE'
if (-not $p.HasExited) { $p.CloseMainWindow() | Out-Null; Start-Sleep 2; if (-not $p.HasExited) { Stop-Process $p -Force } }
Get-ChildItem "$env:LOCALAPPDATA\MCIE" -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName) $($_.Length)" }
# Aide MCIE, comme sur le PC d'un client
$c.Restart(); $p = Start-Process "$repo\MCIE\Aide\MCIE-Aide-Setup.exe" '/S /CLIENT=PRO' -PassThru; $p.WaitForExit(60000) | Out-Null; "installateur Aide : code $($p.ExitCode) en $([int]$c.Elapsed.TotalSeconds) s"
$aide = Get-ChildItem "$env:ProgramFiles\MCIE*\MCIE-Aide.exe" -ErrorAction SilentlyContinue | Select-Object -First 1; "aide : $($aide.FullName) $($aide.VersionInfo.FileVersion)"
if ($aide) { $p = Start-Process $aide.FullName -PassThru; Start-Sleep 7; Etat $p 'Aide'; $r = New-Object S+R; [void][S]::GetWindowRect($p.MainWindowHandle, [ref]$r); "place aide : $($r.L),$($r.T) a $($r.Ri),$($r.B)"; Vue 'aide'; Clic $p 210 320; Start-Sleep 3; Vue 'aide-ticket'; [Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep 1; Clic $p 700 320; Start-Sleep 3; Vue 'aide-guide'; Stop-Process $p -Force -ErrorAction SilentlyContinue }
schtasks /query /tn '\MCIE\Mise a jour Aide MCIE' /fo LIST 2>&1 | Out-String
# Programme de la mise a niveau (Windows Server : il doit refuser proprement)
$p = Start-Process "$repo\appli\MISE-A-NIVEAU-WIN11.exe" -PassThru; Start-Sleep 9; Etat $p 'Mise a niveau'; Vue 'niveau'; Stop-Process $p -Force -ErrorAction SilentlyContinue
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 2; StartTime = (Get-Date).AddMinutes(-6) } -ErrorAction SilentlyContinue | Where-Object Message -match 'MCIE|MISE-A' | Select-Object -First 5 | ForEach-Object { "ERREUR WINDOWS : $($_.Message)" }
Set-Location $s; git init -q .; git config user.name essai; git config user.email 'essai@users.noreply.github.com'; git add -A; git commit -q -m 'captures des logiciels'
git push -q -f "https://x-access-token:$($env:JETON)@github.com/$env:GITHUB_REPOSITORY.git" HEAD:essai-applis-ecrans
exit 0

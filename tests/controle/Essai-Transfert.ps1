# Essai du transfert de donnees sur un vrai Windows (GitHub Actions), branche d'essai seulement : jamais pour main.
# Ancien profil invente sur D:\Users\Jean, recu dans la session du runner. L'outil est pilote a la souris comme un technicien.
$ErrorActionPreference = 'Stop'
$out = Join-Path $env:GITHUB_WORKSPACE 'resultats'; New-Item -ItemType Directory -Force $out | Out-Null
$log = Join-Path $out 'essai.txt'
function Note($t) { $t | Tee-Object -FilePath $log -Append | Out-Host }
$script:ko = 0
function Verif($nom, $ok, $detail = '') { if ($ok) { Note "OK     $nom $detail" } else { $script:ko++; Note "ECHEC  $nom $detail" } }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class U {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  public struct R { public int L, T, Ri, B; }
}
'@
function Ecran($nom) { $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $bmp = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $bmp.Save((Join-Path $out "$nom.png")); $g.Dispose(); $bmp.Dispose() }
function Clic($p, $x, $y, $att = 1500) { $r = New-Object U+R; [void][U]::GetWindowRect($p.MainWindowHandle, [ref]$r); [void][U]::SetForegroundWindow($p.MainWindowHandle); [U]::SetCursorPos($r.L + $x, $r.T + $y); Start-Sleep -Milliseconds 200; [U]::mouse_event(2,0,0,0,[IntPtr]::Zero); Start-Sleep -Milliseconds 80; [U]::mouse_event(4,0,0,0,[IntPtr]::Zero); Start-Sleep -Milliseconds $att }

# ---------- Ancien profil invente ----------
$A = 'D:\Users\Jean'; $N = $env:USERPROFILE
function F($chemin, $texte, [datetime]$date = '2024-03-15 10:20:30') { $p = "\\?\$chemin"; [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p)) | Out-Null; [IO.File]::WriteAllText($p, $texte); [IO.File]::SetLastWriteTime($p, $date) }
F "$A\NTUSER.DAT" 'registre'
F "$A\Desktop\note.txt" 'note du bureau'
F "$A\Desktop\desktop.ini" '[.ShellClassInfo]'
F "$A\Documents\rapport.docx" 'rapport ANCIEN version'
F "$A\Documents\identique.txt" 'meme contenu'
F "$A\Documents\Compta\2024\bilan.xlsx" ('x' * 200000)
F "$A\Documents\lecture-seule.txt" 'protege'; Set-ItemProperty "$A\Documents\lecture-seule.txt" IsReadOnly $true
$long = "$A\Documents\" + ((1..12 | ForEach-Object { "dossier-tres-long-numero-$_" }) -join '\') + '\fichier-au-bout.txt'
F $long 'chemin de plus de 260 caracteres'
F "$A\Pictures\vacances\photo1.jpg" ('j' * 300000)
F "$A\Downloads\setup.exe" ('e' * 50000)
F "$A\Music\titre.mp3" ('m' * 40000)
F "$A\Videos\film.mp4" ('v' * 500000)
F "$A\Favorites\site.url" '[InternetShortcut]'
F "$A\OneDrive\Documents\cloud.txt" 'onedrive'
F "$A\Documents\jumeau.txt" 'jumeau DOCUMENTS'
F "$A\OneDrive\Documents\jumeau.txt" 'jumeau ONEDRIVE plus long' '2024-05-01'
F "$A\Documents\Fichiers Outlook\archive.pst" ('p' * 100000)
F "$A\AppData\Local\Microsoft\Outlook\ancien.pst" ('q' * 80000)
F "$A\AppData\Local\Microsoft\Outlook\cache.ost" ('o' * 80000)
F "$A\AppData\Roaming\Microsoft\Signatures\Jean.htm" '<p>Jean</p>'
$C = "$A\AppData\Local\Google\Chrome\User Data"
F "$C\Local State" '{"os_crypt":{"encrypted_key":"ANCIEN"},"profile":{"info_cache":{"Default":{"name":"Jean"},"Profile 1":{"name":"Travail"}},"last_used":"Default","profiles_order":["Default","Profile 1"]}}'
foreach ($pr in 'Default', 'Profile 1') { F "$C\$pr\Preferences" '{}'; F "$C\$pr\Bookmarks" "{`"favoris`":`"$pr`"}"; F "$C\$pr\Login Data" 'chiffre'; F "$C\$pr\Cache\Cache_Data\f_000001" ('c' * 10000) }
$X = "$A\AppData\Roaming\Mozilla\Firefox"
F "$X\profiles.ini" "[Profile0]`r`nName=default-release`r`nIsRelative=1`r`nPath=Profiles/abc.default-release`r`nDefault=1"
foreach ($f in 'places.sqlite', 'key4.db', 'logins.json', 'prefs.js') { F "$X\Profiles\abc.default-release\$f" "firefox $f" }
F "$X\Profiles\abc.default-release\parent.lock" ''
F "$X\Crash Reports\x.dmp" 'crash'
cmd /c mklink /J "$A\Application Data" "$A\AppData\Roaming" | Out-Null
cmd /c mklink /J "$A\Documents\Boucle" "$A\Documents" | Out-Null

# ---------- Ce que le nouveau PC a deja ----------
F "$N\Documents\rapport.docx" 'rapport NOUVEAU' '2026-12-01'
F "$N\Documents\identique.txt" 'meme contenu'
F "$N\AppData\Local\Google\Chrome\User Data\Local State" '{"os_crypt":{"encrypted_key":"NEUF"},"profile":{"info_cache":{"Default":{"name":"Marie"}}}}'
F "$N\AppData\Local\Google\Chrome\User Data\Default\Preferences" '{"neuf":1}'

function Empreintes($r) { Get-ChildItem -LiteralPath $r -Recurse -Force -File -Attributes !ReparsePoint -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\(Application Data|Boucle)\\' } | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)|$((Get-FileHash -LiteralPath $_.FullName).Hash)" } | Sort-Object }
F 'D:\racine\Compta\grand-livre.txt' 'compta racine'
F 'D:\racine\lisezmoi.txt' 'racine'
subst R: D:\racine
$avant = Empreintes $A
Note "Ancien profil : $($avant.Count) fichiers. Ecran : $([System.Windows.Forms.Screen]::PrimaryScreen.Bounds)"
Get-Process chrome, firefox, msedge -ErrorAction SilentlyContinue | Stop-Process -Force

$exe = Join-Path $env:GITHUB_WORKSPACE 'MCIE\Transfert\MCIE-Transfert.exe'
$ini = Join-Path $out 'transfert.ini'
$cN = "$N\AppData\Local\Google\Chrome\User Data"
$verrou = $null
foreach ($tour in 1, 2, 3) {
  Remove-Item $ini -ErrorAction SilentlyContinue
  if ($tour -eq 1) { $verrou = [IO.File]::Open("$cN\Default\Preferences", 'Open', 'ReadWrite', 'None'); Note 'Tour 1 : un fichier du profil Chrome Default de ce PC est retenu' }
  if ($tour -eq 2) { [IO.File]::WriteAllText("$cN\Profile 1\Bookmarks", 'ajoute par le client apres le tour 1'); Note 'Tour 2 : le client a change Profile 1\Bookmarks' }
  if ($tour -eq 3) { [IO.File]::WriteAllText("$cN\Default\Bookmarks", 'ajoute par le client apres le tour 2'); Note 'Tour 3 : le client a change Default\Bookmarks' }
  $p = Start-Process $exe -ArgumentList "/installation /statut `"$ini`" /destination `"$N`" /journal `"$out`"" -PassThru
  for ($i = 0; $i -lt 60 -and $p.MainWindowHandle -eq 0; $i++) { Start-Sleep 1; $p.Refresh() }
  Start-Sleep 4; Ecran "$tour-1-profils"
  Clic $p 300 223; Ecran "$tour-2-profil-choisi"
  Clic $p 778 631 3000; Ecran "$tour-3-choix"
  Clic $p 778 631 1500
  for ($i = 0; $i -lt 120 -and -not (Test-Path $ini); $i++) { Start-Sleep 1 }
  Start-Sleep 2; Ecran "$tour-4-fin"
  if (Test-Path $ini) { Note "--- transfert.ini, tour $tour"; Get-Content $ini -Encoding UTF8 | ForEach-Object { Note "    $_" } } else { Note "Tour $tour : pas de transfert.ini" }
  $s = @{}; if (Test-Path $ini) { Get-Content $ini -Encoding UTF8 | ForEach-Object { if ($_ -match '^\uFEFF?([A-Z_]+)=(.*)$') { $s[$Matches[1]] = $Matches[2] } } }
  if ($verrou) { $verrou.Dispose(); $verrou = $null }
  if ($tour -eq 1) { Verif 'Tour 1 : le fichier retenu est signale' ($s.ERREURS -eq '1') "$($s.STATUT) / $($s.ERREURS) / $($s.PREMIERES_ERREURS)" }
  else { Verif "Tour $tour : STATUT=FAIT" ($s.STATUT -eq 'FAIT') $s.STATUT; Verif "Tour $tour : aucune erreur" ($s.ERREURS -eq '0') $s.ERREURS }
  if ($tour -eq 1) {
    Verif 'Bureau copie, date gardee' ((Test-Path "$N\Desktop\note.txt") -and (Get-Item "$N\Desktop\note.txt").LastWriteTime -eq [datetime]'2024-03-15 10:20:30')
    Verif 'desktop.ini non copie' (-not (Test-Path "$N\Desktop\desktop.ini" -PathType Leaf) -or (Get-Content "$N\Desktop\desktop.ini" -Raw) -notmatch 'ShellClassInfo\]$')
    Verif 'Conflit : fichier du PC garde' ((Get-Content "$N\Documents\rapport.docx" -Raw) -eq 'rapport NOUVEAU')
    Verif 'Conflit : ancien renomme (ancien PC)' ((Get-Content -LiteralPath "$N\Documents\rapport (ancien PC).docx" -Raw) -eq 'rapport ANCIEN version')
    Verif 'Identique non duplique' (-not (Test-Path -LiteralPath "$N\Documents\identique (ancien PC).txt"))
    Verif 'Sous-dossiers' ((Get-Item "$N\Documents\Compta\2024\bilan.xlsx").Length -eq 200000)
    Verif 'Lecture seule gardee' ((Get-Item "$N\Documents\lecture-seule.txt").IsReadOnly)
    $lN = $long.Replace($A, $N); Verif "Chemin long ($($lN.Length) car.)" ([IO.File]::Exists("\\?\$lN"))
    Verif 'Images, Telechargements, Musique, Videos, Favoris' ((Test-Path "$N\Pictures\vacances\photo1.jpg") -and (Test-Path "$N\Downloads\setup.exe") -and (Test-Path "$N\Music\titre.mp3") -and (Test-Path "$N\Videos\film.mp4") -and (Test-Path "$N\Favorites\site.url"))
    Verif 'Jonctions non suivies' (-not (Test-Path "$N\Documents\Boucle\Boucle")) 
    Verif 'PST copies' ((Test-Path "$N\Documents\Fichiers Outlook\archive.pst") -and (Test-Path "$N\AppData\Local\Microsoft\Outlook\ancien.pst"))
    Verif '.ost non copie' (-not (Test-Path "$N\AppData\Local\Microsoft\Outlook\cache.ost"))
    Verif 'Signature Outlook' (Test-Path "$N\AppData\Roaming\Microsoft\Signatures\Jean.htm")
    Verif 'Cas 1 : profil Chrome retenu laisse intact (pas ecrase)' (((Get-Content "$cN\Default\Preferences" -Raw) -match 'neuf') -and -not (Test-Path "$cN\Default\Bookmarks") -and -not (Test-Path "$cN\Default avant-transfert"))
    Verif 'Chrome : autre profil copie' ((Test-Path "$cN\Profile 1\Bookmarks") -and -not (Test-Path "$cN\Profile 1\Cache"))
    $ls = Get-Content "$cN\Local State" -Raw; Verif 'Chrome : Local State garde la cle du PC, ajoute Travail, garde le nom Marie' ($ls -match 'NEUF' -and $ls -notmatch 'ANCIEN' -and $ls -match 'Travail' -and $ls -match 'Marie') $ls
    Verif 'Cas 3 : jumeaux Documents / OneDrive gardes tous les deux' ((Test-Path "$N\Documents\jumeau.txt") -and (Test-Path -LiteralPath "$N\Documents\jumeau (ancien PC).txt") -and ((Get-Content "$N\Documents\jumeau.txt" -Raw) -ne (Get-Content -LiteralPath "$N\Documents\jumeau (ancien PC).txt" -Raw)))
    $fN = "$N\AppData\Roaming\Mozilla\Firefox"
    Verif 'Firefox : profil et mots de passe' ((Test-Path "$fN\profiles.ini") -and (Test-Path "$fN\Profiles\abc.default-release\logins.json") -and (Test-Path "$fN\Profiles\abc.default-release\key4.db"))
    Verif 'Firefox : verrou et rapports de plantage non copies' (-not (Test-Path "$fN\Profiles\abc.default-release\parent.lock") -and -not (Test-Path "$fN\Crash Reports"))
    Verif 'OneDrive decoche par defaut' (-not (Test-Path "$N\Documents\OneDrive de l'ancien PC"))
  } elseif ($tour -eq 2) {
    Verif 'Tour 2 : Default retenu au tour 1 maintenant mis de cote puis copie' (((Get-Content "$cN\Default avant-transfert\Preferences" -Raw -ErrorAction SilentlyContinue) -match 'neuf') -and (Test-Path "$cN\Default\Bookmarks"))
    Verif 'Cas 2 : modif du client dans Profile 1 gardee a cote' ((Get-Content "$cN\Profile 1 avant-transfert\Bookmarks" -Raw -ErrorAction SilentlyContinue) -match 'client')
  } else {
    Verif 'Cas 2 : seconde mise de cote, la premiere intacte' (((Get-Content "$cN\Default avant-transfert 2\Bookmarks" -Raw -ErrorAction SilentlyContinue) -match 'client') -and ((Get-Content "$cN\Default avant-transfert\Preferences" -Raw) -match 'neuf') -and ((Get-Content "$cN\Default\Bookmarks" -Raw) -match 'Default'))
    Verif 'Deuxieme passage : aucun doublon cree' (-not (Test-Path -LiteralPath "$N\Documents\rapport (ancien PC 2).docx") -and -not (Test-Path -LiteralPath "$N\Desktop\note (ancien PC).txt"))
    Verif 'Deuxieme passage : deja presents reconnus' ($s.FICHIERS -match '0 copies|[1-9]\d* deja presents') $s.FICHIERS
  }
  Clic $p 778 631 2000
  if (-not $p.HasExited) { Note "Tour $tour : fenetre encore ouverte apres Terminer"; Ecran "$tour-5-pas-ferme"; $p | Stop-Process -Force }
}
# Cas 4 : racine d'un disque ajoutee a la main (R:\ = subst), par le moteur de l'outil (la boite de choix de dossier ne se pilote pas)
$h = Join-Path $out 'racine.exe'
& C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /out:$h /main:Mcie.EssaiRacine /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll /r:System.Web.Extensions.dll (Join-Path $env:GITHUB_WORKSPACE 'tests\controle\EssaiRacine.cs') (Join-Path $env:GITHUB_WORKSPACE 'tools\transfert\*.cs') (Join-Path $env:GITHUB_WORKSPACE 'tools\app\Socle.cs') (Join-Path $env:GITHUB_WORKSPACE 'MCIE\Scripts\Verre.cs') | Out-Host
$r4 = & $h 'R:' $A $N (Join-Path $out 'racine.log'); Note "Racine : $r4"
Verif 'Cas 4 : racine de disque lue et copiee' ($r4 -match 'ERREURS=0' -and (Test-Path "$N\Documents\Ancien PC\Disque R\Compta\grand-livre.txt") -and (Test-Path "$N\Documents\Ancien PC\Disque R\lisezmoi.txt")) ((Get-ChildItem "$N\Documents\Ancien PC" -Recurse -Name -ErrorAction SilentlyContinue) -join ', ')
subst R: /d
$apres = Empreintes $A
Verif 'Ancien disque intact (empreintes identiques)' ((Compare-Object $avant $apres | Measure-Object).Count -eq 0)
Note "Bilan : $script:ko echec(s)"
Get-ChildItem $out -Filter 'transfert-*.log' | ForEach-Object { Copy-Item $_.FullName (Join-Path $out 'journal.txt') }
if ($script:ko) { exit 1 }

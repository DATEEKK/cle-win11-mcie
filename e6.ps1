. C:\MCIE\Scripts\Interface.ps1
Initialize-Ecran
Get-Process OpenWith, chrome -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 2
$exe = "$((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe').'(default)')"
$l = (New-Object -ComObject WScript.Shell).CreateShortcut('C:\exp\c.lnk'); $l.TargetPath = $exe; $l.Arguments = '--force-renderer-accessibility'; $l.Save(); Start-Process explorer.exe 'C:\exp\c.lnk'
$r = Wait-Pour { Get-ChoixGoogle } 25; "radio : $($r.Nom) actif $($r.Actif)"
Start-Sleep 2
"motifs : $(@($r.Objet.GetSupportedPatterns() | ForEach-Object ProgrammaticName) -join ', ')"
$voir = { param($q) $s = Get-Motif $r 'SelectionItemPattern'; "$q : choisi $($s.Current.IsSelected) ; hors ecran $($r.Objet.Current.IsOffscreen) ; cadre $($r.Objet.Current.BoundingRectangle) ; boutons $(@(foreach ($f in Get-FenetresChrome) { foreach ($b in Get-Elements $f 'Button') { if ($b.Nom -match 'défaut') { $p = [Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($b.Objet).Current; "$($b.Nom) actif $($b.Actif) dans $($p.ControlType.ProgrammaticName) $($p.ClassName) $($p.Name)" } } }) -join ' | ')" }
& $voir 'debut'
$w = [Windows.Automation.TreeWalker]::ControlViewWalker; $p = $r.Objet; while ($p) { "  parent $($p.Current.ControlType.ProgrammaticName) « $($p.Current.Name) » $($p.Current.ClassName) $($p.Current.BoundingRectangle) motifs $(@($p.GetSupportedPatterns() | ForEach-Object ProgrammaticName) -join ', ')"; $p = $w.GetParent($p) }
$m = Get-Motif $r 'SelectionItemPattern'; if ($m) { try { $m.Select() } catch { "$_" } }; Start-Sleep 2; & $voir 'Select'
$l = $w.GetParent($r.Objet); $m = $null; if ($l.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$m)) { $m.Invoke(); Start-Sleep 2; & $voir 'Invoke ligne' }
$c = $l.Current.BoundingRectangle; $h = [IntPtr]$r.Fenetre; Show-Fenetre $r.Fenetre; Start-Sleep 1
"clic : $([McieEcran]::Clic($h, [int]($c.X + $c.Width / 2), [int]($c.Y + $c.Height / 2)))"; Start-Sleep 2; & $voir 'Souris ligne'

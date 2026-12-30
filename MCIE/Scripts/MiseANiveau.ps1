# Mise a niveau d'un PC client de Windows 10 vers Windows 11, sans rien effacer. Lance par MISE-A-NIVEAU-WIN11.exe (tools\miseaniveau) :
#   -Etape Avant   : juste avant l'installateur de Microsoft. Releve le reseau, les lecteurs reseau et les logiciels du client (lecture
#                    seule) pour les comparer a la fin, et prepare la reprise a l'ouverture de session.
#   -Etape Retour  : lance par Windows a la fin de la migration (setupcomplete.cmd), au cas ou la tache planifiee n'aurait pas suivi.
#   -Etape Suite   : a l'ouverture de session. Sous Windows 11 : reglages, puis PostInstall.ps1 (logiciels, pilotes, mises a jour, rapport).
#                    Encore sous Windows 10 : la migration a ete annulee par Windows, on l'explique et on nettoie.
#   -Etape Annuler : l'installateur a refuse, rien n'a change : le PC est remis comme avant.
param([ValidateSet('Avant', 'Retour', 'Suite', 'Annuler')][string]$Etape = 'Suite')
. "$PSScriptRoot\Common.ps1"
$tache = 'MCIE-Suite-Installation'
$sources = Join-Path $env:SystemDrive 'MCIE-W11'         # fichiers d'installation de Windows 11 copies de la cle
$demarrage = Join-Path $McieLogs 'demarrage.txt'         # date du dernier demarrage au moment de lancer la migration
$a = Get-McieAnswers
function Get-Demarrage { (Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 60).LastBootUpTime.ToUniversalTime().ToString('yyyyMMddHHmm') }

# Tout ce qui a ete copie sur le PC est retire, sauf les journaux
function Clear-Migration {
    Unregister-ScheduledTask -TaskName $tache -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $sources -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $McieRoot -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike 'Logs*' -and $_.Name -ne 'Scripts' } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    icacls.exe $McieRoot /reset /T /C /Q 2>&1 | Out-Null
}

switch ($Etape) {
    'Avant' {
        try {
            # Copie des reponses pour le rapport, sans la cle Office (comme Specialize.ps1)
            $a.GetEnumerator() | Where-Object { $_.Key -ne 'CLE_OFFICE2021' } | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value } |
                Set-Content -LiteralPath (Join-Path $McieLogs 'attendu.ini') -Encoding UTF8 -ErrorAction Stop
            Get-McieEtatClient | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $McieEtatAvant -Encoding UTF8 -ErrorAction Stop
            Get-Demarrage | Set-Content -LiteralPath $demarrage -Encoding ASCII -ErrorAction Stop
            # Icones du bureau du client : a la fin, seules celles ajoutees par MCIE sont rangees (Icones.ps1). Sans ce releve, rien n'est range
            $releve = Join-Path $McieLogs 'bureau-avant.txt'
            Remove-Item -LiteralPath $releve -Force -ErrorAction SilentlyContinue
            try {
                $p = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Icones.ps1`" -Releve `"$releve`""
                if (-not $p.WaitForExit(90000)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Remove-Item -LiteralPath $releve -Force -ErrorAction SilentlyContinue }
            } catch { Write-McieLog "Releve des icones du bureau : $_" }
            # Reglage documente par Microsoft : accepte un processeur hors liste ou un TPM 1.2 (deja pose par les cles MCIE)
            Set-McieReg 'HKLM:\SYSTEM\Setup\MoSetup' 'AllowUpgradesWithUnsupportedTPMOrCPU' 1
            $dossier = Join-Path $McieRoot 'MiseANiveau'
            New-Item -ItemType Directory -Force -Path $dossier -ErrorAction Stop | Out-Null
            "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Etape Retour`r`n" | Set-Content -LiteralPath (Join-Path $dossier 'setupcomplete.cmd') -Encoding ASCII -ErrorAction Stop
            Register-McieSuite $PSCommandPath '-Etape Suite' $a.COMPTE_SID
            Write-McieLog "Mise a niveau preparee : $($a.WINDOWS_AVANT), session $($a.COMPTE)" OK
            exit 0
        } catch { Write-McieLog "Preparation de la mise a niveau : $_" ERREUR; exit 1 }
    }
    'Retour' {
        try { Register-McieSuite $PSCommandPath '-Etape Suite' $a.COMPTE_SID; Write-McieLog 'Windows 11 installe, suite prete pour l''ouverture de session' OK }
        catch { Write-McieLog "Tache de reprise : $_" ERREUR }
    }
    'Suite' {
        if ($a.MODE -ne 'MISEANIVEAU' -or -not (Test-Path (Join-Path $McieRoot 'answers.ini'))) { Unregister-ScheduledTask -TaskName $tache -Confirm:$false -ErrorAction SilentlyContinue; exit }
        $build = [int](Get-McieReg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'CurrentBuildNumber')
        if ($build -ge 22000) {
            if (-not (Test-Path (Join-Path $McieLogs 'etat-maj.txt'))) {
                Write-McieLog "Windows 11 en place (build $build)" OK
                Set-McieReglagesMachine -SurPlace
                Remove-Item -LiteralPath $sources -Recurse -Force -ErrorAction SilentlyContinue
            }
            & "$PSScriptRoot\PostInstall.ps1"
            exit
        }
        # Session fermee puis rouverte avant le redemarrage : la migration n'a pas encore eu lieu. Date du demarrage non lue (WMI qui ne
        # repond pas encore a l'ouverture de session) : rien n'est retire sur un doute, la tache refera le point a la prochaine ouverture.
        $maintenant = try { Get-Demarrage } catch { '' }
        if (-not $maintenant -or "$(Get-Content -LiteralPath $demarrage -ErrorAction SilentlyContinue)".Trim() -eq $maintenant) { exit }
        Write-McieLog "La mise a niveau n'a pas abouti : Windows est encore en build $build" ERREUR
        Clear-Migration
        [void](New-Object -ComObject WScript.Shell).Popup("Le passage à Windows 11 n'a pas abouti. Windows a remis le PC comme avant : rien n'est perdu.`n`n" +
            "Causes courantes : un pilote ou un antivirus qui bloque, un disque abîmé ou presque plein.`n`nDétail pour MCIE : C:\MCIE\Logs et C:\`$WINDOWS.~BT\Sources\Panther", 0, 'MCIE - Mise à niveau vers Windows 11', 48 + 4096)
    }
    'Annuler' { Clear-Migration; Write-McieLog 'Mise a niveau abandonnee avant toute modification de Windows, fichiers retires' }
}

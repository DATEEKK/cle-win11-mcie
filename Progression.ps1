# Ecran de progression plein ecran (style « Liquid Glass » du logiciel MCIE-CLE), affiche pendant PostInstall.ps1.
# Le dessin est dans Progression.cs et Verre.cs. Se ferme a 100 % ou si PostInstall.ps1 s'arrete.
param([int]$ParentPid = 0)   # pas $Pid : variable automatique de PowerShell, en lecture seule (le script plantait)
$ErrorActionPreference = 'Stop'
# -IgnoreWarnings : sinon PowerShell 5.1 traite un simple avertissement du compilateur comme une erreur
Add-Type -IgnoreWarnings -ReferencedAssemblies System.Windows.Forms, System.Drawing -Path "$PSScriptRoot\Verre.cs", "$PSScriptRoot\Progression.cs"
[Mcie.Progression]::Lancer('C:\MCIE\Logs', (Join-Path (Split-Path $PSScriptRoot -Parent) 'Assets\logo.png'), $ParentPid)

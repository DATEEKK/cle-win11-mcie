# Clés USB Windows 11 – MCIE

Clés USB qui installent ou mettent à niveau Windows 11 presque sans intervention, pour Micro Concept Informatique.

> ⚠️ Une clé Pro ou Famille efface le disque interne de **n'importe quel PC** qui démarre dessus. Ne pas la laisser traîner.

## Trois clés, indépendantes l'une de l'autre

| Clé | Pour | Particularités |
|---|---|---|
| **Pro** (rouge) | Clients professionnels, avec ou sans contrat | Outil Aide MCIE, session de secours MCIE07, PC dans GLPI (agent sous contrat ; sinon seulement son nom, son code AnyDesk et le rapport) |
| **Famille** (bleue) | Particuliers | Bureau rangé pour un usage à la maison, Wi-Fi de l'atelier si aucun câble n'est branché |
| **Mise à niveau** (verte) | PC sous Windows 10 déjà en service | Se lance depuis Windows 10 ; fichiers, logiciels et réglages du client gardés, réseau jamais touché |

## Créer une clé

1. Installer **MCIE-CLE** avec [`appli/MCIE-CLE-Setup.exe`](appli/MCIE-CLE-Setup.exe). Il se met ensuite à jour tout seul.
2. Brancher une clé USB : 32 Go pour Pro ou Famille (16 Go possibles, sans les gros pilotes graphiques), 16 Go pour Mise à niveau. Prévoir environ 20 Go libres sur le PC la première fois.
3. Cliquer sur « Créer la clé », choisir la clé USB, accepter la demande de Windows.

La première clé télécharge tout ; les suivantes ne font que copier les fichiers du PC. La petite horloge de chaque bloc montre les changements récents ([HISTORIQUE.md](HISTORIQUE.md)).

## Documentation

- [Clés Pro et Famille](docs/installation.md) : déroulement, création, fichiers privés, limites connues
- [Clé de mise à niveau](docs/mise-a-niveau.md)
- [Contenu du dépôt et construction des logiciels](docs/developpement.md), avec l'envoi des mises à jour de l'Aide MCIE et Bitdefender
- [Contrôles automatiques et nouvelles versions de Windows](docs/controles.md)
- [Tester dans une machine virtuelle](docs/tests.md)

## Dossiers

| Dossier | Contenu |
|---|---|
| `appli/` | Logiciels publiés. MCIE-CLE lit ici ses mises à jour : **ne pas déplacer** |
| `MCIE/` | Ce qui est copié sur les clés : écran de démarrage, scripts, réglages, listes des logiciels et des pilotes. Les PC des clients lisent `MCIE/Aide/maj.txt` : **ne pas déplacer** |
| `tools/` | Création de la clé (`Creer-Cle.ps1`) et sources des logiciels |
| `installer/` | Installateurs de MCIE-CLE et de l'Aide MCIE |
| `tests/` | Essais dans une machine virtuelle et vérifications automatiques |
| `docs/` | Documentation détaillée |
| `CREER-CLE.bat` | Secours : crée la clé sans le logiciel, dans une fenêtre visible |

Rien de secret ici : le dépôt est public. Mots de passe, liens Bitdefender, liste GLPI et AnyDesk sont dans le dépôt privé `DATEEKK/cle-win11-mcie-prive`.

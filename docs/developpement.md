# Contenu du dépôt, construction et mises à jour des logiciels

Retour au [sommaire](../README.md)

## Contenu du dépôt

| Fichier | Rôle |
|---|---|
| `autounattend.xml` | Réponses automatiques de l'installeur Windows |
| `MCIE\WinPE\Ask.cmd` | Lance l'écran des questions (ou les pose en mode texte), partitionnement, installation de l'image, copie des scripts |
| `MCIE\WinPE\MCIE-Demarrage.exe` | Écran des questions et de progression au démarrage sur la clé. Sources en C dans `tools\winpe`, compilées par `tools/app/construire.sh` (mingw-w64) : `questions.c`, et `liste.h` pour relire la liste des entreprises par Internet. `racines.crt` contient les certificats publics qui manquent à l'installeur de Windows pour joindre GitHub |
| `MCIE\WinPE\Reseau.cmd` | Pendant l'écran des questions, si le PC n'a pas encore de carte réseau : charge les pilotes Ethernet de la clé pour le bouton « Rafraîchir » |
| `MCIE\Scripts\Specialize.ps1` | Nom du PC, compte administrateur local |
| `MCIE\Scripts\PostInstall.ps1` | Apparence, sauvegarde, applications, Office, point de restauration |
| `MCIE\Scripts\Progression.ps1` | Écran plein écran affiché pendant l'installation du bureau (`Progression.cs`, et `Verre.cs` partagé avec le logiciel MCIE-CLE) |
| `MCIE\Scripts\Precharger-Maj.ps1` | Télécharge les mises à jour pendant l'installation des logiciels, et les installe pendant celle d'Office |
| `MCIE\Scripts\Interface.ps1` | Ce qui ne se règle qu'à l'écran : messages de sécurité et maintenance, premier lancement de Chrome, Adobe pour les PDF (effacé du PC à la fin ; chaque geste est noté dans `C:\MCIE\Logs\interface-*.log`) |
| `MCIE\Scripts\Pilotes.ps1` | Pilotes manquants après Windows Update, pris dans le catalogue de Microsoft (effacé du PC à la fin) |
| `MCIE\Scripts\Icones.ps1` | Range les icônes du bureau (peut être relancé à tout moment) |
| `MCIE\Scripts\Verify.ps1` | Vérification et rapport (peut être relancé à tout moment). Le rapport est aussi confié à l'agent GLPI du PC, dans `C:\Program Files\MCIE\rapport-glpi.json` (`Send-McieRapportGlpi`) ; le plugin MCIE de GLPI le lit dans `src/Installations.php` |
| `MCIE\Scripts\Envoi-GLPI.ps1` | Client sans contrat : envoie à GLPI le nom du PC, le code AnyDesk et le rapport, sans agent. Lancé depuis `C:\Program Files\MCIE` (dossier réservé aux administrateurs), s'efface du PC une fois l'envoi reçu. `versionclient` vaut `MCIE-cle` : le plugin reconnaît ainsi ces PC, ne pas le changer sans lui. `hardware.uuid` et `bios.ssn` (`MCIE-…`) portent un numéro tiré au hasard une fois par PC : sans lui, un GLPI sans le plugin confond deux PC du même nom |
| `MCIE\Transfert\MCIE-Transfert.exe` | Transfert de données d'un ancien disque : lancé par `PostInstall.ps1` à la fin si la case est cochée (son résultat `Logs\transfert.ini` est lu par `Verify.ps1`), et copié par CREER-CLE à la racine des clés (`MCIE-TRANSFERT.exe`) pour un usage à la main. Source : `tools\transfert\` (`Fenetre.cs` : pages, `Analyse.cs` : disques, profils, dossiers, Outlook, Chrome, Firefox, `Copie.cs` : copie et fusion, `Fichiers.cs` : chemins longs et lecture des profils d'un autre PC) |
| `MCIE\apps.txt` | Liste des applications proposées (à modifier ici) |
| `MCIE\config.ini` | Version de Windows validée pour les clés, clés de licence, taille des points de restauration, outil d'aide (installé ou mis de côté, adresses) |
| `MCIE\Aide\MCIE-Aide-Setup.exe` | Installateur de l'outil de demande d'aide : utilisé par la clé si `AIDE_MCIE=OUI` (mis de côté pour l'instant), et à lancer à la main sur un PC client déjà installé, où il demande Pro ou Contrat (source : `installer\MCIE-Aide.nsi`) |
| `MCIE\Aide\MCIE-Aide.exe` | L'outil de demande d'aide lui-même. Source : `tools\aide\` (`Accueil.cs` : accueil et contact, `Guide.cs` : textes du guide, `Illustrations.cs` : images du guide, `Aide.cs` : formulaire, `Messagerie.cs` : mail, `icone.py` : dessin du logo) |
| `MCIE\Assets\devanture.jpg` | Photo du magasin affichée dans la fiche de contact |
| `MCIE\Office\*.xml` | Configuration d'Office 365 / 2021 |
| `MCIE\Assets\logo-mcie-07.jpg` | Fond d'écran |
| `MCIE\Assets\verrouillage-mcie.jpg` | Écran de verrouillage (dessiné par `tools\images\verrouillage.py`) |
| `appli\MCIE-CLE-Setup.exe` | Installateur de l'outil MCIE-CLE (raccourcis Bureau et menu Démarrer, sans droits admin). L'outil crée la clé (CREER-CLE tourne caché, son avancement s'affiche dans le logiciel), rafraîchit les fichiers gardés sur le PC (page « Fichiers du PC »), vérifie si la clé est à jour, affiche les grosses mises à jour de Windows 11 et se met à jour depuis GitHub. Au premier lancement, il retrouve la copie GitHub déjà présente ou la télécharge dans `%USERPROFILE%\MCIE-CLE` (Git nécessaire) |
| `MCIE\pilotes.txt` | Pilotes mis sur les clés, par numéro de puce |
| `HISTORIQUE.md` | Changements majeurs, affichés par l'horloge des trois blocs de MCIE-CLE (à compléter ici, puis reconstruire) |
| `appli\MISE-A-NIVEAU-WIN11.exe` | Programme de la clé de mise à niveau. Source : `tools\miseaniveau\` |
| `tools\WinUtil\` | À part, pas sur les clés : lance WinUtil avec des choix enregistrés |
| `tools\app\`, `installer\` | Source de l'outil et de l'installateur (`CONSTRUIRE-APPLI.bat` sous Windows, `construire.sh` sous Linux) |
| `CREER-CLE.bat` | Secours, sans le logiciel : met à jour la config (git pull) et crée la clé dans une fenêtre visible |
| `tests\TESTER-VM.bat`, `tests\TESTER-HYPERV.bat` | Testent la clé dans une machine virtuelle VirtualBox ou Hyper-V, sans toucher aux disques réels |
| `tests\Verifier.ps1` | Vérifications du dépôt à chaque envoi sur GitHub (`.github\workflows\verifications.yml`) |
| `tests\controle\` | Contrôle de la semaine et essai complet du mois, faits par GitHub : voir [Contrôles automatiques](controles.md) |
| `tools\Creer-Cle.ps1` | Télécharge Windows 11 chez Microsoft, garde l'édition Pro, ajoute la config MCIE, écrit la clé |

## Mises à jour de l'Aide MCIE

- Sur chaque PC client, une tâche planifiée lit `MCIE/Aide/maj.txt` sur ce dépôt, à l'ouverture de session puis toutes les 4 heures. Une version plus récente est téléchargée et installée sans fenêtre ni question, en gardant le choix Pro ou Contrat. Si l'outil est ouvert, il reste ouvert : la nouvelle version sert à la prochaine ouverture. Le détail est dans `C:\Program Files\MCIE Aide\maj.log`.
- Un PC n'accepte qu'une version **signée** avec la clé privée de MCIE et plus récente que la sienne. Cette clé (`cle-signature-aide.pem`) n'est jamais dans ce dépôt, ni dans le dépôt privé que les techniciens lisent avec leur token : la garder dans un coffre-fort de mots de passe. Sans elle, plus aucune mise à jour automatique n'est possible.
- Pour envoyer une version aux clients : changer la version dans `tools/aide/Programme.cs`, `construire.sh`, commit et push, puis `tools/app/publier-aide.sh cle-signature-aide.pem`, commit et push de `maj.txt`. Tant que `maj.txt` n'a pas changé, les clients ne reçoivent rien.
- Les PC qui ont une version 1.2 ou plus ancienne doivent recevoir une fois `MCIE-Aide-Setup.exe` à la main.

## Bitdefender

Les deux logiciels (`MCIE-CLE.exe`, `MCIE-Aide.exe`) ne sont ni compressés ni masqués, portent le nom de l'entreprise et ne font rien en arrière-plan, à deux exceptions près. L'icône de l'Aide MCIE à côté de l'heure (`MCIE-Aide.exe /barre`, lancée par la clé de registre `Run`) attend seulement un clic, sans accès au réseau. La tâche planifiée `MCIE\Mise a jour Aide MCIE`, visible dans le Planificateur de tâches, vérifie toutes les 4 heures s'il y a une nouvelle version, puis s'arrête. Pour trouver l'adresse mail, l'Aide MCIE lit seulement le nom du compte dans les réglages d'Outlook ou de Thunderbird et le titre des fenêtres de Chrome : ni mot de passe, ni mail, ni profil Chrome. Ils ne sont pas signés : un antivirus peut donc encore se méfier d'un programme peu connu. Pour l'éviter :
- dans GravityZone, ajouter une exclusion de dossier pour `C:\Program Files\MCIE Aide` (PC clients, mises à jour comprises) et `%LOCALAPPDATA%\Programs\MCIE-CLE` (PC des techniciens),
- ou signer les `.exe` avec un certificat de signature de code au nom de l'entreprise.

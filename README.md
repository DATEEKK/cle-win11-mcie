# Clé USB Windows 11 Pro – MCIE

Installation de Windows 11 Pro entièrement automatique pour Micro Concept Informatique.

## Ce que fait la clé

1. **Au démarrage** : on choisit la clé dans le menu de démarrage, on appuie sur une touche, puis une page plein écran demande :
   - le nom d'utilisateur (la session est créée sans mot de passe),
   - le nom NetBIOS du PC (15 caractères maximum),
   - le type de client (Pro ou Contrat), sur les clés Pro seulement,
   - pour un client Contrat, la case **Installer GLPI** (décochée au départ) et l'entreprise, à retrouver avec un champ de recherche,
   - la création de la session admin de secours MCIE07 (cochée au départ), si la clé a son mot de passe,
   - la case **PowerShell à la fin** (décochée au départ) : une fenêtre vide s'ouvre quand tout est installé, pour taper une commande,
   - la bureautique (Microsoft 365, Office 2021, LibreOffice ou aucune),
   - les applications à installer (toutes cochées au départ),
   - le disque à effacer, seulement si le PC a plusieurs disques internes, ou si son seul disque est une mémoire eMMC,
   - facultatif, bouton « Ignorer », avec Office 2021 : sa clé, si `CLE_OFFICE2021` n'est pas déjà renseignée. Le compte Microsoft 365 du client se connecte à la main, au premier lancement de Word,

   Un récapitulatif demande confirmation avant d'effacer le disque, puis la même page montre l'avancement de l'installation de Windows (pourcentage, barre, étapes). La touche **F8** affiche à la place les questions en mode texte ; c'est aussi ce qui s'affiche tout seul si la page ne peut pas s'ouvrir sur un PC.
2. **Installation de Windows** sans aucun clic et **sans Internet** : le disque interne est effacé (la clé et les disques USB ne sont jamais proposés), en UEFI ou en BIOS selon le PC, les pilotes de la clé sont ajoutés (stockage Intel RST/VMD et AMD RAID, carte graphique Intel / AMD / NVIDIA, Wi-Fi, Ethernet, pavé tactile, processeur de sécurité et audio AMD, composants Intel ; seulement ceux qui correspondent au PC), Windows est installé en français (clavier AZERTY, fuseau de Paris), sans compte Microsoft, et les écrans d'accueil sont sautés.
3. **Première ouverture de session** (automatique) :
   - le fond d'écran LOGO MCIE 07 est appliqué en mode centré, ainsi que sur l'écran de verrouillage,
   - le mode sombre est activé pour Windows et pour les applications,
   - le menu Démarrer ne s'ouvre plus tout seul à l'arrivée sur le bureau,
   - les effets visuels sont réglés en mode personnalisé comme sur les captures, et l'assistance à distance est désactivée,
   - la protection du système est activée sur C: (10 % maximum),
   - le chiffrement automatique du disque (BitLocker) est désactivé : le disque reste lisible sur un autre PC en cas de panne, mais aussi en cas de vol,
   - les applications choisies (Chrome, VLC, WinRAR, Adobe Reader) et AnyDesk sont installés depuis la clé, avec les installeurs du dossier `MCIE\Installeurs` : pas besoin d'Internet pour eux. Adobe Reader devient le lecteur PDF par défaut et Chrome devient le navigateur par défaut (barre de favoris toujours visible). À la fin, le premier lancement de Chrome est fait automatiquement : pas de connexion, Google comme moteur de recherche (le client peut en changer), AdBlock installé et visible en haut (le client peut le mettre en pause, pas le retirer),
   - sur les clés Pro, l'outil **Aide MCIE** est installé, avec son icône en haut à droite du bureau, dans la barre des tâches et à côté de l'heure (un clic l'ouvre, un clic droit propose le ticket ou le guide). Il s'ouvre sur deux grandes cases, **Support ticket** et **Guide d'aide rapide**, et sur la fiche de contact MCIE. Le guide explique 7 pannes courantes en images, étape par étape, sans rien modifier sur le PC. Pour un ticket, le client remplit un court formulaire et un mail prêt à envoyer s'ouvre dans sa messagerie (objet `Téléphone / NOM / CATÉGORIE`, une petite question facultative selon la catégorie, puis les informations techniques : nom NetBIOS, adresse IP, code AnyDesk, session), adressé à `MAIL_CONTRAT` ou `MAIL_PRO` selon le type de client. C'est un vrai logiciel, présent dans « Applications installées » et désinstallable de là. Il cherche tout seul l'adresse mail du client (compte réglé dans Outlook ou Thunderbird ; pour Gmail et Outlook Web, une vérification dans Chrome, retenue ensuite), l'affiche, et confirme à la fin que la demande est envoyée. Il se met à jour tout seul (voir « Mises à jour de l'Aide MCIE »),
   - Office ou LibreOffice est installé depuis la clé (sans Access), avec l'Office Deployment Tool de Microsoft,
   - le contrôle de compte d'utilisateur (UAC) est sur « Ne jamais m'avertir » et tous les messages du Centre de sécurité et de maintenance sont décochés,
   - le réseau, coupé pendant l'installation de Windows, est rallumé : toutes les mises à jour Windows et tous les pilotes, facultatifs compris, sont installés, avec les redémarrages nécessaires, jusqu'à ce qu'une recherche ne trouve plus rien. Un matériel resté sans pilote est ensuite cherché dans le catalogue de Microsoft avec l'identifiant de sa puce, quelle que soit la marque du PC. Avec une clé Famille, un PC qui a le Wi-Fi se connecte tout seul à celui de l'atelier si aucun câble n'est branché ; ce Wi-Fi est effacé du PC à la fin,
   - si Bitdefender a été coché au début, il est installé avec le lien GravityZone de l'entreprise (un lien pour les clés Pro, un autre pour les clés Famille),
   - si GLPI a été coché, l'agent GLPI est installé avec le TAG de l'entreprise choisie : le PC arrive dans la bonne entité de GLPI,
   - la veille, la veille prolongée et l'extinction de l'écran sont désactivées, sur secteur et sur batterie (fermer le capot garde le réglage de Windows),
   - si la case a été cochée, une fenêtre PowerShell administrateur vide s'ouvre à la fin : quand elle est fermée, l'installation se termine et le rapport s'ouvre,
   - un point de restauration est créé et les autres icônes du bureau sont rangées en bas à gauche, la Corbeille tout en bas ; LibreOffice Writer, Calc et Impress prennent la place de Word, Excel et PowerPoint, et l'icône blanche LibreOffice celle d'Outlook ;
   - les options de performances de Windows sont remises à la fin (toutes les clés) ;
   - sur les clés Famille : icônes du bureau par colonnes (dossiers ; Acrobat, Chrome, Outlook, VLC ; Word, Excel, PowerPoint ; AnyDesk), AnyDesk et Sécurité Windows toujours visibles à côté de l'heure, et « Démarrage et récupération » sans liste au démarrage, sans redémarrage automatique après un écran bleu et sans fichier de vidage.
4. **Vérification** : un rapport HTML est créé dans `C:\`, dans `C:\MCIE\Logs` et dans le dossier `Rapports` de la clé (gardé quand la clé est recréée). Il liste chaque contrôle avec un état OK, ATTENTION ou ERREUR, donne la ligne `Nom NetBIOS : Code AnyDesk`, et la durée de chaque étape de l'installation. Si les mises à jour n'ont pas pu être vérifiées (pas d'Internet par exemple), il est marqué PROVISOIRE.

> ⚠️ La clé efface le disque interne de **n'importe quel PC** qui démarre dessus. Ne pas la laisser traîner.

## Contenu du dépôt

| Fichier | Rôle |
|---|---|
| `autounattend.xml` | Réponses automatiques de l'installeur Windows |
| `MCIE\WinPE\Ask.cmd` | Lance l'écran des questions (ou les pose en mode texte), partitionnement, installation de l'image, copie des scripts |
| `MCIE\WinPE\MCIE-Demarrage.exe` | Écran des questions et de progression au démarrage sur la clé. Sources en C dans `tools\winpe`, compilées par `tools/app/construire.sh` (mingw-w64) |
| `MCIE\Scripts\Specialize.ps1` | Nom du PC, compte administrateur local |
| `MCIE\Scripts\PostInstall.ps1` | Apparence, sauvegarde, applications, Office, point de restauration |
| `MCIE\Scripts\Progression.ps1` | Écran plein écran affiché pendant l'installation du bureau (`Progression.cs`, et `Verre.cs` partagé avec le logiciel MCIE-CLE) |
| `MCIE\Scripts\Precharger-Maj.ps1` | Télécharge les mises à jour pendant l'installation des logiciels |
| `MCIE\Scripts\Interface.ps1` | Ce qui ne se règle qu'à l'écran : messages de sécurité et maintenance, premier lancement de Chrome, Adobe pour les PDF (effacé du PC à la fin ; chaque geste est noté dans `C:\MCIE\Logs\interface-*.log`) |
| `MCIE\Scripts\Pilotes.ps1` | Pilotes manquants après Windows Update, pris dans le catalogue de Microsoft (effacé du PC à la fin) |
| `MCIE\Scripts\Icones.ps1` | Range les icônes du bureau (peut être relancé à tout moment) |
| `MCIE\Scripts\Verify.ps1` | Vérification et rapport (peut être relancé à tout moment) |
| `MCIE\apps.txt` | Liste des applications proposées (à modifier ici) |
| `MCIE\config.ini` | Clés de licence, taille des points de restauration, adresses de l'outil d'aide |
| `MCIE\Aide\MCIE-Aide-Setup.exe` | Installateur de l'outil de demande d'aide : utilisé par la clé, et à lancer à la main sur un PC client déjà installé, où il demande Pro ou Contrat (source : `installer\MCIE-Aide.nsi`) |
| `MCIE\Aide\MCIE-Aide.exe` | L'outil de demande d'aide lui-même. Source : `tools\aide\` (`Accueil.cs` : accueil et contact, `Guide.cs` : textes du guide, `Illustrations.cs` : images du guide, `Aide.cs` : formulaire, `Messagerie.cs` : mail, `icone.py` : dessin du logo) |
| `MCIE\Assets\devanture.jpg` | Photo du magasin affichée dans la fiche de contact |
| `MCIE\Office\*.xml` | Configuration d'Office 365 / 2021 |
| `MCIE\Assets\logo-mcie-07.jpg` | Fond d'écran |
| `MCIE\Assets\verrouillage-mcie.jpg` | Écran de verrouillage (dessiné par `tools\images\verrouillage.py`) |
| `appli\MCIE-CLE-Setup.exe` | Installateur de l'outil MCIE-CLE (raccourcis Bureau et menu Démarrer, sans droits admin). L'outil crée la clé (CREER-CLE tourne caché, son avancement s'affiche dans le logiciel), rafraîchit les fichiers gardés sur le PC (page « Fichiers du PC »), vérifie si la clé est à jour, affiche les grosses mises à jour de Windows 11 et se met à jour depuis GitHub. Au premier lancement, il retrouve la copie GitHub déjà présente ou la télécharge dans `%USERPROFILE%\MCIE-CLE` (Git nécessaire) |
| `tools\app\`, `installer\` | Source de l'outil et de l'installateur (`CONSTRUIRE-APPLI.bat` sous Windows, `construire.sh` sous Linux) |
| `CREER-CLE.bat` | Secours, sans le logiciel : met à jour la config (git pull) et crée la clé dans une fenêtre visible |
| `TESTER-VM.bat` / `tools\Tester-VM.ps1` | Teste la clé dans une machine virtuelle VirtualBox, sans toucher aux disques réels |
| `tools\Creer-Cle.ps1` | Télécharge Windows 11 chez Microsoft, garde l'édition Pro, ajoute la config MCIE, écrit la clé |

## Créer ou mettre à jour la clé (chaque mois)

1. Brancher une clé USB de 32 Go (16 Go au minimum : des pilotes graphiques sont alors laissés de côté). Le PC doit avoir environ 20 Go libres la première fois.
2. Dans le logiciel **MCIE-CLE**, cliquer sur « Créer la clé » (Pro, Famille ou Mise à niveau), choisir la clé USB, puis accepter la demande d'administrateur de Windows.
3. Le script fait tout seul, comme l'outil de création de média de Microsoft :
   - il récupère la dernière configuration avec `git pull`,
   - il télécharge la dernière version de Windows 11 en français depuis les serveurs de Microsoft et vérifie son empreinte (le fichier est gardé dans `cache\`). La version ne dépasse pas 26H2 tant que la suivante n'a pas été essayée : c'est le nombre `$buildMax` au début de `tools\Creer-Cle.ps1`,
   - il ne garde que l'édition Pro et ajoute `autounattend.xml` et le dossier `MCIE`,
   - il télécharge la dernière version de Chrome, VLC, WinRAR, Adobe Reader et LibreOffice chez leurs éditeurs (signature vérifiée) et les met sur la clé,
   - il efface la clé choisie (après confirmation), la formate en FAT32 sur toute sa capacité (`tools\Fat32.cs` au-delà de 32 Go, que Windows refuse) et copie tout dessus.

Une barre d'avancement affiche l'étape en cours, le pourcentage global, la vitesse de copie et le temps restant.
Les fichiers Windows construits (édition Pro, démarrage MCIE) sont gardés dans `cache\`. Les clés suivantes sautent cette étape, la plus longue.

**Créer une clé, c'est copier ce qui est déjà sur le PC** : Windows, logiciels, Office et pilotes présents dans `cache\` sont repris tels quels, quel que soit leur âge. Seule vérification, en quelques secondes : la version majeure de Windows (25H2, 26H2…). Si elle est à jour, ou si Microsoft ne répond pas, l'image du PC est copiée sans changement ; sinon la nouvelle remplace l'ancienne. Chaque bloc a sa propre image, et une seule : une pour Pro, une pour Famille, une pour la mise à niveau. Seul ce qui manque est téléchargé ; les gros pilotes NVIDIA et AMD ont 10 minutes au plus, puis la clé est finie sans ceux qui ne sont pas prêts, et la clé suivante reprend leur téléchargement où il s'était arrêté (sans limite avec « Fichiers du PC »). Les nouvelles versions se prennent quand on veut avec « Fichiers du PC » dans le logiciel MCIE-CLE (ou `-Preparer -Rafraichir …`) : un fichier n'est remplacé que si sa version est différente. Un message à la fin de la création rappelle les fichiers anciens. La configuration MCIE (`autounattend.xml`, dossier `MCIE`) est toujours reprise du dépôt.

**La clé est relue avant d'être annoncée prête** : nombre et taille de tous les fichiers, puis contenu des fichiers de démarrage, relus sur la clé elle-même et comparés à ceux du PC. Un fichier abîmé est recopié une fois ; s'il l'est encore, la création s'arrête et le dit (clé ou port USB à changer). Sans cela, le PC à installer affichait un écran bleu « winload.efi, 0xc0000098 ». L'image Windows gardée sur le PC est contrôlée aussi, et refaite si elle est abîmée.

**Arrêter une création** : « Annuler » attend la fin de l'étape en cours. Si c'est trop long, « Forcer l'arrêt » coupe tout en quelques secondes (`tools\Arret.cs`), même pendant une étape de Windows. La clé n'est à refaire que si sa copie avait commencé.

**Le ménage est automatique** dans `cache\` et `travail\` : au début et en cas d'annulation, les restes des créations interrompues ; à la fin, les anciennes images Windows, le fichier de Microsoft une fois les images faites, les logiciels et pilotes retirés des listes. Les dossiers de test (`CLE`, `VM-TEST`, `VM-HYPERV`) et les ISO (`out`) ne sont jamais effacés.

Options, en PowerShell administrateur :
- `.\tools\Creer-Cle.ps1 -SourceIso D:\Win11.iso` utilise une ISO déjà téléchargée.
- `.\tools\Creer-Cle.ps1 -Iso` crée aussi `out\Win11-Pro-MCIE-AAAA-MM.iso`. Cette option nécessite `oscdimg.exe`, fourni avec le *Windows ADK*.
- `.\tools\Creer-Cle.ps1 -PasDeCle` crée seulement l'ISO, sans écrire de clé.
- `.\tools\Creer-Cle.ps1 -Preparer -Rafraichir windows,image,logiciels,pilotes,office` remplace les fichiers du PC choisis dont la version a changé, sans toucher à une clé (page « Fichiers du PC » du logiciel). Pour tout refaire même à version égale : ajouter `-Reconstruire`.
- `.\tools\Creer-Cle.ps1 -Demarrage2023` crée une clé dont le démarrage est signé avec le certificat Secure Boot de 2023 (case « Démarrage pour PC très récent » du logiciel).
- `.\tools\Creer-Cle.ps1 -MiseANiveau` crée une clé réservée aux mises à niveau de Windows 10 (bloc « Mise à niveau » du logiciel).
- `.\tools\Creer-Cle.ps1 -Reconstruire` refait les fichiers Windows même s'ils sont déjà dans `cache\`.
- `.\tools\Creer-Cle.ps1 -Dossier .\CLE` prépare le dossier `CLE` avec Windows et la config MCIE déjà dedans. Il suffit ensuite de copier tout son contenu à la racine d'une clé formatée en FAT32.

## Passer un PC client de Windows 10 à Windows 11 sans rien effacer

Dans MCIE-CLE, le bloc « Mise à niveau » crée une clé faite seulement pour cela (16 Go suffisent). Elle convient à tous les clients, Pro ou Famille. Un PC ne démarre pas dessus et elle n'a rien de ce qui efface un disque : Windows est rangé dans le dossier `Windows11`, sans `boot.wim` ni `autounattend.xml`, et les pilotes n'y sont pas puisque le PC garde les siens. Elle a son propre Windows sur le PC du technicien (`cache\windows-niveau-…`), séparé de ceux des clés Pro et Famille.

Les clés Pro et Famille ne contiennent rien de la mise à niveau : elles servent seulement à installer. Lancer `MISE-A-NIVEAU-WIN11.exe`, à la racine de la clé de mise à niveau, depuis la session Windows 10 du client (compte administrateur).

1. Il vérifie le PC (langue, place, secteur, mises à jour en attente, édition présente sur la clé), puis pose les mêmes questions que la clé : Pro, Contrat ou Particulier, GLPI, bureautique, logiciels. Ceux qui sont déjà là sont grisés.
2. Il copie ce qu'il faut sur le PC, demande de retirer la clé, puis lance l'installateur de Microsoft en mise à niveau, sans mise à jour en ligne (`/dynamicupdate disable`). Fichiers, logiciels et réglages sont gardés.
3. À la première ouverture de session sous Windows 11 : écran de progression, réglages MCIE, logiciels cochés, mises à jour et pilotes, puis rapport.

Jamais touchés : le réseau (adresse IP, DNS, lecteurs), les comptes, les logiciels présents, le nom du PC, un fond d'écran ou un écran de verrouillage personnalisé, les programmes par défaut. Le rapport compare le réseau, les lecteurs et les logiciels avant et après. Pendant 10 jours, Windows peut revenir à Windows 10 (Paramètres > Système > Récupération).

Les réglages ajoutés aux clés servent aussi ici : UAC sur « Ne jamais m'avertir », messages de sécurité décochés, veille désactivée, écran de verrouillage, clé Office 2021. Restent ceux du client : fond d'écran et écran de verrouillage personnalisés, programmes par défaut, rangement du bureau, chiffrement du disque, pilotes (graphiques compris, donc la résolution), applications Windows.

L'image Windows de cette clé contient Windows 11 Pro et Famille, car une mise à niveau garde l'édition du PC. Celles des clés Pro et Famille ne contiennent que leur édition. Restent communs aux trois : Office et les logiciels gardés dans `cache\`, et les scripts de réglage. Sources : `tools\miseaniveau\`, `MCIE\Scripts\MiseANiveau.ps1`, et les passages `$surPlace` de `PostInstall.ps1` et `Verify.ps1`.

## Tester dans une machine virtuelle

Double-cliquer sur **`TESTER-VM.bat`** :
- il prépare le dossier `CLE`, en téléchargeant Windows 11 si besoin,
- il installe VirtualBox s'il est absent,
- il crée la VM `MCIE-TEST`, avec un disque virtuel qui remplace la clé USB, puis la démarre.

Il suffit ensuite de répondre aux questions dans la fenêtre de la VM. Le rapport final s'ouvre tout seul dans la VM. Ajouter `-Reconstruire` pour refaire le dossier `CLE` après une mise à jour des scripts.

**Si Hyper-V est actif sur le PC** (VirtualBox est alors trop lent et reste sur un écran noir), double-cliquer plutôt sur **`TESTER-HYPERV.bat`** : même test, dans une VM Hyper-V (génération 2, démarrage sécurisé, TPM). La fenêtre « Connexion à une machine virtuelle » montre l'écran de la VM.

## Avant la première utilisation

- Les réglages secrets sont dans le dépôt GitHub **privé** `DATEEKK/cle-win11-mcie-prive` : `config-prive.ini` (`COMPTE_ADMIN2`, `MDP_ADMIN2`, `LIEN_BITDEFENDER` pour les clés Pro, `LIEN_BITDEFENDER_FAMILLE` pour les clés Famille, `GLPI_SERVEUR`, `WIFI_SSID` et `WIFI_MDP` pour le Wi-Fi de l'atelier des clés Famille, et si besoin `CLE_WINDOWS`, `CLE_OFFICE2021`), `AnyDesk.exe` et `glpi-agent-tag.txt`. CREER-CLE les lit avec un token GitHub, collé une seule fois par PC avec le bouton « Ajouter le token » du logiciel MCIE-CLE (ou demandé par CREER-CLE s'il manque). Token : GitHub > Settings > Developer settings > Fine-grained tokens, limité à ce dépôt, permission *Contents : Read-only*. Un token par personne : le supprimer sur GitHub coupe son accès.
- AnyDesk : sans `AnyDesk.exe` dans le dépôt privé, CREER-CLE prend un fichier `AnyDesk*.exe` trouvé dans Téléchargements, sur le Bureau ou dans Documents, sinon la version officielle du site.
- GLPI : `glpi-agent-tag.txt` contient une entreprise par ligne, `TAG;Nom affiché` (ou `TAG` seul). Les lignes « Non utilisé » et les doublons sont ignorés. Pour ajouter une entreprise, modifier ce fichier dans le dépôt privé : les clés créées ensuite l'auront. La liste reste sur la clé et n'est jamais copiée sur les PC. L'agent officiel (version fixe, empreinte vérifiée, dans `Creer-Cle.ps1`) est téléchargé par CREER-CLE. Sans la liste ou sans `GLPI_SERVEUR`, la case GLPI est remplacée par un message.
- Pour ajouter un logiciel, l'ajouter à `apps.txt` (type `fichier`) avec son option d'installation silencieuse, et soit son adresse de téléchargement (colonne Source), soit son installeur déposé dans `MCIE\Installeurs`. Si l'installeur manque sur la clé, l'identifiant winget de la dernière colonne sert de secours.
- Renseigner, si besoin, `CLE_WINDOWS` et `CLE_OFFICE2021` dans `MCIE\config.ini`. Les PC professionnels ont en général leur licence Windows Pro dans le BIOS : l'activation se fait alors toute seule.
- **Tester d'abord dans une machine virtuelle** (Hyper-V : génération 2, TPM activé, au moins 64 Go de disque), puis sur un PC de test.

## Limites connues

- CREER-CLE a besoin d'Internet : il télécharge Windows, les applications, Office (plusieurs Go, gardés en cache) et les pilotes du fichier `MCIE\pilotes.txt`. Les pilotes (sauf stockage) restent dans l'archive `.cab` de Microsoft sur la clé, un seul fichier par pilote au lieu de milliers : ils sont décompressés sur le disque du PC. Ceux de NVIDIA et d'AMD sont remis dans une archive `.wim`. Une étape qui n'avance plus depuis 2 minutes est arrêtée : la création ne reste jamais bloquée. Cartes graphiques NVIDIA et AMD : trois pilotes généralistes officiels, pris sur nvidia.com et amd.com, signature vérifiée : un NVIDIA (GTX 750 à RTX 50) et deux AMD (RX 5000 à 9000 et Ryzen récents ; Vega, RX 400-500 et Ryzen 2000-5000). Celui de NVIDIA reste à la version 581.80, la dernière à prendre toutes ces cartes : Windows Update le met à jour ensuite sur les PC. Les pilotes sont téléchargés et préparés plusieurs à la fois, et un même pilote Intel sert à toutes les puces qu'il prend en charge. Un pilote que le PC n'arrive pas à préparer n'est pas retenté pendant un mois, sauf avec « Fichiers du PC ». Il faut Windows 11 à jour (son `tar` ouvre ces fichiers), ou 7-Zip ou WinRAR, sur le PC qui crée la clé. Office (environ 3,3 Go) n'est pas retéléchargé non plus : les PC le mettent à jour eux-mêmes une fois au bureau. Pour forcer : `CREER-CLE.bat -OfficeNeuf`.
- **Windows 11 Famille** : `CREER-CLE.bat -Edition Famille`, ou le choix « Famille » dans le logiciel MCIE-CLE. Même installation, mais sans le compte de secours MCIE07, sans l'outil Aide MCIE et sans la clé Pro de l'entreprise ; l'activation se fait avec la licence du BIOS.
- Le PC n'a pas besoin d'Internet pendant l'installation. L'activation, les mises à jour, Bitdefender et le code AnyDesk se font ensuite, une fois sur le bureau, avec un câble Ethernet (ou le Wi-Fi de l'atelier avec une clé Famille).
- La session de l'utilisateur n'a pas de mot de passe : il peut en mettre un ensuite dans Paramètres > Comptes. Le mot de passe de la session MCIE07 est en clair sur la clé ; il est effacé du PC à la fin de l'installation.
- PC compatibles : tous les PC Intel et AMD 64 bits, récents (UEFI) ou anciens (BIOS), y compris les petits portables et mini PC dont le disque est une mémoire eMMC. Windows voit cette mémoire comme une carte SD : elle est proposée seulement s'il n'y a pas d'autre disque interne, et le technicien doit la choisir lui-même. Les PC à processeur ARM (Snapdragon) ne sont pas pris en charge.
- Si un PC très récent refuse de démarrer sur la clé avec un message « Secure Boot » (nouveau certificat Microsoft de 2023), recréer la clé en cochant « Démarrage pour PC très récent » dans MCIE-CLE. À défaut, désactiver Secure Boot dans le BIOS le temps de l'installation, puis le réactiver. Ne pas laisser cette case cochée pour les autres PC : les plus anciens ne connaissent que le certificat de 2011.
- Un installeur bloqué n'arrête plus tout : au bout de 20 à 30 minutes (90 pour Office), l'installation continue et le rapport le signale. Si l'horloge du PC est fausse (pile du BIOS vide), elle est remise à l'heure dès qu'Internet est branché.
- WinRAR est un logiciel payant pour une utilisation en entreprise.

## Mises à jour de l'Aide MCIE

- Sur chaque PC client, une tâche planifiée lit `MCIE/Aide/maj.txt` sur ce dépôt, à l'ouverture de session puis toutes les 4 heures. Une version plus récente est téléchargée et installée sans fenêtre ni question, en gardant le choix Pro ou Contrat. Si l'outil est ouvert, il reste ouvert : la nouvelle version sert à la prochaine ouverture. Le détail est dans `C:\Program Files\MCIE Aide\maj.log`.
- Un PC n'accepte qu'une version **signée** avec la clé privée de MCIE et plus récente que la sienne. Cette clé (`cle-signature-aide.pem`) n'est jamais dans ce dépôt, ni dans le dépôt privé que les techniciens lisent avec leur token : la garder dans un coffre-fort de mots de passe. Sans elle, plus aucune mise à jour automatique n'est possible.
- Pour envoyer une version aux clients : changer la version dans `tools/aide/Programme.cs`, `construire.sh`, commit et push, puis `tools/app/publier-aide.sh cle-signature-aide.pem`, commit et push de `maj.txt`. Tant que `maj.txt` n'a pas changé, les clients ne reçoivent rien.
- Les PC qui ont une version 1.2 ou plus ancienne doivent recevoir une fois `MCIE-Aide-Setup.exe` à la main.

## Bitdefender

Les deux logiciels (`MCIE-CLE.exe`, `MCIE-Aide.exe`) ne sont ni compressés ni masqués, portent le nom de l'entreprise et ne font rien en arrière-plan, à deux exceptions près. L'icône de l'Aide MCIE à côté de l'heure (`MCIE-Aide.exe /barre`, lancée par la clé de registre `Run`) attend seulement un clic, sans accès au réseau. La tâche planifiée `MCIE\Mise a jour Aide MCIE`, visible dans le Planificateur de tâches, vérifie toutes les 4 heures s'il y a une nouvelle version, puis s'arrête. Pour trouver l'adresse mail, l'Aide MCIE lit seulement le nom du compte dans les réglages d'Outlook ou de Thunderbird et le titre des fenêtres de Chrome : ni mot de passe, ni mail, ni profil Chrome. Ils ne sont pas signés : un antivirus peut donc encore se méfier d'un programme peu connu. Pour l'éviter :
- dans GravityZone, ajouter une exclusion de dossier pour `C:\Program Files\MCIE Aide` (PC clients, mises à jour comprises) et `%LOCALAPPDATA%\Programs\MCIE-CLE` (PC des techniciens),
- ou signer les `.exe` avec un certificat de signature de code au nom de l'entreprise.

# Clés Pro et Famille : fonctionnement

Retour au [sommaire](../README.md)

## Ce que fait la clé

1. **Au démarrage** : on choisit la clé dans le menu de démarrage, on appuie sur une touche, puis une page plein écran demande :
   - le client, sur les clés Pro seulement : on cherche son entreprise, avec **CONTRAT** ou **SANS CONTRAT** à côté de chaque nom, et la clé coche « Contrat » ou « Pro, sans contrat » toute seule. Pour un client sous contrat, l'agent GLPI s'installe dans cette entreprise. Un client absent de la liste se coche à la main,
   - le nom d'utilisateur (la session est créée sans mot de passe),
   - le nom NetBIOS du PC (15 caractères maximum),
   - la création de la session admin de secours MCIE07 (cochée au départ), si la clé a son mot de passe,
   - la case **PowerShell à la fin** (cochée au départ) : une fenêtre vide s'ouvre quand tout est installé, pour taper une commande,
   - la bureautique (Microsoft 365, Office 2021, LibreOffice ou aucune),
   - les applications à installer (toutes cochées au départ, sauf Bitdefender),
   - le disque à effacer, seulement si le PC a plusieurs disques internes, ou si son seul disque est une mémoire eMMC,
   - facultatif, bouton « Ignorer », avec Office 2021 : sa clé, si `CLE_OFFICE2021` n'est pas déjà renseignée. Le compte Microsoft 365 du client se connecte à la main, au premier lancement de Word,

   Un récapitulatif demande confirmation avant d'effacer le disque, puis la même page montre l'avancement de l'installation de Windows (pourcentage, barre, étapes). La touche **F8** affiche à la place les questions en mode texte ; c'est aussi ce qui s'affiche tout seul si la page ne peut pas s'ouvrir sur un PC.
2. **Installation de Windows** sans aucun clic et **sans Internet** : le disque interne est effacé (la clé et les disques USB ne sont jamais proposés), en UEFI ou en BIOS selon le PC, les pilotes de la clé sont ajoutés (stockage Intel RST/VMD et AMD RAID, carte graphique Intel / AMD / NVIDIA, Wi-Fi, Ethernet, pavé tactile, processeur de sécurité et audio AMD, composants Intel, chipset Intel et AMD ; seulement ceux qui correspondent au PC), Windows est installé en français (clavier AZERTY, fuseau de Paris), sans compte Microsoft, et les écrans d'accueil sont sautés.
3. **Première ouverture de session** (automatique) :
   - le fond d'écran LOGO MCIE 07 est appliqué en mode centré, ainsi que sur l'écran de verrouillage,
   - les couleurs sont réglées en « Personnalisé » : Windows en sombre (barre des tâches, menu Démarrer), applications en clair,
   - le menu Démarrer ne s'ouvre plus tout seul à l'arrivée sur le bureau,
   - les effets visuels sont réglés en mode personnalisé comme sur les captures, et l'assistance à distance est désactivée,
   - la protection du système est activée sur C: (10 % maximum),
   - le chiffrement automatique du disque (BitLocker) est désactivé : le disque reste lisible sur un autre PC en cas de panne, mais aussi en cas de vol,
   - les applications choisies (Chrome, VLC, WinRAR, Adobe Reader) et AnyDesk sont installés depuis la clé, avec les installeurs du dossier `MCIE\Installeurs` : pas besoin d'Internet pour eux. Adobe Reader devient le lecteur PDF par défaut et Chrome devient le navigateur par défaut (barre de favoris toujours visible). À la fin, le premier lancement de Chrome est fait automatiquement : pas de connexion, Google comme moteur de recherche (le client peut en changer), AdBlock installé et visible en haut (le client peut le mettre en pause, pas le retirer),
   - sur les clés Pro, l'outil **Aide MCIE** est installé, avec son icône en haut à droite du bureau, dans la barre des tâches et à côté de l'heure (un clic l'ouvre, un clic droit propose le ticket ou le guide). Il s'ouvre sur deux grandes cases, **Support ticket** et **Guide d'aide rapide**, et sur la fiche de contact MCIE. Le guide explique 7 pannes courantes en images, étape par étape, sans rien modifier sur le PC. Pour un ticket, le client remplit un court formulaire et un mail prêt à envoyer s'ouvre dans sa messagerie (objet `Téléphone / NOM / CATÉGORIE`, une petite question facultative selon la catégorie, puis les informations techniques : nom NetBIOS, adresse IP, code AnyDesk, session), adressé à `MAIL_CONTRAT` ou `MAIL_PRO` selon le type de client. C'est un vrai logiciel, présent dans « Applications installées » et désinstallable de là. Il cherche tout seul l'adresse mail du client (compte réglé dans Outlook ou Thunderbird ; pour Gmail et Outlook Web, une vérification dans Chrome, retenue ensuite), l'affiche, et confirme à la fin que la demande est envoyée. Il se met à jour tout seul (voir « Mises à jour de l'Aide MCIE »),
   - Office ou LibreOffice est installé depuis la clé (sans Access), avec l'Office Deployment Tool de Microsoft. Pendant ce temps, s'il y a Internet, le bureau et Chrome sont réglés et les mises à jour de Windows s'installent,
   - le contrôle de compte d'utilisateur (UAC) est sur « Ne jamais m'avertir » et tous les messages du Centre de sécurité et de maintenance sont décochés,
   - le réseau, coupé pendant l'installation de Windows, est rallumé : toutes les mises à jour Windows et tous les pilotes, facultatifs compris, sont installés, avec les redémarrages nécessaires, jusqu'à ce qu'une recherche ne trouve plus rien. Une dernière recherche est faite juste avant le rapport. Un matériel resté sans pilote est ensuite cherché dans le catalogue de Microsoft avec l'identifiant de sa puce, quelle que soit la marque du PC. Avec une clé Famille, un PC qui a le Wi-Fi se connecte tout seul à celui de l'atelier si aucun câble n'est branché ; ce Wi-Fi est effacé du PC à la fin,
   - si Bitdefender a été coché au début, il est installé avec le lien GravityZone de l'entreprise (un lien pour les clés Pro, un autre pour les clés Famille),
   - pour une entreprise sous contrat choisie dans la liste, l'agent GLPI est installé avec son TAG : le PC arrive dans la bonne entité de GLPI,
   - la veille, la veille prolongée et l'extinction de l'écran sont désactivées, sur secteur et sur batterie (fermer le capot garde le réglage de Windows),
   - si la case est restée cochée, une fenêtre PowerShell administrateur vide s'ouvre à la fin : quand elle est fermée, l'installation se termine et le rapport s'ouvre,
   - un point de restauration est créé et les autres icônes du bureau sont rangées en bas à gauche, la Corbeille tout en bas ; LibreOffice Writer, Calc et Impress prennent la place de Word, Excel et PowerPoint, et l'icône blanche LibreOffice celle d'Outlook ;
   - les options de performances de Windows sont remises à la fin (toutes les clés) ;
   - sur les clés Famille : icônes du bureau par colonnes (dossiers ; Acrobat, Chrome, Outlook, VLC ; Word, Excel, PowerPoint ; AnyDesk), AnyDesk et Sécurité Windows toujours visibles à côté de l'heure, et « Démarrage et récupération » sans liste au démarrage, sans redémarrage automatique après un écran bleu et sans fichier de vidage.
4. **Vérification** : un rapport HTML est créé dans `C:\`, dans `C:\MCIE\Logs` et dans le dossier `Rapports` de la clé (gardé quand la clé est recréée). Il liste chaque contrôle avec un état OK, ATTENTION ou ERREUR, donne la ligne `Nom NetBIOS : Code AnyDesk`, et la durée de chaque étape de l'installation. Si les mises à jour n'ont pas pu être vérifiées (pas d'Internet par exemple), il est marqué PROVISOIRE. Quand le PC a l'agent GLPI, le rapport apparaît aussi sur sa fiche dans GLPI (plugin MCIE), quelques minutes après la fin ; sans Internet, il part une fois le PC redémarré et connecté.

> ⚠️ La clé efface le disque interne de **n'importe quel PC** qui démarre dessus. Ne pas la laisser traîner.

## Créer ou mettre à jour la clé

1. Brancher une clé USB de 32 Go (16 Go au minimum : des pilotes graphiques sont alors laissés de côté). Le PC doit avoir environ 20 Go libres la première fois.
2. Dans le logiciel **MCIE-CLE**, cliquer sur « Créer la clé » (Pro, Famille ou Mise à niveau), choisir la clé USB, puis accepter la demande d'administrateur de Windows. Si la clé contient déjà cette sorte d'installation, le logiciel le dit et propose deux boutons :
   - **Mettre à jour** : la clé est comparée avec les fichiers du PC, et seul ce qui a changé est réécrit (elle est quand même refaite si elle est abîmée ou trop différente),
   - **Refaire la clé** : elle est formatée, puis tout est recopié.

   Dans les deux cas, le dossier `Rapports` est gardé et les autres fichiers ajoutés sur la clé sont effacés.
3. Le script fait tout seul, comme l'outil de création de média de Microsoft :
   - il récupère la dernière configuration avec `git pull`,
   - il télécharge la dernière version de Windows 11 en français depuis les serveurs de Microsoft et vérifie son empreinte (le fichier est gardé dans `cache\`). La version ne dépasse pas 26H2 tant que la suivante n'a pas été essayée : voir [Contrôles automatiques](controles.md),
   - il ne garde que l'édition Pro et ajoute `autounattend.xml` et le dossier `MCIE`,
   - il télécharge la dernière version de Chrome, VLC, WinRAR, Adobe Reader et LibreOffice chez leurs éditeurs (signature vérifiée) et les met sur la clé,
   - sauf pour une simple mise à jour de la clé, il efface la clé choisie (après confirmation), la formate en FAT32 sur toute sa capacité (`tools\Fat32.cs` au-delà de 32 Go, que Windows refuse) et copie tout dessus.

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
- `.\tools\Creer-Cle.ps1 -FormaterCle` refait entièrement une clé MCIE au lieu de la mettre à jour (bouton « Refaire la clé » du logiciel).
- `.\tools\Creer-Cle.ps1 -Demarrage2023` crée une clé dont le démarrage est signé avec le certificat Secure Boot de 2023 (case « Démarrage pour PC très récent » du logiciel).
- `.\tools\Creer-Cle.ps1 -MiseANiveau` crée une clé réservée aux mises à niveau de Windows 10 (bloc « Mise à niveau » du logiciel).
- `.\tools\Creer-Cle.ps1 -Reconstruire` refait les fichiers Windows même s'ils sont déjà dans `cache\`.
- `.\tools\Creer-Cle.ps1 -Dossier .\CLE` prépare le dossier `CLE` avec Windows et la config MCIE déjà dedans. Il suffit ensuite de copier tout son contenu à la racine d'une clé formatée en FAT32.

## Réglages et fichiers privés

- Les réglages secrets sont dans le dépôt GitHub **privé** `DATEEKK/cle-win11-mcie-prive` : `config-prive.ini` (`COMPTE_ADMIN2`, `MDP_ADMIN2`, `LIEN_BITDEFENDER` pour les clés Pro, `LIEN_BITDEFENDER_FAMILLE` pour les clés Famille, `GLPI_SERVEUR`, `WIFI_SSID` et `WIFI_MDP` pour le Wi-Fi de l'atelier des clés Famille, et si besoin `CLE_WINDOWS`, `CLE_OFFICE2021`), `AnyDesk.exe` et `glpi-agent-tag.txt`. CREER-CLE les lit avec un token GitHub, collé une seule fois par PC avec le bouton « Ajouter le token » du logiciel MCIE-CLE (ou demandé par CREER-CLE s'il manque). Token : GitHub > Settings > Developer settings > Fine-grained tokens, limité à ce dépôt, permission *Contents : Read-only*. Un token par personne : le supprimer sur GitHub coupe son accès. Un token a une date de fin : le logiciel prévient 30 jours avant. Après une lecture réussie, les réglages sont gardés sur le PC, chiffrés pour la session Windows : si GitHub ne répond pas, ou si le token est arrivé à sa date de fin, la création continue avec eux et le signale. Un token supprimé avant sa date les efface.
- AnyDesk : sans `AnyDesk.exe` dans le dépôt privé, CREER-CLE prend un fichier `AnyDesk*.exe` trouvé dans Téléchargements, sur le Bureau ou dans Documents, sinon la version officielle du site.
- GLPI : `glpi-agent-tag.txt` contient une entreprise par ligne, `TAG;Nom affiché` (ou `TAG` seul), avec `; SANS CONTRAT` à la fin pour une entreprise sans contrat : sans cette mention, elle est sous contrat. Le plugin MCIE de GLPI tient cette liste à jour. Les lignes « Non utilisé » et les doublons sont ignorés. Pour ajouter une entreprise, modifier ce fichier dans le dépôt privé : les clés créées ensuite l'auront. La liste reste sur la clé et n'est jamais copiée sur les PC. L'agent officiel (version fixe, empreinte vérifiée, dans `Creer-Cle.ps1`) est téléchargé par CREER-CLE. Sans la liste ou sans `GLPI_SERVEUR`, l'écran demande seulement Pro ou Contrat, et GLPI ne s'installe pas.
- Pour ajouter un logiciel, l'ajouter à `apps.txt` (type `fichier`) avec son option d'installation silencieuse, et soit son adresse de téléchargement (colonne Source), soit son installeur déposé dans `MCIE\Installeurs`. Si l'installeur manque sur la clé, l'identifiant winget de la dernière colonne sert de secours.
- Renseigner, si besoin, `CLE_WINDOWS` et `CLE_OFFICE2021` dans `MCIE\config.ini`. Les PC professionnels ont en général leur licence Windows Pro dans le BIOS : l'activation se fait alors toute seule.
- **Tester d'abord dans une machine virtuelle** (Hyper-V : génération 2, TPM activé, au moins 64 Go de disque), puis sur un PC de test.

## Limites connues

- CREER-CLE a besoin d'Internet : il télécharge Windows, les applications, Office (plusieurs Go, gardés en cache) et les pilotes du fichier `MCIE\pilotes.txt`. Les pilotes (sauf stockage) restent dans l'archive `.cab` de Microsoft sur la clé, un seul fichier par pilote au lieu de milliers : ils sont décompressés sur le disque du PC. Ceux de NVIDIA et d'AMD sont remis dans une archive `.wim`. Une étape qui n'avance plus depuis 2 minutes est arrêtée : la création ne reste jamais bloquée. Cartes graphiques NVIDIA et AMD : trois pilotes généralistes officiels, pris sur nvidia.com et amd.com, signature vérifiée : un NVIDIA (GTX 750 à RTX 50) et deux AMD (RX 5000 à 9000 et Ryzen récents ; Vega, RX 400-500 et Ryzen 2000-5000). Celui de NVIDIA reste à la version 581.80, la dernière à prendre toutes ces cartes : Windows Update le met à jour ensuite sur les PC. Les pilotes sont téléchargés et préparés plusieurs à la fois, et un même pilote Intel sert à toutes les puces qu'il prend en charge. Aucun pilote de la clé ne sert qu'aux PC Intel d'avant la 8e génération : Windows Update s'en occupe. Un pilote que le PC n'arrive pas à préparer n'est pas retenté pendant un mois, sauf avec « Fichiers du PC ». Il faut Windows 11 à jour (son `tar` ouvre ces fichiers), ou 7-Zip ou WinRAR, sur le PC qui crée la clé. Office (environ 3,3 Go) n'est pas retéléchargé non plus : les PC le mettent à jour eux-mêmes une fois au bureau. Pour forcer : `CREER-CLE.bat -OfficeNeuf`.
- **Windows 11 Famille** : `CREER-CLE.bat -Edition Famille`, ou le choix « Famille » dans le logiciel MCIE-CLE. Même installation, mais sans le compte de secours MCIE07, sans l'outil Aide MCIE et sans la clé Pro de l'entreprise ; l'activation se fait avec la licence du BIOS.
- Le PC n'a pas besoin d'Internet pendant l'installation. L'activation, les mises à jour, Bitdefender et le code AnyDesk se font ensuite, une fois sur le bureau, avec un câble Ethernet (ou le Wi-Fi de l'atelier avec une clé Famille).
- La session de l'utilisateur n'a pas de mot de passe : il peut en mettre un ensuite dans Paramètres > Comptes. Le mot de passe de la session MCIE07 est en clair sur la clé ; il est effacé du PC à la fin de l'installation.
- PC compatibles : tous les PC Intel et AMD 64 bits, récents (UEFI) ou anciens (BIOS), y compris les petits portables et mini PC dont le disque est une mémoire eMMC. Windows voit cette mémoire comme une carte SD : elle est proposée seulement s'il n'y a pas d'autre disque interne, et le technicien doit la choisir lui-même. Les PC à processeur ARM (Snapdragon) ne sont pas pris en charge.
- Si un PC très récent refuse de démarrer sur la clé avec un message « Secure Boot » (nouveau certificat Microsoft de 2023), recréer la clé en cochant « Démarrage pour PC très récent » dans MCIE-CLE. À défaut, désactiver Secure Boot dans le BIOS le temps de l'installation, puis le réactiver. Ne pas laisser cette case cochée pour les autres PC : les plus anciens ne connaissent que le certificat de 2011.
- Un installeur bloqué n'arrête plus tout : au bout de 20 à 30 minutes (90 pour Office), l'installation continue et le rapport le signale. Si l'horloge du PC est fausse (pile du BIOS vide), elle est remise à l'heure dès qu'Internet est branché.
- WinRAR est un logiciel payant pour une utilisation en entreprise.

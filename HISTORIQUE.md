# Historique des changements majeurs

Le logiciel MCIE-CLE lit ce fichier : la petite horloge en haut de chaque carte (Pro, Famille, Mise à niveau) affiche sa partie.
Une partie par sorte de clé (`##`), une date (`###`), puis une ligne par changement (`-`), le plus récent en premier.

## Pro

### 31 décembre 2026
- Tests du son et de la caméra : la page s'affiche vraiment et attend le technicien (elle se fermait seule, cachée, et les tests étaient notés « passés »)
- Icônes du bureau : Ce PC et la Corbeille reviennent dans le carré en bas à gauche (elles restaient en haut à gauche)
- Mises à jour : l'outil de suppression de logiciels malveillants (KB890830) s'installe à part, en arrière-plan, et ne bloque plus la barre à 70 %. Un chrono montre depuis combien de temps une mise à jour est en cours

### 30 décembre 2026
- Fin d'installation : un son et le message « Le PC est prêt pour vous » préviennent le technicien, puis toutes ses actions s'enchaînent : tests, Microsoft 365, PowerShell, transfert
- Nouvelle page de tests : haut-parleurs, casque et caméra, validés par le technicien (bouton « Passer les tests »). Le résultat est dans le rapport
- Si Windows attend encore un redémarrage, le PC redémarre seul avant le rapport : plus aucune mise à jour en attente à la fin
- Rapport : UUID du PC (lu dans le BIOS)
- Compatibilité AMD et Intel : RAID Intel RST et AMD expliqués, eMMC, 49 cartes Wi-Fi et réseau de plus, clé de licence du BIOS posée quand Windows n'est pas activé
- Icônes du bureau : une seule icône par logiciel ou dossier, même si « Microsoft Excel » ou « Ce PC - Raccourci » existait déjà, et les colonnes restent en place
- Point de restauration : 10 minutes au plus, puis l'installation continue et le rapport le signale
- Defender : sa mise à jour se fait à part, en arrière-plan, et ne bloque plus l'installation
- Plus aucune attente sans fin : disques RAID, services, licences, réseau, Windows Update bloqué et code AnyDesk ont tous une limite
- Durées du rapport justes même quand Windows se remet à l'heure au retour du réseau (« Applications 1 h 00 min » sur un vrai PC)
- Installation des logiciels : plus d'attente de 20 minutes quand un installeur laisse un programme ouvert
- Microsoft 365 : à la fin, Word s'ouvre pour que le technicien ou le client se connecte lui-même à son compte, puis l'installation reprend toute seule (bouton « Passer »). Le rapport dit si le compte est connecté
- Rapport Office plus précis : clé Office 2021 refusée (faute de frappe, ou clé d'une autre édition), compte Microsoft 365 connecté mais sans licence, compte Windows devenu compte Microsoft pendant la connexion
- Office 2021 sans Internet : la clé donnée au début n'est plus perdue, elle est entrée dans Office avant la fin (activée si Internet est revenu)
- Fin de la copie : le PC attend que la clé soit retirée (20 secondes au plus) avant de redémarrer. Retirée pendant le redémarrage, elle pouvait provoquer l'erreur 0xc000000f
- Création : la présence de tous les fichiers de démarrage est contrôlée avant de toucher à la clé
- Création : un disque USB qui porte Windows ou MCIE-CLE n'est jamais proposé ni effacé, et une clé sans lettre garde son dossier Rapports
- Écran rouge « Aucun disque interne trouvé » : il dit quoi vérifier (mode RAID/VMD du BIOS, emplacement M.2 qui n'accepte que le SATA, disque mal enfoncé), dit quand le PC a un contrôleur Intel en mode RAID et note les détails sur la clé, dans Rapports

### 27 décembre 2026
- Mises à jour de Windows : chacune s'installe dès qu'elle est téléchargée, pendant qu'Office s'installe
- Rapport de fin prêt plus vite : dernière recherche de mises à jour en arrière-plan, et contrôle de l'activation immédiat
- Transfert de données : case « Transfert » au début, l'outil s'ouvre à la fin pour récupérer l'ancien disque du client (dossiers, Outlook, Chrome, Firefox), et son résultat est dans le rapport et dans GLPI
- MCIE-TRANSFERT.exe à la racine de la clé : le même transfert, à lancer à la main sur n'importe quel PC
- Client sans contrat : le nom du PC, le code AnyDesk et le rapport de fin arrivent dans GLPI, sans installer d'agent sur le PC
- Entreprise absente de la liste : la vérifier dans GLPI est obligatoire, et le bouton « Rafraîchir » relit la liste par Internet
- Entreprise pas encore notée sans contrat dans GLPI : le technicien peut cocher « Pro, sans contrat » à la main
- Agent GLPI 1.22 pour les clients sous contrat : correctif de sécurité de l'éditeur
- Aide MCIE mis de côté pour l'instant : la clé ne l'installe plus, les PC qui l'ont déjà le gardent
- Icônes du bureau rangées en colonnes et « Démarrage et récupération » réglé, comme sur les clés Famille

### 26 décembre 2026
- L'entreprise se cherche en premier : CONTRAT ou SANS CONTRAT est écrit à côté de chaque nom, et la bonne case se coche toute seule
- GLPI s'installe tout seul dans l'entreprise choisie, seulement si elle est sous contrat
- Le récapitulatif avant d'effacer le disque commence par le client et son contrat
- Le rapport de fin arrive aussi sur la fiche du PC dans GLPI, quand il a l'agent GLPI

### 23 décembre 2026
- Clé déjà faite : le logiciel la reconnaît et demande s'il faut la mettre à jour ou la refaire
- Au départ, Bitdefender est décoché et « PowerShell à la fin » est coché
- Contrôle automatique chaque semaine de tout ce que la clé télécharge ; le résultat s'affiche dans la carte Configuration
- Un site ou un pilote qui change ne bloque plus la création : la dernière adresse qui marchait est utilisée
- Une future version de Windows (27H2) attend d'avoir été essayée : ni sur la clé, ni pendant l'installation
- Token GitHub : prévenu 30 jours avant sa fin, et la création continue si GitHub ne répond pas
- Clés de licence de Windows et d'Office posées même sans VBScript, que Microsoft retire
- Catalogue de Microsoft surchargé : les pilotes sans réponse sont redemandés, au lieu de manquer sur la clé
- Port Ethernet Realtek : pilote de 2026, au lieu d'un pilote de 2024 ou absent certains jours
- Partition de récupération plus grande : Windows peut mettre à jour son outil de dépannage, sans mise à jour en échec
- Écran de démarrage de la clé : l'écriture n'est plus penchée
- Plus aucune mise à jour ni pilote Intel ou AMD en attente à la fin : dernière recherche juste avant le rapport
- Pilotes chipset Intel et AMD sur la clé, chaque PC reçoit les siens ; plus de pilote réservé aux Intel d'avant la 8e génération
- Installation plus courte : mises à jour et réglages faits pendant qu'Office s'installe
- Première création bien plus rapide ; ensuite, seuls les fichiers changés sont réécrits sur la clé
- Applications en mode clair, barre des tâches toujours sombre
- Agent GLPI installé même si le PC redémarre pendant les mises à jour
- Installation essayée en entier sur un vrai Windows, de la création de la clé au rapport
- « Sécurité et maintenance » : les cases sont vraiment décochées, et vérifiées
- Chrome : Google est choisi tout seul sur la page des moteurs de recherche
- Office 365 n'ajoute plus le nouvel Outlook à côté de l'Outlook habituel
- PC qui redémarre sur la clé au lieu du disque : il attend le retrait de la clé, il ne repose plus les questions
- Le rapport montre en premier ce qu'il faut regarder, et signale chaque étape qui n'a pas abouti
- Office n'est plus jamais arrêté trop tôt, et son installation est refaite toute seule si elle échoue

### 22 décembre 2026
- Vérification complète : une installation coupée (panne de courant, redémarrage) reprend toute seule là où elle en était
- Démarrage sur la clé : la clé et les disques lents à répondre sont attendus et recherchés à nouveau, au lieu d'un écran d'erreur
- Fichiers de démarrage relus sur la clé après la copie, et refaits s'ils sont abîmés
- Pilotes AMD, Intel et NVIDIA pour toutes les marques, dont le « Contrôleur de codage/décodage PCI » ; ceux qui manquent encore sont cherchés tout seuls
- Création plus rapide : simple copie des fichiers déjà sur ce PC, clé formatée sur toute sa capacité
- Agent GLPI pour les clients sous contrat, avec le choix de l'entreprise
- Google par défaut dans Chrome, AdBlock visible, Adobe Reader pour les PDF, plus de messages de sécurité inutiles
- Rapport final dans C:\, et dossier Rapports de la clé toujours gardé

### 21 décembre 2026
- Nouvel écran de questions au démarrage sur la clé, avec l'avancement de l'installation
- Choix Pro ou Contrat, outil Aide MCIE installé sur le PC du client
- Bitdefender, AnyDesk, Adobe Reader et LibreOffice au choix
- Session de secours MCIE au choix, cochée au départ

### 18 décembre 2026
- Toutes les mises à jour de Windows et les pilotes sont installés avant le rapport, sur un écran d'avancement
- Le PC redémarre sur Windows et plus sur la clé

### 16 décembre 2026
- Installation sans Internet jusqu'au bureau, Office copié depuis la clé
- Compatible avec les PC UEFI et les anciens PC BIOS

### 10 octobre 2026
- Première version de la clé Windows 11 Pro MCIE

## Famille

### 31 décembre 2026
- Tests du son et de la caméra : la page s'affiche vraiment et attend le technicien (elle se fermait seule, cachée, et les tests étaient notés « passés »)
- Icônes du bureau : Ce PC et la Corbeille reviennent dans le carré en bas à gauche (elles restaient en haut à gauche)
- Mises à jour : l'outil de suppression de logiciels malveillants (KB890830) s'installe à part, en arrière-plan, et ne bloque plus la barre à 70 %. Un chrono montre depuis combien de temps une mise à jour est en cours

### 30 décembre 2026
- Fin d'installation : un son et le message « Le PC est prêt pour vous » préviennent le technicien, puis toutes ses actions s'enchaînent : tests, Microsoft 365, PowerShell, transfert
- Nouvelle page de tests : haut-parleurs, casque et caméra, validés par le technicien (bouton « Passer les tests »). Le résultat est dans le rapport
- Si Windows attend encore un redémarrage, le PC redémarre seul avant le rapport : plus aucune mise à jour en attente à la fin
- Rapport : UUID du PC (lu dans le BIOS)
- Compatibilité AMD et Intel : RAID Intel RST et AMD expliqués, eMMC, 49 cartes Wi-Fi et réseau de plus, clé de licence du BIOS posée quand Windows n'est pas activé
- Icônes du bureau : une seule icône par logiciel ou dossier, même si « Microsoft Excel » ou « Ce PC - Raccourci » existait déjà, et les colonnes restent en place
- Point de restauration : 10 minutes au plus, puis l'installation continue et le rapport le signale
- Defender : sa mise à jour se fait à part, en arrière-plan, et ne bloque plus l'installation
- Plus aucune attente sans fin : disques RAID, services, licences, réseau, Windows Update bloqué et code AnyDesk ont tous une limite
- Durées du rapport justes même quand Windows se remet à l'heure au retour du réseau (« Applications 1 h 00 min » sur un vrai PC)
- Installation des logiciels : plus d'attente de 20 minutes quand un installeur laisse un programme ouvert
- Microsoft 365 : à la fin, Word s'ouvre pour que le technicien ou le client se connecte lui-même à son compte, puis l'installation reprend toute seule (bouton « Passer »). Le rapport dit si le compte est connecté
- Rapport Office plus précis : clé Office 2021 refusée (faute de frappe, ou clé d'une autre édition), compte Microsoft 365 connecté mais sans licence, compte Windows devenu compte Microsoft pendant la connexion
- Office 2021 sans Internet : la clé donnée au début n'est plus perdue, elle est entrée dans Office avant la fin (activée si Internet est revenu)
- Fin de la copie : le PC attend que la clé soit retirée (20 secondes au plus) avant de redémarrer. Retirée pendant le redémarrage, elle pouvait provoquer l'erreur 0xc000000f
- Création : la présence de tous les fichiers de démarrage est contrôlée avant de toucher à la clé
- Création : un disque USB qui porte Windows ou MCIE-CLE n'est jamais proposé ni effacé, et une clé sans lettre garde son dossier Rapports
- Écran rouge « Aucun disque interne trouvé » : il dit quoi vérifier (mode RAID/VMD du BIOS, emplacement M.2 qui n'accepte que le SATA, disque mal enfoncé), dit quand le PC a un contrôleur Intel en mode RAID et note les détails sur la clé, dans Rapports

### 27 décembre 2026
- Mises à jour de Windows : chacune s'installe dès qu'elle est téléchargée, pendant qu'Office ou LibreOffice s'installe
- Rapport de fin prêt plus vite : dernière recherche de mises à jour en arrière-plan, et contrôle de l'activation immédiat
- Transfert de données : case « Transfert » au début, l'outil s'ouvre à la fin pour récupérer l'ancien disque du client (dossiers, Outlook, Chrome, Firefox)
- MCIE-TRANSFERT.exe à la racine de la clé : le même transfert, à lancer à la main sur n'importe quel PC

### 23 décembre 2026
- Le Wi-Fi de l'atelier est effacé du PC même après une coupure de courant à la toute fin de l'installation
- Clé déjà faite : le logiciel la reconnaît et demande s'il faut la mettre à jour ou la refaire
- Au départ, Bitdefender est décoché et « PowerShell à la fin » est coché
- Contrôle automatique chaque semaine de tout ce que la clé télécharge ; le résultat s'affiche dans la carte Configuration
- Un site ou un pilote qui change ne bloque plus la création : la dernière adresse qui marchait est utilisée
- Une future version de Windows (27H2) attend d'avoir été essayée : ni sur la clé, ni pendant l'installation
- Token GitHub : prévenu 30 jours avant sa fin, et la création continue si GitHub ne répond pas
- Clés de licence de Windows et d'Office posées même sans VBScript, que Microsoft retire
- Catalogue de Microsoft surchargé : les pilotes sans réponse sont redemandés, au lieu de manquer sur la clé
- Port Ethernet Realtek : pilote de 2026, au lieu d'un pilote de 2024 ou absent certains jours
- Partition de récupération plus grande : Windows peut mettre à jour son outil de dépannage, sans mise à jour en échec
- Écran de démarrage de la clé : l'écriture n'est plus penchée
- Plus aucune mise à jour ni pilote Intel ou AMD en attente à la fin : dernière recherche juste avant le rapport
- Pilotes chipset Intel et AMD sur la clé, chaque PC reçoit les siens ; plus de pilote réservé aux Intel d'avant la 8e génération
- Installation plus courte : mises à jour et réglages faits pendant qu'Office s'installe
- Première création bien plus rapide ; ensuite, seuls les fichiers changés sont réécrits sur la clé
- Applications en mode clair, barre des tâches toujours sombre
- Installation essayée en entier sur un vrai Windows, de la création de la clé au rapport
- « Sécurité et maintenance » : les cases sont vraiment décochées, et vérifiées
- Chrome : Google est choisi tout seul sur la page des moteurs de recherche
- Office 365 n'ajoute plus le nouvel Outlook à côté de l'Outlook habituel
- PC qui redémarre sur la clé au lieu du disque : il attend le retrait de la clé, il ne repose plus les questions
- Le rapport montre en premier ce qu'il faut regarder, et signale chaque étape qui n'a pas abouti
- Office n'est plus jamais arrêté trop tôt, et son installation est refaite toute seule si elle échoue

### 22 décembre 2026
- Vérification complète : une installation coupée (panne de courant, redémarrage) reprend toute seule là où elle en était
- Démarrage sur la clé : la clé et les disques lents à répondre sont attendus et recherchés à nouveau, au lieu d'un écran d'erreur
- Fichiers de démarrage relus sur la clé après la copie, et refaits s'ils sont abîmés
- Pilotes AMD, Intel et NVIDIA pour toutes les marques, dont le « Contrôleur de codage/décodage PCI » ; ceux qui manquent encore sont cherchés tout seuls
- Wi-Fi de l'atelier utilisé si aucun câble n'est branché
- Bureau rangé pour les particuliers : icônes en colonnes, AnyDesk et Sécurité Windows visibles près de l'heure
- Google par défaut dans Chrome, AdBlock visible, Adobe Reader pour les PDF, plus de messages de sécurité inutiles
- Création plus rapide : simple copie des fichiers déjà sur ce PC, clé formatée sur toute sa capacité

### 21 décembre 2026
- Nouvel écran de questions au démarrage sur la clé, avec l'avancement de l'installation
- Bitdefender pour particuliers, AnyDesk, Adobe Reader et LibreOffice au choix

### 18 décembre 2026
- Toutes les mises à jour de Windows et les pilotes sont installés avant le rapport, sur un écran d'avancement
- Le PC redémarre sur Windows et plus sur la clé

### 16 décembre 2026
- Première version de la clé Windows 11 Famille, sans compte de secours

## Mise à niveau

### 31 décembre 2026
- Icônes ajoutées (Ce PC, Corbeille) de nouveau rangées en bas à gauche, sans toucher à celles du client
- Mises à jour : l'outil de suppression de logiciels malveillants (KB890830) s'installe à part, en arrière-plan, et ne bloque plus la barre à 70 %

### 30 décembre 2026
- Si Windows attend encore un redémarrage, le PC redémarre seul avant le rapport : plus aucune mise à jour en attente à la fin
- Rapport : UUID du PC (lu dans le BIOS)
- PC AMD et Intel : message clair sur la puce TPM (Intel PTT, AMD fTPM), un doute de Windows sur le matériel ne bloque plus la mise à niveau
- Nos icônes sont rangées dans les mêmes colonnes que sur les clés, sans effacer ni déplacer celles du client. La Corbeille de Windows 10 n'est plus notée absente
- PC impossible (processeur ARM, édition non prise en charge, Windows pas sur C:, stratégie d'entreprise qui interdit les scripts) refusé avant toute modification, avec un message clair
- Erreurs de l'installateur de Microsoft expliquées (logiciel incompatible, pilote ou antivirus, autre installation en cours)
- Le Chrome du client n'est plus touché, un Office 32 bits est reconnu, rien ne reste sur le PC après une annulation
- Point de restauration et mise à jour de Defender limités dans le temps, comme sur les clés
- Rapport : l'Office déjà présent chez le client (laissé tel quel) n'est plus signalé « Microsoft 365 : non trouvé »

### 27 décembre 2026
- Mise à niveau plus rapide : mises à jour et réglages du bureau faits pendant qu'Office s'installe
- Rapport de fin prêt plus vite : dernière recherche de mises à jour en arrière-plan, et contrôle de l'activation immédiat
- Client sans contrat : le nom du PC, le code AnyDesk et le rapport de fin arrivent dans GLPI, sans installer d'agent sur le PC
- Entreprise absente de la liste : la vérifier dans GLPI est obligatoire, et le bouton « Rafraîchir » relit la liste par Internet
- Entreprise pas encore notée sans contrat dans GLPI : le technicien peut cocher « Pro, sans contrat » à la main
- Aide MCIE mis de côté pour l'instant : la clé ne l'installe plus, les PC qui l'ont déjà le gardent

### 26 décembre 2026
- L'entreprise se cherche en premier : CONTRAT ou SANS CONTRAT est écrit à côté de chaque nom, et la bonne case se coche toute seule
- GLPI s'installe tout seul dans l'entreprise choisie, seulement si elle est sous contrat et si le PC ne l'a pas déjà
- Le rapport de fin arrive aussi sur la fiche du PC dans GLPI, quand il a l'agent GLPI

### 23 décembre 2026
- Clé déjà faite : le logiciel la reconnaît et demande s'il faut la mettre à jour ou la refaire
- Au départ, Bitdefender est décoché et « PowerShell à la fin » est coché
- Contrôle automatique chaque semaine de tout ce que la clé télécharge ; le résultat s'affiche dans la carte Configuration
- Un site ou un pilote qui change ne bloque plus la création : la dernière adresse qui marchait est utilisée
- Une future version de Windows (27H2) attend d'avoir été essayée : ni sur la clé, ni pendant l'installation
- Token GitHub : prévenu 30 jours avant sa fin, et la création continue si GitHub ne répond pas
- Clés de licence de Windows et d'Office posées même sans VBScript, que Microsoft retire
- Plus aucune mise à jour ni pilote Intel ou AMD en attente à la fin : dernière recherche juste avant le rapport
- Première création de la clé plus rapide
- Applications en mode clair, barre des tâches toujours sombre
- Migration essayée en entier sur un vrai Windows 10, de la création de la clé au rapport
- « Sécurité et maintenance » : les cases sont vraiment décochées, et vérifiées
- Le menu Démarrer ne cache plus l'écran d'avancement
- Le rapport montre en premier ce qu'il faut regarder, et signale chaque étape qui n'a pas abouti
- Office n'est plus jamais arrêté trop tôt, et son installation est refaite toute seule si elle échoue

### 22 décembre 2026
- Vérification complète : une mise à niveau coupée reprend toute seule, et un logiciel qui bloque est passé puis signalé
- Troisième carte du logiciel : une clé qui passe un PC de Windows 10 à Windows 11 sans rien effacer
- Fichiers, réglages, logiciels, réseau et lecteurs du client gardés, avec une comparaison avant et après dans le rapport
- Image de Windows à part, avec Pro et Famille : le PC garde son édition
- Mêmes réglages que les autres clés : plus de messages de sécurité inutiles, aucune mise en veille, écran de verrouillage MCIE

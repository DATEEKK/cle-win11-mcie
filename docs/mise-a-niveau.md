# Clé de mise à niveau : passer un PC de Windows 10 à Windows 11 sans rien effacer

Retour au [sommaire](../README.md)

Dans MCIE-CLE, le bloc « Mise à niveau » crée une clé faite seulement pour cela (16 Go suffisent). Elle convient à tous les clients, Pro ou Famille. Un PC ne démarre pas dessus et elle n'a rien de ce qui efface un disque : Windows est rangé dans le dossier `Windows11`, sans `boot.wim` ni `autounattend.xml`, et les pilotes n'y sont pas puisque le PC garde les siens. Elle a son propre Windows sur le PC du technicien (`cache\windows-niveau-…`), séparé de ceux des clés Pro et Famille.

Les clés Pro et Famille ne contiennent rien de la mise à niveau : elles servent seulement à installer. Lancer `MISE-A-NIVEAU-WIN11.exe`, à la racine de la clé de mise à niveau, depuis la session Windows 10 du client (compte administrateur).

1. Il vérifie le PC (langue, place, secteur, mises à jour en attente, édition présente sur la clé), puis pose les mêmes questions que la clé : Pro ou Particulier, l'entreprise (la clé sait si elle est sous contrat ; absente de la liste, elle doit être vérifiée dans GLPI, avec le même bouton « Rafraîchir » que les clés Pro), bureautique, logiciels. Ceux qui sont déjà là sont grisés.
2. Il copie ce qu'il faut sur le PC, demande de retirer la clé, puis lance l'installateur de Microsoft en mise à niveau, sans mise à jour en ligne (`/dynamicupdate disable`). Fichiers, logiciels et réglages sont gardés.
3. À la première ouverture de session sous Windows 11 : écran de progression, réglages MCIE, logiciels cochés, mises à jour et pilotes, puis rapport.

Jamais touchés : le réseau (adresse IP, DNS, lecteurs), les comptes, les logiciels présents, le nom du PC, un fond d'écran ou un écran de verrouillage personnalisé, les programmes par défaut. Le rapport compare le réseau, les lecteurs et les logiciels avant et après. Ce rapport apparaît aussi sur la fiche du PC dans GLPI : envoyé par l'agent GLPI, posé par la clé ou déjà là, ou par la clé elle-même pour une entreprise sans contrat. Un agent GLPI déjà présent n'est jamais retiré ; chez un client sans contrat, le rapport le signale. Pendant 10 jours, Windows peut revenir à Windows 10 (Paramètres > Système > Récupération).

Les réglages ajoutés aux clés servent aussi ici : UAC sur « Ne jamais m'avertir », messages de sécurité décochés, veille désactivée, écran de verrouillage, clé Office 2021. Restent ceux du client : fond d'écran et écran de verrouillage personnalisés, programmes par défaut, rangement du bureau, chiffrement du disque, pilotes (graphiques compris, donc la résolution), applications Windows.

L'image Windows de cette clé contient Windows 11 Pro et Famille, car une mise à niveau garde l'édition du PC. Celles des clés Pro et Famille ne contiennent que leur édition. Restent communs aux trois : Office et les logiciels gardés dans `cache\`, et les scripts de réglage. Sources : `tools\miseaniveau\`, `MCIE\Scripts\MiseANiveau.ps1`, et les passages `$surPlace` de `PostInstall.ps1` et `Verify.ps1`.

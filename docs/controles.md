# Contrôles automatiques et nouvelles versions de Windows

Retour au [sommaire](../README.md)

Les clés dépendent de Microsoft, des fabricants de pilotes et des éditeurs de logiciels, qui changent leurs sites et leurs fichiers sans prévenir. GitHub vérifie donc tout seul, sur de vrais Windows, que rien n'est cassé. Aucun réglage privé de l'entreprise n'est utilisé : les mots de passe et entreprises des essais sont inventés.

## Contrôle de la semaine

Chaque lundi matin (`.github/workflows/veille.yml`, `tests/controle/Veille.ps1`), avec les mêmes fonctions que la création d'une clé :

- Windows 11 : la version des clés est toujours proposée par Microsoft, son fichier se télécharge, et elle a encore plus de six mois de mises à jour devant elle ;
- chaque pilote de `MCIE\pilotes.txt`, chaque logiciel de `MCIE\apps.txt`, LibreOffice, Office, AnyDesk, l'agent GLPI et AdBlock ;
- les mises à jour de MCIE-CLE et de l'Aide MCIE, avec leur signature.

Un site en panne est rappelé 5 puis 15 minutes plus tard, pour ne pas donner de fausse alerte. Le résultat va sur la branche `veille` :

- `etat.txt` : affiché par le logiciel MCIE-CLE, dans la carte « Configuration » (« Contrôle du 21/12 : tout va bien », ou les points à voir) ;
- `secours.txt` : les dernières adresses qui marchaient. La création d'une clé les utilise seulement quand un site ne répond plus ou a changé. Le fichier reste contrôlé (empreinte ou signature).

Un problème ouvre aussi une fiche dans l'onglet « Issues » du dépôt, que GitHub envoie par mail au propriétaire. Elle se referme toute seule quand le problème a disparu.

GitHub peut arrêter ces contrôles si le dépôt n'a aucune activité pendant 60 jours. MCIE-CLE affiche alors « Contrôle arrêté » : ouvrir la page [Controle de la semaine](https://github.com/DATEEKK/cle-win11-mcie/actions/workflows/veille.yml), cliquer sur « Enable workflow », puis sur « Run workflow ».

## À chaque envoi sur `main`

`.github/workflows/verifications.yml` relit les scripts et les listes (`tests/Verifier.ps1`), puis installe le vrai agent GLPI et vérifie que le rapport de fin part avec son inventaire (`tests/controle/Rapport.ps1`, avec un petit serveur à la place de GLPI). Il vérifie aussi ce que la clé envoie pour un client sans contrat : le nom du PC, le code AnyDesk et le rapport, rien d'autre, puis plus rien sur le PC.

## Essai complet du mois

Le 20 de chaque mois, après les mises à jour de Microsoft (`.github/workflows/essai-complet.yml`, `tests/controle/Essai.ps1`) : une vraie clé Pro est créée sur un disque virtuel, puis elle installe Windows toute seule dans une machine virtuelle, jusqu'au rapport final. Un mois sur deux, le client est sans contrat : son entreprise manque sur la clé et s'ajoute avec « Rafraîchir » (liste inventée `tests/controle/entreprises-essai.txt`), et la clé envoie elle-même son rapport à un faux GLPI. L'autre mois, il est sous contrat, avec l'agent GLPI. Le résultat s'ajoute à `etat.txt` ; les captures, les journaux et le rapport se téléchargent pendant 30 jours sur la page de l'essai.

Les réponses à l'écran des questions sont données par des clics à des endroits fixes. Si la disposition de cet écran change (`tools/winpe/questions.c`), les adapter dans `Essai.ps1`. Lancé depuis une autre branche que `main` (« Run workflow », choix de la branche), l'essai sert à contrôler un changement avant de le publier : son résultat ne va pas dans `etat.txt`.

## Valider une nouvelle version de Windows

La version acceptée est à un seul endroit, `MCIE\config.ini` : `WINDOWS_MAX` (numéro) et `WINDOWS_NOM` (nom). Tant qu'elle n'est pas changée, une version plus récente n'est ni mise sur les clés, ni installée par les mises à jour pendant l'installation ; Windows Update la proposera au client plus tard.

1. Quand Microsoft publie une nouvelle version, le contrôle de la semaine lance l'essai complet avec elle, et ouvre une fiche « Windows 11 27H2 est sorti » avec le résultat. À la main : page [Essai complet](https://github.com/DATEEKK/cle-win11-mcie/actions/workflows/essai-complet.yml), « Run workflow », nom et numéro de la version.
2. Si l'essai est bon, changer les deux lignes de `config.ini` sur un seul PC, créer une clé et l'essayer sur un vrai PC récent et sur un ancien.
3. Envoyer les deux lignes sur GitHub : toutes les clés créées ensuite auront la nouvelle version.

## Si un site change

1. La création d'une clé continue : adresse de secours, puis winget pour les logiciels, sinon le fichier déjà sur le PC.
2. Corriger ensuite la source : `MCIE\apps.txt`, `MCIE\pilotes.txt`, ou la fonction de `tools\Creer-Cle.ps1` citée dans la fiche.
3. Relancer le contrôle avec « Run workflow » : la fiche se referme si tout est bon.

#!/bin/sh
# Propose la version courante de l'Aide MCIE a tous les PC clients (mise a jour automatique, tools/aide/MiseAJour.cs).
# Ecrit MCIE/Aide/maj.txt, signe avec la cle privee de MCIE. Cette cle ne doit JAMAIS aller dans ce depot public.
# Ordre : construire.sh, commit, push, puis : publier-aide.sh <cle privee .pem>, commit et push de maj.txt.
set -e
cd "$(dirname "$0")/../.."
CLE=${1:?"usage : publier-aide.sh <cle privee .pem>"}; SETUP=MCIE/Aide/MCIE-Aide-Setup.exe
VERSION=$(grep -o 'AssemblyVersion("[0-9.]*' tools/aide/Programme.cs | grep -o '[0-9]*\.[0-9]*\.[0-9]*' | head -1)
COMMIT=$(git log -1 --format=%H -- $SETUP)
EMPREINTE=$(git show "$COMMIT:$SETUP" | sha256sum | cut -d' ' -f1)
[ "$EMPREINTE" = "$(sha256sum < $SETUP | cut -d' ' -f1)" ] || { echo "$SETUP n'est pas encore enregistre dans git (commit)."; exit 1; }
git fetch -q origin main && git merge-base --is-ancestor "$COMMIT" origin/main || { echo "Envoyer d'abord le commit $COMMIT sur GitHub."; exit 1; }
SIGNATURE=$(printf 'MCIE-Aide\n%s\n%s\n%s\n' "$VERSION" "$COMMIT" "$EMPREINTE" | openssl dgst -sha256 -sign "$CLE" | base64 | tr -d '\n')
printf 'version=%s\ncommit=%s\nsha256=%s\nsignature=%s\n' "$VERSION" "$COMMIT" "$EMPREINTE" "$SIGNATURE" > MCIE/Aide/maj.txt
echo "Aide MCIE $VERSION prete : enregistrer et envoyer MCIE/Aide/maj.txt."

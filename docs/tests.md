# Tester la clé dans une machine virtuelle

Retour au [sommaire](../README.md)

Double-cliquer sur **`tests\TESTER-VM.bat`** :
- il prépare le dossier `CLE`, en téléchargeant Windows 11 si besoin,
- il installe VirtualBox s'il est absent,
- il crée la VM `MCIE-TEST`, avec un disque virtuel qui remplace la clé USB, puis la démarre.

Il suffit ensuite de répondre aux questions dans la fenêtre de la VM. Le rapport final s'ouvre tout seul dans la VM. Ajouter `-Reconstruire` pour refaire le dossier `CLE` après une mise à jour des scripts.

**Si Hyper-V est actif sur le PC** (VirtualBox est alors trop lent et reste sur un écran noir), double-cliquer plutôt sur **`tests\TESTER-HYPERV.bat`** : même test, dans une VM Hyper-V (génération 2, démarrage sécurisé, TPM). La fenêtre « Connexion à une machine virtuelle » montre l'écran de la VM.

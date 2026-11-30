# CiscoRepackager 2.0

Application macOS native (SwiftUI) qui transforme le DMG *predeploy* de Cisco Secure Client
en **un seul PKG** installable en silencieux depuis Jamf Pro, avec la sélection de modules
de votre choix.

macOS 13 → macOS 26 (Tahoe). Binaire universel Apple Silicon + Intel.

---

## Arborescence

```
CiscoRepackager/
├── project.yml                     ← définition XcodeGen (version, identifiants, réglages)
├── generate.sh                     ← génère et ouvre le .xcodeproj
├── build.sh                        ← build de secours en swiftc, sans Xcode
├── Sources/                        ← code Swift
│   ├── CiscoRepackagerApp.swift
│   ├── ContentView.swift
│   ├── DesignSystem.swift
│   ├── Models.swift
│   ├── Repackager.swift            ← moteur : montage DMG, choices, pkgbuild
│   └── Shell.swift
├── Resources/
│   ├── Assets.xcassets/AppIcon.appiconset/   ← icône pour le build Xcode
│   └── AppIcon.iconset/                      ← icône pour le build swiftc
├── Support/Info.plist              ← généré par XcodeGen (ne pas éditer)
└── Tools/make_icon.py              ← régénère l'icône
```

---

## Build avec XcodeGen (recommandé)

```bash
brew install xcodegen        # une seule fois
bash generate.sh             # génère CiscoRepackager.xcodeproj et l'ouvre
```

Puis ⌘R dans Xcode. Le projet généré n'est pas à versionner : `project.yml` est la
source de vérité.

### Changer la version de l'app

Une seule ligne dans `project.yml` :

```yaml
settings:
  base:
    MARKETING_VERSION: "2.0"       ← affiché dans la pastille en haut à droite
    CURRENT_PROJECT_VERSION: "1"   ← numéro de build
```

Relancez `bash generate.sh` après modification.

### Changer l'icône

`Tools/make_icon.py` dessine l'icône par programme (Pillow requis) et remplit les deux
dossiers d'assets :

```bash
python3 -m pip install --user Pillow
python3 Tools/make_icon.py
bash generate.sh
```

Pour une icône maison, déposez simplement vos PNG aux tailles attendues dans
`Resources/Assets.xcassets/AppIcon.appiconset/` en gardant les noms du `Contents.json`.

### Signature

Par défaut le projet signe en ad-hoc (`CODE_SIGN_IDENTITY: "-"`), ce qui permet de
compiler sans compte développeur. Pour une distribution interne, éditez `project.yml` :

```yaml
CODE_SIGN_STYLE: Automatic
DEVELOPMENT_TEAM: VOTRETEAMID
ENABLE_HARDENED_RUNTIME: YES
```

## Build sans Xcode

Si seuls les Command Line Tools sont disponibles :

```bash
bash build.sh
open build/CiscoRepackager.app
```

Ce script fabrique le bundle lui-même, embarque l'icône via `iconutil` et signe en ad-hoc.

---

## Analyse hors-ligne

La détection des modules ne consulte jamais l'état du Mac qui fait tourner l'app. Elle lit
uniquement le manifeste `Distribution` embarqué dans le PKG, extrait avec `xar` (repli :
`pkgutil --expand`). Aucun reçu d'installation, aucun module Cisco déjà présent, aucune
version de macOS n'influence le résultat : le même DMG donne toujours la même liste de
modules, sur n'importe quelle machine.

Vous pouvez donc garder Cisco Secure Client installé sur votre poste de travail et
construire autant de PKG que nécessaire.

Les seules commandes exécutées par l'app sont `hdiutil` (monter et démonter le DMG),
`xar` ou `pkgutil` (lire le manifeste) et `pkgbuild` (assembler le package). Aucune
n'installe quoi que ce soit localement.

---

## Utilisation

1. **Source** — glissez `cisco-secure-client-macos-5.1.17.3382-predeploy-k9.dmg` puis
   **Analyze**. L'app monte le DMG en lecture seule, lit les *choices* réelles du package
   via `installer -showChoicesXML`, extrait le numéro de version, copie le PKG dans une
   zone de travail locale et démonte immédiatement le volume.
2. **Modules** — la liste correspond exactement aux modules présents dans votre DMG.
   Seul **Core & AnyConnect VPN** est actif par défaut ; raccourcis *Select all* et
   *VPN only* disponibles.
3. **Configuration** — `OrgInfo.json` optionnel, bascules `ACTransforms.xml`
   (désactivation VPN et Customer Experience Feedback), identifiant du package éditable.
4. **Build for Jamf** — produit `CiscoSecureClient-<version>-Jamf.pkg`.

---

## Ce que contient le PKG généré

Le PKG Cisco est un *distribution package* : Jamf ne peut pas lui transmettre un
`choiceChanges.xml`. Le PKG produit est donc un wrapper qui contient :

```
/private/tmp/ciscorepackager/
├── Cisco Secure Client.pkg     ← le package Cisco d'origine, intact
├── choices.xml                 ← votre sélection de modules
├── ACTransforms.xml            ← seulement si une bascule est activée
└── OrgInfo.json                ← seulement si fourni
```

et un script **postinstall** qui exécute :

```bash
cd /private/tmp/ciscorepackager
/usr/sbin/installer -pkg "Cisco Secure Client.pkg" \
                    -applyChoiceChangesXML choices.xml -target /
```

puis nettoie `/private/tmp/ciscorepackager`. `ACTransforms.xml` et `OrgInfo.json` doivent se
trouver dans le même répertoire que le PKG au moment de l'installation — d'où le staging
commun avant l'appel à `installer`.

- Version du PKG : celle du DMG, visible via `pkgutil --pkg-info`, et reprise dans le nom
  du fichier.
- Identifiant : modifiable dans la section Configuration.
- Journal côté client : `/var/log/ciscorepackager.log`.

---

## Déploiement Jamf Pro

1. Uploadez le PKG dans **Settings → Computer Management → Packages** (ou via Jamf Admin).
2. Créez une **Policy** → payload *Packages* → action **Install**.
3. Aucun script « After » n'est requis : tout est dans le postinstall du package.

### PPPC / profils de configuration

Le repackaging ne dispense pas des autorisations système. Prévoyez les profils habituels
avant l'installation :

- **System Extension** (Team ID `DE8Y96K9QP`) pour VPN, NVM, Umbrella, ZTA ;
- **Content Filter / DNS Proxy** pour Umbrella et ZTA ;
- **PPPC** (Full Disk Access) pour DART et ISE Posture ;
- **Notifications** managées pour éviter les invites utilisateur.

Sans ces profils, l'installation réussit mais les modules restent bloqués en attente
d'approbation utilisateur.

---

## Vérifications

```bash
installer -pkginfo -pkg CiscoSecureClient-5.1.17.3382-Jamf.pkg
sudo installer -pkg CiscoSecureClient-5.1.17.3382-Jamf.pkg -target /
tail -f /var/log/ciscorepackager.log
```

Testez toujours sur une VM propre correspondant à la version de macOS cible avant
un déploiement en production.

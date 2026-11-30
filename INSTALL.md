# Démarrage rapide

## 1. Compiler

```bash
brew install xcodegen      # une seule fois
cd CiscoRepackager
bash generate.sh           # génère le .xcodeproj et l'ouvre dans Xcode
```

Puis ⌘R dans Xcode.

Sans Xcode complet (Command Line Tools seuls) :

```bash
bash build.sh
open build/CiscoRepackager.app
```

## 2. Utiliser

1. Glissez le DMG predeploy, cliquez **Analyze**
2. Cochez les modules voulus (VPN actif par défaut, les modules verrouillés par
   Cisco s'affichent en *Required*)
3. Ajoutez `OrgInfo.json` si besoin, ajustez l'identifiant du package
4. **Build Jamf Package…** → `CiscoSecureClient-<version>-Jamf.pkg`

## 3. Régler les détails

| Ce que vous voulez changer | Où |
|---|---|
| Version de l'app (2.0) | `project.yml` → `MARKETING_VERSION` |
| Identifiant de l'app | `project.yml` → `PRODUCT_BUNDLE_IDENTIFIER` |
| Signature Developer ID | `project.yml` → `CODE_SIGN_STYLE` / `DEVELOPMENT_TEAM` |
| Icône | `python3 Tools/make_icon.py`, ou remplacez les PNG de `Resources/Assets.xcassets/AppIcon.appiconset/` |
| Identifiant du PKG produit | dans l'app, section Configuration |

Après toute modification de `project.yml`, relancez `bash generate.sh`.

Détails complets dans `README.md`.

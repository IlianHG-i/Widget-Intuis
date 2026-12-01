# Feature : app-widget

## Objectif
App macOS + widget bureau (WidgetKit) pour piloter les radiateurs Intuis Connect.
- Widget taille MOYENNE uniquement (systemMedium). Onglet "Actuellement" : un curseur vertical par piece (bleu en bas / rouge en haut) a cote de la temperature mesuree, +/- 0.5 deg.
- Onglet "Planning" : modes globaux (planning / absent / hors-gel), grille de zones applicables ; "Planning" remet aussi les pieces manuelles sur le planning.

## Decisions
- API : https://app.muller-intuitiv.net, OAuth2 password grant (scopes read_muller write_muller), endpoints Netatmo Energy (homesdata, homestatus, setstate).
- Lecture confirmee. Ecriture (api/setstate JSON) NON verifiee sur le vrai serveur.
- Pas de vrais curseurs dans un widget : segments cliquables (Button + AppIntent).
- Pas de signature Apple : signature ad hoc, pas d'App Groups. Les identifiants sont lus dans .env par scripts/gen_config.py et compiles dans Shared/Config.generated.swift (ignore par git).
- Projet genere avec XcodeGen (project.yml), Swift 5 mode, macOS 14+.

## Fichiers
- Shared/ : Models, IntuisClient (actor), Store (UserDefaults), Actions, Format
- Widget/ : IntuisWidget, Views, Intents, Theme
- App/ : fenetre de test de connexion
- scripts/build.sh : config + xcodegen + xcodebuild ; scripts/probe.py : test API en Python

## TODOs
- Tester l'ecriture sur une piece (setstate) et corriger si besoin
- Verifier le rendu du widget sur le bureau (taille large / extra large)
- Icone d'app, README
- Eventuellement Keychain / App Group si signature Apple disponible

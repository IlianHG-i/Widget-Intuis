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

## Workflow de mise a jour (IMPORTANT)
Toujours utiliser `./scripts/install.sh` (build + install + verification).
Regles apprises a la dure :
- NE JAMAIS changer le `kind` ("IntuisMediumWidget") ni les tailles (`supportedFamilies`) sans necessite : macOS garde des instances fantomes
  et chaque rechargement echoue ("No matching descriptor...") -> widget noir ou squelette. Si ca arrive : nouveau kind + supprimer/re-ajouter le widget.
- Chaque build a un CURRENT_PROJECT_VERSION unique (timestamp) : sinon macOS garde l'ancien descripteur en cache et la galerie montre l'ancienne version.
- Ne PAS faire `killall chronod` juste apres l'installation : il n'a pas fini de relire les descripteurs et garde la liste perimee.
- Une mise a jour du code seul (meme kind, memes tailles) ne demande aucune action : le widget deja pose se met a jour.
- Debug : `/usr/bin/log show --last 5m --predicate 'process == "chronod" OR process == "IntuisWidget"'` (utiliser /usr/bin/log, `log` est masque dans zsh).

### Mise a jour du workflow (apres plusieurs essais)
- Apercu interactif DANS l'app (fenetre = vue du widget, 344x164, mise a jour en direct) : c'est la boucle de dev principale, pas besoin d'attendre macOS.
- xcodebuild enregistre une copie dans build/ aupres de LaunchServices : elle prend le pas sur ~/Applications (ancien processus, "Bundle version did not match",
  "connection invalidated pid -1"). install.sh la desenregistre (lsregister -u).
- Ne rien tuer PENDANT l'installation (macOS lit les descripteurs en lancant l'extension). Verification = log "reload: succeeded" ; sinon relance IntuisWidget puis chronod.

### Consommation electrique (explore le 2026-12-01)
- getmeasure (sum_energy_elec) : 403 "Operation is forbidden" avec nos identifiants/scope.
- getroommeasure : temperature / sp_temperature OK (historique 30min et jour) ; sum_energy_elec et heating_power_request renvoient [] (vide).
- homestatus/homesdata : aucune puissance. Seul le contrat est present (EDF Tarif Bleu HP/HC, 6 kVA, prix 0.2142 / 0.1589 EUR).
=> Pas de conso reelle via l'API ; options : estimer (wattage des radiateurs x temps de chauffe) ou analyser l'app officielle avec REA.
- Dev rapide : ./scripts/dev.sh (app seule, sans attendre le widget du bureau).

- Palette par defaut : Neon (index 1). Selecteur dans l'app (apercu) ; le widget du bureau utilise la palette par defaut (conteneurs separes, pas d'App Group).

### Ecriture : verifie le 2026-12-01
- `POST api/setstate` JSON {home:{id, rooms:[{id, therm_setpoint_mode, ...}]}} : OK (HTTP 200 status ok, teste en neutre sur une piece deja en planning).
- `POST api/setthermmode` (form home_id, mode=schedule|away|hg) : OK. `setstate` avec therm_mode seul => 400 "rooms or modules are required".

### Bouton Weekend (remplace "Absent")
- Coupe le chauffage du samedi 19h30 au dimanche 19h30 en modifiant la timetable du planning (`POST api/synchomeschedule`, JSON : home_id, schedule_id, name, hg_temp, away_temp, timetable, zones, schedule_type=therm).
- Le serveur refuse deux zones identiques consecutives (erreur dans le corps, HTTP 200) -> `Weekend.normalize`.
- 2e appui : restaure les plages d'origine (sauvegarde dans Store.weekendBackup ; secours : plages du vendredi). Etat actif deduit du planning serveur.
- Aller-retour teste sur le vrai planning le 2026-12-01 (identique apres restore). Sauvegarde complete du planning dans backups/ (ignore par git).
- Logique : Shared/Weekend.swift.

### Weekend a 3 etats (maj)
- Clic 1 : coupe samedi 19h30 -> dimanche 19h30 ; clic 2 : coupe des vendredi 19h30 ; clic 3 : restaure l'original. Etat deduit du planning serveur (Weekend.level).
- Sauvegarde = plages d'origine de toute la fenetre ven. 19h30 -> dim. 19h30 (Store.weekendBackup), prise a l'etat 0.
- Legende du planning : seulement les zones presentes dans la timetable.

### Incident weekend (2026-12-01) et correctif
- Cause : une sauvegarde de l'ancienne version (fenetre sam. 19h30 -> dim.) etait reutilisee par la version a 3 etats, qui a besoin de la fenetre depuis ven. 19h30 => ven. soir et sam. matin perdus. Planning repare depuis backups/ (identique, 29 entrees).
- Correctif : Store.weekendBackup n'est valable que si weekendBackupStart == Weekend.fridayStart (sinon plan de secours) ; syncTimetable relit le planning et echoue s'il ne correspond pas.
- A garder : toujours une sauvegarde complete du planning dans backups/ avant de tester une ecriture sur le planning.

### Panneau bureau avec vrai glissement (2026-12-01)
- WidgetKit ne gere pas le glisser : l'app affiche donc la meme vue dans un NSPanel borderless au niveau du bureau (desktopIconWindow+1, tous les Spaces), avec DragGesture (valeur arrondie au 0,5, envoyee au relachement, retour haptique).
- Flag de compilation APP_TARGET (project.yml) : curseur glissable dans l'app, zones cliquables dans le widget WidgetKit.
- App en LSUIElement (pas de Dock) : icone dans la barre des menus (afficher/masquer, au-dessus des fenetres, palette, replacer, lancer au demarrage, quitter).
- Le widget WidgetKit reste dans le projet (galerie de widgets) mais n'est plus necessaire pour l'usage quotidien.

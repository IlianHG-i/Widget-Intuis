# Feature : stats

## Objectif
Historiser l'etat des pieces a chaque actualisation dans un CSV, et l'afficher en graphiques dans l'app (temperatures, modes sur la journee, temps de chauffe).

## Decisions
- CSV (pas JSON) : ajout en fin de fichier, format long (une ligne par piece et par releve), facile a charger dans pandas/Excel.
- Fichier : Application Support/Intuis/history.csv, dans le conteneur sandbox de l'app.
- Releve au plus toutes les 5 min, ou immediatement si une consigne / un mode / l'etat de chauffe change (sinon ~8 600 lignes/jour avec un refresh toutes les 30 s).
- Ecriture uniquement dans l'app (`#if APP_TARGET` dans Actions.refresh) : le widget WidgetKit a un autre conteneur.
- Graphiques en Swift Charts, fenetre `Window("Statistiques")` ouverte depuis le menu de la barre des menus.
- Temps de chauffe = estimation (consigne > mesure + 0,2), l'API ne renvoie pas de puissance (voir app-widget.md).
- Ecart > 15 min entre deux releves = app fermee, pas compte comme du temps de chauffe / de mode.

## Fichiers
- Shared/StatsLog.swift : Sample, ecriture / lecture CSV
- App/StatsView.swift : fenetre et 3 graphiques
- App/IntuisApp.swift : entree de menu "Statistiques..."

## TODOs
- Verifier visuellement les graphiques avec de vraies donnees apres quelques heures
- Option : rattraper l'historique passe via getroommeasure (temperature / consigne, pas de chauffe)
- Option : rotation / purge du CSV au-dela de N mois

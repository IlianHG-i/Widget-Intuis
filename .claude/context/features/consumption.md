# consumption

## Objectif
Afficher dans la fenetre Statistiques la consommation electrique des radiateurs, les memes valeurs que la partie « Consommation » de l'app Intuis officielle.

## Decisions
- Source : `POST /api/gethomemeasure` (JSON), par piece, types `sum_energy_elec$1` (heures pleines) et `sum_energy_elec$2` (heures creuses), en Wh. Valeurs verifiees contre l'app (14,2 kWh le 01/12 pour 14,5 affiches).
- Lue directement dans l'API a l'ouverture de la fenetre (au plus toutes les 5 min, tout de suite si la periode change) : l'historique est cote Intuis, rien a stocker dans le CSV ni sur le serveur de stats.
- Pas selon la periode : 1 h -> 30 min, 24 h -> 1 h, 7 et 30 jours -> 1 jour. `date_begin` aligne sur une frontiere (minuit pour les jours), `beg_time` renvoye = milieu de la tranche.
- Deux cartes : consommation empilee par piece (avec total, aujourd'hui, moyenne) et repartition heures pleines / creuses. Survol par le calque leger `ChartHoverOverlay`.
- Pieces par ordre alphabetique, memes couleurs que les autres graphes.

## Fichiers
- Shared/Energy.swift (modele + decodage), Shared/IntuisClient.swift (`fetchEnergy`), App/StatsEnergy.swift (cartes), App/StatsView.swift (lecture + affichage)

## TODOs
- Cout en euros : il faudrait le tarif (HP / HC) de l'utilisateur, non expose par l'API.
- Rapprocher la consommation du temps de chauffe estime (calibrer l'estimation sur les vraies valeurs).

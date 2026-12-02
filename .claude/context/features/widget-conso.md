# widget-conso

## Objectif
Afficher la consommation electrique (valeurs Intuis, voir consumption.md) dans le widget : sous chaque radiateur, et dans un onglet dedie.

## Decisions
- `Actions.refresh()` lit aussi la consommation d'hier et d'aujourd'hui par heure (`fetchEnergy`, echelle 1 h), au plus toutes les 4 min, mise en cache dans `Store.energyCache`. Une erreur garde l'ancien cache. Le widget WidgetKit et l'app ont chacun leur cache (conteneurs separes).
- Onglet « Actuellement » : sous le mode de chaque piece, une ligne « en direct » `⚡ 0 W` ou `⚡ ≈ 1.5 kW` (orange quand ca chauffe), puis `x.x kWh auj.`. Rien tant que la consommation n'a pas ete lue.
- Pas de puissance instantanee dans l'API : les mesures Intuis ont 45 a 60 min de retard (verifie : a 12h43 la derniere tranche finit a 12h00) et aucun type de mesure de puissance n'existe (power, heating_power, heating_power_request... tous vides). Le « direct » = etat de chauffe en temps reel (consigne > mesure + 0,2, la flamme) x puissance habituelle du radiateur, deduite de sa pointe horaire sur 7 jours (>= 300 W sinon inconnue). Marque « ≈ » car estime.
- La lecture couvre donc 7 jours (1 h) : aujourd'hui et hier pour l'affichage, le reste pour calibrer la puissance.
- Nouvel onglet ⚡ (icone seule) : aujourd'hui en grand, hier, part d'heures creuses, barres heure par heure sur 24 h (orange : heures pleines, bleu : heures creuses).
- Barre du haut : `ViewThatFits`, l'info zone / temperature exterieure disparait si la place manque plutot que de tronquer les onglets.

## Fichiers
- Shared/Store.swift, Shared/Actions.swift, Shared/Energy.swift (Codable), Widget/Views.swift, Widget/IntuisWidget.swift, App/IntuisApp.swift

## TODOs
- Verifier a l'oeil sur le bureau (rendu verifie seulement en images, clair et sombre).

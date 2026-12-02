# widget-conso

## Objectif
Afficher la consommation electrique (valeurs Intuis, voir consumption.md) dans le widget : sous chaque radiateur, et dans un onglet dedie.

## Decisions
- `Actions.refresh()` lit aussi la consommation d'hier et d'aujourd'hui par heure (`fetchEnergy`, echelle 1 h), au plus toutes les 4 min, mise en cache dans `Store.energyCache`. Une erreur garde l'ancien cache. Le widget WidgetKit et l'app ont chacun leur cache (conteneurs separes).
- Onglet « Actuellement » : ligne `⚡ x.x kWh` (consommation du jour) sous le mode de chaque piece, rien tant que rien n'a ete lu.
- Nouvel onglet ⚡ (icone seule) : aujourd'hui en grand, hier, part d'heures creuses, barres heure par heure sur 24 h (orange : heures pleines, bleu : heures creuses).
- Barre du haut : `ViewThatFits`, l'info zone / temperature exterieure disparait si la place manque plutot que de tronquer les onglets.

## Fichiers
- Shared/Store.swift, Shared/Actions.swift, Shared/Energy.swift (Codable), Widget/Views.swift, Widget/IntuisWidget.swift, App/IntuisApp.swift

## TODOs
- Verifier a l'oeil sur le bureau (rendu verifie seulement en images, clair et sombre).

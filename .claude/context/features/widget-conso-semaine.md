# widget-conso-semaine

## Objectif
Dans l'onglet ⚡ du widget, pouvoir voir la consommation de la semaine.

## Decisions
- Meme onglet, deux variantes : `energy` (Jour) et `energy-week` (7 jours), choisies par un petit selecteur « Jour | 7 jours » en haut a gauche. Pas de nouvel intent : `SelectTabIntent` stocke la valeur telle quelle. L'icone ⚡ de la barre du haut reste active sur les deux.
- Vue « 7 jours » : total des 7 derniers jours (aujourd'hui compris), moyenne par jour (jours avec donnees), part d'heures creuses, une barre par jour (orange : heures pleines, bleu : heures creuses) avec le total au-dessus et l'initiale du jour dessous.
- Aucune lecture supplementaire : le cache couvre deja 7 jours (1 h), voir widget-conso.md.

## Fichiers
- Widget/Views.swift (`IntuisWidgetView`, `TopBar`, `EnergyView`)

## TODOs
- Verifier a l'oeil sur le bureau (rendu verifie seulement en images, clair et sombre).

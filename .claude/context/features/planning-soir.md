# planning-soir

> Obsolete : la superposition a ete retiree (branche fix/soir-confort-20h). Le bouton modifie maintenant le vrai planning, qui s'affiche tel quel. Voir soir-confort-20h.md.

## Objectif
Montrer dans l'onglet Planning que ce soir on chauffe a 18 °C quand le bouton « Soir » (je ne vais pas a la salle) est arme ou allume.

## Decisions
- Sur la ligne du jour en cours, une plage 20h-22h est superposee a la barre, dans la couleur de la zone a 18 °C (Comfort+). Arme : plus pale avec un liseré ; allume : pleine (commence a l'heure d'allumage si c'est apres 20h, `Store.eveningOnAt`).
- Bouton eteint : planning inchange (Soir 15 °C de 17h30 a 22h).
- La plage n'est qu'un affichage : le planning serveur n'est jamais modifie par le bouton.

## Fichiers
- Shared/Evening.swift (`overlay`), Shared/Store.swift (`eveningOnAt`), Shared/Actions.swift, Widget/Views.swift (`PlanningView`, `WeekTimetable`)

## TODOs
- Verifier a l'oeil sur le bureau.

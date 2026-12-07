# soir-confort-20h

## Objectif
Fonctionnement du soir :
- par defaut : 17h30 -> 20h zone « Soir » (15 °C partout), 20h -> 22h Comfort+ (18 °C), puis Nuit ;
- bouton maison : Comfort+ (18 °C) de 17h30 a 22h, en MODIFIANT LE PLANNING du jour (comme le Weekend).

## Decisions
- Planning serveur (2026-12-07, sauvegarde avant `~/.claude/backups/intuis-planning-20261207-094147.json`) : entree Comfort+ a 20h ajoutee les 7 jours (36 entrees). Simule avec le Weekend : coupure et restauration OK.
- Le bouton ecrit la timetable (`synchomeschedule`) : aujourd'hui, Soir 17h30 devient Comfort+ 17h30 et l'entree de 20h disparait (le serveur refuse deux zones identiques de suite). Visible dans l'appli Intuis immediatement, et le serveur l'applique meme si l'app du Mac est fermee. Un second clic remet Soir 17h30 / Comfort+ 20h.
- Abandonne : l'ancienne version « armee » + consignes manuelles (non visible dans l'appli officielle avant 17h30, demandait l'app ouverte).
- Etat du bouton deduit du serveur : allume = aujourd'hui a Comfort+ a 17h30 sans entree a 20h, et il n'est pas encore 22h. Aucun etat local.
- Remise a la normale : `Actions.cleanupEvening` (appelee a chaque `refresh`) restaure tout jour force qui n'est plus « aujourd'hui avant 22h », sans etat local (motif reconnu), donc ca marche que le clic vienne de l'app ou du widget. Si l'app est fermee apres 22h, c'est fait a sa prochaine ouverture (au pire le meme jour de la semaine suivante aurait Comfort+ des 17h30).
- Weekend : si un jour est coupe, il n'y a pas d'entree a 17h30 -> le bouton ne fait rien et affiche une erreur. Simule : Weekend sur un jour force, puis restauration + nettoyage OK.
- Le Planning du widget montre la vraie timetable (plus de superposition).

## Fichiers
- Shared/Evening.swift, Shared/Actions.swift (`toggleEvening`, `cleanupEvening`), Widget/Views.swift (bouton)

## TODOs
- Verifier a l'oeil sur le bureau et dans l'appli Intuis.

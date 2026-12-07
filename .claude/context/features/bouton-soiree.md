# bouton-soiree

## Objectif
Un bouton dans le widget pour choisir si on chauffe ce soir : chauffage de base des 17h30 a 15 °C, et « je suis la » = 18 °C jusqu'a 22h.

## Decisions
- Planning (ecrit sur le serveur le 2026-12-07, sauvegarde `~/.claude/backups/intuis-planning-20261207-091705.json`) : nouvelle zone « Soir » (id 6, type 4, 15 °C dans les 3 pieces) de 17h30 a 22h, tous les jours ; plus de Comfort+ a 19h30 le soir ; Nuit a 22h inchange. Comfort+ du matin (5h30, 18 °C, fin 7h20 en semaine) inchange.
- Bouton « Soir » (icone maison, seule : le libelle ne rentre pas) dans la barre du haut. Allume = les 3 pieces en manuel a 18 °C finissant a 22h (`Evening.isOn` le deduit du serveur, pas d'etat local). Un second clic = retour au planning (15 °C). Apres 22h : grise, ne fait rien.
- « Reset » passe en icone seule pour faire la place.
- Pas d'ecriture du planning par le bouton : seulement des consignes manuelles qui expirent seules a 22h (rien a nettoyer si on oublie).
- Verifie sur le serveur : `therm_setpoint_end_time` revient exactement a l'heure envoyee.

## Fichiers
- Shared/Evening.swift, Shared/Actions.swift (`toggleEvening`), Shared/IntuisClient.swift (`setRoomTemps(until:)`), Widget/Intents.swift, Widget/Views.swift (`TopBar`)

## TODOs
- Verifier a l'oeil sur le bureau.
- Le mode Weekend coupe a partir de 19h30 : le vendredi, le creneau Soir (15 °C) tient donc de 17h30 a 19h30 avant la coupure.

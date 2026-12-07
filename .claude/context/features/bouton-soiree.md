# bouton-soiree

## Objectif
Un bouton dans le widget pour choisir si on chauffe ce soir : chauffage de base des 17h30 a 15 °C, et « je suis la » = 18 °C jusqu'a 22h.

## Decisions
- Planning (ecrit sur le serveur le 2026-12-07, sauvegarde `~/.claude/backups/intuis-planning-20261207-091705.json`) : nouvelle zone « Soir » (id 6, type 4, 15 °C dans les 3 pieces) de 17h30 a 22h, tous les jours ; plus de Comfort+ a 19h30 le soir ; Nuit a 22h inchange. Comfort+ du matin (5h30, 18 °C, fin 7h20 en semaine) inchange.
- Bouton « Soir » (icone maison, seule : le libelle ne rentre pas) dans la barre du haut, 3 etats : eteint (maison vide), arme (contour orange), allume (orange plein).
  - Avant 20h : un clic l'ARME (`Store.eveningArmedDay` = jour du jour, aucun appel serveur). Le planning reste a 15 °C ; a 20h, `Actions.applyArmedEvening` (appelee a chaque `refresh`, donc toutes les 30 s dans l'app) passe les 3 pieces en manuel a 18 °C jusqu'a 22h.
  - De 20h a 22h : un clic chauffe tout de suite (manuel 18 °C jusqu'a 22h). `Evening.isOn` le deduit du serveur (3 pieces manuel, 18, fin 22h).
  - Un clic sur un bouton arme ou allume l'annule (retour au planning, 15 °C). Apres 22h : grise, ne fait rien.
  - Limite : le declenchement de 20h demande que l'app (ou un widget WidgetKit pose) rafraichisse a ce moment ; si l'app est fermee a 20h, ca part a sa prochaine ouverture (tant qu'il est avant 22h).
- « Reset » passe en icone seule pour faire la place.
- Pas d'ecriture du planning par le bouton : seulement des consignes manuelles qui expirent seules a 22h (rien a nettoyer si on oublie).
- Verifie sur le serveur : `therm_setpoint_end_time` revient exactement a l'heure envoyee.

## Fichiers
- Shared/Evening.swift, Shared/Actions.swift (`toggleEvening`), Shared/IntuisClient.swift (`setRoomTemps(until:)`), Widget/Intents.swift, Widget/Views.swift (`TopBar`)

## TODOs
- Verifier a l'oeil sur le bureau.
- (fait, branche fix/weekend-17h30) Le mode Weekend coupait a partir de 19h30 : il restait un bout de « Soir » (15 °C) de 17h30 a 19h30 avant la coupure. Debut et fin de coupure passes a 17h30 (`Weekend.eveningStart`) : sam. 17h30 -> dim. 17h30 (niveau 1) et ven. 17h30 -> dim. 17h30 (niveau 2). Simule sur le vrai planning : coupure, restauration identique et plan de secours OK. Ancienne sauvegarde locale (fenetre 19h30) ignoree automatiquement.
- Incident (07/12) : un Weekend niveau 1 active avec les ANCIENNES heures (19h30) est reste sur le serveur apres le passage a 17h30 ; l'app, avec les nouvelles constantes, le lisait comme « niveau 0 » (samedi 17h30 = Soir, pas coupe). Samedi soir/dimanche etaient decales (dimanche sans Comfort+ du matin, Soir a 19h30). Planning repare a la main (sauvegarde `~/.claude/backups/intuis-planning-20261207-093045.json`) : sam. et dim. identiques aux autres jours (matin Comfort+ 5h30-7h30, Soir 17h30, Nuit 22h). Lecon : avant de changer les heures du Weekend, remettre le Weekend a l'etat 0 (sinon son etat n'est plus reconnu).

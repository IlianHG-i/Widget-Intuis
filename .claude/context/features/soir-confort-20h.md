# soir-confort-20h

## Objectif
Nouveau fonctionnement du soir (remplace la logique « bouton = 18 °C de 20h a 22h » de bouton-soiree.md) :
- par defaut : 17h30 -> 20h zone « Soir » (15 °C partout), 20h -> 22h Comfort+ (18 °C), puis Nuit ;
- bouton maison : Comfort+ (18 °C) de 17h30 a 22h.

## Decisions
- Planning serveur (2026-12-07, sauvegarde avant `~/.claude/backups/intuis-planning-20261207-094147.json`) : entree Comfort+ a 20h ajoutee les 7 jours (36 entrees). Simule avec le Weekend : coupure et restauration OK.
- Bouton : avant 17h30 il s'arme et part seul a 17h30 (`applyArmedEvening`, appelee a chaque `refresh`) ; entre 17h30 et 22h il chauffe tout de suite (manuel 18 °C jusqu'a 22h) ; un clic sur arme/allume annule ; apres 22h grise.
- Planning (widget) : bouton arme = plage 17h30-20h en orange pale avec liseré (20h-22h est deja Comfort+) ; allume = 17h30-22h en Comfort+ plein (depuis l'heure du clic si apres 17h30).
- A 20h le planning passe de toute facon a 18 °C meme sans le bouton : le bouton ne sert qu'a anticiper de 17h30 a 20h.

## Fichiers
- Shared/Evening.swift (`startMinute`, `comfortMinute`, `overlay`), Widget/Views.swift

## TODOs
- Verifier a l'oeil sur le bureau.

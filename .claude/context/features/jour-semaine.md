# jour-semaine

## Objectif
Corriger le decalage d'un jour dans `Snapshot.weekPosition` : le widget prenait le lundi pour le mardi (et le dimanche pour le lundi).

## Cause
`Calendar(identifier: .iso8601)` numerote `weekday` avec 1 = DIMANCHE (verifie : lundi = 2), pas 1 = lundi. Le code faisait `weekday - 1`.

## Decisions
- `day = ((weekday + 5) % 7)` (lundi = 0). Teste sur lundi, mardi, vendredi, samedi, dimanche.
- Touche : ligne « aujourd'hui » en gras et trait « maintenant » du planning, `currentZone()` (nom de la zone, Reset, etc.), tout ce qui utilise `weekPosition`.

## Fichiers
- Shared/Models.swift

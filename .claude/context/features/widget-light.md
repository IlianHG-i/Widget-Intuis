# widget-light

## Objectif
Version claire des deux widgets (WidgetKit et panneau du bureau de l'app) qui suit le mode clair / sombre du systeme.

## Decisions
- `Theme.background` (sombre) reste inchange : la fenetre de stats l'utilise et reste toujours sombre.
- Nouveau fond adaptatif `WidgetBackground` (Theme.swift) pour le widget et le panneau.
- `Ink(scheme)` : encre du widget (texte, teintes translucides, texte inverse, contour) a la place des `.white` codes en dur.
- `Theme.textColor(for:_:)` : couleur de temperature pour le texte, assombrie en mode clair (jaune illisible sur blanc). Les remplissages (curseur) gardent `Theme.color(for:)`.
- Panneau du bureau : `preferredColorScheme(.dark)` retire, il suit maintenant le systeme.

## Fichiers
- Widget/Theme.swift, Widget/Views.swift, Widget/IntuisWidget.swift, App/IntuisApp.swift (DesktopRoot)

## TODOs
- Verifier a l'oeil le widget sur le bureau en mode clair (la frise du planning de la semaine n'a pas ete rendue : pas de planning dans l'exemple).

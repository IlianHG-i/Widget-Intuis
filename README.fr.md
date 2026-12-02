<p align="center"><img src="docs/logo.png" width="128" alt="Widget Intuis"></p>

# Widget Intuis

[English](README.md) | **Français**

Pilote tes radiateurs **Intuis Connect** (ex Muller Intuitiv) directement depuis le bureau de ton Mac : température de chaque pièce, réglage de la consigne, planning de la semaine et modes, sans ouvrir l'application mobile.

> Projet personnel et **non officiel**. Il n'est affilié ni à Intuis, ni à Muller, ni à Netatmo. Il s'utilise avec **ton propre compte** Intuis Connect.

## Ce que ça fait

Deux onglets, en haut du widget :

**Actuellement**
- Un curseur vertical par pièce, du bleu (froid, en bas) au rouge (chaud, en haut), en verre translucide.
- Température mesurée en grand, consigne en couleur, indicateur de chauffe et de fenêtre ouverte.
- Un petit repère blanc sur le curseur indique la température mesurée.
- Les valeurs sont arrondies au 0,5 °C, de 10 °C à 25 °C.
- Bouton **Reset** : enlève toutes les valeurs mises à la main, les pièces repartent sur le planning.
- Température extérieure et bouton d'actualisation.

**Planning**
- Ton planning de la semaine : une barre de 24 h par jour (lundi en haut), colorée par zone (Nuit, Comfort, Absent…), avec un trait blanc pour l'heure actuelle.
- Légende des zones présentes dans le planning. Un clic applique la zone à toutes les pièces.
- Modes : **Planning**, **Weekend** et **Hors-gel**.
- **Weekend** : coupe le chauffage pour les week-ends où tu n'es pas là, puis le remet comme avant (voir plus bas).

## Deux façons de l'afficher

| | Panneau bureau | Widget macOS |
|---|---|---|
| Nature | fenêtre sans cadre posée sur le fond d'écran, lancée par l'app (icône dans la barre des menus) | vrai widget WidgetKit, dans la galerie des widgets |
| Réglage de la température | **on glisse le curseur** | on clique à la hauteur voulue |
| Mise à jour | instantanée | gérée par macOS (quelques minutes) |
| Contenu | identique | identique |

Pourquoi deux versions ? macOS n'autorise dans un widget que des clics, pas de glissement. Le panneau bureau contourne cette limite en affichant la même vue dans une fenêtre normale, au niveau du fond d'écran.

Le panneau a une **épingle** en haut à droite : verrouillée (par défaut), glisser un curseur ne déplace jamais le panneau ; déverrouillée, on le déplace en le tirant par le fond.

L'icône thermomètre de la barre des menus permet d'afficher ou masquer le panneau, de le placer au-dessus des fenêtres, de verrouiller sa position, de choisir la palette de couleurs (Vif, Néon, Blanc chaud, Sunset), d'actualiser les données et de lancer l'application au démarrage.

## Installation

Prérequis : macOS 14 ou plus, Xcode, [Homebrew](https://brew.sh) et un compte Intuis Connect.

```bash
brew install xcodegen
git clone https://github.com/IlianHG-i/Widget-Intuis.git
cd Widget-Intuis
cp .env.example .env      # puis remplis .env (voir ci-dessous)
./scripts/install.sh
```

`install.sh` compile l'application, l'installe dans `~/Applications`, l'enregistre auprès de macOS et vérifie que le widget se recharge.

Ensuite :
1. L'icône thermomètre apparaît dans la barre des menus : le panneau s'affiche sur le bureau.
2. Pour le vrai widget : clic droit sur le fond d'écran, **Modifier les widgets**, cherche **Intuis**, ajoute le format moyen.

### Configuration (`.env`)

| Variable | Rôle |
|---|---|
| `INTUIS_USERNAME` | email de ton compte Intuis Connect |
| `INTUIS_PASSWORD` | mot de passe du compte |
| `INTUIS_CLIENT_ID` | identifiant client de l'application officielle Intuis Connect |
| `INTUIS_CLIENT_SECRET` | secret client de l'application officielle |
| `INTUIS_BASE_URL` | `https://app.muller-intuitiv.net` |
| `INTUIS_SCOPE` | `read_muller write_muller` |

Le client id et le secret sont ceux de l'application mobile officielle : ils ne sont pas fournis dans ce dépôt. Les intégrations communautaires (par exemple pour Home Assistant) expliquent comment les retrouver.

> ⚠️ **Sécurité.** Tes identifiants sont lus dans `.env` **au moment de la compilation** et intégrés à l'application (fichier `Shared/Config.generated.swift`, ignoré par git). Ne partage **jamais** l'application compilée, et ne commite jamais `.env`.

## Statistiques

L'app note l'état de chaque pièce dans un fichier CSV (une ligne par pièce, au plus toutes les 5 minutes, ou dès qu'une consigne ou un mode change). Barre des menus → **Statistiques…** ouvre des graphiques sur 1 h / 24 h / 7 jours / 30 jours : températures (mesurée, consigne, extérieure), modes par pièce (zone du planning, manuel, absent, hors-gel) et temps de chauffe estimé par jour.

- Fichier : `~/Library/Containers/com.ilianhg.intuis/Data/Library/Application Support/Intuis/history.csv`
- Colonnes : `timestamp,room_id,room,measured,setpoint,room_mode,heating,open_window,home_mode,zone,outdoor`
- Enregistré par l'app uniquement (pas par le widget WidgetKit) : laisse-la tourner. Le temps de chauffe est une estimation (consigne au-dessus de la mesure). La consommation électrique, elle, n'est pas estimée : elle est lue en direct sur le compte Intuis (kWh par pièce, heures pleines et creuses) et affichée dans les graphiques **Consommation**, avec les mêmes valeurs que l'app officielle.

## Le mode Weekend

Le bouton **Weekend** a trois états, à chaque clic :

1. **Samedi soir** : plus de chauffage du samedi 19h30 au dimanche 19h30.
2. **Vendredi soir aussi** : plus de chauffage dès le vendredi 19h30, jusqu'au dimanche 19h30.
3. **Retour** au planning d'origine.

Il **modifie ton vrai planning Intuis** (il remplace les plages de la fenêtre par la zone « Absent »), puis remet exactement les plages d'origine au troisième clic. Pour que ce soit sûr :
- les plages d'origine sont sauvegardées avant toute modification ;
- après chaque écriture, l'application relit le planning et annule si le résultat ne correspond pas ;
- si la sauvegarde manque, la restauration reprend les plages du vendredi.

Si tu modifies ton planning dans l'application Intuis pendant qu'un week-end est coupé, seules les plages de la fenêtre sont restaurées ; le reste de ton planning est conservé.

## Comment ça marche

L'application parle à l'API cloud d'Intuis (famille Netatmo Energy), avec le compte de l'utilisateur :

- connexion : `POST /oauth2/token` (OAuth2, mot de passe) ;
- lecture : `/api/homesdata` (structure, planning) et `/api/homestatus` (température, consigne) ;
- consignes et retour au planning : `/api/setstate` ;
- mode global : `/api/setthermmode` ;
- planning de la semaine : `/api/synchomeschedule`.

La consommation électrique n'est **pas** accessible avec cette API (les mesures d'énergie sont refusées ou vides).

## Limites connues

- Pas de vrai glissement dans le widget macOS (limite de WidgetKit) : il faut cliquer. Le panneau bureau, lui, se glisse.
- L'application n'est signée qu'en local (signature « ad hoc », sans compte développeur) : pas de partage de données entre l'app et le widget, d'où les identifiants compilés dans le binaire.
- Une seule maison, le planning de chauffage sélectionné, plage de réglage de 10 à 25 °C.
- Le widget ne se met à jour que selon le rythme décidé par macOS.

## Développement

```
App/        application (barre des menus, panneau bureau avec curseurs glissables)
Widget/     extension WidgetKit et vues SwiftUI partagées (curseurs, planning, thème)
Shared/     client API, modèles, actions, mode Weekend, stockage local
scripts/    build.sh, dev.sh, install.sh, gen_config.py, probe.py
project.yml description du projet Xcode (XcodeGen)
```

| Commande | Effet |
|---|---|
| `./scripts/dev.sh` | compile et relance **seulement l'app** (le panneau) : boucle de développement rapide |
| `./scripts/install.sh` | compile, installe et met à jour le widget macOS |
| `python3 scripts/probe.py` | teste la connexion et affiche les pièces, sans rien modifier |

Règles à respecter pour mettre à jour le widget macOS sans le casser :
- ne pas changer le `kind` (`IntuisMediumWidget`) ni les tailles prises en charge sans nécessité : macOS garde des instances fantômes qui font échouer les rechargements ;
- chaque compilation reçoit un numéro de version unique, sinon macOS garde l'ancienne description du widget ;
- ne pas redémarrer le service des widgets juste après l'installation : `install.sh` vérifie dans les journaux de macOS que le rechargement a réussi, et ne relance des processus qu'en cas d'échec.

Branches : `feat/…`, `fix/…`, `chore/…`, `docs/…` ; commits courts, au format [Conventional Commits](https://www.conventionalcommits.org/fr/).

## Crédits

Le fonctionnement de l'API a été compris en lisant le code de l'intégration communautaire [jerome-gr/intuis](https://github.com/jerome-gr/intuis) pour Home Assistant, puis vérifié sur un compte réel. Aucun code n'en est repris.

## Licence

[MIT](LICENSE). Le logiciel est fourni tel quel, sans garantie : il modifie les réglages de ton chauffage et ton planning Intuis, utilise-le à tes risques.

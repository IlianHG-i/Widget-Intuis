# Serveur de stats (facultatif)

> **Il n'existe pas de serveur central.** Ce dossier est un modèle : chacun héberge **son propre** serveur, avec **ses** identifiants Intuis et **sa** clé d'API. L'app n'a aucune adresse de serveur par défaut : tu la saisis toi-même dans les réglages.

Petit conteneur Docker (Python, sans dépendance) qui interroge Intuis en continu, garde l'historique dans SQLite et le sert à l'app. Il évite les trous quand le Mac est éteint.

## Installer

```bash
cd server
cp .env.example .env     # remplir API_KEY (openssl rand -hex 24) et les identifiants Intuis
docker compose up -d --build
```

Par défaut le port `8787` n'est publié que sur `127.0.0.1` du serveur : **rien n'est exposé**. Pour y accéder depuis le Mac, passe par un tunnel SSH (`ssh -N -L 8787:127.0.0.1:8787 utilisateur@serveur`) ou mets `BIND_ADDR` à l'IP locale du serveur (réseau de la maison seulement). Ne le mets jamais derrière un reverse proxy public.

## API

Clé dans l'en-tête `X-API-Key` (sauf `/health`).

| Route | Rôle |
|---|---|
| `GET /health` | `{"ok": true}` |
| `GET /history.csv?since=<secondes Unix>` | relevés au format CSV de l'app (horodatage UTC) |
| `POST /import` | corps = CSV, ajoute les lignes (doublons ignorés) |

## Dans l'app

Fenêtre **Statistiques** → icône serveur : adresse (ex. `http://127.0.0.1:8787` avec le tunnel) et clé. L'adresse et la clé restent dans les réglages de l'app, jamais dans le code. Si le serveur est injoignable, l'app retombe sur le CSV local. Le bouton « Envoyer le CSV local » pousse l'historique local vers le serveur.

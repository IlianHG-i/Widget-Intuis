#!/usr/bin/env python3
"""Teste le login Intuis et affiche homesdata / homestatus (stdlib uniquement)."""
import json, sys, urllib.parse, urllib.request, urllib.error
from pathlib import Path

def load_env():
    env = {}
    for line in (Path(__file__).resolve().parent.parent / ".env").read_text().splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip()
    return env

def call(url, data=None, token=None):
    headers = {"Content-Type": "application/x-www-form-urlencoded"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    body = urllib.parse.urlencode(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code} sur {url}\n{e.read().decode()[:500]}", file=sys.stderr)
        sys.exit(1)

env = load_env()
if not env.get("INTUIS_USERNAME") or not env.get("INTUIS_PASSWORD"):
    sys.exit("Remplis INTUIS_USERNAME et INTUIS_PASSWORD dans .env")
base = env["INTUIS_BASE_URL"].rstrip("/")

tok = call(f"{base}/oauth2/token", {
    "grant_type": "password",
    "client_id": env["INTUIS_CLIENT_ID"],
    "client_secret": env["INTUIS_CLIENT_SECRET"],
    "username": env["INTUIS_USERNAME"],
    "password": env["INTUIS_PASSWORD"],
    "scope": env["INTUIS_SCOPE"],
    "user_prefix": "muller",
})
print("Login OK, scope:", tok.get("scope"), "| expire dans", tok.get("expires_in"), "s")
access = tok["access_token"]

homes = call(f"{base}/api/homesdata", {}, access)
Path(__file__).resolve().parent.parent.joinpath("homesdata.json").write_text(json.dumps(homes, indent=2))
for h in homes["body"]["homes"]:
    print("Maison:", h.get("name"), h["id"], "-", len(h.get("rooms", [])), "pieces")
    status = call(f"{base}/api/homestatus", {"home_id": h["id"]}, access)
    Path(__file__).resolve().parent.parent.joinpath("homestatus.json").write_text(json.dumps(status, indent=2))
    for r in status["body"]["home"].get("rooms", []):
        print("  piece", r["id"], "mesure:", r.get("therm_measured_temperature"), "consigne:", r.get("therm_setpoint_temperature"), r.get("therm_setpoint_mode"))
print("Reponses completes sauvegardees: homesdata.json, homestatus.json")

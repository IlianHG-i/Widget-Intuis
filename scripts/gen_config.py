#!/usr/bin/env python3
"""Lit .env et genere Shared/Config.generated.swift (ignore par git)."""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
env = {}
for line in (root / ".env").read_text().splitlines():
    line = line.strip()
    if line and not line.startswith("#") and "=" in line:
        k, v = line.split("=", 1)
        env[k.strip()] = v.strip()

def lit(key):
    if key not in env or not env[key]:
        raise SystemExit(f"{key} manquant dans .env")
    return json.dumps(env[key], ensure_ascii=False)

out = f"""// Genere par scripts/gen_config.py - ne pas commiter
enum Config {{
    static let username = {lit("INTUIS_USERNAME")}
    static let password = {lit("INTUIS_PASSWORD")}
    static let clientId = {lit("INTUIS_CLIENT_ID")}
    static let clientSecret = {lit("INTUIS_CLIENT_SECRET")}
    static let baseURL = {lit("INTUIS_BASE_URL")}
    static let scope = {lit("INTUIS_SCOPE")}
}}
"""
target = root / "Shared" / "Config.generated.swift"
if not target.exists() or target.read_text() != out:
    target.write_text(out)
print("Config generee")

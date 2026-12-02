#!/usr/bin/env python3
"""Serveur de stats Intuis : collecte en continu l'etat des pieces, le garde dans SQLite et le sert a l'app.

- Collecte : meme logique que l'app (un releve toutes les MIN_INTERVAL secondes, ou des qu'une consigne / un mode change).
- API (cle obligatoire dans l'en-tete X-API-Key, sauf /health) :
    GET  /health                 -> {"ok": true}
    GET  /history.csv?since=TS   -> releves depuis TS (secondes Unix), meme format que le CSV de l'app
    POST /import                 -> ajoute des lignes CSV (doublons ignores), pour y envoyer l'historique local
Stdlib uniquement, aucune dependance.
"""
import csv, hmac, io, json, os, sqlite3, sys, threading, time, urllib.error, urllib.parse, urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from zoneinfo import ZoneInfo

HEADER = ["timestamp", "room_id", "room", "measured", "setpoint", "room_mode", "heating",
          "open_window", "home_mode", "zone", "outdoor", "presence", "anticipating", "wifi"]

DATA_DIR = os.environ.get("DATA_DIR", "/data")
API_KEY = os.environ.get("API_KEY", "")
POLL_SECONDS = int(os.environ.get("POLL_SECONDS", "30"))
MIN_INTERVAL = int(os.environ.get("MIN_INTERVAL", "300"))
COLLECT = os.environ.get("COLLECT", "1") == "1"
PORT = int(os.environ.get("PORT", "8787"))
MAX_BODY = 20 * 1024 * 1024

db_lock = threading.Lock()


def log(*a):
    print(datetime.now().strftime("%Y-%m-%d %H:%M:%S"), *a, flush=True)


# --------------------------------------------------------------------------- stockage

def db():
    c = sqlite3.connect(os.path.join(DATA_DIR, "stats.db"), timeout=30)
    c.execute("PRAGMA journal_mode=WAL")
    return c


def init_db():
    os.makedirs(DATA_DIR, exist_ok=True)
    with db_lock, db() as c:
        c.execute("""CREATE TABLE IF NOT EXISTS samples (
            ts INTEGER NOT NULL, room_id TEXT NOT NULL, room TEXT NOT NULL,
            measured REAL, setpoint REAL, room_mode TEXT NOT NULL DEFAULT '',
            heating INTEGER NOT NULL DEFAULT 0, open_window INTEGER NOT NULL DEFAULT 0,
            home_mode TEXT NOT NULL DEFAULT '', zone TEXT NOT NULL DEFAULT '', outdoor REAL,
            PRIMARY KEY (ts, room_id))""")
        # Colonnes ajoutees apres coup (base existante : on complete sans rien perdre)
        have = {r[1] for r in c.execute("PRAGMA table_info(samples)")}
        for col, typ in (("presence", "INTEGER"), ("anticipating", "INTEGER"), ("wifi", "INTEGER")):
            if col not in have:
                c.execute(f"ALTER TABLE samples ADD COLUMN {col} {typ}")


COLUMNS = ("ts, room_id, room, measured, setpoint, room_mode, heating, open_window, home_mode, zone, outdoor, "
           "presence, anticipating, wifi")


def insert_rows(rows):
    """rows : tuples (ts, room_id, room, measured, setpoint, room_mode, heating, open_window, home_mode, zone,
    outdoor, presence, anticipating, wifi)."""
    with db_lock, db() as c:
        before = c.total_changes
        c.executemany(f"INSERT OR IGNORE INTO samples ({COLUMNS}) VALUES ({','.join('?' * 14)})", rows)
        return c.total_changes - before


def num(v):
    return "" if v is None else f"{v:.1f}"


def flag(v):
    return "" if v is None else str(int(v))


def fint(s):
    try:
        return int(s) if s not in ("", None) else None
    except ValueError:
        return None


def export_csv(since):
    out = io.StringIO()
    w = csv.writer(out, lineterminator="\n")
    w.writerow(HEADER)
    with db_lock, db() as c:
        for r in c.execute(f"SELECT {COLUMNS} FROM samples WHERE ts >= ? ORDER BY ts, room", (since,)):
            ts, rid, room, meas, sp, rmode, heat, ow, hmode, zone, outd, pres, anti, wifi = r
            w.writerow([datetime.fromtimestamp(ts, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        rid, room, num(meas), num(sp), rmode, heat, ow, hmode, zone, num(outd),
                        flag(pres), flag(anti), "" if wifi is None else wifi])
    return out.getvalue()


def fnum(s):
    try:
        return float(s) if s not in ("", None) else None
    except ValueError:
        return None


def import_csv(text):
    rows = []
    for rec in csv.DictReader(io.StringIO(text)):
        try:
            ts = int(datetime.fromisoformat(rec["timestamp"].replace("Z", "+00:00")).timestamp())
            rows.append((ts, rec["room_id"], rec["room"], fnum(rec["measured"]), fnum(rec["setpoint"]),
                         rec.get("room_mode", ""), int(rec.get("heating") or 0), int(rec.get("open_window") or 0),
                         rec.get("home_mode", ""), rec.get("zone", ""), fnum(rec.get("outdoor")),
                         fint(rec.get("presence")), fint(rec.get("anticipating")), fint(rec.get("wifi"))))
        except (KeyError, ValueError):
            continue
    return len(rows), insert_rows(rows)


# --------------------------------------------------------------------------- collecte Intuis

class Intuis:
    def __init__(self):
        self.base = os.environ["INTUIS_BASE_URL"].rstrip("/")
        self.token, self.expires = None, 0

    def _post(self, path, data, token=None):
        h = {"Content-Type": "application/x-www-form-urlencoded"}
        if token:
            h["Authorization"] = f"Bearer {token}"
        req = urllib.request.Request(self.base + path, data=urllib.parse.urlencode(data).encode(), headers=h)
        with urllib.request.urlopen(req, timeout=25) as r:
            return json.load(r)

    def _login(self):
        e = os.environ
        t = self._post("/oauth2/token", {
            "grant_type": "password", "client_id": e["INTUIS_CLIENT_ID"], "client_secret": e["INTUIS_CLIENT_SECRET"],
            "username": e["INTUIS_USERNAME"], "password": e["INTUIS_PASSWORD"], "scope": e["INTUIS_SCOPE"],
            "user_prefix": "muller"})
        self.token = t["access_token"]
        self.expires = time.time() + float(t.get("expires_in", 10800)) - 120

    def call(self, path, data):
        if not self.token or time.time() > self.expires:
            self._login()
        try:
            return self._post(path, data, self.token)
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                self._login()
                return self._post(path, data, self.token)
            raise

    def snapshot(self):
        homes = self.call("/api/homesdata", {})["body"]["homes"]
        home = homes[0]
        st = self.call("/api/homestatus", {"home_id": home["id"]})["body"]["home"]
        s_rooms = {r["id"]: r for r in st.get("rooms", [])}
        outdoor = next((m["outdoor_temperature"] for m in st.get("modules", []) if "outdoor_temperature" in m), None)

        rooms = []
        for r in home.get("rooms", []):
            s = s_rooms.get(r["id"], {})
            rooms.append({"id": r["id"], "name": r.get("name", r["id"]),
                          "measured": s.get("therm_measured_temperature"), "setpoint": s.get("therm_setpoint_temperature"),
                          "mode": s.get("therm_setpoint_mode", "home"), "open": bool(s.get("open_window", False)),
                          "presence": s.get("presence"), "anticipating": s.get("anticipating")})

        scheds = home.get("therm_schedules", [])
        sched = next((x for x in scheds if x.get("selected")), scheds[0] if scheds else {})
        zones = {z["id"]: z.get("name", f"Zone {z['id']}") for z in sched.get("zones", [])}
        timetable = sorted(((t["m_offset"], t["zone_id"]) for t in sched.get("timetable", [])))
        tz = ZoneInfo(home.get("timezone", "Europe/Paris"))
        now = datetime.now(tz)
        week_min = now.weekday() * 1440 + now.hour * 60 + now.minute   # lundi 00:00 = 0
        zone = ""
        if timetable:
            cur = [t for t in timetable if t[0] <= week_min]
            zone = zones.get((cur[-1] if cur else timetable[-1])[1], "")
        wifi = next((m["wifi_strength"] for m in st.get("modules", []) if "wifi_strength" in m), None)
        return {"mode": home.get("therm_mode", "schedule"), "zone": zone, "outdoor": outdoor, "wifi": wifi, "rooms": rooms}


def collector():
    client = Intuis()
    last_ts, last_sig = 0, ""
    while True:
        try:
            snap = client.snapshot()
            sig = snap["mode"] + "|" + ",".join(
                f"{r['id']}:{r['setpoint']}:{r['mode']}:{_heating(r)}" for r in snap["rooms"])
            now = int(time.time())
            if sig != last_sig or now - last_ts >= MIN_INTERVAL:
                rows = [(now, r["id"], r["name"], r["measured"], r["setpoint"], r["mode"], int(_heating(r)),
                         int(r["open"]), snap["mode"], snap["zone"], snap["outdoor"],
                         None if r["presence"] is None else int(bool(r["presence"])),
                         None if r["anticipating"] is None else int(bool(r["anticipating"])),
                         snap["wifi"]) for r in snap["rooms"]]
                insert_rows(rows)
                last_ts, last_sig = now, sig
                log(f"releve : {len(rows)} pieces")
            time.sleep(POLL_SECONDS)
        except Exception as e:   # reseau, 5xx, etc. : on reessaie plus tard
            log("collecte en erreur :", repr(e)[:200])
            time.sleep(min(POLL_SECONDS * 4, 300))


def _heating(r):
    return r["measured"] is not None and r["setpoint"] is not None and r["setpoint"] > r["measured"] + 0.2


# --------------------------------------------------------------------------- API HTTP

class Handler(BaseHTTPRequestHandler):
    server_version = "intuis-stats"

    def log_message(self, fmt, *args):   # pas de journal d'acces (pas d'IP / de cle dans les logs)
        pass

    def _send(self, code, body, ctype="application/json"):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _authorized(self):
        key = self.headers.get("X-API-Key", "")
        if API_KEY and hmac.compare_digest(key.encode(), API_KEY.encode()):
            return True
        time.sleep(1)   # ralentit les essais de cle
        self._send(401, '{"error":"unauthorized"}')
        return False

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        if url.path == "/health":
            return self._send(200, '{"ok":true}')
        if url.path == "/history.csv":
            if not self._authorized():
                return
            q = urllib.parse.parse_qs(url.query)
            since = int(float(q.get("since", ["0"])[0] or 0))
            return self._send(200, export_csv(since), "text/csv; charset=utf-8")
        self._send(404, '{"error":"not found"}')

    def do_POST(self):
        if urllib.parse.urlparse(self.path).path != "/import":
            return self._send(404, '{"error":"not found"}')
        if not self._authorized():
            return
        n = int(self.headers.get("Content-Length", "0"))
        if n <= 0 or n > MAX_BODY:
            return self._send(413, '{"error":"body size"}')
        seen, added = import_csv(self.rfile.read(n).decode("utf-8", "replace"))
        log(f"import : {seen} lignes lues, {added} ajoutees")
        self._send(200, json.dumps({"read": seen, "added": added}))


def main():
    if not API_KEY or len(API_KEY) < 16:
        sys.exit("API_KEY manquante ou trop courte (16 caracteres minimum)")
    init_db()
    if COLLECT:
        threading.Thread(target=collector, daemon=True).start()
    log(f"ecoute sur :{PORT} (collecte {'active' if COLLECT else 'desactivee'})")
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()

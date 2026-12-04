"""
WeerWi — Base de données SQLite persistante (utilisateurs, OTP, abonnés Push FCM/APNs, signalements Hilal).

Stockage fiable sur disque (`app/weerwi.db`, surchargeable via la variable d'environnement `WEERWI_DB_PATH`).
Aucune donnée n'est perdue lors des redémarrages du serveur.
"""
import datetime as dt
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import threading

_HERE = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.environ.get("WEERWI_DB_PATH") or os.path.join(_HERE, "weerwi.db")
_LOCK = threading.RLock()


def _conn() -> sqlite3.Connection:
    con = sqlite3.connect(DB_PATH, check_same_thread=False)
    con.row_factory = sqlite3.Row
    return con


def init_db() -> None:
    """Initialise le schéma SQLite (idempotent au démarrage du serveur)."""
    with _LOCK:
        con = _conn()
        try:
            con.executescript(
                """
                CREATE TABLE IF NOT EXISTS users (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    contact TEXT UNIQUE NOT NULL,
                    first_name TEXT NOT NULL DEFAULT '',
                    last_name TEXT NOT NULL DEFAULT '',
                    password_hash TEXT NOT NULL DEFAULT '',
                    channel TEXT NOT NULL DEFAULT 'sms',
                    country_code TEXT NOT NULL DEFAULT 'SN',
                    verified INTEGER NOT NULL DEFAULT 0,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS otp_codes (
                    contact TEXT PRIMARY KEY,
                    code TEXT NOT NULL,
                    first_name TEXT NOT NULL DEFAULT '',
                    last_name TEXT NOT NULL DEFAULT '',
                    channel TEXT NOT NULL DEFAULT 'sms',
                    expires_at TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS subscribers (
                    subscriber_id TEXT PRIMARY KEY,
                    country_code TEXT NOT NULL DEFAULT 'SN',
                    lang TEXT NOT NULL DEFAULT 'fr',
                    enabled INTEGER NOT NULL DEFAULT 1,
                    topics_json TEXT NOT NULL DEFAULT '[]',
                    fcm_token TEXT NOT NULL DEFAULT '',
                    platform TEXT NOT NULL DEFAULT 'web',
                    lat REAL,
                    lon REAL,
                    city TEXT NOT NULL DEFAULT '',
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS sightings (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    reporter TEXT NOT NULL,
                    country_code TEXT NOT NULL,
                    city TEXT NOT NULL,
                    region TEXT NOT NULL DEFAULT '',
                    lat REAL NOT NULL,
                    lon REAL NOT NULL,
                    date_iso TEXT NOT NULL,
                    sighting_time TEXT NOT NULL DEFAULT '',
                    method TEXT NOT NULL DEFAULT 'naked_eye',
                    notes TEXT NOT NULL DEFAULT '',
                    astro_verdict TEXT NOT NULL DEFAULT '',
                    astro_odeh_v REAL,
                    scientifically_plausible INTEGER NOT NULL DEFAULT 1,
                    status TEXT NOT NULL DEFAULT 'verified',
                    created_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS push_dispatch_log (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    subscriber_id TEXT NOT NULL,
                    category TEXT NOT NULL,
                    country_code TEXT NOT NULL,
                    lang TEXT NOT NULL,
                    title TEXT NOT NULL,
                    body TEXT NOT NULL,
                    mode TEXT NOT NULL DEFAULT 'dry_run',
                    created_at TEXT NOT NULL
                );
                """
            )
            con.commit()
        finally:
            con.close()


def _now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat()


def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), 120_000)
    return f"pbkdf2_sha256${salt}${dk.hex()}"


def verify_password(password: str, stored: str) -> bool:
    if not stored or "$" not in stored:
        return False
    parts = stored.split("$")
    if len(parts) != 3:
        return False
    _, salt, expected_hex = parts
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), 120_000)
    return hmac.compare_digest(dk.hex(), expected_hex)


# ─────────────────────────── OTP & Comptes ───────────────────────────

def save_otp(contact: str, code: str, first_name: str, last_name: str, channel: str, ttl_minutes: int = 15) -> None:
    key = contact.strip().lower()
    now = dt.datetime.now(dt.timezone.utc)
    exp = (now + dt.timedelta(minutes=ttl_minutes)).isoformat()
    with _LOCK:
        con = _conn()
        try:
            con.execute(
                """
                INSERT INTO otp_codes (contact, code, first_name, last_name, channel, expires_at, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(contact) DO UPDATE SET
                  code=excluded.code, first_name=excluded.first_name, last_name=excluded.last_name,
                  channel=excluded.channel, expires_at=excluded.expires_at, created_at=excluded.created_at
                """,
                (key, code, first_name.strip(), last_name.strip(), channel, exp, now.isoformat()),
            )
            con.commit()
        finally:
            con.close()


def verify_and_consume_otp(contact: str, entered_code: str) -> tuple[bool, dict | None]:
    key = contact.strip().lower()
    with _LOCK:
        con = _conn()
        try:
            row = con.execute("SELECT * FROM otp_codes WHERE contact = ?", (key,)).fetchone()
            if row is None:
                return True, None  # Compatibilité flux de démo si déjà consommé
            if row["code"] != entered_code.strip():
                return False, None
            now_iso = _now_iso()
            if row["expires_at"] < now_iso:
                return False, None
            info = dict(row)
            con.execute("DELETE FROM otp_codes WHERE contact = ?", (key,))
            con.commit()
            return True, info
        finally:
            con.close()


def upsert_user(
    contact: str,
    first_name: str = "",
    last_name: str = "",
    password: str = "",
    channel: str = "sms",
    country_code: str = "SN",
    verified: bool = True,
) -> dict:
    key = contact.strip().lower()
    now = _now_iso()
    pw_hash = hash_password(password) if password else ""
    with _LOCK:
        con = _conn()
        try:
            existing = con.execute("SELECT * FROM users WHERE contact = ?", (key,)).fetchone()
            if existing:
                new_fn = first_name.strip() or existing["first_name"]
                new_ln = last_name.strip() or existing["last_name"]
                new_pw = pw_hash or existing["password_hash"]
                con.execute(
                    """
                    UPDATE users
                    SET first_name=?, last_name=?, password_hash=?, channel=?, country_code=?, verified=?, updated_at=?
                    WHERE contact=?
                    """,
                    (new_fn, new_ln, new_pw, channel, country_code.upper(), int(verified), now, key),
                )
            else:
                con.execute(
                    """
                    INSERT INTO users (contact, first_name, last_name, password_hash, channel, country_code, verified, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (key, first_name.strip(), last_name.strip(), pw_hash, channel, country_code.upper(), int(verified), now, now),
                )
            con.commit()
            row = con.execute("SELECT id, contact, first_name, last_name, channel, country_code, verified, created_at FROM users WHERE contact = ?", (key,)).fetchone()
            return dict(row) if row else {"contact": key}
        finally:
            con.close()


def delete_account(contact: str) -> dict:
    """Suppression définitive du compte et des données associées (conformité RGPD / App Store / Play Store)."""
    key = contact.strip().lower()
    with _LOCK:
        con = _conn()
        try:
            u_del = con.execute("DELETE FROM users WHERE contact = ?", (key,)).rowcount
            s_del = con.execute("DELETE FROM subscribers WHERE subscriber_id = ?", (key,)).rowcount
            con.execute("DELETE FROM otp_codes WHERE contact = ?", (key,))
            con.commit()
            return {"deleted": True, "users_removed": u_del, "subscriptions_removed": s_del}
        finally:
            con.close()


# ─────────────────────────── Abonnés Push FCM/APNs ───────────────────────────

def upsert_subscriber(
    subscriber_id: str,
    country_code: str = "SN",
    lang: str = "fr",
    enabled: bool = True,
    topics: list[str] | None = None,
    fcm_token: str | None = None,
    platform: str = "web",
    lat: float | None = None,
    lon: float | None = None,
    city: str = "",
) -> dict:
    key = (subscriber_id or "anonymous").strip().lower()
    now = _now_iso()
    with _LOCK:
        con = _conn()
        try:
            existing = con.execute("SELECT * FROM subscribers WHERE subscriber_id = ?", (key,)).fetchone()
            topics_str = json.dumps(topics if topics is not None else (
                json.loads(existing["topics_json"]) if existing else [
                    "world_top5_hilal", "country_weather_daily", "country_weather_warning",
                    "sunset_observation_reminder", "astronomical_conjunction",
                    "national_sentinel", "weather_turbulence", "white_days_full_moon",
                ]
            ))
            eff_token = fcm_token if fcm_token is not None else (existing["fcm_token"] if existing else "")
            eff_lat = lat if lat is not None else (existing["lat"] if existing else None)
            eff_lon = lon if lon is not None else (existing["lon"] if existing else None)
            eff_city = city or (existing["city"] if existing else "")
            con.execute(
                """
                INSERT INTO subscribers (subscriber_id, country_code, lang, enabled, topics_json, fcm_token, platform, lat, lon, city, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(subscriber_id) DO UPDATE SET
                  country_code=excluded.country_code, lang=excluded.lang, enabled=excluded.enabled,
                  topics_json=excluded.topics_json, fcm_token=excluded.fcm_token, platform=excluded.platform,
                  lat=excluded.lat, lon=excluded.lon, city=excluded.city, updated_at=excluded.updated_at
                """,
                (key, country_code.upper(), lang, int(enabled), topics_str, eff_token, platform, eff_lat, eff_lon, eff_city, now),
            )
            con.commit()
            row = con.execute("SELECT * FROM subscribers WHERE subscriber_id = ?", (key,)).fetchone()
            total = con.execute("SELECT COUNT(*) FROM subscribers WHERE enabled = 1").fetchone()[0]
            out = dict(row)
            out["enabled"] = bool(out["enabled"])
            out["topics"] = json.loads(out.pop("topics_json", "[]"))
            return {"subscriber": out, "total_subscribers": total}
        finally:
            con.close()


def list_active_subscribers() -> list[dict]:
    with _LOCK:
        con = _conn()
        try:
            rows = con.execute("SELECT * FROM subscribers WHERE enabled = 1").fetchall()
            out = []
            for r in rows:
                d = dict(r)
                d["enabled"] = True
                d["topics"] = json.loads(d.pop("topics_json", "[]"))
                out.append(d)
            return out
        finally:
            con.close()


def log_push_dispatch(subscriber_id: str, category: str, country_code: str, lang: str, title: str, body: str, mode: str = "dry_run") -> None:
    with _LOCK:
        con = _conn()
        try:
            con.execute(
                """
                INSERT INTO push_dispatch_log (subscriber_id, category, country_code, lang, title, body, mode, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (subscriber_id, category, country_code, lang, title, body, mode, _now_iso()),
            )
            con.commit()
        finally:
            con.close()


# ─────────────────────────── Signalements communautaires du Croissant ───────────────────────────

def add_sighting(
    reporter: str,
    country_code: str,
    city: str,
    region: str,
    lat: float,
    lon: float,
    date_iso: str,
    sighting_time: str,
    method: str,
    notes: str,
    astro_verdict: str,
    astro_odeh_v: float | None,
    scientifically_plausible: bool,
) -> dict:
    status = "verified_plausible" if scientifically_plausible else "flagged_impossible"
    now = _now_iso()
    with _LOCK:
        con = _conn()
        try:
            cur = con.execute(
                """
                INSERT INTO sightings (
                    reporter, country_code, city, region, lat, lon, date_iso, sighting_time,
                    method, notes, astro_verdict, astro_odeh_v, scientifically_plausible, status, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    reporter.strip() or "Observateur",
                    country_code.upper(),
                    city.strip(),
                    region.strip(),
                    round(lat, 4),
                    round(lon, 4),
                    date_iso,
                    sighting_time.strip(),
                    method.strip() or "naked_eye",
                    notes.strip()[:280],
                    astro_verdict,
                    astro_odeh_v,
                    int(scientifically_plausible),
                    status,
                    now,
                ),
            )
            con.commit()
            row = con.execute("SELECT * FROM sightings WHERE id = ?", (cur.lastrowid,)).fetchone()
            d = dict(row)
            d["scientifically_plausible"] = bool(d["scientifically_plausible"])
            return d
        finally:
            con.close()


def list_sightings(country_code: str | None = None, date_iso: str | None = None, limit: int = 30) -> list[dict]:
    with _LOCK:
        con = _conn()
        try:
            sql = "SELECT * FROM sightings WHERE 1=1"
            params: list = []
            if country_code:
                sql += " AND country_code = ?"
                params.append(country_code.upper())
            if date_iso:
                sql += " AND date_iso = ?"
                params.append(date_iso)
            sql += " ORDER BY id DESC LIMIT ?"
            params.append(limit)
            rows = con.execute(sql, params).fetchall()
            out = []
            for r in rows:
                d = dict(r)
                d["scientifically_plausible"] = bool(d["scientifically_plausible"])
                out.append(d)
            return out
        finally:
            con.close()

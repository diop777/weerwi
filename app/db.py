"""
WeerWi — Couche de persistance Dual-Engine (PostgreSQL en production + SQLite en local).

- Si la variable d'environnement `DATABASE_URL` commence par `postgres://` ou `postgresql://`,
  WeerWi utilise automatiquement PostgreSQL (persistant sur Render, Railway, Supabase, AWS RDS, Docker).
- Sinon, WeerWi utilise SQLite sur disque (`app/weerwi.db` ou `WEERWI_DB_PATH`).

Inclut également :
- Cache persistant clé/valeur (`kv_cache`) avec TTL pour protéger Photon / Open-Meteo contre le rate-limit.
- Journalisation intégrée des erreurs client (`client_errors`) pour le monitoring open-source sans frais.
"""
import datetime as dt
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import threading
import time
from typing import Any

_HERE = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.environ.get("WEERWI_DB_PATH") or os.path.join(_HERE, "weerwi.db")
DATABASE_URL = (os.environ.get("DATABASE_URL") or "").strip()
_LOCK = threading.RLock()

_USE_PG = DATABASE_URL.startswith("postgres://") or DATABASE_URL.startswith("postgresql://")
_psycopg2 = None
_pg_extras = None
if _USE_PG:
    try:
        import psycopg2 as _psycopg2  # type: ignore
        import psycopg2.extras as _pg_extras  # type: ignore
    except ImportError:
        _USE_PG = False


def db_engine_info() -> dict[str, Any]:
    return {
        "engine": "postgresql" if _USE_PG else "sqlite",
        "persistent_cloud": _USE_PG,
        "path": None if _USE_PG else DB_PATH,
    }


class _UnifiedConn:
    """Adaptateur léger unifiant l'API sqlite3 (`?`) et psycopg2 (`%s`) avec lignes dictionnaire."""

    def __init__(self, raw: Any, is_pg: bool):
        self._raw = raw
        self._is_pg = is_pg

    def execute(self, sql: str, params: tuple | list | None = None):
        if self._is_pg:
            pg_sql = sql.replace("?", "%s")
            cur = self._raw.cursor(cursor_factory=_pg_extras.RealDictCursor)
            cur.execute(pg_sql, params or ())
            return cur
        return self._raw.execute(sql, params or ())

    def commit(self) -> None:
        self._raw.commit()

    def close(self) -> None:
        self._raw.close()


def _conn() -> _UnifiedConn:
    if _USE_PG and _psycopg2 is not None:
        dsn = DATABASE_URL.replace("postgres://", "postgresql://", 1) if DATABASE_URL.startswith("postgres://") else DATABASE_URL
        raw = _psycopg2.connect(dsn)
        return _UnifiedConn(raw, True)
    raw = sqlite3.connect(DB_PATH, check_same_thread=False)
    raw.row_factory = sqlite3.Row
    return _UnifiedConn(raw, False)


def _ddl_statements(is_pg: bool) -> list[str]:
    pk_auto = "SERIAL PRIMARY KEY" if is_pg else "INTEGER PRIMARY KEY AUTOINCREMENT"
    real_t = "DOUBLE PRECISION" if is_pg else "REAL"
    return [
        f"""
        CREATE TABLE IF NOT EXISTS users (
            id {pk_auto},
            contact TEXT UNIQUE NOT NULL,
            first_name TEXT NOT NULL DEFAULT '',
            last_name TEXT NOT NULL DEFAULT '',
            password_hash TEXT NOT NULL DEFAULT '',
            channel TEXT NOT NULL DEFAULT 'sms',
            country_code TEXT NOT NULL DEFAULT 'SN',
            verified INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        )
        """,
        """
        CREATE TABLE IF NOT EXISTS otp_codes (
            contact TEXT PRIMARY KEY,
            code TEXT NOT NULL,
            first_name TEXT NOT NULL DEFAULT '',
            last_name TEXT NOT NULL DEFAULT '',
            channel TEXT NOT NULL DEFAULT 'sms',
            expires_at TEXT NOT NULL,
            created_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS subscribers (
            subscriber_id TEXT PRIMARY KEY,
            country_code TEXT NOT NULL DEFAULT 'SN',
            lang TEXT NOT NULL DEFAULT 'fr',
            enabled INTEGER NOT NULL DEFAULT 1,
            topics_json TEXT NOT NULL DEFAULT '[]',
            fcm_token TEXT NOT NULL DEFAULT '',
            platform TEXT NOT NULL DEFAULT 'web',
            lat {real_t},
            lon {real_t},
            city TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS sightings (
            id {pk_auto},
            reporter TEXT NOT NULL,
            country_code TEXT NOT NULL,
            city TEXT NOT NULL,
            region TEXT NOT NULL DEFAULT '',
            lat {real_t} NOT NULL,
            lon {real_t} NOT NULL,
            date_iso TEXT NOT NULL,
            sighting_time TEXT NOT NULL DEFAULT '',
            method TEXT NOT NULL DEFAULT 'naked_eye',
            notes TEXT NOT NULL DEFAULT '',
            astro_verdict TEXT NOT NULL DEFAULT '',
            astro_odeh_v {real_t},
            scientifically_plausible INTEGER NOT NULL DEFAULT 1,
            status TEXT NOT NULL DEFAULT 'verified',
            created_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS push_dispatch_log (
            id {pk_auto},
            subscriber_id TEXT NOT NULL,
            category TEXT NOT NULL,
            country_code TEXT NOT NULL,
            lang TEXT NOT NULL,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            mode TEXT NOT NULL DEFAULT 'dry_run',
            created_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS kv_cache (
            cache_key TEXT PRIMARY KEY,
            payload_json TEXT NOT NULL,
            expires_at {real_t} NOT NULL,
            updated_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS client_errors (
            id {pk_auto},
            platform TEXT NOT NULL DEFAULT 'unknown',
            app_version TEXT NOT NULL DEFAULT '',
            error_type TEXT NOT NULL DEFAULT 'exception',
            message TEXT NOT NULL,
            stack_trace TEXT NOT NULL DEFAULT '',
            context_json TEXT NOT NULL DEFAULT '{{}}',
            created_at TEXT NOT NULL
        )
        """,
        f"""
        CREATE TABLE IF NOT EXISTS hilal_photos (
            id {pk_auto},
            photo_id TEXT NOT NULL UNIQUE,
            photo_url TEXT NOT NULL,
            reporter TEXT NOT NULL DEFAULT 'Observateur',
            country_code TEXT NOT NULL,
            city TEXT NOT NULL,
            lat {real_t} NOT NULL,
            lon {real_t} NOT NULL,
            date_iso TEXT NOT NULL,
            zoom_level {real_t} NOT NULL DEFAULT 1.0,
            ai_confidence INTEGER NOT NULL DEFAULT 0,
            exceeded_model INTEGER NOT NULL DEFAULT 0,
            reason TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL
        )
        """,
    ]


def init_db() -> None:
    """Initialise le schéma PostgreSQL ou SQLite et purge le cache expiré (idempotent au démarrage)."""
    with _LOCK:
        con = _conn()
        try:
            for stmt in _ddl_statements(con._is_pg):
                con.execute(stmt)
            con.execute("DELETE FROM kv_cache WHERE expires_at < ?", (time.time(),))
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


# ─────────────────────────── Cache Persistant (Anti Rate-Limit) ───────────────────────────

def cache_get(cache_key: str) -> Any | None:
    now_ts = time.time()
    with _LOCK:
        con = _conn()
        try:
            row = con.execute(
                "SELECT payload_json, expires_at FROM kv_cache WHERE cache_key = ?",
                (cache_key,),
            ).fetchone()
            if not row:
                return None
            if float(row["expires_at"]) < now_ts:
                con.execute("DELETE FROM kv_cache WHERE cache_key = ?", (cache_key,))
                con.commit()
                return None
            return json.loads(row["payload_json"])
        except Exception:
            return None
        finally:
            con.close()


def cache_set(cache_key: str, payload: Any, ttl_seconds: int = 21600) -> None:
    exp = time.time() + max(60, ttl_seconds)
    now_iso = _now_iso()
    encoded = json.dumps(payload, ensure_ascii=False)
    with _LOCK:
        con = _conn()
        try:
            con.execute(
                """
                INSERT INTO kv_cache (cache_key, payload_json, expires_at, updated_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(cache_key) DO UPDATE SET
                  payload_json=excluded.payload_json,
                  expires_at=excluded.expires_at,
                  updated_at=excluded.updated_at
                """,
                (cache_key, encoded, exp, now_iso),
            )
            con.commit()
        except Exception:
            pass
        finally:
            con.close()


# ─────────────────────────── Télémétrie & Suivi de Crashs (Open-Source) ───────────────────────────

def log_client_error(
    platform: str,
    app_version: str,
    error_type: str,
    message: str,
    stack_trace: str = "",
    context: dict | None = None,
) -> dict:
    now = _now_iso()
    with _LOCK:
        con = _conn()
        try:
            con.execute(
                """
                INSERT INTO client_errors (platform, app_version, error_type, message, stack_trace, context_json, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    (platform or "unknown")[:32],
                    (app_version or "")[:32],
                    (error_type or "exception")[:64],
                    (message or "")[:600],
                    (stack_trace or "")[:2500],
                    json.dumps(context or {}, ensure_ascii=False)[:1000],
                    now,
                ),
            )
            con.commit()
            return {"recorded": True, "created_at": now}
        finally:
            con.close()


def list_client_errors(limit: int = 30) -> list[dict]:
    with _LOCK:
        con = _conn()
        try:
            rows = con.execute(
                "SELECT id, platform, app_version, error_type, message, created_at FROM client_errors ORDER BY id DESC LIMIT ?",
                (max(1, min(limit, 100)),),
            ).fetchall()
            return [dict(r) for r in rows]
        finally:
            con.close()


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
    is_prod = os.environ.get("WEERWI_ENV", "").strip().lower() == "production"
    with _LOCK:
        con = _conn()
        try:
            row = con.execute("SELECT * FROM otp_codes WHERE contact = ?", (key,)).fetchone()
            if row is None:
                return (False, None) if is_prod else (True, None)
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


def get_user(contact: str) -> dict | None:
    key = contact.strip().lower()
    if not key:
        return None
    with _LOCK:
        con = _conn()
        try:
            row = con.execute("SELECT * FROM users WHERE contact = ?", (key,)).fetchone()
            return dict(row) if row else None
        finally:
            con.close()


def authenticate_or_register_user(
    contact: str,
    password: str,
    first_name: str = "",
    last_name: str = "",
    channel: str = "sms",
    country_code: str = "SN",
) -> tuple[bool, dict | None]:
    """
    Si l'utilisateur existe déjà avec un mot de passe enregistré, vérifie strictement le mot de passe
    sans jamais l'écraser. S'il n'existe pas encore (ou a été créé via OTP sans mot de passe), l'enregistre.
    """
    existing = get_user(contact)
    if existing and existing.get("password_hash"):
        if not password or not verify_password(password, existing["password_hash"]):
            return False, None
        # Met uniquement à jour les métadonnées non sensibles (sans écraser password_hash)
        user = upsert_user(
            contact=contact,
            first_name=first_name,
            last_name=last_name,
            password="",
            channel=channel or existing.get("channel", "sms"),
            country_code=country_code or existing.get("country_code", "SN"),
            verified=True,
        )
        return True, user
    user = upsert_user(
        contact=contact,
        first_name=first_name,
        last_name=last_name,
        password=password,
        channel=channel,
        country_code=country_code,
        verified=True,
    )
    return True, user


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
            row = con.execute(
                "SELECT id, contact, first_name, last_name, channel, country_code, verified, created_at FROM users WHERE contact = ?",
                (key,),
            ).fetchone()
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
            con.execute("DELETE FROM push_dispatch_log WHERE subscriber_id = ?", (key,))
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
                    "prayer_times_change", "observatory_3d_invite",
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
            total_row = con.execute("SELECT COUNT(*) AS cnt FROM subscribers WHERE enabled = 1").fetchone()
            total = int(total_row["cnt"]) if isinstance(total_row, dict) or hasattr(total_row, "keys") else int(total_row[0])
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
            sql_base = """
                INSERT INTO sightings (
                    reporter, country_code, city, region, lat, lon, date_iso, sighting_time,
                    method, notes, astro_verdict, astro_odeh_v, scientifically_plausible, status, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
            params = (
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
            )
            if con._is_pg:
                cur = con.execute(sql_base + " RETURNING *", params)
                row = cur.fetchone()
                con.commit()
            else:
                cur = con.execute(sql_base, params)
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


# ─────────────────────────── Photos Hilal Vérifiées (Diffusion Nationale) ───────────────────────────

def save_hilal_photo(
    *,
    photo_id: str,
    photo_url: str,
    reporter: str,
    country_code: str,
    city: str,
    lat: float,
    lon: float,
    date_iso: str,
    zoom_level: float,
    ai_confidence: int,
    exceeded_model: bool,
    reason: str,
) -> dict:
    now = _now_iso()
    with _LOCK:
        con = _conn()
        try:
            sql_base = """
                INSERT INTO hilal_photos (
                    photo_id, photo_url, reporter, country_code, city, lat, lon,
                    date_iso, zoom_level, ai_confidence, exceeded_model, reason, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
            params = (
                photo_id,
                photo_url,
                (reporter or "Observateur").strip()[:60],
                country_code.upper(),
                city.strip()[:80],
                round(lat, 4),
                round(lon, 4),
                date_iso,
                round(zoom_level, 1),
                int(ai_confidence),
                int(exceeded_model),
                reason[:500],
                now,
            )
            if con._is_pg:
                row = con.execute(sql_base + " RETURNING *", params).fetchone()
                con.commit()
            else:
                cur = con.execute(sql_base, params)
                con.commit()
                row = con.execute("SELECT * FROM hilal_photos WHERE id = ?", (cur.lastrowid,)).fetchone()
            out = dict(row)
            out["exceeded_model"] = bool(out["exceeded_model"])
            return out
        finally:
            con.close()


def list_hilal_photos(country_code: str | None = None, limit: int = 12) -> list[dict]:
    with _LOCK:
        con = _conn()
        try:
            sql = "SELECT * FROM hilal_photos WHERE 1=1"
            params: list = []
            if country_code:
                sql += " AND country_code = ?"
                params.append(country_code.upper())
            sql += " ORDER BY id DESC LIMIT ?"
            params.append(limit)
            rows = con.execute(sql, params).fetchall()
            out = []
            for r in rows:
                d = dict(r)
                d["exceeded_model"] = bool(d["exceeded_model"])
                out.append(d)
            return out
        finally:
            con.close()

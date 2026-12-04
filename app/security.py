"""
WeerWi Production Security Utilities:
- Zero-dependency HMAC-SHA256 signed JWT tokens (access tokens for authenticated endpoints)
- Cryptographic password hashing & verification via hashlib.scrypt (salted, constant-time compare)
"""
import base64
import hashlib
import hmac
import json
import os
import secrets
import time


def _get_jwt_secret() -> bytes:
    env_sec = os.environ.get("WEERWI_JWT_SECRET", "").strip()
    if env_sec:
        return env_sec.encode("utf-8")
    # Persiste une clé secrète locale unique pour les environnements dev/auto-hébergés
    secret_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".weerwi_jwt.key")
    if os.path.exists(secret_path):
        try:
            with open(secret_path, "r", encoding="utf-8") as f:
                val = f.read().strip()
                if val:
                    return val.encode("utf-8")
        except Exception:
            pass
    generated = secrets.token_urlsafe(48)
    try:
        with open(secret_path, "w", encoding="utf-8") as f:
            f.write(generated)
    except Exception:
        pass
    return generated.encode("utf-8")


_JWT_SECRET = _get_jwt_secret()


def _b64u_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64u_decode(s: str) -> bytes:
    pad = "=" * ((4 - len(s) % 4) % 4)
    return base64.urlsafe_b64decode((s + pad).encode("ascii"))


def create_access_token(subject: str, extra: dict | None = None, ttl_seconds: int = 86400 * 30) -> str:
    """Émet un JWT HS256 signé valide 30 jours par défaut."""
    now = int(time.time())
    header = {"alg": "HS256", "typ": "JWT"}
    payload = {"sub": subject, "iat": now, "exp": now + ttl_seconds}
    if extra:
        payload.update(extra)
    h_b64 = _b64u_encode(json.dumps(header, separators=(",", ":")).encode("utf-8"))
    p_b64 = _b64u_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    signing_input = f"{h_b64}.{p_b64}".encode("ascii")
    sig = hmac.new(_JWT_SECRET, signing_input, hashlib.sha256).digest()
    return f"{h_b64}.{p_b64}.{_b64u_encode(sig)}"


def verify_access_token(token: str) -> dict | None:
    """Vérifie la signature HS256 et l'expiration d'un JWT. Retourne le payload ou None."""
    try:
        parts = token.strip().split(".")
        if len(parts) != 3:
            return None
        h_b64, p_b64, s_b64 = parts
        signing_input = f"{h_b64}.{p_b64}".encode("ascii")
        expected_sig = hmac.new(_JWT_SECRET, signing_input, hashlib.sha256).digest()
        got_sig = _b64u_decode(s_b64)
        if not hmac.compare_digest(expected_sig, got_sig):
            return None
        payload = json.loads(_b64u_decode(p_b64).decode("utf-8"))
        if int(payload.get("exp", 0)) < int(time.time()):
            return None
        return payload
    except Exception:
        return None


def hash_password(password: str) -> str:
    """Hache un mot de passe avec hashlib.scrypt (sel aléatoire 16 octets)."""
    if not password:
        return ""
    salt = secrets.token_bytes(16)
    dk = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=16384, r=8, p=1, dklen=32)
    return f"scrypt${_b64u_encode(salt)}${_b64u_encode(dk)}"


def verify_password(password: str, stored_hash: str) -> bool:
    """Vérifie un mot de passe contre un hash scrypt en temps constant."""
    if not stored_hash:
        return True
    if not stored_hash.startswith("scrypt$"):
        return hmac.compare_digest(password, stored_hash)
    try:
        _, salt_b64, dk_b64 = stored_hash.split("$", 2)
        salt = _b64u_decode(salt_b64)
        expected = _b64u_decode(dk_b64)
        got = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=16384, r=8, p=1, dklen=len(expected))
        return hmac.compare_digest(expected, got)
    except Exception:
        return False

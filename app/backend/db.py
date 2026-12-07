"""
Snowflake connection handling.

Inside Snowpark Container Services (SPCS) Snowflake mounts a short-lived OAuth
token at /snowflake/session/token and injects SNOWFLAKE_HOST / SNOWFLAKE_ACCOUNT
/ SNOWFLAKE_DATABASE / SNOWFLAKE_SCHEMA. We connect *as the service* with that
token - no secrets in the image.

Locally we fall back to either a named connection in ~/.snowflake/connections.toml
(SNOWFLAKE_CONNECTION_NAME) or plain SNOWFLAKE_* env vars.
"""
import logging
import os
import threading
import time
from typing import Any, Dict, List, Optional

import snowflake.connector
from snowflake.connector import DictCursor
from snowflake.connector.errors import DatabaseError, ProgrammingError

log = logging.getLogger(__name__)

TOKEN_PATH = "/snowflake/session/token"
DATABASE = os.getenv("APP_DATABASE", os.getenv("SNOWFLAKE_DATABASE", "MEDALLION_DB"))
GOLD_SCHEMA = os.getenv("GOLD_SCHEMA", "GOLD")
WAREHOUSE = os.getenv("SNOWFLAKE_WAREHOUSE", "MEDALLION_WH")
CACHE_TTL_SECONDS = int(os.getenv("CACHE_TTL_SECONDS", "120"))

_conn_lock = threading.Lock()
_conn: Optional[snowflake.connector.SnowflakeConnection] = None
_cache: Dict[Any, Any] = {}


def running_in_spcs() -> bool:
    return os.path.isfile(TOKEN_PATH)


def _connect() -> snowflake.connector.SnowflakeConnection:
    common = dict(
        database=DATABASE,
        schema=GOLD_SCHEMA,
        warehouse=WAREHOUSE,
        client_session_keep_alive=True,
        application="medallion_dashboard",
    )
    if running_in_spcs():
        with open(TOKEN_PATH) as f:
            token = f.read()  # re-read every time: Snowflake rotates this file
        log.info("Connecting to Snowflake with SPCS OAuth token")
        return snowflake.connector.connect(
            host=os.environ["SNOWFLAKE_HOST"],
            account=os.environ["SNOWFLAKE_ACCOUNT"],
            port=int(os.getenv("SNOWFLAKE_PORT", "443")),
            protocol="https",
            authenticator="oauth",
            token=token,
            **common,
        )

    if os.getenv("SNOWFLAKE_CONNECTION_NAME"):
        log.info("Connecting with connections.toml entry %s", os.environ["SNOWFLAKE_CONNECTION_NAME"])
        return snowflake.connector.connect(connection_name=os.environ["SNOWFLAKE_CONNECTION_NAME"], **common)

    missing = [v for v in ("SNOWFLAKE_ACCOUNT", "SNOWFLAKE_USER") if not os.getenv(v)]
    if missing:
        raise RuntimeError(
            f"No Snowflake credentials: set {', '.join(missing)} (or SNOWFLAKE_CONNECTION_NAME). "
            "Inside SPCS this is automatic."
        )
    log.info("Connecting with SNOWFLAKE_* environment variables")
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        password=os.getenv("SNOWFLAKE_PASSWORD"),
        authenticator=os.getenv("SNOWFLAKE_AUTHENTICATOR", "snowflake"),
        role=os.getenv("SNOWFLAKE_ROLE"),
        **common,
    )


def _get_conn(force_new: bool = False) -> snowflake.connector.SnowflakeConnection:
    global _conn
    with _conn_lock:
        if force_new or _conn is None or _conn.is_closed():
            if _conn is not None:
                try:
                    _conn.close()
                except Exception:  # noqa: BLE001
                    pass
            _conn = _connect()
        return _conn


def _execute(sql: str, params: Optional[Dict[str, Any]], force_new: bool) -> List[Dict[str, Any]]:
    conn = _get_conn(force_new=force_new)
    with conn.cursor(DictCursor) as cur:
        cur.execute(sql, params or {})
        rows = cur.fetchall()
    # lower-case keys + JSON-friendly values
    out = []
    for r in rows:
        clean = {}
        for k, v in r.items():
            if hasattr(v, "isoformat"):
                v = v.isoformat()
            elif v.__class__.__name__ == "Decimal":
                v = float(v)
            clean[k.lower()] = v
        out.append(clean)
    return out


def query(sql: str, params: Optional[Dict[str, Any]] = None, cache: bool = True) -> List[Dict[str, Any]]:
    """Run a read-only query against the GOLD schema, with a small TTL cache."""
    key = (sql, tuple(sorted((params or {}).items())))
    now = time.time()
    if cache and key in _cache and now - _cache[key][0] < CACHE_TTL_SECONDS:
        return _cache[key][1]
    try:
        rows = _execute(sql, params, force_new=False)
    except (DatabaseError, ProgrammingError) as exc:
        # expired session / rotated token -> reconnect once and retry
        log.warning("Query failed (%s); reconnecting and retrying once", exc)
        rows = _execute(sql, params, force_new=True)
    if cache:
        _cache[key] = (now, rows)
    return rows


def clear_cache() -> None:
    _cache.clear()

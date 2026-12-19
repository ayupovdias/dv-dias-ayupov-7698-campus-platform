import sys
import time

from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError

from .config import ConfigError, env, resolve_db_url
from .db import Base

LOCK_ID = 7698


def migrate(db_url: str) -> None:
    engine = create_engine(db_url)
    try:
        with engine.begin() as conn:
            if conn.dialect.name == "postgresql":
                conn.execute(text("SELECT pg_advisory_xact_lock(:lock_id)"), {"lock_id": LOCK_ID})
            Base.metadata.create_all(conn)
    finally:
        engine.dispose()


def main() -> int:
    try:
        db_url = resolve_db_url()
    except ConfigError as exc:
        print(f"CONFIG ERROR: {exc}", file=sys.stderr)
        return 2
    attempts = int(env("MIGRATE_ATTEMPTS", "30") or 30)
    for attempt in range(1, attempts + 1):
        try:
            migrate(db_url)
            print("schema is ready")
            return 0
        except OperationalError as exc:
            print(f"database is not ready (attempt {attempt}/{attempts}): {type(exc).__name__}", file=sys.stderr)
            time.sleep(2)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

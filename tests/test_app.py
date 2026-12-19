import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect

from app.config import ConfigError, load_settings
from app.main import clean_request_id, create_app
from app.migrate import main as migrate_main
from app.migrate import migrate
from app.security import check_password

GOOD_KEY = "x" * 40
OWNER = "Dias Aiupov (S23069825)"
STRONG_EXAMPLE = "GalleryOpening2026Spring"


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("APP_OWNER", OWNER)
    monkeypatch.setenv("APP_NAME", "Art Exhibitions")
    with TestClient(create_app()) as c:
        yield c


def test_health_and_ready(client):
    assert client.get("/healthz").json() == {"status": "ok"}
    r = client.get("/readyz")
    assert r.status_code == 200
    assert r.json()["checks"] == {"db": True, "storage": True}


def test_home_and_info_show_owner_and_theme(client):
    page = client.get("/").text
    assert "Art Exhibitions" in page
    assert OWNER in page
    info = client.get("/info").json()
    assert info["owner"] == OWNER
    assert info["app"] == "Art Exhibitions"
    assert info["db_engine"] == "sqlite"
    assert info["password_policy"] == {"min_length": 16, "require_symbol": False}


def test_exhibitions_crud(client):
    body = {
        "title": "The Starry Night",
        "artist": "Vincent van Gogh",
        "venue": "City Gallery",
        "opens_on": "2026-03-01",
        "closes_on": "2026-05-31",
    }
    r = client.post("/api/exhibitions", json=body)
    assert r.status_code == 201
    exhibition_id = r.json()["id"]
    got = client.get(f"/api/exhibitions/{exhibition_id}").json()
    assert got["artist"] == "Vincent van Gogh"
    assert got["closes_on"] == "2026-05-31"
    r = client.put(f"/api/exhibitions/{exhibition_id}", json={**body, "venue": "National Museum"})
    assert r.json()["venue"] == "National Museum"
    assert len(client.get("/api/exhibitions").json()) == 1
    assert client.delete(f"/api/exhibitions/{exhibition_id}").status_code == 204
    assert client.get(f"/api/exhibitions/{exhibition_id}").status_code == 404


def test_closing_date_before_opening_is_rejected(client):
    r = client.post(
        "/api/exhibitions", json={"title": "Bad dates", "opens_on": "2026-05-01", "closes_on": "2026-04-01"}
    )
    assert r.status_code == 422


def test_attachment_roundtrip(client):
    exhibition_id = client.post("/api/exhibitions", json={"title": "with poster"}).json()["id"]
    files = {"file": ("poster.txt", b"hello", "text/plain")}
    r = client.post(f"/api/exhibitions/{exhibition_id}/attachment", files=files)
    assert r.json()["attachment_name"] == "poster.txt"
    assert client.get(f"/api/exhibitions/{exhibition_id}/attachment").content == b"hello"


def test_metrics(client):
    client.post("/api/exhibitions", json={"title": "m"})
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert "exhibitions_total 1.0" in body
    assert "db_up 1.0" in body


def test_request_id_is_returned_and_cleaned(client):
    r = client.get("/healthz", headers={"x-request-id": "trace-dias-001"})
    assert r.headers["x-request-id"] == "trace-dias-001"
    assert clean_request_id("bad id\nwith newline") == "badidwithnewline"
    assert len(clean_request_id(None)) == 16


def test_password_policy_from_variant(client):
    weak = client.post("/api/admin/check-password", json={"password": "password"}).json()
    assert weak["ok"] is False
    assert weak["min_length"] == 16
    assert weak["require_symbol"] is False
    strong = client.post("/api/admin/check-password", json={"password": STRONG_EXAMPLE}).json()
    assert strong["ok"] is True
    assert check_password("Abcdefghijklmn12")["ok"] is True
    assert check_password("Abcdefghijklm12")["rules"]["min_length"] is False
    assert "has_symbol" not in check_password(STRONG_EXAMPLE)["rules"]
    assert check_password(STRONG_EXAMPLE, require_symbol=True)["ok"] is False


def test_secret_key_required(monkeypatch):
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("SECRET_KEY", "too-short")
    with pytest.raises(ConfigError):
        load_settings()


def test_secrets_from_files(tmp_path, monkeypatch):
    (tmp_path / "key").write_text(GOOD_KEY + "\n")
    (tmp_path / "pw").write_text("p@ss/word")
    monkeypatch.delenv("SECRET_KEY", raising=False)
    monkeypatch.setenv("SECRET_KEY_FILE", str(tmp_path / "key"))
    monkeypatch.setenv("DB_PASSWORD_FILE", str(tmp_path / "pw"))
    monkeypatch.setenv("DB_URL", "postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus")
    s = load_settings()
    assert s.secret_key == GOOD_KEY
    assert s.db_url == "postgresql+psycopg://app_rw:p%40ss%2Fword@db:5432/campus"
    assert s.db_engine == "postgresql"


def test_migrate_creates_schema_twice(tmp_path):
    url = f"sqlite:///{tmp_path / 'migrate.db'}"
    migrate(url)
    migrate(url)
    assert "exhibitions" in inspect(create_engine(url)).get_table_names()


def test_migrate_command(tmp_path, monkeypatch):
    url = f"sqlite:///{tmp_path / 'command.db'}"
    monkeypatch.setenv("DB_URL", url)
    assert migrate_main() == 0
    assert "exhibitions" in inspect(create_engine(url)).get_table_names()
    monkeypatch.setenv("DB_URL", "oracle://nope")
    assert migrate_main() == 2


def test_schema_creation_can_be_disabled(tmp_path, monkeypatch):
    url = f"sqlite:///{tmp_path / 'off.db'}"
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", url)
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("DB_CREATE_SCHEMA", "false")
    with TestClient(create_app()) as c:
        assert c.get("/healthz").status_code == 200
    assert inspect(create_engine(url)).get_table_names() == []

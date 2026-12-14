from app import app


def test_healthz():
    response = app.test_client().get("/healthz")
    assert response.status_code == 200
    assert response.get_json() == {"status": "ok"}


def test_version_reads_environment(monkeypatch):
    monkeypatch.setenv("APP_VERSION", "42")
    monkeypatch.setenv("APP_ENV", "staging")
    body = app.test_client().get("/version").get_json()
    assert body == {"version": "42", "environment": "staging"}


def test_index():
    assert app.test_client().get("/").status_code == 200

import logging
import uuid

import pytest


async def _login(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_meta_lists_membership_levels_publicly(client):
    res = await client.get("/api/meta")
    assert res.status_code == 200
    assert [l["code"] for l in res.json()["membershipLevels"]] == ["free", "plus", "premium"]


@pytest.mark.asyncio
async def test_meta_key_provided_uses_trimmed_env_key(client, monkeypatch):
    monkeypatch.delenv("DEEPSEEK_API_KEY", raising=False)
    assert (await client.get("/api/meta")).json()["keyProvided"] is False
    monkeypatch.setenv("DEEPSEEK_API_KEY", "   ")
    assert (await client.get("/api/meta")).json()["keyProvided"] is False
    monkeypatch.setenv("DEEPSEEK_API_KEY", "sk-real-key")
    assert (await client.get("/api/meta")).json()["keyProvided"] is True


@pytest.mark.asyncio
async def test_chat_without_key_returns_400_not_401(client, make_user, monkeypatch):
    monkeypatch.delenv("DEEPSEEK_API_KEY", raising=False)
    await make_user(username="alice")
    alice = await _login(client, "alice")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    res = await client.post(
        "/api/chat", json={"sessionId": sid, "message": "hi"}, headers=alice
    )
    assert res.status_code == 400
    assert "API key" in res.json()["detail"]
    # A missing key is not a session failure: no 401 shape, token stays valid.
    assert "www-authenticate" not in res.headers
    assert (await client.get("/api/auth/me", headers=alice)).status_code == 200
    # Whitespace-only server key and apiKey hit the same 400, never a logout.
    monkeypatch.setenv("DEEPSEEK_API_KEY", "   ")
    res = await client.post(
        "/api/chat", json={"sessionId": sid, "apiKey": "  ", "message": "hi"}, headers=alice
    )
    assert res.status_code == 400
    assert (await client.get("/api/auth/me", headers=alice)).status_code == 200


@pytest.mark.asyncio
async def test_lifespan_warns_when_secret_key_is_default(monkeypatch, caplog):
    from health_expert.config import DEFAULT_SECRET_KEY, settings
    from health_expert.doors import bootstrap, http

    monkeypatch.setattr(bootstrap, "run_migrations", lambda: None)

    async def _no_admin() -> bool:
        return False

    monkeypatch.setattr(bootstrap, "ensure_admin", _no_admin)

    monkeypatch.setattr(settings, "SECRET_KEY", DEFAULT_SECRET_KEY)
    with caplog.at_level(logging.WARNING, logger="health_expert.doors.http"):
        async with http.lifespan(http.app):
            pass
    assert "default SECRET_KEY" in caplog.text

    caplog.clear()
    monkeypatch.setattr(settings, "SECRET_KEY", "a-real-production-secret")
    with caplog.at_level(logging.WARNING, logger="health_expert.doors.http"):
        async with http.lifespan(http.app):
            pass
    assert "default SECRET_KEY" not in caplog.text


@pytest.mark.asyncio
async def test_chat_and_session_require_token(client, make_user):
    await make_user(username="alice")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    assert (await client.post("/api/chat", json={"sessionId": sid, "apiKey": "scripted", "message": "hi"})).status_code == 401
    assert (await client.get(f"/api/session?sessionId={sid}")).status_code == 401
    assert (await client.post("/api/session/reset", json={"sessionId": sid})).status_code == 401


@pytest.mark.asyncio
async def test_authenticated_chat_runs_and_session_is_owned(client, make_user):
    await make_user(username="alice")
    await make_user(username="bob")
    alice = await _login(client, "alice")
    bob = await _login(client, "bob")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    res = await client.post(
        "/api/chat",
        json={"sessionId": sid, "apiKey": "scripted", "message": "我今天走了 8432 步"},
        headers=alice,
    )
    assert res.status_code == 200
    assert "data:" in res.text
    session = await client.get(f"/api/session?sessionId={sid}", headers=alice)
    assert session.status_code == 200
    assert session.json()["health"]["steps"] == 8432
    # 别人的会话拒绝访问、拒绝续聊、拒绝重置
    assert (await client.get(f"/api/session?sessionId={sid}", headers=bob)).status_code == 403
    assert (await client.post("/api/chat", json={"sessionId": sid, "apiKey": "scripted", "message": "hi"}, headers=bob)).status_code == 403
    assert (await client.post("/api/session/reset", json={"sessionId": sid}, headers=bob)).status_code == 403
    assert (await client.post("/api/session/reset", json={"sessionId": sid}, headers=alice)).status_code == 200


@pytest.mark.asyncio
async def test_session_read_of_unknown_id_is_empty_and_does_not_create(client, make_user):
    from health_expert.doors.http import sessions

    await make_user(username="alice")
    alice = await _login(client, "alice")
    sid = f"s-{uuid.uuid4().hex[:8]}"
    res = await client.get(f"/api/session?sessionId={sid}", headers=alice)
    assert res.status_code == 200
    assert res.json() == {"health": {}, "turns": 0}
    assert sessions.peek(sid) is None
    assert (await client.post("/api/session/reset", json={"sessionId": sid}, headers=alice)).status_code == 200

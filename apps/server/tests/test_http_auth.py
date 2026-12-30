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

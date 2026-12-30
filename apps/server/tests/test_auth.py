import pytest
from fastapi import HTTPException
from health_expert.doors.guard import LOGIN_ATTEMPTS, LoginAttempts


async def _bearer(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_register_logs_in_as_free_user(client):
    res = await client.post("/api/auth/register", json={"username": "  bob  ", "password": "secret123", "display_name": "鲍勃"})
    assert res.status_code == 201
    body = res.json()
    assert body["user"]["username"] == "bob"
    assert body["user"]["role"] == "user"
    assert body["user"]["membership_level"] == "free"
    assert body["user"]["display_name"] == "鲍勃"
    me = await client.get("/api/auth/me", headers={"Authorization": f"Bearer {body['access_token']}"})
    assert me.status_code == 200 and me.json()["username"] == "bob"


@pytest.mark.asyncio
async def test_register_rejects_duplicate_blank_and_overlong_password(client, make_user):
    await make_user(username="alice")
    dup = await client.post("/api/auth/register", json={"username": "alice", "password": "secret123"})
    assert dup.status_code == 409
    blank = await client.post("/api/auth/register", json={"username": "   ", "password": "secret123"})
    assert blank.status_code == 400
    long_pw = await client.post("/api/auth/register", json={"username": "carol", "password": "密" * 30})
    assert long_pw.status_code == 400
    short_pw = await client.post("/api/auth/register", json={"username": "dave", "password": "123"})
    assert short_pw.status_code == 400


@pytest.mark.asyncio
async def test_login_failures_and_account_states(client, make_user):
    await make_user(username="alice")
    bad = await client.post("/api/auth/login", json={"username": "alice", "password": "nope"})
    assert bad.status_code == 401 and bad.json()["detail"] == "Invalid credentials"
    await make_user(username="disabled", is_active=False)
    off = await client.post("/api/auth/login", json={"username": "disabled", "password": "secret123"})
    assert off.status_code == 403 and off.json()["detail"] == "Account disabled"
    await make_user(username="gone", deleted=True)
    deleted = await client.post("/api/auth/login", json={"username": "gone", "password": "secret123"})
    assert deleted.status_code == 403 and deleted.json()["detail"] == "Account deleted"


@pytest.mark.asyncio
async def test_login_rate_limit_blocks_after_ten_failures(client, make_user):
    await make_user(username="ratelimited", password="secret123")
    LOGIN_ATTEMPTS.reset()
    for _ in range(10):
        res = await client.post("/api/auth/login", json={"username": "ratelimited", "password": "bad"})
        assert res.status_code == 401
    blocked = await client.post("/api/auth/login", json={"username": "ratelimited", "password": "secret123"})
    assert blocked.status_code == 429
    LOGIN_ATTEMPTS.reset()


@pytest.mark.asyncio
async def test_register_rate_limit_returns_429(client, monkeypatch):
    from health_expert.doors import guard

    monkeypatch.setattr(guard, "REGISTER_LIMIT", guard.RateLimit(2))
    for name in ("fresh1", "fresh2"):
        res = await client.post(
            "/api/auth/register", json={"username": name, "password": "secret123"}
        )
        assert res.status_code == 201
    blocked = await client.post(
        "/api/auth/register", json={"username": "fresh3", "password": "secret123"}
    )
    assert blocked.status_code == 429
    assert "registrations" in blocked.json()["detail"]


@pytest.mark.asyncio
async def test_old_token_is_rejected_after_disable(client, sessionmaker, make_user):
    user = await make_user(username="alice")
    headers = await _bearer(client, "alice")
    assert (await client.get("/api/auth/me", headers=headers)).status_code == 200
    async with sessionmaker() as db:
        from health_expert.models.user import User
        from sqlalchemy import select
        row = (await db.execute(select(User).where(User.id == user.id))).scalar_one()
        row.is_active = False
        await db.commit()
    assert (await client.get("/api/auth/me", headers=headers)).status_code == 401


@pytest.mark.asyncio
async def test_user_can_switch_own_membership_level(client, make_user):
    await make_user(username="alice")
    headers = await _bearer(client, "alice")
    res = await client.patch("/api/auth/me/membership", json={"membership_level": "premium"}, headers=headers)
    assert res.status_code == 200 and res.json()["membership_level"] == "premium"
    bad = await client.patch("/api/auth/me/membership", json={"membership_level": "vip"}, headers=headers)
    assert bad.status_code == 422


@pytest.mark.asyncio
async def test_require_membership_compares_levels():
    from types import SimpleNamespace

    from health_expert.doors.deps import require_membership

    dep = require_membership("plus")
    free = SimpleNamespace(membership_level="free")
    plus = SimpleNamespace(membership_level="plus")
    with pytest.raises(HTTPException) as err:
        await dep(user=free)
    assert err.value.status_code == 403
    assert await dep(user=plus) is plus
    with pytest.raises(HTTPException):
        await dep(user=SimpleNamespace(membership_level="vip"))


def test_login_attempts_evict_lru_without_unblocking_target():
    attempts = LoginAttempts(max_attempts=2, window_seconds=300.0, max_accounts=2)
    attempts.record_failure("target")
    attempts.record_failure("target")
    assert attempts.blocked("target")
    for index in range(10):
        assert attempts.blocked("target")
        attempts.record_failure(f"other{index}")
        assert attempts.blocked("target")
        assert "target" in attempts._failures
        assert len(attempts._failures) <= 2
    assert "other0" not in attempts._failures
    assert "other9" in attempts._failures

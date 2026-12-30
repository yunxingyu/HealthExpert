import pytest


async def _login(client, username, password="secret123"):
    res = await client.post("/api/auth/login", json={"username": username, "password": password})
    assert res.status_code == 200, res.text
    return {"Authorization": f"Bearer {res.json()['access_token']}"}


@pytest.mark.asyncio
async def test_only_admin_can_manage_users(client, make_user):
    await make_user(username="alice", role="user")
    headers = await _login(client, "alice")
    assert (await client.get("/api/users", headers=headers)).status_code == 403
    assert (await client.post("/api/users", json={"username": "x", "password": "secret123"}, headers=headers)).status_code == 403


@pytest.mark.asyncio
async def test_admin_creates_lists_updates_and_soft_deletes(client, make_user):
    await make_user(username="admin", role="admin", membership_level="premium")
    headers = await _login(client, "admin")
    created = await client.post(
        "/api/users",
        json={"username": "bob", "password": "secret123", "display_name": "鲍勃", "role": "user", "membership_level": "plus"},
        headers=headers,
    )
    assert created.status_code == 201
    bob = created.json()
    assert bob["membership_level"] == "plus"

    dup = await client.post("/api/users", json={"username": "bob", "password": "secret123"}, headers=headers)
    assert dup.status_code == 409

    patched = await client.patch(f"/api/users/{bob['id']}", json={"membership_level": "premium", "display_name": "小鲍"}, headers=headers)
    assert patched.status_code == 200
    assert patched.json()["membership_level"] == "premium"
    assert patched.json()["display_name"] == "小鲍"

    bad_level = await client.patch(f"/api/users/{bob['id']}", json={"membership_level": "vip"}, headers=headers)
    assert bad_level.status_code == 422

    all_users = await client.get("/api/users", headers=headers)
    assert [u["username"] for u in all_users.json()] == ["admin", "bob"]

    deleted = await client.delete(f"/api/users/{bob['id']}", headers=headers)
    assert deleted.status_code == 204
    remaining = await client.get("/api/users", headers=headers)
    assert [u["username"] for u in remaining.json()] == ["admin"]
    # 软删除后旧凭据不能登录，旧 token 也不能用
    gone = await client.post("/api/auth/login", json={"username": "bob", "password": "secret123"})
    assert gone.status_code == 403 and gone.json()["detail"] == "Account deleted"


@pytest.mark.asyncio
async def test_password_update_takes_effect(client, make_user):
    await make_user(username="admin", role="admin", membership_level="premium")
    await make_user(username="bob")
    headers = await _login(client, "admin")
    users = (await client.get("/api/users", headers=headers)).json()
    bob = next(u for u in users if u["username"] == "bob")
    res = await client.patch(f"/api/users/{bob['id']}", json={"password": "newsecret1"}, headers=headers)
    assert res.status_code == 200
    assert (await client.post("/api/auth/login", json={"username": "bob", "password": "secret123"})).status_code == 401
    assert (await client.post("/api/auth/login", json={"username": "bob", "password": "newsecret1"})).status_code == 200


@pytest.mark.asyncio
async def test_admin_cannot_lock_themselves_out(client, make_user):
    admin = await make_user(username="admin", role="admin", membership_level="premium")
    headers = await _login(client, "admin")
    for body in ({"is_active": False}, {"role": "user"}):
        res = await client.patch(f"/api/users/{admin.id}", json=body, headers=headers)
        assert res.status_code == 400
    self_delete = await client.delete(f"/api/users/{admin.id}", headers=headers)
    assert self_delete.status_code == 400
    # 还能管理其他管理员
    other = await make_user(username="admin2", role="admin", membership_level="premium")
    ok = await client.patch(f"/api/users/{other.id}", json={"is_active": False}, headers=headers)
    assert ok.status_code == 200 and ok.json()["is_active"] is False


@pytest.mark.asyncio
async def test_self_protection_messages(client, make_user):
    admin = await make_user(username="admin", role="admin", membership_level="premium")
    headers = await _login(client, "admin")
    demote = await client.patch(f"/api/users/{admin.id}", json={"role": "user"}, headers=headers)
    assert demote.status_code == 400 and demote.json()["detail"] == "不能取消自己的管理员角色"
    disable = await client.patch(f"/api/users/{admin.id}", json={"is_active": False}, headers=headers)
    assert disable.status_code == 400 and disable.json()["detail"] == "不能禁用当前登录账号"
    delete = await client.delete(f"/api/users/{admin.id}", headers=headers)
    assert delete.status_code == 400 and delete.json()["detail"] == "不能删除当前账号"


@pytest.mark.asyncio
async def test_admin_validates_password_username_and_missing_users(client, make_user):
    import uuid

    await make_user(username="admin", role="admin", membership_level="premium")
    gone = await make_user(username="gone", deleted=True)
    headers = await _login(client, "admin")

    blank = await client.post("/api/users", json={"username": "   ", "password": "secret123"}, headers=headers)
    assert blank.status_code == 400
    short_pw = await client.post("/api/users", json={"username": "carol", "password": "123"}, headers=headers)
    assert short_pw.status_code == 400
    long_pw = await client.post("/api/users", json={"username": "carol", "password": "密" * 30}, headers=headers)
    assert long_pw.status_code == 400

    created = await client.post(
        "/api/users",
        json={"username": "  卡罗尔  ", "password": "密码强123", "display_name": "", "email": "  "},
        headers=headers,
    )
    assert created.status_code == 201
    carol = created.json()
    assert carol["username"] == "卡罗尔"
    assert carol["display_name"] is None and carol["email"] is None

    bad_patch_pw = await client.patch(f"/api/users/{carol['id']}", json={"password": "123"}, headers=headers)
    assert bad_patch_pw.status_code == 400
    too_long = await client.patch(f"/api/users/{carol['id']}", json={"password": "密" * 30}, headers=headers)
    assert too_long.status_code == 400
    empty_patch_pw = await client.patch(f"/api/users/{carol['id']}", json={"password": ""}, headers=headers)
    assert empty_patch_pw.status_code == 200
    login = await client.post("/api/auth/login", json={"username": "卡罗尔", "password": "密码强123"})
    assert login.status_code == 200

    for target in (uuid.uuid4(), gone.id):
        patch = await client.patch(f"/api/users/{target}", json={"display_name": "x"}, headers=headers)
        assert patch.status_code == 404 and patch.json()["detail"] == "用户不存在"
        delete = await client.delete(f"/api/users/{target}", headers=headers)
        assert delete.status_code == 404 and delete.json()["detail"] == "用户不存在"
    listed = await client.get("/api/users", headers=headers)
    assert [u["username"] for u in listed.json()] == ["admin", "卡罗尔"]


@pytest.mark.asyncio
async def test_deleted_user_old_token_is_rejected(client, make_user):
    await make_user(username="admin", role="admin", membership_level="premium")
    bob = await make_user(username="bob")
    bob_headers = await _login(client, "bob")
    admin_headers = await _login(client, "admin")
    assert (await client.get("/api/auth/me", headers=bob_headers)).status_code == 200
    assert (await client.delete(f"/api/users/{bob.id}", headers=admin_headers)).status_code == 204
    assert (await client.get("/api/auth/me", headers=bob_headers)).status_code == 401

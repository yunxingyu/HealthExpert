"""Helpers shared by the API routers: password rules and account invariants."""

from __future__ import annotations

import uuid

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ... import security
from ...models.user import User

#: Shortest password this service accepts.
MIN_PASSWORD_LENGTH = 6


def hash_user_password(password: str) -> str:
    if len(password) < MIN_PASSWORD_LENGTH:
        raise HTTPException(status_code=400, detail="密码至少需要 6 位")
    if len(password.encode("utf-8")) > security.MAX_PASSWORD_BYTES:
        raise HTTPException(status_code=400, detail="密码过长（最多 72 字节）")
    return security.hash_password(password)


async def ensure_username_unique(
    db: AsyncSession,
    username: str,
    exclude_user_id: uuid.UUID | None = None,
) -> None:
    """Refuse a username already taken — soft-deleted accounts still hold theirs."""
    query = select(User.id).where(User.username == username)
    if exclude_user_id is not None:
        query = query.where(User.id != exclude_user_id)
    if (await db.execute(query)).first() is not None:
        raise HTTPException(status_code=409, detail=f"用户名 {username} 已存在")


def is_usable_admin(user: User) -> bool:
    """An admin who can still sign in: active, not deleted, and an admin."""
    return user.role == "admin" and user.is_active and user.deleted_at is None


async def usable_admin_count(
    db: AsyncSession, exclude_id: uuid.UUID | None = None
) -> int:
    query = select(func.count()).select_from(User).where(
        User.role == "admin",
        User.is_active.is_(True),
        User.deleted_at.is_(None),
    )
    if exclude_id is not None:
        query = query.where(User.id != exclude_id)
    return int((await db.execute(query)).scalar_one())

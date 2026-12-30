"""Admin-only user management: list, create, update and soft-delete accounts.

Every route requires an admin. Accounts are never physically removed — a
deleted user keeps their username and row, loses sign-in and old tokens, and
drops out of the listing. Two invariants keep the system administrable: an
admin can neither lock themselves out nor remove the last usable admin.
"""

from __future__ import annotations

import uuid
from datetime import UTC, datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.concurrency import run_in_threadpool

from ...database import get_db
from ...models.user import User
from ...schemas.user import UserCreate, UserResponse, UserUpdate
from ..deps import require_admin
from .common import (
    ensure_username_unique,
    hash_user_password,
    is_usable_admin,
    usable_admin_count,
)

router = APIRouter(prefix="/users", tags=["users"])

MAX_USERNAME_LENGTH = 100


def _clean_optional(value: str | None) -> str | None:
    """Treat an absent, blank or whitespace-only optional text as NULL."""
    return (value or "").strip() or None


async def _get_live_user(db: AsyncSession, user_id: uuid.UUID) -> User:
    user = (
        await db.execute(
            select(User).where(User.id == user_id, User.deleted_at.is_(None))
        )
    ).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=404, detail="用户不存在")
    return user


@router.get("", response_model=list[UserResponse])
async def list_users(
    _admin: User = Depends(require_admin),  # noqa: B008 - FastAPI dependency
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> list[User]:
    query = (
        select(User)
        .where(User.deleted_at.is_(None))
        .order_by(User.created_at.asc(), User.username.asc())
    )
    return list((await db.execute(query)).scalars().all())


@router.post("", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
async def create_user(
    body: UserCreate,
    _admin: User = Depends(require_admin),  # noqa: B008 - FastAPI dependency
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> User:
    username = body.username.strip()
    if not username:
        raise HTTPException(status_code=400, detail="用户名不能为空")
    if len(username) > MAX_USERNAME_LENGTH:
        raise HTTPException(status_code=400, detail="用户名过长（最多 100 个字符）")
    await ensure_username_unique(db, username)
    password_hash = await run_in_threadpool(hash_user_password, body.password)
    user = User(
        username=username,
        display_name=_clean_optional(body.display_name),
        email=_clean_optional(body.email),
        password_hash=password_hash,
        role=body.role,
        membership_level=body.membership_level,
        is_active=body.is_active,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)
    return user


@router.patch("/{user_id}", response_model=UserResponse)
async def update_user(
    user_id: uuid.UUID,
    body: UserUpdate,
    admin: User = Depends(require_admin),  # noqa: B008 - FastAPI dependency
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> User:
    user = await _get_live_user(db, user_id)
    updates = body.model_dump(exclude_unset=True)

    if "password" in updates:
        password = updates.pop("password")
        if password:
            updates["password_hash"] = await run_in_threadpool(
                hash_user_password, password
            )
    # Null is not a value for these columns; an explicit null means "leave it".
    for field in ("role", "membership_level", "is_active"):
        if field in updates and updates[field] is None:
            del updates[field]
    for field in ("display_name", "email"):
        if field in updates:
            updates[field] = _clean_optional(updates[field])

    new_role = updates.get("role", user.role)
    new_active = updates.get("is_active", user.is_active)

    if user.id == admin.id:
        if new_role != "admin":
            raise HTTPException(status_code=400, detail="不能取消自己的管理员角色")
        if not new_active:
            raise HTTPException(status_code=400, detail="不能禁用当前登录账号")

    loses_admin = is_usable_admin(user) and (
        new_role != "admin" or not new_active
    )
    if loses_admin and await usable_admin_count(db, exclude_id=user.id) == 0:
        raise HTTPException(status_code=400, detail="不能禁用或降级最后一个管理员")

    for field, value in updates.items():
        setattr(user, field, value)
    await db.commit()
    await db.refresh(user)
    return user


@router.delete("/{user_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_user(
    user_id: uuid.UUID,
    admin: User = Depends(require_admin),  # noqa: B008 - FastAPI dependency
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> None:
    if user_id == admin.id:
        raise HTTPException(status_code=400, detail="不能删除当前账号")
    user = await _get_live_user(db, user_id)
    if is_usable_admin(user) and await usable_admin_count(db, exclude_id=user.id) == 0:
        raise HTTPException(status_code=400, detail="不能删除最后一个管理员")
    user.deleted_at = datetime.now(UTC)
    user.is_active = False
    await db.commit()

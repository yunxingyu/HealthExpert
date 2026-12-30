"""Account endpoints: register, log in, who am I, and choosing a membership level."""

from __future__ import annotations

from datetime import UTC, datetime

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.concurrency import run_in_threadpool

from ...brain import membership
from ...database import get_db
from ...models.user import User
from ...schemas.user import (
    MembershipUpdate,
    RegisterRequest,
    TokenResponse,
    UserLogin,
    UserResponse,
)
from ...security import create_access_token, verify_password
from .. import guard
from ..deps import get_current_user
from .common import ensure_username_unique, hash_user_password

auth_router = APIRouter(prefix="/auth", tags=["auth"])


def _token_response(user: User) -> TokenResponse:
    return TokenResponse(
        access_token=create_access_token(str(user.id)),
        user=UserResponse.model_validate(user),
    )


@auth_router.post(
    "/register",
    response_model=TokenResponse,
    status_code=status.HTTP_201_CREATED,
)
async def register(
    request: Request,
    body: RegisterRequest,
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> TokenResponse:
    address = guard.client_address(
        request.headers, request.client.host if request.client else None
    )
    if not guard.REGISTER_LIMIT.allow(address):
        raise HTTPException(
            status_code=429,
            detail="Too many registrations from this address. Try again later.",
        )
    username = body.username.strip()
    if not username:
        raise HTTPException(status_code=400, detail="用户名不能为空")
    await ensure_username_unique(db, username)
    display_name = (body.display_name or "").strip() or None
    password_hash = await run_in_threadpool(hash_user_password, body.password)
    user = User(
        username=username,
        display_name=display_name,
        password_hash=password_hash,
        role="user",
        membership_level=membership.DEFAULT_LEVEL,
    )
    db.add(user)
    await db.commit()
    await db.refresh(user)
    return _token_response(user)


@auth_router.post("/login", response_model=TokenResponse)
async def login(body: UserLogin, db: AsyncSession = Depends(get_db)) -> TokenResponse:  # noqa: B008 - FastAPI dependency
    username = body.username.strip()
    if guard.LOGIN_ATTEMPTS.blocked(username):
        raise HTTPException(
            status_code=429,
            detail="Too many login attempts. Try again in 5 minutes.",
        )
    user = (
        await db.execute(select(User).where(User.username == username))
    ).scalar_one_or_none()
    verified = user is not None and await run_in_threadpool(
        verify_password, body.password, user.password_hash
    )
    if not verified:
        guard.LOGIN_ATTEMPTS.record_failure(username)
        raise HTTPException(status_code=401, detail="Invalid credentials")
    if user.deleted_at is not None:
        raise HTTPException(status_code=403, detail="Account deleted")
    if not user.is_active:
        raise HTTPException(status_code=403, detail="Account disabled")
    guard.LOGIN_ATTEMPTS.clear(username)
    user.last_login_at = datetime.now(UTC)
    await db.commit()
    await db.refresh(user)
    return _token_response(user)


@auth_router.get("/me", response_model=UserResponse)
async def me(user: User = Depends(get_current_user)) -> User:  # noqa: B008 - FastAPI dependency
    return user


@auth_router.patch("/me/membership", response_model=UserResponse)
async def update_my_membership(
    body: MembershipUpdate,
    user: User = Depends(get_current_user),  # noqa: B008 - FastAPI dependency
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> User:
    """Any signed-in account may move itself between the defined levels."""
    user.membership_level = body.membership_level
    await db.commit()
    await db.refresh(user)
    return user

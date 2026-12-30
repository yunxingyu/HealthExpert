"""Request dependencies: who is calling, and what they may do.

Every protected endpoint resolves the caller through `get_current_user`. The
token carries only the user id; the account is read on each request, so a
user disabled, deleted or demoted takes effect on their very next call.
"""

from __future__ import annotations

import uuid

from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..brain import membership
from ..database import get_db
from ..models.user import User
from ..security import decode_access_token

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/auth/login")


def _unauthorized() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )


async def get_current_user(
    token: str = Depends(oauth2_scheme),
    db: AsyncSession = Depends(get_db),  # noqa: B008 - FastAPI dependency
) -> User:
    subject = decode_access_token(token)
    if subject is None:
        raise _unauthorized()
    try:
        user_id = uuid.UUID(subject)
    except ValueError:
        raise _unauthorized() from None
    user = (
        await db.execute(select(User).where(User.id == user_id))
    ).scalar_one_or_none()
    if user is None or user.deleted_at is not None or not user.is_active:
        raise _unauthorized()
    return user


def require_admin(user: User = Depends(get_current_user)) -> User:  # noqa: B008 - FastAPI dependency
    if user.role != "admin":
        raise HTTPException(status_code=403, detail="Admin access required")
    return user


def require_membership(required: str):
    """A dependency that lets through users at or above `required`.

    Unknown levels fail closed, and the message names the level in Chinese
    when it is one this server defines.
    """
    found = membership.level(required)
    label = found.label if found is not None else required

    async def _depends(user: User = Depends(get_current_user)) -> User:  # noqa: B008 - FastAPI dependency
        if not membership.at_least(user.membership_level, required):
            raise HTTPException(
                status_code=403,
                detail=f"需要{label}及以上会员等级",
            )
        return user

    return _depends

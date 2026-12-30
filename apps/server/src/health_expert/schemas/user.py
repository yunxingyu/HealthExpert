"""Account, auth and membership request/response schemas."""

from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

from ..brain import membership

Role = Literal["admin", "user"]


def _check_level(value: str) -> str:
    if not membership.is_level(value):
        raise ValueError(f"未知的会员等级: {value}")
    return value


class RegisterRequest(BaseModel):
    username: str = Field(min_length=1, max_length=100)
    password: str
    display_name: str | None = None


class UserLogin(BaseModel):
    username: str
    password: str


class MembershipUpdate(BaseModel):
    membership_level: str

    @field_validator("membership_level")
    @classmethod
    def _valid_level(cls, value: str) -> str:
        return _check_level(value)


class UserCreate(BaseModel):
    username: str
    password: str
    display_name: str | None = None
    email: str | None = None
    role: Role = "user"
    membership_level: str = membership.DEFAULT_LEVEL
    is_active: bool = True

    @field_validator("membership_level")
    @classmethod
    def _valid_level(cls, value: str) -> str:
        return _check_level(value)


class UserUpdate(BaseModel):
    display_name: str | None = None
    email: str | None = None
    password: str | None = None
    role: Role | None = None
    membership_level: str | None = None
    is_active: bool | None = None

    @field_validator("membership_level")
    @classmethod
    def _valid_level(cls, value: str | None) -> str | None:
        if value is None:
            return None
        return _check_level(value)


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    username: str
    display_name: str | None
    email: str | None
    role: str
    membership_level: str
    is_active: bool
    created_at: datetime
    last_login_at: datetime | None


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse

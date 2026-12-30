"""Aggregates the JSON API routers included at `/api` by the HTTP door."""

from __future__ import annotations

from fastapi import APIRouter

from .auth import auth_router
from .users import router as users_router

api_router = APIRouter()
api_router.include_router(auth_router)
api_router.include_router(users_router)

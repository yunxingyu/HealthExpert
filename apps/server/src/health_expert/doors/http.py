"""The HTTP surface: one service, a front end and an agent behind it.

    /               the React client
    /api/*          the agent, the session and the catalog

One service rather than two, and that is a decision worth stating. Splitting
the front end from the API would buy nothing here — there is no independent
scaling story and no second team — while costing a cross-origin configuration
and a class of bug where the two halves are different versions of the same
app. Same origin means the browser sends no preflight and the client needs no
base URL at all.

The API key is never stored. It arrives on the request that uses it and leaves
with it; a deployment may carry its own, and then the UI stops asking.
"""

from __future__ import annotations

import asyncio
import json
import logging
import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.responses import (
    FileResponse,
    JSONResponse,
    PlainTextResponse,
    StreamingResponse,
)
from fastapi.staticfiles import StaticFiles
from starlette.exceptions import HTTPException as StarletteHTTPException

from .. import ROOT
from ..brain import data, inbound, membership
from ..brain import health as model
from ..brain.skills import describe_all_skills
from ..brain.ui import STANDING_SURFACES
from ..config import DEFAULT_SECRET_KEY, settings
from ..models.user import User
from ..sessions import SessionStore
from . import bootstrap, guard
from .api.router import api_router
from .deps import get_current_user
from .settings import DEFAULT_MODEL, _today
from .turn import TurnRequest, TurnResult, run_turn, ui_events

#: Where the built client is. It may be missing: `npm run dev:web` serves the
#: client on its own port against this API.
WEB_DIST = ROOT / "apps" / "web" / "dist"

#: What this deployment can run, reported for information.
MODELS = [
    {
        "id": "deepseek-chat",
        "label": "DeepSeek Chat",
        "note": "Default. Fast to a first surface; follows the whole record",
    },
    {
        "id": "deepseek-reasoner",
        "label": "DeepSeek Reasoner",
        "note": "Thinks before answering; slower, for harder analysis",
    },
]

SURFACES = ["inline", "home"]

logger = logging.getLogger(__name__)

sessions = SessionStore()

OPENERS = [
    "我今天走了 8432 步，帮我记录一下",
    "昨晚 11 点半睡、7 点起，睡得好吗",
    "把每天的步数目标设成 8000",
    "今天有点累，给我一些建议",
]


def _model(requested: Any) -> str:
    return guard.chosen_model(
        requested, (entry["id"] for entry in MODELS), DEFAULT_MODEL
    )


def _shared_key_refused(request: Any, own_key: str) -> bool:
    """True when this request would run on the server's key past its limit."""
    if own_key.strip() or not guard.server_key():
        return False
    address = guard.client_address(
        request.headers, request.client.host if request.client else None
    )
    return not guard.SHARED_KEY_LIMIT.allow(address)


def _warn_default_secret() -> None:
    """Say so when the signing secret is still the development placeholder.

    With the default secret anyone can forge an admin token, so a deployment
    that never set SECRET_KEY should not be able to miss it.
    """
    if settings.SECRET_KEY == DEFAULT_SECRET_KEY:
        logger.warning(
            "Using default SECRET_KEY — set SECRET_KEY in .env or the environment"
        )


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    """Bring the schema up to date and seed the first admin before serving."""
    _warn_default_secret()
    await asyncio.to_thread(bootstrap.run_migrations)
    await bootstrap.ensure_admin()
    yield


app = FastAPI(title="HealthExpert", docs_url=None, redoc_url=None, lifespan=lifespan)
app.include_router(api_router, prefix="/api")


def _no_store(payload: Any, status: int = 200) -> JSONResponse:
    return JSONResponse(
        payload, status_code=status, headers={"cache-control": "no-store"}
    )


@app.get("/api/meta")
async def meta() -> JSONResponse:
    """Everything a client needs to configure itself, so none of it is compiled in."""
    return _no_store({
        "name": os.environ.get("PUBLIC_NAME", "HealthExpert"),
        "catalogId": "https://health-expert.dev/catalogs/a2ui-health/catalog.json",
        "protocolVersion": "1.0",
        "defaultModel": DEFAULT_MODEL,
        "defaultSkill": "express-modular",
        "models": MODELS,
        "membershipLevels": membership.describe_levels(),
        "surfaces": SURFACES,
        "skills": describe_all_skills(),
        # What an empty conversation offers to say first.
        "openers": OPENERS,
        # True when the deployment carries its own key and the UI need not ask.
        "keyProvided": bool(guard.server_key()),
        "runtime": "python",
        # One runtime: DeepSeek's chat completions, driven from this server.
        "backends": [
            {
                "id": "python",
                "label": "Python server",
                "origin": "",
                "voice": False,
                "note": (
                    "DeepSeek chat completions, driven from this server. Typed "
                    "conversation; surfaces stream in as the model composes them."
                ),
            },
        ],
    })


@app.get("/api/catalog")
async def catalog() -> JSONResponse:
    from ..brain.catalog import CATALOG_JSON

    return JSONResponse(CATALOG_JSON, headers={"cache-control": "public, max-age=300"})


@app.post("/api/express")
async def express(request: Request) -> JSONResponse:
    """A surface's messages, as Express — by the A2UI SDK's decompiler.

    For the Wire view. The server holds the catalog and the SDK, so it answers.
    """
    from ..brain.catalog import decompile

    body = await _json_body(request)
    messages = body.get("messages")
    if not isinstance(messages, list) or not messages or len(messages) > 50:
        raise HTTPException(
            status_code=400, detail="messages must be a list of 1 to 50 A2UI messages"
        )
    try:
        text = decompile(messages)
    except Exception as error:  # noqa: BLE001 - a surface that does not decompile is a 422, not a 500
        return JSONResponse(
            {"error": f"{type(error).__name__}: {error}"}, status_code=422
        )
    return _no_store({"express": text})


@app.get("/api/session")
async def get_session(
    sessionId: str = "",
    user: User = Depends(get_current_user),  # noqa: B008 - FastAPI dependency
) -> JSONResponse:
    if not sessionId:
        raise HTTPException(status_code=400, detail="sessionId is required")
    session = sessions.peek(sessionId)
    if session is None:
        return _no_store({"health": {}, "turns": 0})
    if session.user_id not in (None, str(user.id)):
        raise HTTPException(status_code=403, detail="This session belongs to another user")
    return _no_store({"health": session.health, "turns": session.turns})


@app.post("/api/session/reset")
async def reset_session(
    request: Request,
    user: User = Depends(get_current_user),  # noqa: B008 - FastAPI dependency
) -> JSONResponse:
    body = await _json_body(request)
    session_id = body.get("sessionId")
    if not session_id:
        raise HTTPException(status_code=400, detail="sessionId is required")
    session = sessions.peek(str(session_id))
    if session is not None and session.user_id not in (None, str(user.id)):
        raise HTTPException(status_code=403, detail="This session belongs to another user")
    sessions.reset(str(session_id))
    return _no_store({"ok": True})


async def _json_body(request: Request) -> dict[str, Any]:
    try:
        body = await request.json()
    except Exception:  # noqa: BLE001 - a malformed body is a 400, not a 500
        return {}
    return body if isinstance(body, dict) else {}


def _host_action_patch(action: inbound.SurfaceAction) -> dict[str, Any] | None:
    """What a press the host answers itself settles, or None when the model must.

    Quick-log buttons carry their own values (`quickLog`), so a tap lands the
    number in the record with no model turn: nothing to decide, and the panel
    moves at once.
    """
    if action.name != "quickLog":
        return None
    kind = str(action.context.get("kind") or "")
    value = action.context.get("value")
    if kind not in model.METRIC_LABELS or isinstance(value, bool) or not isinstance(
        value, (int, float)
    ):
        return None
    return {kind: value}


@app.post("/api/chat")
async def chat(
    request: Request,
    user: User = Depends(get_current_user),  # noqa: B008 - FastAPI dependency
) -> StreamingResponse:
    """One turn, as server-sent events. The request and events are `docs/transport.md`."""
    body = await _json_body(request)
    api_key = (str(body.get("apiKey") or "").strip() or guard.server_key()).strip()
    if not api_key:
        raise HTTPException(
            status_code=400,
            detail="A DeepSeek API key is required. Send it as `apiKey` in the body.",
        )
    if _shared_key_refused(request, str(body.get("apiKey") or "")):
        raise HTTPException(status_code=429, detail=guard.LIMITED)

    session_id = str(body.get("sessionId") or sessions.new_id())
    session = sessions.get(session_id)
    if session.user_id is None:
        session.user_id = str(user.id)
    elif session.user_id != str(user.id):
        raise HTTPException(status_code=403, detail="This session belongs to another user")
    renderer = inbound.read(body)
    canvas = session.canvas
    unrenderable = canvas.negotiate(renderer.capabilities)
    if unrenderable is not None:

        async def refused() -> AsyncIterator[bytes]:
            yield _sse({"type": "session", "sessionId": session_id})
            yield _sse({"type": "error", "message": unrenderable, "retryable": False})
            yield _sse({"type": "done", "stopReason": "error"})

        return StreamingResponse(refused(), media_type="text/event-stream")

    held = renderer.surfaces
    if (
        held is not None
        and renderer.action is not None
        and renderer.action.surface_id not in held
    ):
        held = [*held, renderer.action.surface_id]
    stale = canvas.reconcile(held)

    # A standing surface keeps its id for the conversation; every inline card
    # gets a new one, so answering a question never rewrites an earlier card.
    requested_surface = str(body.get("surface") or "inline")
    if requested_surface in STANDING_SURFACES:
        drawn_surface_id = requested_surface
    else:
        drawn_surface_id = session.next_inline_surface_id(held or ())

    turn = TurnRequest(
        api_key=api_key,
        model=_model(body.get("model")),
        message=str(body.get("message") or ""),
        action=renderer.action,
        errors=renderer.errors,
        data_model=renderer.data_model,
        health=_resumed(body, "health") or dict(session.health),
        surface=requested_surface,
        surface_id=drawn_surface_id,
        client_hints=body.get("client")
        if isinstance(body.get("client"), dict)
        else None,
        canvas=canvas,
    )

    async def events() -> AsyncIterator[bytes]:
        yield _sse({"type": "session", "sessionId": session_id})
        for problem in renderer.refused:
            yield _sse({"type": "warning", "message": f"Not read: {problem}"})
        for event in ui_events(stale, done=True):
            yield _sse(event)

        # A press the host answers itself: nothing to decide, so no model turn.
        action = renderer.action
        if action is not None:
            patch = _host_action_patch(action)
            if patch is not None:
                record = model.merge(turn.health, patch)
                sessions.save(session_id, health=record)
                today = _today(turn.client_hints)
                values = lambda _surface: data.health_values(record, today)
                for event in ui_events(canvas.provide(values), done=True):
                    yield _sse(event)
                yield _sse({"type": "health", "health": record})
                yield _sse({"type": "resume", "health": record})
                yield _sse({"type": "done", "stopReason": "host"})
                return

        async for event in run_turn(turn):
            if event["type"] == "__result__":
                result: TurnResult = event["result"]
                # The receipt: everything needed for the next turn, held by the
                # client and sent back, so any instance can answer it.
                yield _sse({"type": "resume", "health": result.health})
                sessions.save(session_id, health=result.health)
                continue
            # Written the moment it moves, so a stream the person cancels by
            # pressing something still leaves the record recorded.
            if event["type"] == "health" and isinstance(event.get("health"), dict):
                sessions.save(session_id, health=event["health"])
            yield _sse(event)

    return StreamingResponse(
        events(),
        media_type="text/event-stream",
        headers={
            "cache-control": "no-store",
            # A buffering proxy turns a stream into a slow response.
            "x-accel-buffering": "no",
            "connection": "keep-alive",
        },
    )


def _sse(event: dict[str, Any]) -> bytes:
    return f"data: {json.dumps(event, ensure_ascii=False)}\n\n".encode()


def _resumed(body: dict[str, Any], key: str) -> Any:
    """A value the client carried back from the last turn, if it did.

    Read defensively: a client that omits it, or sends the wrong shape, falls
    back to this instance's own memory rather than failing.
    """
    resume = body.get("resume")
    if not isinstance(resume, dict):
        return None
    value = resume.get(key)
    if key == "health":
        return dict(value) if isinstance(value, dict) and value else None
    return value if isinstance(value, str) and value else None


@app.get("/api/healthz")
@app.get("/healthz")
async def healthz() -> JSONResponse:
    """Whether this process is up, and how much it is holding.

    Answered at two paths because one of them does not always arrive behind a
    cloud front end that intercepts `/healthz` before the app sees it.
    """
    return JSONResponse({"ok": True, "sessions": len(sessions)})


def _is_api(path: str) -> bool:
    return path.startswith(("/api/", "/healthz"))


class BuiltClient(StaticFiles):
    """A front end served from its build folder, looked up on each request.

    So a client built while the server is running is served at once, with no
    restart, and one not built yet says how to build it instead of a bare 404.
    """

    def __init__(self, directory: Any, how_to_build: str) -> None:
        super().__init__(directory=directory, html=True, check_dir=False)
        self.folder = directory
        self.how_to_build = how_to_build

    async def __call__(self, scope: Any, receive: Any, send: Any) -> None:
        if self.folder.is_dir():
            await super().__call__(scope, receive, send)
            return
        path = scope.get("path", "")
        if _is_api(path):
            raise HTTPException(status_code=404)
        page = f"Not built yet. {self.how_to_build}, then reload this page.\n"
        await PlainTextResponse(page, status_code=404)(scope, receive, send)


def mount_clients() -> None:
    """Serves the front end at `/`.

    Mounted last so nothing here can shadow an API route.
    """
    app.mount(
        "/",
        BuiltClient(
            WEB_DIST,
            "Build the React client: npm install && npm run build",
        ),
        name="web",
    )

    @app.exception_handler(404)
    async def spa_fallback(request: Request, exc: Any) -> Any:
        # An endpoint that raises its own 404 (e.g. an unknown user id) keeps
        # its `detail`, the shape every other API error uses. Only unmatched
        # routes fall through to the SPA below.
        if isinstance(exc, StarletteHTTPException) and exc.detail != "Not Found":
            return _no_store({"detail": exc.detail}, 404)
        # A single-page app owns its own routing, so an unknown path that is
        # not an API path is a route the client knows about and the server
        # does not. An API path stays a 404, or a typo in a fetch silently
        # returns HTML and fails somewhere much less obvious.
        if _is_api(request.url.path) or not (WEB_DIST / "index.html").is_file():
            return _no_store({"error": f"No route for {request.url.path}"}, 404)
        return FileResponse(WEB_DIST / "index.html")


mount_clients()

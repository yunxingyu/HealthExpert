"""One conversation's health record, and its mirror of the renderer.

The record stays ours regardless. It is what the person reported, and it has
to survive a model that forgets and a chain that breaks. The client also
carries it back with every request (`resume`), so any instance can answer a
turn even when this store does not know the conversation.

What deliberately does not live here: the API key. It arrives with each request
and leaves with it.

**In memory, and that is a decision with a consequence.** Nothing is written to
disk and nothing outlives the process. The consequence is that this server does
not scale horizontally: a second instance would not know the first instance's
conversations. That is a real limit, written down here rather than discovered
when two people use the demo at once — and the fix, when it is wanted, is a
shared store behind this class, not a change to anything that calls it.
"""

from __future__ import annotations

import secrets
import threading
import time
from dataclasses import dataclass, field
from typing import Any

from .brain.ui import Canvas

#: How long an untouched conversation is kept.
#:
#: Reloading the page starts a new conversation, which is what a person means by
#: reloading — and every reload leaves a session behind that nothing will ever
#: ask for again. So they expire.
SESSION_TTL_SECONDS = 24 * 60 * 60

#: Above this many live sessions, the oldest are dropped regardless of age.
MAX_SESSIONS = 500


@dataclass
class Session:
    """One conversation."""

    id: str
    #: What the person has reported.
    health: dict[str, Any] = field(default_factory=dict)
    #: The surfaces this conversation's renderer holds, mirrored.
    canvas: Canvas = field(default_factory=Canvas)
    turns: int = 0
    #: How many inline surfaces this conversation has handed out. Separate
    #: from `turns`: a turn that failed still drew a card, and its id is not
    #: reused.
    inline_surfaces: int = 0
    #: The account the conversation belongs to, bound on first authenticated
    #: access. `None` until then.
    user_id: str | None = None

    def next_inline_surface_id(self, held: Any = ()) -> str:
        """A fresh id for an inline card, never one the renderer holds."""
        while True:
            self.inline_surfaces += 1
            candidate = f"inline-{self.inline_surfaces}"
            if candidate not in (held or ()):
                return candidate


class SessionStore:
    """The conversations, keyed by id, with a TTL and a count ceiling."""

    def __init__(self) -> None:
        self._sessions: dict[str, tuple[float, Session]] = {}
        self._lock = threading.Lock()

    def new_id(self) -> str:
        return secrets.token_hex(12)

    def get(self, session_id: str) -> Session:
        with self._lock:
            self._expire_locked()
            found = self._sessions.get(session_id)
            if found is None:
                session = Session(id=session_id)
                self._sessions[session_id] = (time.monotonic(), session)
                return session
            _, session = found
            self._sessions[session_id] = (time.monotonic(), session)
            return session

    def peek(self, session_id: str) -> Session | None:
        """The session if it exists, else None — never creates, never refreshes TTL."""
        with self._lock:
            self._expire_locked()
            found = self._sessions.get(session_id)
            return found[1] if found is not None else None

    def save(
        self,
        session_id: str,
        *,
        health: dict[str, Any] | None = None,
        turns: int | None = None,
    ) -> None:
        session = self.get(session_id)
        if health is not None:
            session.health = health
        if turns is not None:
            session.turns = turns

    def reset(self, session_id: str) -> None:
        with self._lock:
            self._sessions.pop(session_id, None)

    def _expire_locked(self) -> None:
        now = time.monotonic()
        expired = [
            session_id
            for session_id, (seen, _) in self._sessions.items()
            if now - seen > SESSION_TTL_SECONDS
        ]
        for session_id in expired:
            self._sessions.pop(session_id, None)
        if len(self._sessions) > MAX_SESSIONS:
            oldest = sorted(self._sessions.items(), key=lambda entry: entry[1][0])
            for session_id, _ in oldest[: len(self._sessions) - MAX_SESSIONS]:
                self._sessions.pop(session_id, None)

    def __len__(self) -> int:
        with self._lock:
            return len(self._sessions)

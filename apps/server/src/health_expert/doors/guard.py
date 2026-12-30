"""What a request may ask of this server, and how often on the server's key.

A visitor normally brings their own DeepSeek key, and pays for their own turns.
A deployment can also hold one (`DEEPSEEK_API_KEY`), so a demo works with no
key typed in. Then every turn is on the deployment's account, and these rules
are what stop the server being an open DeepSeek proxy:

  - a client may choose only a model this server advertises; anything else
    falls back to the server's default;
  - turns on the server's key are limited per client address, to
    `SHARED_KEY_TURNS_PER_HOUR` (default 60). Turns on a visitor's own key are
    not limited here.

None of this replaces putting the service behind an API gateway when it must
not be public.
"""

from __future__ import annotations

import os
import threading
import time
from collections import OrderedDict, deque
from collections.abc import Iterable
from typing import Any

#: Requests per address per hour on the server's own key.
SHARED_KEY_TURNS_PER_HOUR = int(os.environ.get("SHARED_KEY_TURNS_PER_HOUR", "60"))

_WINDOW_SECONDS = 3600.0
_MAX_ADDRESSES = 10_000


def chosen_model(requested: Any, allowed: Iterable[str], default: str) -> str:
    """The model to run: the one asked for if this server offers it, else the default."""
    asked = str(requested or "").strip()
    return asked if asked and asked in set(allowed) else default


def server_key() -> str:
    return os.environ.get("DEEPSEEK_API_KEY", "").strip()


def client_address(headers: Any, peer: str | None) -> str:
    """The caller's address: the last `X-Forwarded-For` hop behind a proxy."""
    forwarded = [
        hop.strip()
        for hop in str(headers.get("x-forwarded-for") or "").split(",")
        if hop.strip()
    ]
    return forwarded[-1] if forwarded else (peer or "unknown")


class RateLimit:
    """A sliding hour of requests per address, in this process's memory."""

    def __init__(self, per_hour: int) -> None:
        self.per_hour = per_hour
        self._seen: dict[str, deque[float]] = {}
        self._lock = threading.Lock()

    def allow(self, address: str, now: float | None = None) -> bool:
        if self.per_hour <= 0:
            return False
        moment = time.monotonic() if now is None else now
        with self._lock:
            if len(self._seen) > _MAX_ADDRESSES:
                self._seen.clear()
            stamps = self._seen.setdefault(address, deque())
            while stamps and moment - stamps[0] > _WINDOW_SECONDS:
                stamps.popleft()
            if len(stamps) >= self.per_hour:
                return False
            stamps.append(moment)
            return True

    def reset(self) -> None:
        with self._lock:
            self._seen.clear()


SHARED_KEY_LIMIT = RateLimit(SHARED_KEY_TURNS_PER_HOUR)

#: Said when the server's key has been used up for this address.
LIMITED = (
    "This demo's shared key has reached its limit for now. Add your own DeepSeek "
    "key (it stays in your browser) to keep going."
)

#: Registrations per address per hour. Registration is public and hashes a
#: password with bcrypt, so it is throttled like the shared key.
REGISTER_PER_HOUR = int(os.environ.get("REGISTER_PER_HOUR", "30"))
REGISTER_LIMIT = RateLimit(REGISTER_PER_HOUR)


_MAX_LOGIN_ACCOUNTS = 10_000


class LoginAttempts:
    """A sliding window of failed logins per username, in this process's memory.

    Once `max_attempts` failures land inside `window_seconds`, that username
    is refused before the database is touched. A successful login clears the
    record, so one typo does not count forever.

    The tracked usernames are capped at `max_accounts`. Overflow evicts the
    least-recently-used username, not the whole map: clearing everything
    would let an attacker flush a target's block by spraying cheap failures
    at other usernames. `blocked` and `record_failure` both count as use.
    """

    def __init__(
        self,
        max_attempts: int = 10,
        window_seconds: float = 300.0,
        max_accounts: int = _MAX_LOGIN_ACCOUNTS,
    ) -> None:
        self.max_attempts = max_attempts
        self.window_seconds = window_seconds
        self.max_accounts = max_accounts
        self._failures: OrderedDict[str, deque[float]] = OrderedDict()
        self._lock = threading.Lock()

    def _live(self, username: str, moment: float) -> deque[float]:
        stamps = self._failures.get(username)
        if stamps is None:
            return deque()
        while stamps and moment - stamps[0] > self.window_seconds:
            stamps.popleft()
        if not stamps:
            del self._failures[username]
        return stamps

    def blocked(self, username: str) -> bool:
        with self._lock:
            stamps = self._live(username, time.monotonic())
            if stamps:
                self._failures.move_to_end(username)
            return len(stamps) >= self.max_attempts

    def record_failure(self, username: str) -> None:
        moment = time.monotonic()
        with self._lock:
            stamps = self._live(username, moment)
            if not stamps:
                stamps = deque()
                self._failures[username] = stamps
            self._failures.move_to_end(username)
            stamps.append(moment)
            while len(self._failures) > self.max_accounts:
                self._failures.popitem(last=False)

    def clear(self, username: str) -> None:
        with self._lock:
            self._failures.pop(username, None)

    def reset(self) -> None:
        with self._lock:
            self._failures.clear()


LOGIN_ATTEMPTS = LoginAttempts()

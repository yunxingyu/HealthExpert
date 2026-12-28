"""The choices a door makes before the agent is asked anything.

Which model answers, and what a turn may cost. None of it is about a
particular door, and all of it has to be the same in every door.

`_today` is here for the same reason: the door is told what day it is by the
client, and has to read that the same sceptical way.
"""

from __future__ import annotations

import datetime as _dt
import os
from typing import Any

#: Tool loops need a ceiling: a model that keeps calling tools should stop, not bill.
MAX_TOOL_ROUNDS = 6

#: The model that answers when nobody picks one.
#:
#: `deepseek-chat` rather than `deepseek-reasoner`. The reasoner is slower to a
#: first surface and its reasoning tokens are not shown here; this app's turns
#: are mostly recall — the catalog, the component signatures and the rules are
#: all in the prompt — and the job is to pick a few components and bind them.
#: Read from the environment here and nowhere else, so setting `DEFAULT_MODEL`
#: moves every door together.
DEFAULT_MODEL = os.environ.get("DEFAULT_MODEL", "deepseek-chat")

#: What a panel turn asks for. Short, because the surface brief in the skill
#: already says what the panel is and what it may contain; this only names the
#: macro. `TodayOverview()` draws the standing home panel, bound to /health, so
#: once drawn it stays current by data alone.
PANEL_REQUEST = (
    "Draw this surface with `TodayOverview()` — bound, so it stays current by"
    " itself. Only the surface — no prose."
)


def _today(client: Any = None) -> str:
    """Today where the person is, not where the container is.

    The server may run in UTC, and a day of health data is counted in a
    calendar the person is holding. The browser is the only party that knows
    which day it is for them, so it says, and this reads it.

    Read sceptically, because it is untrusted input: a well-formed date within
    a day of the server's own is the only thing that can move this, which
    covers every real timezone and nothing else.
    """
    here = _dt.date.today()
    said = client.get("today") if isinstance(client, dict) else None
    if isinstance(said, str):
        try:
            theirs = _dt.date.fromisoformat(said)
        except ValueError:
            return here.isoformat()
        if abs((theirs - here).days) <= 1:
            return theirs.isoformat()
    return here.isoformat()

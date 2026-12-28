"""The data the host publishes for surfaces to bind.

The model composes every surface. The host's part is data: it owns a few
top-level keys of a surface's data model, keeps them current, and sends them as
ordinary `updateDataModel` messages to the surfaces that bind them. It never
rewrites a message the model wrote.

The roots, and what each holds:

    /health    the record: every metric, sleep detail and goal, as stored
    /today     today's date where the person is, as "YYYY-MM-DD"

A surface binds a root when one of its components reads a path under it: an
absolute `@path`, a `List` template over it, or `${/root/...}` inside a
`formatString`. The first time a surface binds a root it receives the root's
current value; after that, it receives the root again whenever the value
changes. `brain/ui.py` does the sending.
"""

from __future__ import annotations

import re
from collections.abc import Iterable
from typing import Any

from . import health as model

#: Roots kept for the whole conversation: any surface may bind them.
SESSION_ROOTS = ("health", "today")

ROOTS = frozenset(SESSION_ROOTS)

_INTERPOLATED = re.compile(r"\$\{\s*/([A-Za-z_][\w-]*)")


def health_values(record: dict[str, Any], today: str) -> dict[str, Any]:
    """What a surface binding `/health` or `/today` is sent."""
    return {"health": model.normalize(record), "today": today}


def roots_bound(components: Iterable[dict[str, Any]]) -> set[str]:
    """The host-owned roots these components read."""
    found: set[str] = set()

    def visit(value: Any) -> None:
        if isinstance(value, dict):
            for key, inner in value.items():
                if (
                    key in ("@path", "path")
                    and isinstance(inner, str)
                    and inner.startswith("/")
                ):
                    root = inner[1:].split("/", 1)[0]
                    if root in ROOTS:
                        found.add(root)
                else:
                    visit(inner)
        elif isinstance(value, list):
            for item in value:
                visit(item)
        elif isinstance(value, str) and "${" in value:
            found.update(root for root in _INTERPOLATED.findall(value) if root in ROOTS)

    for component in components:
        visit(component)
    return found


def components_of(message: dict[str, Any]) -> tuple[str | None, list[dict[str, Any]]]:
    """The surface a message touches and the components it carries."""
    for kind in ("createSurface", "updateComponents"):
        body = message.get(kind)
        if isinstance(body, dict):
            return body.get("surfaceId"), list(body.get("components") or [])
    return None, []

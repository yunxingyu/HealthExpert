"""The agent's system prompt, assembled.

Nothing in it is written here. The health half is markdown in `prompts/`; the
A2UI half is the SDK processor's own `prompt_snippet` (`brain/catalog.py`): the
Express grammar, the pruned catalog with its macros, and the worked examples,
generated from the same configuration that parses what the model writes. The
skills in `skills/` are that same configuration exported for other agents, by
`SkillGenerator(PROCESSOR.format)`, and a test holds the two together.

A prompt has two halves:

  stable     role, flow, data, and the A2UI snippet — identical on every turn,
             so the API's automatic context caching covers it
  volatile   the surface brief, today's date, the surface to draw into, what is
             on screen, and the health record so far — sent with each message
"""

from __future__ import annotations

from collections.abc import Iterable
from typing import Any

from .. import ROOT
from . import health as model
from .catalog import PROCESSOR, PROTOCOL_VERSION

SurfaceKind = str  # "inline" | "home"

#: The skill set this app ships: Express, as the SDK's modular skills.
SKILL_VARIANTS: list[str] = ["express-modular"]


def _read(*parts: str) -> str:
    return ROOT.joinpath(*parts).read_text("utf-8").strip()


ROLE = _read("prompts", "role.md")
FLOW = _read("prompts", "flow.md")
DATA = _read("prompts", "data.md")
SURFACE_BRIEFS: dict[str, str] = {
    kind: _read("prompts", f"surface-{kind}.md")
    for kind in ("inline", "home")
}

#: How a typed reply puts something on the screen.
WRITTEN_DRAWING = """\
## Putting something on the screen

To draw, write an `<a2ui>` block of A2UI Express in your reply, exactly as the
rules below describe. Everything outside the block is shown as prose."""


def describe_skill(variant: str = "express-modular") -> dict[str, Any]:
    """What a client can show about the A2UI skill the agent is given."""
    directory = ROOT / "skills" / variant
    names = (
        sorted(path.name for path in directory.iterdir() if path.is_dir())
        if directory.is_dir()
        else []
    )
    return {
        "variant": variant,
        "skills": names,
        "inferenceFormat": "express",
        "protocolVersion": PROTOCOL_VERSION,
        "characters": len(PROCESSOR.prompt_snippet),
    }


def describe_all_skills() -> list[dict[str, Any]]:
    return [describe_skill(variant) for variant in SKILL_VARIANTS]


def is_skill_variant(value: Any) -> bool:
    return isinstance(value, str) and value in SKILL_VARIANTS


def _json(value: Any) -> str:
    import json

    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def describe_record(record: dict[str, Any], today: str) -> str:
    """The record as the volatile half carries it: facts, not prose."""
    lines = model.summary(record, today)
    return "\n".join(f"  {line}" for line in lines)


def build_prompt_parts(
    *,
    surface: str,
    surface_id: str,
    health: dict[str, Any],
    today: str,
    on_screen: Iterable[str],
) -> tuple[str, str]:
    """The prompt's two halves: what never changes, and what this turn knows.

    `on_screen` is the surfaces the renderer holds, so the model never writes
    a surface again that is already there.
    """
    stable = f"{ROLE}\n\n{FLOW}\n\n{DATA}\n\n{WRITTEN_DRAWING}\n\n{PROCESSOR.prompt_snippet}"

    brief = SURFACE_BRIEFS.get(surface, SURFACE_BRIEFS["inline"])
    screen = (
        f"- Already on screen: {', '.join(f'`{name}`' for name in sorted(on_screen))}."
        if on_screen
        else "- Nothing is on screen yet."
    )
    volatile = "\n\n".join([
        brief,
        f"Today is {today}.",
        f"You are drawing into surface `{surface_id}` this turn.",
        "The health record so far:",
        describe_record(health, today),
        screen,
    ])
    return stable, volatile

"""A whole turn, driven by the scripted model: no key, no network."""

from __future__ import annotations

import pytest
from health_expert.brain.ui import Canvas, surface_of
from health_expert.doors.turn import TurnRequest, run_turn_collected


def request(message: str, **overrides):
    overrides.setdefault("canvas", Canvas())
    return TurnRequest(
        api_key="scripted",
        model="deepseek-chat",
        message=message,
        surface="inline",
        **overrides,
    )


@pytest.mark.asyncio
async def test_a_first_turn_logs_and_draws():
    outcome = await run_turn_collected(request("我今天走了 8432 步，帮我记一下"))

    assert "概览" in outcome["text"]
    assert outcome["errors"] == []
    # log_health ran and the record holds the number.
    assert outcome["health"]["steps"] == 8432
    # The turn drew the inline card and created the standing home panel.
    surfaces = {surface_of(message) for message in outcome["ui"]}
    assert surfaces == {"inline-1", "home"}


@pytest.mark.asyncio
async def test_a_goal_turn_sets_the_goal():
    outcome = await run_turn_collected(request("把每天的步数目标设成 8000"))
    assert outcome["health"]["goals"]["steps"] == 8000


@pytest.mark.asyncio
async def test_a_second_turn_sees_the_record():
    canvas = Canvas()
    first = await run_turn_collected(
        request("我今天走了 8432 步", canvas=canvas, surface_id="inline-1")
    )
    second = await run_turn_collected(
        request(
            "昨晚睡得怎么样",
            canvas=canvas,
            surface_id="inline-2",
            health=first["health"],
        )
    )
    assert second["health"]["steps"] == 8432  # the record survived the turn
    assert second["health"]["sleepHours"] == 7.5  # the sleep scenario logged it
    assert second["health"]["bedtime"] == "23:40"


@pytest.mark.asyncio
async def test_what_drew_is_valid_a2ui():
    """Every message a turn sends is one the renderer's mirror accepts."""
    from health_expert.brain.catalog import renderer_state

    canvas = Canvas()
    outcome = await run_turn_collected(
        request("我今天走了 8432 步", canvas=canvas, surface_id="inline-1")
    )
    mirror = renderer_state()
    for message in outcome["ui"]:
        mirror.apply(message)  # raises if the wire would refuse it
    assert set(mirror.surface_ids) == {"inline-1", "home"}

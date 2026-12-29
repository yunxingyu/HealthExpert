"""The tool switch: known tools act; unknown names are errors, not null."""

from __future__ import annotations

import pytest
from health_expert.brain.tools import ToolContext, run_tool


def _context() -> ToolContext:
    record: dict = {}

    def save(patch: dict) -> None:
        record.update(patch)

    return ToolContext(health=record, save=save)


@pytest.mark.asyncio
async def test_an_unknown_tool_is_an_error_naming_the_real_ones():
    output, is_error = await run_tool("a2ui", {}, _context())
    assert is_error is True
    assert "Unknown tool 'a2ui'" in output["error"]
    assert "log_health" in output["error"]
    assert "log_sleep" in output["error"]
    assert "set_goal" in output["error"]
    # It points the model at the text block instead of a tool call.
    assert "<a2ui>" in output["error"]

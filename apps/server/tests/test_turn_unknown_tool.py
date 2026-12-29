"""A round where the model fabricates a tool name: the error goes back to it.

DeepSeek, told to draw an A2UI block, sometimes emits a tool call named
`a2ui` instead of writing the block in its reply. The turn must answer that
call with an error the model can act on, not a silent null the model retries
until the round limit.
"""

from __future__ import annotations

import json
from types import SimpleNamespace
from typing import Any

import pytest
from health_expert.brain.ui import Canvas
from health_expert.doors.turn import TurnRequest, run_turn


def _chunk(
    content: str | None = None,
    tool_calls: list[Any] | None = None,
    finish_reason: str | None = None,
) -> SimpleNamespace:
    delta = SimpleNamespace(content=content, tool_calls=tool_calls or [])
    choice = SimpleNamespace(delta=delta, finish_reason=finish_reason)
    return SimpleNamespace(choices=[choice], usage=None)


def _call(index: int, id: str, name: str, arguments: str) -> SimpleNamespace:
    function = SimpleNamespace(name=name, arguments=arguments)
    return SimpleNamespace(index=index, id=id, type="function", function=function)


class _Completions:
    def __init__(self, a2ui_args: str = "{}") -> None:
        self.requests: list[dict[str, Any]] = []
        self.a2ui_args = a2ui_args

    def create(self, **body: Any):
        self.requests.append(body)
        return self._stream(body)

    async def _stream(self, body: dict[str, Any]):
        messages = body["messages"]
        if messages[-1].get("role") == "tool":
            # The model got the error back and corrected itself.
            yield _chunk(content="好的，已经记下了。")
            yield _chunk(finish_reason="stop")
            return
        yield _chunk(
            content="8432 步已经记下了。",
            tool_calls=[_call(0, "call_a2ui", "a2ui", self.a2ui_args)],
            finish_reason="tool_calls",
        )


class _Client:
    def __init__(self, completions: _Completions) -> None:
        self.chat = SimpleNamespace(completions=completions)


@pytest.mark.asyncio
async def test_an_unknown_tool_call_is_answered_with_an_error_the_model_can_fix():
    completions = _Completions()
    request = TurnRequest(
        api_key="test-key",
        model="deepseek-chat",
        message="我今天走了 8432 步",
        canvas=Canvas(),
        client=_Client(completions),
    )

    events = [event async for event in run_turn(request)]

    results = [e for e in events if e["type"] == "tool_result"]
    assert len(results) == 1
    assert results[0]["name"] == "a2ui"
    assert results[0]["isError"] is True
    assert "Unknown tool 'a2ui'" in results[0]["result"]["error"]

    # The model saw the error and corrected in the next round: two requests,
    # no six-round march, no error event.
    assert len(completions.requests) == 2
    assert "tool_choice" not in completions.requests[0]
    # After an unknown tool call the next round cannot call tools at all:
    # the model has to write its <a2ui> block in the reply text.
    assert completions.requests[1].get("tool_choice") == "none"
    tool_messages = [
        m for m in completions.requests[1]["messages"] if m.get("role") == "tool"
    ]
    assert "Unknown tool 'a2ui'" in tool_messages[-1]["content"]
    assert not any(e["type"] == "error" for e in events)


@pytest.mark.asyncio
async def test_an_a2ui_tool_call_with_dsl_arguments_draws_its_block():
    dsl = {
        "surface": "inline-1",
        "root": 'Column([heading, note], _, "stretch")',
        "heading": 'Text("### 心率 100 bpm")',
        "note": 'AdviceCard("慢呼吸", "吸气 4 秒、呼气 6 秒。", "健康")',
    }
    completions = _Completions(a2ui_args=json.dumps(dsl, ensure_ascii=False))
    request = TurnRequest(
        api_key="test-key",
        model="deepseek-chat",
        message="目前心率达到100，有何建议",
        canvas=Canvas(),
        client=_Client(completions),
    )

    events = [event async for event in run_turn(request)]

    results = [e for e in events if e["type"] == "tool_result"]
    assert results[0]["name"] == "a2ui"
    assert results[0]["isError"] is False
    ui = [e for e in events if e["type"] == "ui"]
    assert ui and ui[0]["surfaceId"] == "inline-1"
    assert any(
        "### 心率 100 bpm" in json.dumps(m, ensure_ascii=False)
        for e in ui
        for m in e["messages"]
    )
    # Tools stay enabled: no request carried tool_choice.
    assert all("tool_choice" not in body for body in completions.requests)
    assert not any(e["type"] == "error" for e in events)


LEAKED_A2UI = (
    "\n\n<\uFF5C\uFF5CDSML\uFF5C\uFF5C calls>\n"
    '<\uFF5C\uFF5CDSML\uFF5C\uFF5C invoke name="a2ui">\n'
    'surface("inline-1")\n'
    'root = Column([heading, tip], _, "stretch")\n'
    'heading = Text("### 心率 100 bpm")\n'
    'tip = AdviceCard("慢呼吸", "吸气 4 秒、呼气 6 秒。", "健康")\n'
    "</\uFF5C\uFF5CDSML\uFF5C\uFF5C invoke>\n"
    "</\uFF5C\uFF5CDSML\uFF5C\uFF5C calls>"
)


class _LeakCompletions(_Completions):
    async def _stream(self, body: dict[str, Any]):
        if body["messages"][-1].get("role") != "tool":
            yield _chunk(
                content="8432 步已经记下了。",
                tool_calls=[_call(0, "call_a2ui", "a2ui", "{}")],
                finish_reason="tool_calls",
            )
            return
        text = "先看看。\n" + LEAKED_A2UI
        for i in range(0, len(text), 7):
            yield _chunk(content=text[i : i + 7])
        yield _chunk(finish_reason="stop")


@pytest.mark.asyncio
async def test_a_leaked_dsml_drawing_is_drawn_and_kept_out_of_the_text():
    completions = _LeakCompletions()
    request = TurnRequest(
        api_key="test-key",
        model="deepseek-chat",
        message="目前心率达到100，有何建议",
        canvas=Canvas(),
        client=_Client(completions),
    )

    events = [event async for event in run_turn(request)]

    ui = [e for e in events if e["type"] == "ui"]
    assert ui and ui[0]["surfaceId"] == "inline-1"
    assert any(
        "### 心率 100 bpm" in json.dumps(m, ensure_ascii=False)
        for e in ui
        for m in e["messages"]
    )
    text = "".join(e["delta"] for e in events if e["type"] == "text")
    assert "DSML" not in text
    assert "先看看。" in text
    assert not any(e["type"] == "error" for e in events)

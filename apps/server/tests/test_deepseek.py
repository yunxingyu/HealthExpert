"""The DeepSeek layer, driven through the scripted client (no network)."""

from __future__ import annotations

import pytest
from health_expert.deepseek import (
    DeepSeekError,
    _describe,
    describe_api_error,
    stream_interaction,
    tool_result_message,
)
from health_expert.scripted import ScriptedClient


async def collect(events):
    text = []
    result = None
    async for event in events:
        if event["type"] == "text":
            text.append(event["delta"])
        elif event["type"] == "result":
            result = event["result"]
    return "".join(text), result


@pytest.mark.asyncio
async def test_stream_yields_text_then_result():
    client = ScriptedClient()
    messages = [
        {"role": "system", "content": "You are a health assistant."},
        {"role": "user", "content": "我今天走了 8432 步"},
    ]
    text, result = await collect(
        stream_interaction(
            api_key="scripted", model="deepseek-chat", messages=messages, client=client
        )
    )
    assert "概览" in text
    assert result is not None
    # The steps scenario calls log_health, streamed as one delta.
    assert [call.name for call in result.tool_calls] == ["log_health"]
    assert result.tool_calls[0].args == {
        "kind": "steps",
        "value": 8432,
        "unit": "步",
    }
    assert result.status == "tool_calls"
    # Usage arrives because stream_options asked for it.
    assert result.usage.input_tokens > 0
    assert result.usage.output_tokens > 0


@pytest.mark.asyncio
async def test_two_tool_calls_in_one_round():
    client = ScriptedClient()
    _, result = await collect(
        stream_interaction(
            api_key="scripted",
            model="deepseek-chat",
            messages=[{"role": "user", "content": "昨晚 11 点半睡，睡得还行"}],
            client=client,
        )
    )
    assert [(c.name, sorted(c.args)) for c in result.tool_calls] == [
        ("log_sleep", ["bedtime", "quality", "wakeup"]),
        ("log_health", ["kind", "unit", "value"]),
    ]


@pytest.mark.asyncio
async def test_after_tool_round_calls_nothing():
    client = ScriptedClient()
    _, result = await collect(
        stream_interaction(
            api_key="scripted",
            model="deepseek-chat",
            messages=[
                {"role": "user", "content": "步"},
                {"role": "assistant", "content": None, "tool_calls": []},
                {"role": "tool", "tool_call_id": "call_steps", "content": "{}"},
            ],
            client=client,
        )
    )
    assert result.tool_calls == []
    assert result.status == "stop"


def test_tool_call_replays_as_an_assistant_message():
    from health_expert.deepseek import ToolCall

    call = ToolCall(id="call_1", name="log_health", args={"kind": "steps", "value": 10})
    assert call.as_message() == {
        "role": "assistant",
        "content": None,
        "tool_calls": [
            {
                "id": "call_1",
                "type": "function",
                "function": {
                    "name": "log_health",
                    "arguments": '{"kind": "steps", "value": 10}',
                },
            }
        ],
    }


def test_tool_result_message_pairs_with_the_call():
    from health_expert.deepseek import ToolCall

    call = ToolCall(id="call_1", name="log_health", args={})
    message = tool_result_message(call, {"recorded": {"steps": 10}})
    assert message["role"] == "tool"
    assert message["tool_call_id"] == "call_1"
    assert "steps" in message["content"]


def test_errors_get_sentences():
    assert "rejected" in str(_describe(401, "bad key"))
    assert not _describe(401, "x").retryable
    assert _describe(429, "busy").retryable
    assert _describe(503, "down").retryable
    assert not _describe(404, "no model").retryable
    assert "balance" in str(_describe(402, "insufficient balance"))


def test_describe_api_error_keeps_retryable_flag():
    described = describe_api_error(DeepSeekError("busy", 429, True))
    assert described == {"type": "error", "message": "busy", "retryable": True}


@pytest.mark.asyncio
async def test_tool_choice_is_forwarded_only_when_given():
    from types import SimpleNamespace

    seen: list[dict] = []

    class Completions:
        def create(self, **body):
            seen.append(body)

            async def stream():
                if False:
                    yield None

            return stream()

    client = SimpleNamespace(chat=SimpleNamespace(completions=Completions()))
    tools = [{"type": "function", "function": {"name": "x", "parameters": {}}}]

    await collect(
        stream_interaction(
            api_key="k",
            model="m",
            messages=[],
            tools=tools,
            tool_choice="none",
            client=client,
        )
    )
    assert seen[0]["tool_choice"] == "none"

    await collect(
        stream_interaction(
            api_key="k", model="m", messages=[], tools=tools, client=client
        )
    )
    assert "tool_choice" not in seen[1]

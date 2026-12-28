"""A canned DeepSeek client, for `DEEPSEEK_API_KEY=scripted`.

The same chunk shapes the OpenAI SDK streams, replayed from a script, so the
whole loop — prompt, tools, A2UI blocks, corrections — runs with no key and no
network. It is what the demo shows without a key and what the tests drive.

The script reads the conversation it is handed and answers one of four ways:

  1. The person logged something by hand (a `tool` message is present): the
     model confirms and refreshes the standing home panel.
  2. The person mentioned steps: it draws a quick-log card, creates the home
     panel, and calls `log_health`.
  3. The person mentioned sleep: it draws the sleep report, and calls
     `log_sleep` plus `log_health`.
  4. The person mentioned a goal: it draws the steps goal and calls
     `set_goal`.
  5. Anything else: plain advice, plus the home panel.

Every first turn also creates the standing home panel, so the refresh after a
tool round always has a surface to update.
"""

from __future__ import annotations

from collections.abc import AsyncIterator, Sequence
from types import SimpleNamespace
from typing import Any

__all__ = ["ScriptedClient"]


def _chunk(
    content: str | None = None,
    tool_calls: list[Any] | None = None,
    finish_reason: str | None = None,
    usage: dict[str, int] | None = None,
) -> SimpleNamespace:
    """One SSE chunk, shaped like the OpenAI SDK's `ChatCompletionChunk`.

    Only the fields `deepseek.py` reads: one choice, its delta, a finish
    reason, and the final usage.
    """
    delta = SimpleNamespace(content=content, tool_calls=tool_calls or [])
    choice = SimpleNamespace(delta=delta, finish_reason=finish_reason)
    return SimpleNamespace(
        choices=[choice],
        usage=SimpleNamespace(**usage) if usage else None,
    )


def _tool_call_delta(
    index: int, id: str, name: str, arguments: str
) -> SimpleNamespace:
    function = SimpleNamespace(name=name, arguments=arguments)
    return SimpleNamespace(index=index, id=id, type="function", function=function)


def _content_chunks(text: str, size: int = 12) -> list[SimpleNamespace]:
    """The prose as several deltas, so the streaming path is exercised."""
    return [_chunk(content=text[i : i + size]) for i in range(0, len(text), size)]


def _text_of(messages: Sequence[dict[str, Any]]) -> str:
    """What the person actually said, not the prompt around it.

    The turn sends the volatile half of the prompt and the person's words in
    one user message, separated by `---`. The scripted model decides on the
    words, so it reads only past the marker.
    """
    last_user = next(
        (m for m in reversed(messages) if m.get("role") == "user"), None
    )
    content = last_user.get("content") if last_user else None
    text = str(content) if isinstance(content, str) else ""
    marker = "\n\n---\n\n"
    return text.split(marker, 1)[1].strip() if marker in text else text.strip()


def _has_tool_round(messages: Sequence[dict[str, Any]]) -> bool:
    return any(m.get("role") == "tool" for m in messages)


def _finished(usage: dict[str, int], reason: str) -> SimpleNamespace:
    return _chunk(finish_reason=reason, usage=usage)


def _usage(input_tokens: int = 400, output_tokens: int = 120) -> dict[str, int]:
    return {
        "prompt_tokens": input_tokens,
        "completion_tokens": output_tokens,
        "prompt_cache_hit_tokens": input_tokens // 2,
        "prompt_cache_miss_tokens": input_tokens - input_tokens // 2,
    }



async def _scripted_stream(messages: Sequence[dict[str, Any]]) -> AsyncIterator[Any]:
    """The canned replies, picked by what the conversation holds."""
    said = _text_of(messages)
    after_tool = _has_tool_round(messages)

    async def emit(text: str) -> AsyncIterator[Any]:
        for chunk in _content_chunks(text):
            yield chunk

    if after_tool:
        async for chunk in emit(
            "已记录。首页已经更新，你可以继续问我，或者直接在卡片上操作。"
        ):
            yield chunk
        async for chunk in emit(
            '\n\n<a2ui>\nsurface("home", update=true)\nroot = TodayOverview()\n</a2ui>\n'
        ):
            yield chunk
        yield _finished(_usage(), "stop")
        return

    if "睡" in said:
        async for chunk in emit("好的，我先记下你昨晚的睡眠数据。"):
            yield chunk
        async for chunk in emit(
            '\n\n<a2ui>\nroot = Column([report, note], _, "stretch")\n'
            'report = SleepReport()\nnote = Text("规律的睡眠节奏比时长更重要。")'
            '\nsurface("home")\nroot = TodayOverview()\n</a2ui>\n'
        ):
            yield chunk
        yield _chunk(tool_calls=[
            _tool_call_delta(
                0,
                "call_sleep",
                "log_sleep",
                '{"bedtime": "23:40", "wakeup": "07:10", "quality": "good"}',
            ),
            _tool_call_delta(
                1,
                "call_hours",
                "log_health",
                '{"kind": "sleepHours", "value": 7.5, "unit": "小时"}',
            ),
        ])
        yield _finished(_usage(), "tool_calls")
        return

    if "目标" in said:
        async for chunk in emit("好的，目标更新如下。"):
            yield chunk
        async for chunk in emit(
            '\n\n<a2ui>\nroot = StepsGoal()\nsurface("home")\nroot = TodayOverview()\n</a2ui>\n'
        ):
            yield chunk
        yield _chunk(tool_calls=[
            _tool_call_delta(0, "call_goal", "set_goal", '{"metric": "steps", "value": 8000}')
        ])
        yield _finished(_usage(), "tool_calls")
        return

    if "步" in said:
        async for chunk in emit("好的，我先记下你的步数，再给你今天的概览。"):
            yield chunk
        async for chunk in emit(
            '\n\n<a2ui>\nroot = Column([tip, quick], _, "stretch")\n'
            'tip = AdviceCard("动起来", "每坐一小时就起身活动两分钟，'
            '对腰背和血糖都有好处。", "运动")\n'
            "quick = Button(quick_child, \"primary\", "
            'Event("quickLog", {kind: "steps", value: 5000, unit: "步"}))\n'
            'quick_child = Text("记 5000 步")\n'
            'surface("home")\nroot = TodayOverview()\n</a2ui>\n'
        ):
            yield chunk
        yield _chunk(tool_calls=[
            _tool_call_delta(
                0,
                "call_steps",
                "log_health",
                '{"kind": "steps", "value": 8432, "unit": "步"}',
            )
        ])
        yield _finished(_usage(), "tool_calls")
        return

    async for chunk in emit(
        "我可以帮你记录健康数据、分析睡眠、管理目标。"
        "告诉我今天的步数或昨晚的睡眠，或者直接让我给些建议。"
    ):
        yield chunk
    async for chunk in emit(
        '\n\n<a2ui>\nroot = AdviceCard("每日小建议", "每天喝够 8 杯水，'
        '久坐时每小时起身活动两分钟。", "健康")\n'
        'surface("home")\nroot = TodayOverview()\n</a2ui>\n'
    ):
        yield chunk
    yield _finished(_usage(), "stop")


class _Completions:
    async def create(self, **kwargs: Any) -> AsyncIterator[Any]:
        # An async generator, like the OpenAI SDK's `create(stream=True)`
        # returns; `deepseek.py` awaits it when awaitable, then iterates.
        messages = kwargs.get("messages") or []
        async for chunk in _scripted_stream(messages):
            yield chunk


class _Chat:
    def __init__(self) -> None:
        self.completions = _Completions()


class ScriptedClient:
    """The interface `deepseek.py` expects: `client.chat.completions.create`."""

    def __init__(self) -> None:
        self.chat = _Chat()
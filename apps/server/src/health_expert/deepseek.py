"""The DeepSeek model, through its OpenAI-compatible chat completions API.

The `openai` SDK does the transport (`https://api.deepseek.com` by default;
`DEEPSEEK_BASE_URL` overrides for a proxy or another OpenAI-compatible
provider). `chat.completions.create(stream=True)` yields chunks; what is left
is this app's part: turning a stream of chunks into one result the agent loop
can act on.

Three things the SDK does not decide, which cost real bugs the first time:

  **A tool call's arguments are not whole until the stream ends.** They arrive
  as partial JSON across several deltas, one fragment per chunk. Only the
  assembled string parses.

  **Usage only arrives if you ask.** Without `stream_options={"include_usage":
  true}` the stream's final chunk carries no usage, and every turn reports zero
  tokens. DeepSeek also reports the context cache hits, because it caches the
  message prefix automatically and charges less for it — `cacheReadTokens`
  carries that, so the numbers on screen match the bill.

  **`deepseek-reasoner` thinks before it answers.** Its reasoning arrives as
  `reasoning_content` deltas, separate from the answer. This app defaults to
  `deepseek-chat`, and drops reasoning deltas; switching `DEFAULT_MODEL` to
  the reasoner keeps working with no code change.

The DeepSeek API has no server-side conversation: the whole history is resent
every round and cached by prefix, so there is no interaction id to resume, and
the conversation's state lives in the health record the client carries back.

`DEEPSEEK_API_KEY=scripted` selects the scripted client (`scripted.py`), so the
app runs with no key at all: the same loop, a canned model. That is also how
the tests drive the loop without a network.
"""

from __future__ import annotations

import inspect
import json
import os
import re
from collections.abc import AsyncIterator, Sequence
from dataclasses import dataclass, field
from typing import Any

__all__ = [
    "DeepSeekError",
    "InteractionResult",
    "ToolCall",
    "Usage",
    "client_for",
    "describe_api_error",
    "stream_interaction",
    "tool_result_message",
]


@dataclass
class Usage:
    input_tokens: int = 0
    output_tokens: int = 0
    cached_tokens: int = 0
    thought_tokens: int = 0

    def as_dict(self) -> dict[str, int]:
        return {
            "inputTokens": self.input_tokens,
            "outputTokens": self.output_tokens,
            # DeepSeek caches the message prefix automatically and reports the
            # hits in `usage`; there is no write to pay for separately.
            "cacheReadTokens": self.cached_tokens,
            "cacheWriteTokens": 0,
            "thoughtTokens": self.thought_tokens,
        }


@dataclass
class ToolCall:
    id: str
    name: str
    args: dict[str, Any]

    def as_message(self) -> dict[str, Any]:
        """This call as an `assistant` message the API will accept back.

        A round of tool use is two halves — what the model asked for and what
        came back — and the API only accepts the second if it is preceded by
        the first, in this exact shape.
        """
        return {
            "role": "assistant",
            "content": None,
            "tool_calls": [
                {
                    "id": self.id,
                    "type": "function",
                    "function": {
                        "name": self.name,
                        "arguments": json.dumps(self.args, ensure_ascii=False),
                    },
                }
            ],
        }


def tool_result_message(call: ToolCall, output: Any) -> dict[str, Any]:
    """A tool's answer, as the `tool` message that pairs with the call."""
    return {
        "role": "tool",
        "tool_call_id": call.id,
        "content": json.dumps(
            output if isinstance(output, dict) else {"result": output},
            ensure_ascii=False,
            default=str,
        ),
    }


@dataclass
class InteractionResult:
    tool_calls: list[ToolCall] = field(default_factory=list)
    text: str = ""
    usage: Usage = field(default_factory=Usage)
    #: The stream's finish_reason: "stop", "tool_calls", "length", ...
    status: str | None = None


class DeepSeekError(Exception):
    """An API failure in words the person in front of the app can act on.

    "401" is not a message; "that key was rejected" is. The key comes from the
    person using the app, so auth failures are the most likely error here and
    deserve the clearest wording.
    """

    def __init__(
        self, message: str, status: int = 500, retryable: bool = False
    ) -> None:
        super().__init__(message)
        self.status = status
        self.retryable = retryable


def _google_style_message(detail: str) -> str:
    """The `message` inside an API error body, or the detail as it came."""
    found = re.search(r"""['"]message['"]\s*:\s*['"](.+?)['"]\s*[,}]""", detail)
    return (found.group(1) if found else detail).strip()


def _describe(status: int, detail: str) -> DeepSeekError:
    if status in (401, 403):
        return DeepSeekError(
            "That API key was rejected. Check it is a DeepSeek key"
            " (platform.deepseek.com/api_keys).",
            status,
            False,
        )
    if status == 402:
        return DeepSeekError(
            "That DeepSeek account has no balance left. Top it up at"
            " platform.deepseek.com.",
            status,
            False,
        )
    if status == 429:
        return DeepSeekError(
            "That key has hit its rate limit. Wait a moment and try again.",
            status,
            True,
        )
    if status in (400, 404, 422):
        # A model that does not exist, a request the API refuses: a second
        # attempt with the same body is not going to go better.
        said = _google_style_message(detail)
        return DeepSeekError(
            f"DeepSeek refused the request: {said or 'bad request'}", status, False
        )
    if status >= 500:
        said = detail.strip()
        return DeepSeekError(
            f"DeepSeek had a problem. Worth trying again. ({said[:300]})"
            if said
            else "DeepSeek had a problem. Worth trying again.",
            status,
            True,
        )
    return DeepSeekError(detail or f"DeepSeek returned {status}.", status, False)


def _from_api_error(error: Exception) -> DeepSeekError:
    """An SDK exception, turned into one of ours.

    Matched on the status code the SDK carries rather than on the class, so a
    rename upstream degrades to the generic message instead of to a crash.
    """
    if isinstance(error, DeepSeekError):
        return error
    status = (
        getattr(error, "status_code", None)
        or getattr(error, "code", None)
        or getattr(getattr(error, "response", None), "status_code", None)
    )
    try:
        status = int(status)
    except (TypeError, ValueError):
        status = 500

    detail = ""
    try:
        response = getattr(error, "response", None)
        if response is not None:
            payload = response.json() if callable(getattr(response, "json", None)) else None
            if isinstance(payload, dict):
                inner = payload.get("error")
                detail = str(
                    inner.get("message") if isinstance(inner, dict) else (inner or "")
                )
    except Exception:  # noqa: BLE001 - the SDK's own text still carries it
        detail = str(error)
    return _describe(status, detail)


def describe_api_error(error: Exception) -> dict[str, Any]:
    """The error, as the event the browser renders."""
    if isinstance(error, DeepSeekError):
        return {"type": "error", "message": str(error), "retryable": error.retryable}
    if isinstance(error, (TimeoutError, __import__("asyncio").CancelledError)):
        return {"type": "error", "message": "Stopped.", "retryable": False}
    described = _from_api_error(error)
    return {
        "type": "error",
        "message": str(described),
        "retryable": described.retryable,
    }


def client_for(api_key: str, base_url: str | None = None) -> Any:
    """The client this key talks to: DeepSeek's API, or the scripted model."""
    if api_key == "scripted":
        from .scripted import ScriptedClient

        return ScriptedClient()
    from openai import AsyncOpenAI

    return AsyncOpenAI(
        api_key=api_key,
        base_url=(
            base_url
            or os.environ.get("DEEPSEEK_BASE_URL")
            or "https://api.deepseek.com"
        ),
        # One retry on a connection drop is free; the API's own 429 and 5xx
        # are read as errors below, so a busy key gets a sentence, not a hang.
        max_retries=1,
    )


def _read_usage(raw: Any) -> Usage:
    """The final chunk's usage, DeepSeek's extra cache fields included."""
    details = getattr(raw, "completion_tokens_details", None)
    return Usage(
        input_tokens=int(getattr(raw, "prompt_tokens", 0) or 0),
        output_tokens=int(getattr(raw, "completion_tokens", 0) or 0),
        cached_tokens=int(getattr(raw, "prompt_cache_hit_tokens", 0) or 0),
        thought_tokens=int(getattr(details, "reasoning_tokens", 0) or 0),
    )


def _parse_args(raw: str) -> dict[str, Any]:
    """Streamed tool arguments, which are only valid JSON once complete."""
    if not raw.strip():
        return {}
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError:
        return {}
    return parsed if isinstance(parsed, dict) else {}


async def stream_interaction(
    *,
    api_key: str,
    model: str,
    messages: Sequence[dict[str, Any]],
    tools: Sequence[dict[str, Any]] | None = None,
    #: "none" turns tool calls off for this request while [tools] stays in the
    #: body — the way to make a model that keeps calling a fabricated tool
    #: write its answer as text instead.
    tool_choice: str | None = None,
    base_url: str | None = None,
    #: Injectable so a test can drive the whole loop off a scripted stream.
    client: Any | None = None,
) -> AsyncIterator[dict[str, Any]]:
    """One model turn, streamed.

    An async generator rather than a function taking an `on_text` callback, and
    the difference is not stylistic. The caller is itself a generator feeding an
    SSE response, and a callback cannot yield — so a callback-shaped version has
    to buffer every delta until the model turn ends and emit them all at once,
    which is exactly the "screen stays empty, then everything lands" behaviour
    the streaming exists to avoid.

    Yields `{"type": "text", "delta": ...}` as prose arrives, then exactly one
    `{"type": "result", "result": InteractionResult}` last.
    """
    llm = client or client_for(api_key, base_url)
    body: dict[str, Any] = {
        "model": model,
        "messages": [dict(message) for message in messages],
        "stream": True,
        # Without this the stream carries no usage at all, and every turn
        # reports zero tokens. DeepSeek honours it like OpenAI does.
        "stream_options": {"include_usage": True},
    }
    if tools:
        body["tools"] = [dict(tool) for tool in tools]
        if tool_choice is not None:
            body["tool_choice"] = tool_choice

    result = InteractionResult()
    # Tool calls are addressed by index, and a call's arguments arrive across
    # several deltas as partial JSON — whole only once the stream ends.
    open_calls: dict[int, dict[str, str]] = {}

    try:
        # The OpenAI SDK returns an awaitable `AsyncStream`; a caller-supplied
        # client (the scripted one, tests) may return a plain async generator.
        # Both shapes are taken, so `stream_interaction` stays one loop.
        stream = llm.chat.completions.create(**body)
        if inspect.isawaitable(stream):
            stream = await stream
        async for chunk in stream:
            choices = getattr(chunk, "choices", None)
            choice = choices[0] if choices else None
            if choice is None:
                continue
            delta = getattr(choice, "delta", None)
            if delta is not None:
                content = getattr(delta, "content", None)
                if isinstance(content, str) and content:
                    result.text += content
                    yield {"type": "text", "delta": content}
                # Reasoning (deepseek-reasoner) is deliberately not shown: this
                # app defaults to deepseek-chat, and the transcript is for the
                # answer, not the thinking.
                for call in getattr(delta, "tool_calls", None) or []:
                    index = getattr(call, "index", 0)
                    index = index if isinstance(index, int) else 0
                    slot = open_calls.setdefault(
                        index, {"id": "", "name": "", "args": ""}
                    )
                    if getattr(call, "id", None):
                        slot["id"] = str(call.id)
                    function = getattr(call, "function", None)
                    if function is not None:
                        if getattr(function, "name", None):
                            slot["name"] = str(function.name)
                        if getattr(function, "arguments", None):
                            slot["args"] += str(function.arguments)
            usage = getattr(chunk, "usage", None)
            if usage is not None:
                result.usage = _read_usage(usage)
            finish = getattr(choice, "finish_reason", None)
            if finish:
                result.status = str(finish)
    except Exception as error:
        raise _from_api_error(error) from error

    # A stream that ends without a finish reason still owes us its calls.
    for slot in open_calls.values():
        if slot["name"]:
            result.tool_calls.append(
                ToolCall(
                    id=slot["id"] or f"call_{slot['name']}",
                    name=slot["name"],
                    args=_parse_args(slot["args"]),
                )
            )

    yield {"type": "result", "result": result}

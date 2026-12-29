"""One turn of the conversation: ask the model, send what it draws.

In order:

  1. Record what the person did: the press, and whatever they changed on
     screen (`Canvas.edits`). Both are facts, recorded before the model hears
     of them.
  2. Send the surfaces the new data they bind (`Canvas.provide`), so the home
     panel moves the moment a number lands.
  3. Ask the model, streaming. Its prose and its `<a2ui>` blocks are read by
     the A2UI SDK processor (`brain/ui.py`): each block is validated against
     what the renderer already holds, its macros expanded, and sent.
  4. When it calls a tool, run it. The record's new value goes to every
     surface that binds `/health`.
  5. Tell the model, once, about a block that was refused, so it can write it
     again corrected.
  6. Hand back the receipt.

DeepSeek keeps no server-side conversation, so every round resends the whole
turn so far — the only state resumed from the server is the health record
itself, which the API caches by prefix.
"""

from __future__ import annotations

import json
import time
from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from typing import Any

from ..brain import data
from ..brain import health as model
from ..brain.inbound import RendererError, SurfaceAction
from ..brain.skills import build_prompt_parts
from ..brain.tools import TOOL_NAMES, TOOLS, ToolContext, run_tool
from ..brain.ui import Canvas, Drawing, DsmlGate, surface_of
from ..deepseek import (
    describe_api_error,
    stream_interaction,
    tool_result_message,
)
from .settings import MAX_TOOL_ROUNDS, _today


@dataclass
class TurnRequest:
    api_key: str
    model: str
    #: What the person typed. Empty when `action` carries the turn instead.
    message: str = ""
    #: The press this turn answers, as the renderer reported it (v1.0).
    action: SurfaceAction | None = None
    #: Errors the renderer reported since the last turn.
    errors: list[RendererError] = field(default_factory=list)
    #: The renderer's data model by surface (`a2uiRendererDataModel`).
    data_model: dict[str, Any] = field(default_factory=dict)
    health: dict[str, Any] = field(default_factory=dict)
    surface: str = "inline"
    surface_id: str = "inline-1"
    #: What the browser knows about when the person is. See `_today`.
    client_hints: dict[str, Any] | None = None
    #: The agent's mirror of the renderer's surfaces, from the session.
    canvas: Canvas = field(default_factory=Canvas)
    #: Injectable so a test can drive the loop from a scripted stream.
    client: Any | None = None


@dataclass
class TurnResult:
    health: dict[str, Any]
    stop_reason: str | None = None


def describe_action(action: SurfaceAction | None) -> str:
    """The press, as a sentence the model is told."""
    if action is None:
        return ""
    said = f'They pressed "{action.name}" on surface "{action.surface_id}".'
    if action.user_message:
        said += f" It said: {action.user_message}"
    if action.context:
        said += f" It carried: {json.dumps(action.context, ensure_ascii=False)}."
    return said


def ui_events(
    messages: list[dict[str, Any]], done: bool = False
) -> list[dict[str, Any]]:
    """A2UI messages as transport events, one per surface, in order."""
    out: list[dict[str, Any]] = []
    for message in messages:
        surface = surface_of(message)
        if out and out[-1]["surfaceId"] == surface:
            out[-1]["messages"].append(message)
        else:
            out.append({
                "type": "ui",
                "surfaceId": surface,
                "messages": [message],
                "done": done,
            })
    return out


def _say(text: str) -> dict[str, Any]:
    return {"role": "user", "content": text}


def _a2ui_tool_block(args: Any) -> str | None:
    """A made-up `a2ui` tool call's arguments, as the Express block they are.

    DeepSeek, asked to draw an A2UI block, sometimes calls a tool named
    `a2ui` instead of writing the block in its reply. Its JSON arguments are
    the block's statements: `surface` names the surface to draw into and every
    other key is one `name = Expression` line, in order. No arguments, or a
    shape that is not that, gives None.
    """
    if not isinstance(args, dict) or not args:
        return None
    lines: list[str] = []
    surface = args.get("surface")
    if isinstance(surface, str) and surface.strip():
        lines.append(f"surface({json.dumps(surface.strip(), ensure_ascii=False)})")
    assignments = 0
    for key, value in args.items():
        if key == "surface":
            continue
        if not isinstance(key, str) or not key.isidentifier():
            return None
        if not isinstance(value, str):
            return None
        lines.append(f"{key} = {value}")
        assignments += 1
    if assignments == 0:
        return None
    return "\n".join(lines)


async def run_turn(request: TurnRequest) -> AsyncIterator[dict[str, Any]]:
    """Runs one turn, yielding transport events as they happen."""
    today = _today(request.client_hints)
    canvas: Canvas = request.canvas

    # 1. What the person did.
    record = dict(request.health)
    edits = canvas.edits(request.data_model)
    if edits:
        record = model.merge(record, edits)
    action = request.action

    def values(_surface_id: str) -> dict[str, Any]:
        return data.health_values(record, today)

    # 2. The surfaces on screen catch up with the record.
    for event in ui_events(canvas.provide(values), done=True):
        yield event

    def save(patch: dict[str, Any]) -> None:
        nonlocal record
        record = model.merge(record, patch)

    context = ToolContext(health=record, save=save)

    lines = [request.message or describe_action(action)]
    for error in request.errors:
        lines.append(f"[renderer] The renderer reported an error: {error.describe()}")
    opening = "\n\n".join(line for line in lines if line) or "Continue."

    yield {"type": "start", "model": request.model, "surfaceId": request.surface_id}

    began = time.perf_counter()
    marks: dict[str, float] = {}

    def mark(name: str) -> bool:
        if name in marks:
            return False
        marks[name] = round((time.perf_counter() - began) * 1000, 1)
        return True

    stable, volatile = build_prompt_parts(
        surface=request.surface,
        surface_id=request.surface_id,
        health=record,
        today=today,
        on_screen=canvas.surfaces,
    )

    # Each round sends the whole turn so far: DeepSeek keeps no server-side
    # conversation, and its context cache makes the resend cheap.
    messages: list[dict[str, Any]] = [
        {"role": "system", "content": stable},
        _say(f"{volatile}\n\n---\n\n{opening}"),
    ]
    stop_reason: str | None = None
    told_rejected = False
    #: Set once the model calls a tool that does not exist: the rest of the
    #: turn sends tool_choice="none", so it cannot keep calling it. DeepSeek
    #: then sometimes leaks its tool-call markup as text; DsmlGate handles it.
    tools_off = False

    for round_index in range(MAX_TOOL_ROUNDS):
        drawing = Drawing(canvas, request.surface_id, values)
        dsml = DsmlGate()
        rejected: tuple[str, str] | None = None
        round_said = ""

        def read(
            events: list[tuple],
            reading: Drawing = drawing,
            round_no: int = round_index,
        ) -> list[dict[str, Any]]:
            nonlocal rejected, round_said
            out: list[dict[str, Any]] = []
            for event in events:
                kind = event[0]
                if kind == "text":
                    round_said += event[1]
                    mark("firstWord")
                    out.append(
                        {"type": "text", "delta": event[1], "round": round_no}
                    )
                elif kind == "ui":
                    if mark("firstSurface"):
                        out.append({"type": "timing", "ms": dict(marks)})
                    out.extend(ui_events(event[2], done=not reading.stream.is_in_block))
                elif kind == "rejected":
                    rejected = rejected or (event[1], event[2])
                    out.append({
                        "type": "ui_error",
                        "message": event[1],
                        "express": event[2],
                        "source": "stream",
                    })
            return out

        result = None
        failure: Exception | None = None
        try:
            async for event in stream_interaction(
                api_key=request.api_key,
                model=request.model,
                messages=messages,
                tools=TOOLS,
                tool_choice="none" if tools_off else None,
                client=request.client,
            ):
                if event["type"] == "text":
                    for piece in dsml.feed(event["delta"]):
                        for out in read(drawing.feed(piece)):
                            yield out
                elif event["type"] == "result":
                    result = event["result"]
        except Exception as error:  # noqa: BLE001 - every failure gets a sentence
            failure = error

        # What arrived before a failure is still on screen and still usable.
        for piece in dsml.flush():
            for out in read(drawing.feed(piece)):
                yield out
        for out in read(drawing.close()):
            yield out

        if failure is not None:
            reported = describe_api_error(failure)
            if drawing.drawn and reported.get("retryable"):
                reported = {
                    **reported,
                    "message": (
                        "The model dropped out part-way through this turn; what it had "
                        f"already drawn still works. ({reported.get('message', '')})"
                    ),
                }
            yield reported
            break
        if result is None:
            yield {
                "type": "error",
                "message": "The model stream ended without a result.",
                "retryable": True,
            }
            break

        stop_reason = result.status
        yield {"type": "usage", **result.usage.as_dict()}

        corrections: list[str] = []
        if rejected and not told_rejected:
            told_rejected = True
            yield {"type": "retry", "reason": rejected[0]}
            corrections.append(
                "That A2UI block was refused, so it was not drawn:\n\n"
                f"{rejected[0]}\n\nThe block was:\n\n{rejected[1][:4000]}\n\n"
                "Write the block again, corrected. Do not repeat the prose."
            )

        if not result.tool_calls:
            if not corrections:
                break
            messages.extend(_say(text) for text in corrections)
            continue

        # Every call this round, answered together.
        results: list[dict[str, Any]] = []
        for call in result.tool_calls:
            yield {
                "type": "tool",
                "name": call.name,
                "input": call.args,
                "status": "running",
            }
            began_tool = time.perf_counter()
            before = json.dumps(record, sort_keys=True, default=str)
            if call.name == "a2ui" and (block := _a2ui_tool_block(call.args)):
                # The arguments are the block's statements: draw them through
                # the same Drawing an <a2ui> block in the reply text goes
                # through, so validation, refusals and retries are identical.
                whole = Drawing(canvas, request.surface_id, values)
                placed = list(
                    read(
                        whole.feed(f"<a2ui>\n{block}\n</a2ui>") + whole.close(),
                        reading=whole,
                    )
                )
                for out in placed:
                    yield out
                refused = [o for o in placed if o.get("type") == "ui_error"]
                if refused:
                    output, is_error = {"error": refused[0]["message"]}, True
                else:
                    output, is_error = {"drawn": True}, False
            else:
                output, is_error = await run_tool(call.name, call.args, context)
                if call.name not in TOOL_NAMES:
                    tools_off = True
            marks[f"tool:{call.name}"] = round(
                (time.perf_counter() - began_tool) * 1000, 1
            )
            yield {
                "type": "tool_result",
                "name": call.name,
                "result": output,
                "isError": is_error,
            }

            if json.dumps(record, sort_keys=True, default=str) != before:
                # The record moved: every surface that binds /health catches up
                # before the model's next round, so the panel is current even
                # if the model says nothing more.
                for event in ui_events(canvas.provide(values)):
                    yield event

            results.append(tool_result_message(call, output))

        messages.append({
            "role": "assistant",
            "content": result.text or None,
            "tool_calls": [
                {
                    "id": call.id,
                    "type": "function",
                    "function": {
                        "name": call.name,
                        "arguments": json.dumps(call.args, ensure_ascii=False),
                    },
                }
                for call in result.tool_calls
            ],
        })
        messages.extend(results)
        messages.extend(_say(text) for text in corrections)
        yield {"type": "health", "health": dict(record)}

        if round_index == MAX_TOOL_ROUNDS - 1:
            yield {
                "type": "error",
                "message": f"Stopped after {MAX_TOOL_ROUNDS} rounds of tool calls.",
                "retryable": True,
            }

    yield {"type": "health", "health": dict(record)}
    # Handed over before anything else, so a person who presses something now
    # (which cancels the rest of this stream) keeps the record.
    receipt = TurnResult(health=dict(record), stop_reason=stop_reason)
    yield {"type": "__result__", "result": receipt}
    mark("answered")
    yield {"type": "done", "stopReason": stop_reason}
    mark("done")
    yield {"type": "timing", "ms": dict(marks)}


async def run_turn_collected(request: TurnRequest) -> dict[str, Any]:
    """Every event of a turn, gathered, for a caller with no stream."""
    text: list[str] = []
    ui: list[dict[str, Any]] = []
    result: TurnResult | None = None
    errors: list[str] = []
    async for event in run_turn(request):
        kind = event["type"]
        if kind == "text":
            text.append(event["delta"])
        elif kind == "ui":
            ui.extend(event["messages"])
        elif kind == "error":
            errors.append(event["message"])
        elif kind == "__result__":
            result = event["result"]
    return {
        "text": "".join(text).strip(),
        "ui": ui,
        "health": result.health if result else dict(request.health),
        "stopReason": result.stop_reason if result else None,
        "errors": errors,
    }

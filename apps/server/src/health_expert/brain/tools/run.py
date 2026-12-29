"""The switch: the tools' contract, and the dispatch over them.

The tools are the only writers of the health record. The model can suggest
values in a surface's own data model, but nothing reaches the record until a
tool carries it — so the record is always what the person reported, never a
model's guess that slipped in.

    log_health   one metric the person reported: steps, sleep hours, ...
    log_sleep    last night, in words: bedtime, wakeup, quality
    set_goal     a target to work towards: steps, sleep, water, activity

Every answer goes back to the model as JSON, which the model then either says
in words or binds into a surface.
"""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

from .. import health as model


#: What a tool run may change, and the record it reads.
@dataclass
class ToolContext:
    health: dict[str, Any]
    save: Callable[[dict[str, Any]], None]


def _schema(properties: dict[str, Any], required: list[str]) -> dict[str, Any]:
    return {
        "type": "object",
        "properties": properties,
        "required": required,
        "additionalProperties": False,
    }


TOOLS: list[dict[str, Any]] = [
    {
        "type": "function",
        "function": {
            "name": "log_health",
            "description": (
                "Record one health metric the person reported, into the record"
                " surfaces bind at /health. Call it the moment a number is known;"
                " never write a number into the record in any other way."
            ),
            "parameters": _schema(
                {
                    "kind": {
                        "type": "string",
                        "enum": sorted(model.METRIC_LABELS),
                        "description": "Which metric: steps, sleepHours, heartRate, waterCups, weightKg, activeMinutes.",
                    },
                    "value": {
                        "type": "number",
                        "description": "The value, as a number: 8432 steps, 7.5 hours, 62 bpm.",
                    },
                    "unit": {
                        "type": "string",
                        "description": "The unit as the person said it, e.g. 步, 小时, bpm, 杯, kg.",
                    },
                },
                ["kind", "value"],
            ),
        },
    },
    {
        "type": "function",
        "function": {
            "name": "log_sleep",
            "description": (
                "Record last night's sleep, in words. Use it for bedtime, wake-up"
                " time and quality; log_sleepHours through log_health separately."
            ),
            "parameters": _schema(
                {
                    "bedtime": {
                        "type": "string",
                        "description": "When the person went to bed, e.g. '23:40'.",
                    },
                    "wakeup": {
                        "type": "string",
                        "description": "When the person woke up, e.g. '07:10'.",
                    },
                    "quality": {
                        "type": "string",
                        "enum": ["good", "fair", "poor"],
                        "description": "How the person felt the night was.",
                    },
                },
                ["bedtime", "wakeup"],
            ),
        },
    },
    {
        "type": "function",
        "function": {
            "name": "set_goal",
            "description": (
                "Set or change a daily goal. The record stores goals at"
                " /health/goals, where GoalProgress binds them."
            ),
            "parameters": _schema(
                {
                    "metric": {
                        "type": "string",
                        "enum": sorted(model.GOAL_LABELS),
                        "description": "Which goal: steps, sleepHours, waterCups, activeMinutes.",
                    },
                    "value": {
                        "type": "number",
                        "description": "The target, as a number: 8000 steps, 8 hours.",
                    },
                },
                ["metric", "value"],
            ),
        },
    },
]


def _goal_report(record: dict[str, Any], metric: str) -> dict[str, Any]:
    entry = model.progress(record).get(metric) or {}
    return {"goal": entry.get("target"), "progress": entry}


async def _run(
    name: str, args: dict[str, Any], context: ToolContext
) -> dict[str, Any]:
    record = context.health

    if name == "log_health":
        kind = str(args.get("kind") or "")
        if kind not in model.METRIC_LABELS:
            return {
                "error": (
                    f"Unknown metric {kind!r}. Known ones:"
                    f" {', '.join(sorted(model.METRIC_LABELS))}."
                )
            }
        value = args.get("value")
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            return {"error": f"log_health takes a number; got {value!r}."}
        context.save(model.log_metric(record, kind, value))
        return {
            "recorded": {kind: value},
            "unit": args.get("unit") or model.METRIC_LABELS[kind],
            "progress": _goal_report(context.health, kind)["progress"],
        }

    if name == "log_sleep":
        bedtime = str(args.get("bedtime") or "").strip()
        wakeup = str(args.get("wakeup") or "").strip()
        if not bedtime or not wakeup:
            return {"error": "log_sleep needs both bedtime and wakeup."}
        quality = args.get("quality")
        quality = quality if quality in ("good", "fair", "poor") else None
        context.save(model.log_sleep(record, bedtime, wakeup, quality))
        hours = context.health.get("sleepHours")
        return {
            "recorded": {
                "bedtime": bedtime,
                "wakeup": wakeup,
                "sleepQuality": quality,
                "sleepHours": hours,
            }
        }

    if name == "set_goal":
        metric = str(args.get("metric") or "")
        if metric not in model.GOAL_LABELS:
            return {
                "error": (
                    f"Unknown goal {metric!r}. Known ones:"
                    f" {', '.join(sorted(model.GOAL_LABELS))}."
                )
            }
        value = args.get("value")
        if isinstance(value, bool) or not isinstance(value, (int, float)) or value <= 0:
            return {"error": f"set_goal takes a positive number; got {value!r}."}
        context.save(model.set_goal(record, metric, value))
        return {"set": {metric: value}, "progress": model.progress(context.health)}


#: Every name [TOOLS] declares.
TOOL_NAMES: frozenset[str] = frozenset(
    tool["function"]["name"] for tool in TOOLS
)


async def run_tool(
    name: str, args: dict[str, Any], context: ToolContext
) -> tuple[Any, bool]:
    """Runs one tool call. Never raises: a thrown tool is a dead turn."""
    if name not in TOOL_NAMES:
        # A model told to draw a card sometimes calls a made-up tool (such as
        # `a2ui`) instead of writing the `<a2ui>` block. Answer with an error
        # it can act on; a silent null just makes it call again for six rounds.
        return {
            "error": (
                f"Unknown tool {name!r}. The only tools are"
                f" {', '.join(sorted(TOOL_NAMES))}. To draw the interface, do"
                " not call a tool: write the <a2ui>...</a2ui> block in your"
                " reply text."
            )
        }, True
    try:
        return await _run(name, args or {}, context), False
    except Exception as error:  # noqa: BLE001 - the message is what the model gets
        return {"error": str(error)}, True

"""The health record one conversation works on, and the words about it.

The record is the host's half of the conversation: what the person has told
the agent, as data. The model composes every surface; when one binds
`/health/...`, the host sends the value as an ordinary `updateDataModel`, and
sends it again whenever it changes — so a panel stays current by data alone.

The record's fields, by family:

    metrics   numbers the person reports: steps, sleepHours, heartRate,
              waterCups, weightKg, activeMinutes
    sleep     last night, in words: bedtime, wakeup, sleepQuality
    goals     targets the person set: steps, sleepHours, waterCups,
              activeMinutes

Tools are the only writers (`brain/tools`), and `merge` is the only merger: a
model that suggests a value writes it nowhere until a tool carries it, so the
record is always the person's, not the model's guess.
"""

from __future__ import annotations

from typing import Any

__all__ = [
    "GOAL_LABELS",
    "METRIC_LABELS",
    "RECORD_KEYS",
    "SLEEP_KEYS",
    "merge",
    "normalize",
    "progress",
    "summary",
]

#: The metrics the record holds, with their units as a person says them.
METRIC_LABELS: dict[str, str] = {
    "steps": "步",
    "sleepHours": "小时",
    "heartRate": "bpm",
    "waterCups": "杯",
    "weightKg": "kg",
    "activeMinutes": "分钟",
}

#: Whole numbers: a step and a heartbeat do not come in fractions.
_INT_METRICS = frozenset({"steps", "heartRate", "waterCups", "activeMinutes"})

#: Sleep's own fields, which `log_sleep` writes.
SLEEP_KEYS = ("bedtime", "wakeup", "sleepQuality")

#: The metrics a goal may be set for, with what they are called.
GOAL_LABELS: dict[str, str] = {
    "steps": "步数",
    "sleepHours": "睡眠",
    "waterCups": "饮水",
    "activeMinutes": "活动",
}

RECORD_KEYS = tuple(METRIC_LABELS)


def normalize(record: dict[str, Any]) -> dict[str, Any]:
    """The record with numbers as numbers and nothing unknown kept.

    Read sceptically: a client that resumes a conversation carries the record
    back, and it is untrusted input. A string that is not a number is dropped
    rather than stored — the model's prompt sees a clean record, and a surface
    binding `/health/steps` never receives a string.
    """
    out: dict[str, Any] = {}
    for key in RECORD_KEYS:
        value = record.get(key)
        if isinstance(value, bool) or value in (None, ""):
            continue
        try:
            number = float(value)
        except (TypeError, ValueError):
            continue
        # Whole-number metrics are rounded: "62.4" bpm is not a measurement
        # the API can store, and 62 is the honest reading of it.
        out[key] = round(number) if key in _INT_METRICS else number
    for key in SLEEP_KEYS:
        value = record.get(key)
        if isinstance(value, str) and value.strip():
            out[key] = value.strip()
    goals = record.get("goals")
    if isinstance(goals, dict):
        kept: dict[str, int | float] = {}
        for metric in GOAL_LABELS:
            value = goals.get(metric)
            if isinstance(value, bool) or value in (None, ""):
                continue
            try:
                number = float(value)
            except (TypeError, ValueError):
                continue
            if number.is_integer():
                number = int(number)
            if number > 0:
                kept[metric] = number
        if kept:
            out["goals"] = kept
    return out


def merge(record: dict[str, Any], patch: dict[str, Any]) -> dict[str, Any]:
    """The record with `patch` applied, normalized.

    Shallow for the top level, field by field for `goals`, so a goal set today
    does not erase one set last week. Unknown keys in `patch` are dropped by
    `normalize`.
    """
    merged = dict(record)
    for key, value in patch.items():
        if key == "goals" and isinstance(value, dict):
            goals = dict(merged.get("goals") or {})
            goals.update(value)
            merged["goals"] = goals
        else:
            merged[key] = value
    return normalize(merged)


def log_metric(record: dict[str, Any], kind: str, value: Any) -> dict[str, Any]:
    """The record with one metric reported, validated by `normalize`."""
    return merge(record, {kind: value})


def log_sleep(
    record: dict[str, Any], bedtime: str, wakeup: str, quality: str | None
) -> dict[str, Any]:
    patch: dict[str, Any] = {"bedtime": bedtime, "wakeup": wakeup}
    if quality:
        patch["sleepQuality"] = quality
    return merge(record, patch)


def set_goal(record: dict[str, Any], metric: str, value: Any) -> dict[str, Any]:
    return merge(record, {"goals": {metric: value}})


def progress(record: dict[str, Any]) -> dict[str, Any]:
    """Each goal with where the record stands against it, for tool answers."""
    out: dict[str, Any] = {}
    goals = record.get("goals") or {}
    for metric, target in goals.items():
        current = record.get(metric)
        entry: dict[str, Any] = {"target": target}
        if isinstance(current, (int, float)) and isinstance(target, (int, float)):
            entry["current"] = current
            entry["left"] = max(round(target - current, 1), 0)
            entry["percent"] = round(
                min(100.0, current / target * 100) if target else 0.0
            )
        out[metric] = entry
    return out


def _metric_sentence(record: dict[str, Any]) -> str:
    parts = [
        f"{key}={value} ({unit})"
        for key, unit in METRIC_LABELS.items()
        if key in record and (value := record.get(key)) is not None
    ]
    return ", ".join(parts) if parts else "nothing recorded yet"


def summary(record: dict[str, Any], today: str) -> list[str]:
    """The record, as the lines the prompt's volatile half carries.

    What is settled, what each goal stands at, and what sleep says — so the
    model is told the facts every turn without the host choosing the words of
    the reply.
    """
    clean = normalize(record)
    lines: list[str] = []
    metrics = _metric_sentence(clean)
    lines.append(f"- Reported so far: {metrics}.")

    goals = progress(clean)
    if goals:
        said = ", ".join(
            f"{label}: {entry.get('percent', '?')}%"
            + (
                f" ({entry['current']}/{entry['target']})"
                if "current" in entry
                else f" of {entry['target']}"
            )
            for metric, label in GOAL_LABELS.items()
            if (entry := goals.get(metric))
        )
        lines.append(f"- Goals, with progress: {said}.")
    else:
        lines.append("- No goals are set.")

    if any(key in clean for key in SLEEP_KEYS):
        lines.append(
            "- Last night, as recorded: "
            + ", ".join(f"{key}={clean[key]}" for key in SLEEP_KEYS if key in clean)
            + "."
        )
    else:
        lines.append("- Nothing about last night's sleep is recorded.")
    return lines

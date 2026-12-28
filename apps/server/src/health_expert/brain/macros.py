"""Macros: one-line components the model writes and the host expands.

A macro is a component in the model's catalog that no renderer sees. The model
writes `TodayOverview()`; before the surface goes out, the A2UI SDK's
`MacroExpander` replaces it with the components it stands for.

Every macro here is a pure template. What it expands into depends on its
arguments and nothing else; the content arrives as data, bound by path, from
the roots the host publishes (`brain/data.py`). So the model knows exactly what
a macro draws, the same call always draws the same tree, and a panel stays
current through `updateDataModel` with no redraw.

The model decides whether a macro appears, where, beside what and under which
heading. The macro saves it re-typing cards the host's data already fills.
"""

from __future__ import annotations

from typing import Any

from a2ui.builder.v1_0 import (
    Column,
    ComponentBuilderNode,
    DataBinding,
    Row,
    Text,
)
from a2ui.transformers import MacroExpander, macro

# --------------------------------------------------------------------------
# The health components a macro emits
# --------------------------------------------------------------------------


class MetricCard(ComponentBuilderNode):
    component: str = "MetricCard"
    label: Any = None
    value: Any = None
    unit: Any = None
    delta: Any = None


class GoalProgress(ComponentBuilderNode):
    component: str = "GoalProgress"
    label: Any = None
    current: Any = None
    target: Any = None
    unit: Any = None


class AdviceCard(ComponentBuilderNode):
    component: str = "AdviceCard"
    title: Any = None
    body: Any = None
    tag: Any = None


class SleepSummary(ComponentBuilderNode):
    component: str = "SleepSummary"
    bedtime: Any = None
    wakeup: Any = None
    duration: Any = None
    quality: Any = None


# --------------------------------------------------------------------------
# Small pieces
# --------------------------------------------------------------------------


def bind(path: str) -> DataBinding:
    return DataBinding(path=path)


def heading_text(text: str, level: int = 3) -> Text:
    """A heading: in A2UI v1.0, Markdown in a `Text`."""
    return Text(text=f"{'#' * level} {text.lstrip('#').strip()}")


def _titled(title: str, body: Any) -> Column:
    rows: list[Any] = [heading_text(title)] if title.strip() else []
    rows.append(body)
    return Column(children=rows)


# --------------------------------------------------------------------------
# The macros
# --------------------------------------------------------------------------


@macro
def today_overview(heading: str = "") -> Column:
    """The standing home panel: today's metrics as cards, bound to /health.

    Binds the record at /health, so draw it once and it stays current by data
    alone: a logged metric reaches it in one `updateDataModel`, no redraw. The
    cards show steps, sleep, resting heart rate and water, plus the steps and
    water goals as progress bars. A card with no value yet shows a dash.

    Args:
        heading: Optional line above the cards, e.g. '你的今日概览'. Defaults
            to '今日概览'.
    """
    cards = [
        MetricCard(label="步数", value=bind("/health/steps"), unit="步"),
        MetricCard(label="睡眠", value=bind("/health/sleepHours"), unit="小时"),
        MetricCard(label="静息心率", value=bind("/health/heartRate"), unit="bpm"),
        MetricCard(label="饮水", value=bind("/health/waterCups"), unit="杯"),
    ]
    rows: list[Any] = [heading_text(heading or "今日概览")]
    rows.append(Row(children=cards[:2], align="stretch"))
    rows.append(Row(children=cards[2:], align="stretch"))
    rows.append(
        GoalProgress(
            label="步数目标",
            current=bind("/health/steps"),
            target=bind("/health/goals/steps"),
            unit="步",
        )
    )
    rows.append(
        GoalProgress(
            label="饮水目标",
            current=bind("/health/waterCups"),
            target=bind("/health/goals/waterCups"),
            unit="杯",
        )
    )
    return Column(children=rows, align="stretch")


@macro
def sleep_report(heading: str = "") -> Column:
    """Last night's sleep as one card, bound to /health.

    Binds bedtime, wakeup, duration and quality at /health, so it fills in as
    soon as `log_sleep` runs and stays current by data alone.

    Args:
        heading: Optional line above the card, e.g. '昨晚睡得怎么样'.
            Defaults to '睡眠报告'.
    """
    card = SleepSummary(
        bedtime=bind("/health/bedtime"),
        wakeup=bind("/health/wakeup"),
        duration=bind("/health/sleepHours"),
        quality=bind("/health/sleepQuality"),
    )
    return _titled(heading or "睡眠报告", card)


@macro
def steps_goal(heading: str = "") -> Column:
    """The steps goal as a progress bar, bound to /health.

    Binds the current count and the goal at /health, so a logged step count
    moves the bar without a redraw.

    Args:
        heading: Optional line above the bar, e.g. '今天的步数'.
            Defaults to '步数目标'.
    """
    bar = GoalProgress(
        label="步数",
        current=bind("/health/steps"),
        target=bind("/health/goals/steps"),
        unit="步",
    )
    return _titled(heading or "步数目标", bar)


MACROS = (today_overview, sleep_report, steps_goal)

EXPANDER = MacroExpander(list(MACROS))

MACRO_NAMES = frozenset(meta.name for meta in EXPANDER.macros)


def with_macros(catalog: Any) -> Any:
    """The catalog as the model sees it: its components plus the macros."""
    return EXPANDER.transform_to_inference_catalog(catalog)


def expand(messages: Any) -> Any:
    """The messages with every macro replaced by the components it stands for."""
    return EXPANDER.transform_to_transport(list(messages))

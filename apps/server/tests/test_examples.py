"""The worked examples, checked the way a renderer would check them.

Every example is source for the model's prompt (the SDK decompiles them), so a
broken example teaches the model a surface that never renders. Each one must
apply cleanly to a `RendererState` holding the whole catalog — the same mirror
the server applies every outbound message to.
"""

from __future__ import annotations

from health_expert.brain.catalog import EXAMPLES, renderer_state


def test_every_example_applies_cleanly():
    assert len(EXAMPLES) >= 3, "the prompt teaches from the examples; add more"
    for messages in EXAMPLES:
        mirror = renderer_state()
        for message in messages:
            mirror.apply(message)  # raises if the catalog refuses the message
        assert mirror.surface_ids, "an example that draws nothing teaches nothing"


def test_examples_cover_the_health_components():
    from health_expert.brain.data import components_of

    names = {
        component["component"]
        for messages in EXAMPLES
        for message in messages
        for component in components_of(message)[1]
    }
    for expected in ("MetricCard", "SleepSummary", "GoalProgress", "Button"):
        assert expected in names, f"no example teaches {expected}"

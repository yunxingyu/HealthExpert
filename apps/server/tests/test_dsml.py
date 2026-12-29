"""DeepSeek's leaked tool-call markup (DSML) never reaches the person.

With tool calls disabled for a round (tool_choice "none"), DeepSeek V3.2+
sometimes writes its internal tool-call markup into the reply text instead.
The gate drops the markup and turns an `a2ui` invoke's body back into an
<a2ui> block for the normal Drawing to validate and draw.
"""

from __future__ import annotations

from health_expert.brain.ui import DsmlGate

BAR = "\uFF5C"

LEAKED_LOG = (
    f"<{BAR}{BAR}DSML{BAR}{BAR} calls>\n"
    f'<{BAR}{BAR}DSML{BAR}{BAR} invoke name="log_health">\n'
    f'<{BAR}{BAR}DSML{BAR}{BAR} parameter name="kind" string="true">heartRate</{BAR}{BAR}DSML{BAR}{BAR} parameter>\n'
    f"</{BAR}{BAR}DSML{BAR}{BAR} invoke>\n"
    f"</{BAR}{BAR}DSML{BAR}{BAR} calls>"
)

LEAKED_A2UI = (
    f"\n\n<{BAR}{BAR}DSML{BAR}{BAR} calls>\n"
    f'<{BAR}{BAR}DSML{BAR}{BAR} invoke name="a2ui">\n'
    'surface("inline-5")\n'
    'root = Text("hi")\n'
    f"</{BAR}{BAR}DSML{BAR}{BAR} invoke>\n"
    f"</{BAR}{BAR}DSML{BAR}{BAR} calls>"
)


def _joined(pieces: list[str]) -> str:
    return "".join(pieces)


def test_a_leaked_non_a2ui_tool_call_is_stripped_from_the_text():
    gate = DsmlGate()
    pieces = gate.feed("先记录一下这个数字。\n\n" + LEAKED_LOG) + gate.flush()
    joined = _joined(pieces)
    assert joined.strip() == "先记录一下这个数字。"
    assert "DSML" not in joined


def test_a_leaked_a2ui_invoke_becomes_an_a2ui_block():
    gate = DsmlGate()
    joined = _joined(gate.feed(LEAKED_A2UI) + gate.flush())
    assert "<a2ui>" in joined and "</a2ui>" in joined
    assert 'surface("inline-5")' in joined
    assert 'root = Text("hi")' in joined
    assert "DSML" not in joined


def test_dsml_split_across_chunks_reads_the_same_as_one_chunk():
    leaked = "好的。\n" + LEAKED_A2UI
    whole = DsmlGate()
    expected = _joined(whole.feed(leaked) + whole.flush())

    split = DsmlGate()
    pieces: list[str] = []
    for i in range(0, len(leaked), 3):
        pieces.extend(split.feed(leaked[i : i + 3]))
    pieces.extend(split.flush())

    assert _joined(pieces) == expected
    assert "DSML" not in _joined(pieces)
    assert "<a2ui>" in _joined(pieces)


def test_plain_text_passes_through_unchanged():
    gate = DsmlGate()
    assert _joined(gate.feed("你好，这是普通回复。") + gate.flush()) == "你好，这是普通回复。"

"""The tools the model may call: the contract it reads, and what they do.

`run.py` holds both halves: `TOOLS` is the OpenAI-format function list sent
with the request (the contract, read by the model before it decides anything),
and `run_tool` is the dispatch over the names. They are deliberately in one
file so a name cannot appear in one and not the other.
"""

from .run import TOOL_NAMES, TOOLS, ToolContext, run_tool

__all__ = ["TOOLS", "TOOL_NAMES", "ToolContext", "run_tool"]

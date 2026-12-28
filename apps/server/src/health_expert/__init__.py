"""HealthExpert: an AI health companion whose agent answers in A2UI.

The model (DeepSeek) composes every surface; this package holds the brain
(`brain/`) and the transport doors (`doors/`).
"""

from pathlib import Path

#: The repository root: two levels of packages above `src` live the catalogs,
#: prompts and skills this package reads.
ROOT = Path(__file__).resolve().parents[4]

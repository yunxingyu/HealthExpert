"""Membership levels: pure domain definitions, no IO.

Levels gate future health-center features. Ranking is by `rank`: a higher
level includes everything below it, so checks compare ranks rather than lists.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class Level:
    code: str
    label: str
    rank: int
    description: str


#: Every level, ordered by rank ascending.
LEVELS: tuple[Level, ...] = (
    Level(code="free", label="普通会员", rank=0, description="基础健康记录与对话"),
    Level(code="plus", label="高级会员", rank=1, description="进阶健康分析与个性化建议"),
    Level(code="premium", label="尊享会员", rank=2, description="保健中心全部高级功能"),
)

#: The level every new account starts at.
DEFAULT_LEVEL = "free"

_BY_CODE: dict[str, Level] = {item.code: item for item in LEVELS}


def is_level(code: str) -> bool:
    return code in _BY_CODE


def level(code: str) -> Level | None:
    return _BY_CODE.get(code)


def rank_of(code: str) -> int:
    """Rank of a known level; unknown codes rank `-1`."""
    found = _BY_CODE.get(code)
    return found.rank if found is not None else -1


def at_least(level_code: str, required: str) -> bool:
    """Whether `level_code` meets `required`. Unknown codes never qualify."""
    if not is_level(level_code) or not is_level(required):
        return False
    return rank_of(level_code) >= rank_of(required)


def describe_levels() -> list[dict[str, Any]]:
    return [
        {
            "code": item.code,
            "label": item.label,
            "rank": item.rank,
            "description": item.description,
        }
        for item in LEVELS
    ]

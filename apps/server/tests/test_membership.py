from health_expert.brain import membership


def test_levels_are_ordered_and_described():
    assert [l.code for l in membership.LEVELS] == ["free", "plus", "premium"]
    assert [l.rank for l in membership.LEVELS] == [0, 1, 2]
    assert membership.DEFAULT_LEVEL == "free"
    assert membership.describe_levels() == [
        {"code": "free", "label": "普通会员", "rank": 0, "description": "基础健康记录与对话"},
        {"code": "plus", "label": "高级会员", "rank": 1, "description": "进阶健康分析与个性化建议"},
        {"code": "premium", "label": "尊享会员", "rank": 2, "description": "保健中心全部高级功能"},
    ]


def test_at_least_compares_ranks_and_rejects_unknown():
    assert membership.at_least("premium", "plus")
    assert membership.at_least("plus", "plus")
    assert not membership.at_least("free", "plus")
    assert not membership.at_least("vip", "free")
    assert not membership.at_least("free", "vip")
    assert membership.level("plus").label == "高级会员"
    assert membership.level("nope") is None
    assert membership.rank_of("nope") == -1

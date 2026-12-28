"""The health record: the only merger, and the words about it."""

from __future__ import annotations

from health_expert.brain import health as model


def test_merge_keeps_goals_field_by_field():
    record = model.merge({}, {"steps": 8432, "goals": {"steps": 10000}})
    record = model.merge(record, {"goals": {"waterCups": 8}})
    assert record["goals"] == {"steps": 10000, "waterCups": 8}
    assert record["steps"] == 8432


def test_normalize_coerces_and_drops_junk():
    record = model.normalize({
        "steps": "8432",
        "sleepHours": 7.5,
        "heartRate": "62.4",
        "weightKg": "not a number",
        "bedtime": " 23:40 ",
        "wakeup": "",
        "unknown": "x",
        "goals": {"steps": "8000", "waterCups": 0, "weightKg": 70},
    })
    assert record["steps"] == 8432  # whole numbers stay ints
    assert record["heartRate"] == 62
    assert record["sleepHours"] == 7.5
    assert "weightKg" not in record
    assert "unknown" not in record
    assert record["bedtime"] == "23:40"
    assert "wakeup" not in record
    # A goal of zero is dropped; weight is not a goalable metric.
    assert record["goals"] == {"steps": 8000}


def test_log_sleep_and_progress():
    record = model.set_goal({}, "steps", 8000)
    record = model.log_metric(record, "steps", 8432)
    record = model.log_sleep(record, "23:40", "07:10", "good")
    assert record["bedtime"] == "23:40"
    assert record["sleepQuality"] == "good"
    progress = model.progress(record)["steps"]
    assert progress == {"target": 8000, "current": 8432, "left": 0, "percent": 100}


def test_progress_below_goal():
    record = model.merge({}, {"steps": 4000, "goals": {"steps": 8000}})
    entry = model.progress(record)["steps"]
    assert entry["left"] == 4000
    assert entry["percent"] == 50


def test_summary_speaks_of_record_and_goals():
    record = model.merge({}, {"steps": 8432, "goals": {"steps": 10000}})
    lines = model.summary(record, "2026-12-28")
    joined = "\n".join(lines)
    assert "steps=8432" in joined
    assert "步数: 84%" in joined
    assert "sleep" in joined  # says nothing is recorded yet

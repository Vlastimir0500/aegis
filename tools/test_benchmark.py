"""Portable tests for benchmark integrity and documented experiments."""
from copy import deepcopy
import re
import unittest

from benchmark_tables import DATA, ROOT, TABLES
from check_benchmark import replay, validate
from touch_sensitivity import table


class BenchmarkTests(unittest.TestCase):
    def test_reports_complete_design(self):
        self.assertEqual(sum(map(len, validate(DATA).values())), 351)

    def test_rejects_damaged_evidence(self):
        mutations = {
            "missing": lambda d: d["main"].pop(),
            "duplicate": lambda d: d["sensitivity"].append(d["sensitivity"][0]),
            "nonfinite": lambda d: d["estimation"][0].update(rmse=float("nan")),
            "negative interval": lambda d: d["main"][0]["newWeek"].update(ci=-0.5),
            "inconsistent delta": lambda d: d["thresholds"][0]["aegisAdvantageWeek"].update(mean=0.5),
            "missing measurement": lambda d: d["performance"].update(learnerBytes=0),
            "invalid probability": lambda d: d["touch"][0].update(missAegis=1.1),
        }
        for name, modify in mutations.items():
            with self.subTest(name=name):
                damaged = deepcopy(DATA)
                modify(damaged)
                with self.assertRaises(ValueError):
                    validate(damaged)

    def test_replay_compares_results_by_condition(self):
        original = validate(DATA)
        reordered = deepcopy(DATA)
        reordered["main"].reverse()
        reordered["performance"]["fullTaskMicroseconds"] *= 200
        reordered["estimation"][0]["auc"] += 1e-9
        replay(validate(reordered), original)
        reordered["estimation"][0]["auc"] -= 0.01
        with self.assertRaises(ValueError):
            replay(validate(reordered), original)

    def test_published_tables_match_experiments(self):
        docs = (ROOT / "docs/BENCHMARKS.md").read_text(encoding="utf-8")
        found = re.findall(r"<!-- table:(\w+) -->\n\n(.*?)\n\n<!-- end -->", docs, flags=re.S)
        self.assertCountEqual((name for name, _ in found), TABLES.keys())
        for name, body in found:
            with self.subTest(name=name):
                self.assertEqual(body, TABLES[name]())
        self.assertIn(table(), docs)

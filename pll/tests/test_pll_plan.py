"""Checks for the p/q search used by the PLL reference design."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import pll_plan as plan


class PlanTest(unittest.TestCase):
    def test_demo_points_are_legal_and_exact(self):
        rows = plan.demo_points()
        self.assertEqual(len(rows), 4)
        for row in rows:
            self.assertTrue(plan.legal(row["f_ref"], row["p"], row["q"]), row["name"])
            self.assertTrue(row["exact"], row["name"])
            self.assertGreaterEqual(row["half_ns"], 1)

    def test_wb_100_is_the_reset_divider(self):
        rows = {row["name"]: row for row in plan.demo_points()}
        wb = rows["wb_100"]
        self.assertEqual((wb["p"], wb["q"], wb["f_out"]), (35, 14, 100_000_000))
        self.assertEqual(wb["half_ns"], 5)
        self.assertEqual(plan.expected_count(wb["f_out"], 4000), 10000)

    def test_q_width_and_p_floor(self):
        self.assertFalse(plan.legal(40e6, 7, 14))
        self.assertFalse(plan.legal(40e6, 35, 0))
        self.assertFalse(plan.legal(40e6, 35, 16))
        self.assertFalse(plan.legal(40e6, 256, 14))

    def test_pfd_and_output_limits(self):
        # 40 MHz / 10 = 4 MHz at the phase detector.
        self.assertFalse(plan.legal(40e6, 20, 10))
        # 10 MHz * 8 / 5 = 16 MHz, under the 24 MHz floor.
        self.assertFalse(plan.legal(10e6, 8, 5))
        # 40 MHz * 40 / 14 is about 114 MHz.
        self.assertFalse(plan.legal(40e6, 40, 14))

    def test_truncation_is_flagged(self):
        # 40 MHz, p=36, q=15. Output is 96 MHz. Half-period is 5.208 ns.
        self.assertTrue(plan.legal(40e6, 36, 15))
        self.assertFalse(plan.model_exact(40e6, 36, 15))
        self.assertEqual(plan.model_half_ns(40e6, 36, 15), 5)

    def test_search_finds_the_100_mhz_pair(self):
        hits = plan.search(40e6, 100e6)
        pairs = {(row["p"], row["q"]) for row in hits}
        self.assertIn((35, 14), pairs)
        for row in hits:
            self.assertTrue(plan.legal(row["f_ref"], row["p"], row["q"]))

    def test_gpio_ratio(self):
        rows = {row["name"]: row for row in plan.demo_points()}
        slow = rows["gpio_62m5"]
        self.assertEqual(slow["f_out"], 62_500_000)
        self.assertEqual(slow["half_ns"], 8)
        fast = rows["gpio_12m5_100"]
        self.assertEqual(fast["pfd"], 2_500_000)
        self.assertLessEqual(fast["pfd"], 3_000_000)


if __name__ == "__main__":
    unittest.main()

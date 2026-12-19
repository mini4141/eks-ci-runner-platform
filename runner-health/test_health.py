import unittest

from health import evaluate


class EvaluateTest(unittest.TestCase):
    def test_offline_runner_makes_the_check_unhealthy(self):
        runners = {"total_count": 2, "runners": [
            {"name": "a", "status": "online", "busy": True},
            {"name": "b", "status": "offline", "busy": False}]}
        report = evaluate(runners, {"total_count": 0})
        self.assertFalse(report["healthy"])
        self.assertEqual(report["offline"], ["b"])
        self.assertEqual(report["busy"], 1)

    def test_idle_scale_set_is_healthy(self):
        self.assertTrue(evaluate({"total_count": 0, "runners": []}, {"total_count": 0})["healthy"])


if __name__ == "__main__":
    unittest.main()

import importlib.util
import unittest
from pathlib import Path

path = Path(__file__).resolve().parents[1] / 'scripts' / 'analyze_recording.py'
spec = importlib.util.spec_from_file_location('recording_analysis', path)
analysis = importlib.util.module_from_spec(spec)
spec.loader.exec_module(analysis)


class CorrelationTest(unittest.TestCase):
    def test_linear_correlation_and_constant_input(self):
        self.assertAlmostEqual(analysis.correlation([1, 2, 3], [10, 20, 30]), 1.0)
        self.assertAlmostEqual(analysis.correlation([1, 2, 3], [30, 20, 10]), -1.0)
        self.assertIsNone(analysis.correlation([0, 0, 0], [1, 2, 3]))

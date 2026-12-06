import unittest
from server.persistence.trainer_rules import price_for_reputation

class TrainerReputationTests(unittest.TestCase):
    def test_source_boundaries(self):
        for standing,price in [(-42000,100),(0,100),(2999,100),(3000,95),(4000,95),(8999,95),(9000,90),(21000,85),(42000,80),(42999,80)]:
            self.assertEqual(price_for_reputation(100,standing),price)
    def test_truncation(self):
        self.assertEqual(price_for_reputation(10,4000),9)
    def test_invalid_context(self):
        for base,rep in [(-1,0),(100,43000),(100,-42001),(True,0),(100,3.0)]:
            with self.assertRaises(ValueError):
                price_for_reputation(base,rep)

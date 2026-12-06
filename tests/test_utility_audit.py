import unittest
from tools.import_data.utility_audit import creation_bounds
from tools.import_data.wdbc import DataError

class UtilityAuditTests(unittest.TestCase):
    def test_quantity_bounds(self):
        effect={"base":1,"per_level":2.0,"dice":1}
        self.assertEqual(creation_bounds(effect,10,6,6,15,20),[10,10])
        self.assertEqual(creation_bounds(effect,10,4,4,13,5),[5,5])
        self.assertEqual(creation_bounds(effect,20,4,4,13,100),[20,20])

    def test_zero_and_negative_dice(self):
        self.assertEqual(creation_bounds({"base":0,"per_level":0,"dice":0},10,10,10,10,20),[1,1])
        self.assertEqual(creation_bounds({"base":5,"per_level":0,"dice":-2},10,10,10,10,20),[3,6])

    def test_invalid_stack(self):
        with self.assertRaises(DataError):
            creation_bounds({"base":1,"per_level":0,"dice":1},10,10,10,10,0)

import unittest
from tools.import_data.world_rows import rows
from tools.import_data.wdbc import DataError

class WorldRowsTest(unittest.TestCase):
    def test_values(self):
        self.assertEqual(list(rows("(1,'a,b(c)',NULL,-1,1.5),(2,'abc',0,2,3);")),[[1,"a,b(c)",None,-1,1.5],[2,"abc",0,2,3]])
    def test_no_execution(self):
        with self.assertRaises(DataError):
            list(rows("(1,'ok'); DROP TABLE x;"))
    def test_truncated(self):
        with self.assertRaises(DataError):
            list(rows("(1,'bad"))

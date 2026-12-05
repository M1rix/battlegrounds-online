import hashlib
import struct
import unittest
from tools.import_data.combat_coefficients import read_ratio,blob_sha
from tools.import_data.wdbc import DataError

class CombatCoefficientTest(unittest.TestCase):
    def test_positional_rows_can_duplicate(self):
        raw=struct.pack("<4s4I3f",b"WDBC",3,1,4,1,0.5,0.5,0.25)+b"\0"
        self.assertEqual(read_ratio(raw,3,1,blob_sha(raw)),0.5)
        self.assertEqual(read_ratio(raw,3,2,blob_sha(raw)),0.25)
        with self.assertRaises(DataError):
            read_ratio(raw,3,3,blob_sha(raw))
        with self.assertRaises(DataError):
            read_ratio(raw,3,1,"0"*40)
    def test_invalid_schema_and_nonfinite(self):
        raw=struct.pack("<4s4If",b"WDBC",1,1,4,1,float("nan"))+b"\0"
        with self.assertRaises(DataError):
            read_ratio(raw,1,0,blob_sha(raw))
        with self.assertRaises(DataError):
            read_ratio(raw[:-1],1,0,blob_sha(raw[:-1]))

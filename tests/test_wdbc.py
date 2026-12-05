import struct
import unittest
from tools.import_data.wdbc import WDBC, DataError
from tools.import_data.pipeline import canonical, digest

def fixture(rows,strings=b"\0hello\0"):
    return struct.pack("<4s4I",b"WDBC",len(rows),2,8,len(strings))+b"".join(struct.pack("<II",*r) for r in rows)+strings

class WdbcTest(unittest.TestCase):
    def test_read(self):
        table=WDBC(fixture([(3,1)]),2)
        self.assertEqual(table.require(3).s(1),"hello")
        self.assertIsNone(table.optional(0))
    def test_missing(self):
        with self.assertRaises(DataError):
            WDBC(fixture([(3,1)])).require(4)
    def test_duplicate(self):
        with self.assertRaises(DataError):
            WDBC(fixture([(3,1),(3,1)]))
    def test_truncated(self):
        with self.assertRaises(DataError):
            WDBC(fixture([(3,1)])[:-1])
    def test_schema(self):
        with self.assertRaises(DataError):
            WDBC(fixture([(3,1)]),3)
    def test_offset(self):
        with self.assertRaises(DataError):
            WDBC(fixture([(3,999)])).require(3).s(1)
    def test_invalid_magic(self):
        with self.assertRaises(DataError):
            WDBC(b"WDB2"+fixture([(3,1)])[4:])
    def test_determinism(self):
        self.assertEqual(digest(canonical({"b":2,"a":1})),digest(canonical({"a":1,"b":2})))

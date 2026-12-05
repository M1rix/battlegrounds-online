import hashlib
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from tools.import_data import fetch_world as fw
from tools.import_data.wdbc import DataError

class FetchWorldTest(unittest.TestCase):
    def test_hash_and_corruption(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "test.bin"
            payload = b"a\r\n\x00\xff"
            path.write_bytes(payload)
            digest = hashlib.sha256(payload).hexdigest()
            self.assertTrue(fw.valid(path, digest))
            path.write_bytes(b"bad")
            self.assertFalse(fw.valid(path, digest))

    def test_existing_sql_does_not_require_7zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            sql = Path(tmp) / fw.TDB_SQL
            sql.write_bytes(b"cached")
            with patch.object(fw, "SQL_SHA", hashlib.sha256(b"cached").hexdigest()), patch.object(fw, "find_7zip") as find:
                self.assertEqual(fw.ensure_sql(Path(tmp)), sql)
                find.assert_not_called()

    def test_program_files_lookup(self):
        with tempfile.TemporaryDirectory() as tmp:
            exe = Path(tmp) / "7-Zip" / "7z.exe"
            exe.parent.mkdir()
            exe.touch()
            with patch.dict(os.environ, {"ProgramW6432": tmp}), patch.object(fw.shutil, "which", return_value=None):
                self.assertEqual(fw.find_7zip(), str(exe.resolve()))

    def test_bad_extraction_never_replaces_sql(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            archive = root / fw.ARCHIVE
            archive.write_bytes(b"archive")
            sql = root / fw.TDB_SQL
            sql.write_bytes(b"old")
            def fake_extract(*args, **kwargs):
                kwargs["stdout"].write(b"corrupt")
            with patch.object(fw, "ARCHIVE_SHA", hashlib.sha256(b"archive").hexdigest()), patch.object(fw, "find_7zip", return_value="fake"), patch.object(fw.subprocess, "run", side_effect=fake_extract):
                with self.assertRaises(DataError):
                    fw.ensure_sql(root)
            self.assertEqual(sql.read_bytes(), b"old")
            self.assertFalse(sql.with_suffix(".sql.part").exists())

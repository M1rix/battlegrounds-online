import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from tools import start_lobby

class StartLobbyTest(unittest.TestCase):
    def test_configuration_is_stable_and_not_hardcoded(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/".env.m02"
            with patch.object(start_lobby,"ENV_FILE",path):
                first=start_lobby.configuration()
                second=start_lobby.configuration()
            self.assertEqual(first,second)
            self.assertEqual(len(first["LOBBY_ADAPTER_TOKEN"]),64)
            self.assertEqual(len(first["M02_DB_PASSWORD"]),48)
            self.assertNotEqual(first["LOBBY_ADAPTER_TOKEN"],first["M02_DB_PASSWORD"])
            if os.name!="nt":
                self.assertEqual(path.stat().st_mode & 0o777,0o600)

    def test_invalid_config_is_not_overwritten(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/".env.m02"
            path.write_text("M02_DB_PASSWORD=invalid\n",encoding="ascii")
            with patch.object(start_lobby,"ENV_FILE",path):
                with self.assertRaises(ValueError):
                    start_lobby.configuration()
            self.assertEqual(path.read_text(encoding="ascii"),"M02_DB_PASSWORD=invalid\n")

    def test_godot_prefers_project_pinned_executable(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            local=root/".tools"/"Godot_v4.3-stable_win64_console.exe"
            local.parent.mkdir()
            local.touch()
            with patch.object(start_lobby.shutil,"which",return_value="other-godot"):
                self.assertEqual(start_lobby.resolve_godot(root=root),str(local.resolve()))
                self.assertEqual(start_lobby.resolve_godot(".tools/Godot_v4.3-stable_win64_console.exe",root),str(local.resolve()))
                self.assertEqual(start_lobby.resolve_godot("custom-godot",root),"other-godot")

    def test_godot_path_fallback_and_missing_diagnostic(self):
        with tempfile.TemporaryDirectory() as tmp:
            with patch.object(start_lobby.shutil,"which",return_value="path-godot"):
                self.assertEqual(start_lobby.resolve_godot(root=tmp),"path-godot")
            with patch.object(start_lobby.shutil,"which",return_value=None):
                with self.assertRaisesRegex(ValueError,"not found in .tools or PATH"):
                    start_lobby.resolve_godot(root=tmp)
                with self.assertRaisesRegex(ValueError,"missing-godot"):
                    start_lobby.resolve_godot("missing-godot",tmp)

    def test_stop_preserves_volume(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/".env.m02"
            path.touch()
            with patch.object(start_lobby,"ENV_FILE",path), patch.object(start_lobby.shutil,"which",return_value="docker"), patch.object(start_lobby.subprocess,"run") as run, patch.object(start_lobby.sys,"argv",["start_lobby.py","--stop"]):
                self.assertEqual(start_lobby.main(),0)
                self.assertEqual(run.call_args.args[0][-1],"stop")
                self.assertNotIn("-v",run.call_args.args[0])

    def test_source_only_requires_regenerated_catalogs(self):
        import json
        import hashlib
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            for kind in ("server","client"):
                pack=root/"data/generated"/kind
                pack.mkdir(parents=True)
                (pack/"catalog.json").write_text("{}",encoding="utf-8")
                (pack/"manifest.json").write_text(json.dumps({"source":{"importer_version":"1.1.0"}}),encoding="utf-8")
            with self.assertRaisesRegex(ValueError,"setup-data.bat"):
                start_lobby.require_catalog(root)
            for kind in ("server","client"):
                (root/"data/generated"/kind/"manifest.json").write_text(json.dumps({"source":{"importer_version":"1.2.0"}}),encoding="utf-8")
            with self.assertRaisesRegex(ValueError,"setup-data.bat"):
                start_lobby.require_catalog(root)
            rules=root/"data/generated/server/combat.json"
            rules.write_bytes(b"test-rules")
            gt=root/"data/generated/server/combat_coefficients.json"
            gt.write_bytes(b"test-gt")
            with patch.object(start_lobby,"COMBAT_SHA",hashlib.sha256(b"test-rules").hexdigest()), patch.object(start_lobby,"GT_SHA",hashlib.sha256(b"test-gt").hexdigest()):
                start_lobby.require_catalog(root)
                gt.write_bytes(b"tampered-gt")
                with self.assertRaisesRegex(ValueError,"setup-data.bat"):
                    start_lobby.require_catalog(root)
                gt.write_bytes(b"test-gt")
                rules.write_bytes(b"tampered")
                with self.assertRaisesRegex(ValueError,"setup-data.bat"):
                    start_lobby.require_catalog(root)

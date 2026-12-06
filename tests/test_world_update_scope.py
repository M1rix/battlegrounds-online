import unittest
from tools.import_data.audit_world_updates import replay_scope, PROC_FIELDS
from tools.import_data.wdbc import DataError

class WorldUpdateScopeTest(unittest.TestCase):
    def base(self):
        return {"spell_script_names":[{"spell_id":-5143,"ScriptName":"spell_mage_arcane_missiles"}],
                "spell_proc":[{**dict.fromkeys(PROC_FIELDS,0),"SpellId":-168}],
                "spell_linked_spell":[{"spell_trigger":168,"spell_effect":6136,"type":0}]}

    def test_unrelated_changes(self):
        files={"a.sql":"DELETE FROM `spell_script_names` WHERE `spell_id`=999;\nINSERT INTO `spell_script_names` (`spell_id`,`ScriptName`) VALUES (999,'other');"}
        self.assertEqual(replay_scope(files,self.base())["spell_script_names"],2)

    def test_negative_rank_or_script_name_changes_fail(self):
        for sql in ("DELETE FROM `spell_script_names` WHERE `ScriptName`='spell_mage_arcane_missiles';",
                    "UPDATE `spell_proc` SET `SpellTypeMask`=1 WHERE `SpellId`=-168;",
                    "DELETE FROM `spell_linked_spell` WHERE `spell_trigger`=168;"):
            with self.assertRaises(DataError):
                replay_scope({"a.sql":sql},self.base())

    def test_full_proc_row_mutation_fails(self):
        for name in PROC_FIELDS[1:]:
            with self.subTest(name=name), self.assertRaises(DataError):
                replay_scope({"a.sql":f"UPDATE `spell_proc` SET `{name}`=1 WHERE `SpellId`=-168;"},self.base())

    def test_unknown_statement_fails(self):
        with self.assertRaises(DataError):
            replay_scope({"a.sql":"TRUNCATE TABLE `spell_script_names`;"},self.base())

import unittest
from tools.import_data.utility_audit import creation_bounds, consumption_item_signature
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

    def test_consumption_source_signatures(self):
        # Explicit synthetic representation of the audited source rows.
        for iid, spell, category, level in ((5349,433,11,1),
                                             (5350,430,59,1),
                                             (2288,431,59,5)):
            row={"class":0,"subclass":5,"Flags":2097154,"FlagsExtra":0,
                 "duration":0,"maxcount":0,"stackable":20,"RequiredLevel":level,
                 "spellid_1":spell,"spelltrigger_1":0,"spellcharges_1":-1,
                 "spellcooldown_1":0,"spellcategory_1":category,
                 "spellcategorycooldown_1":1000}
            for slot in range(2,6):
                for field in ("spellid","spelltrigger","spellcharges","spellcategory"):
                    row[f"{field}_{slot}"]=0
                for field in ("spellcooldown","spellcategorycooldown"):
                    row[f"{field}_{slot}"]=0 if iid==5349 else -1
            with self.subTest(item=iid):
                signature=consumption_item_signature(iid,row)
                self.assertEqual(signature["spell_id"],spell)
                self.assertEqual(signature["category"],category)
                self.assertEqual(signature["cooldown_ms"],0)
                self.assertEqual(signature["category_cooldown_ms"],1000)
                for key in row:
                    with self.subTest(field=key):
                        with self.assertRaises(DataError):
                            consumption_item_signature(iid,{**row,key:row[key]+1})
                        incomplete=dict(row)
                        del incomplete[key]
                        with self.assertRaises(DataError):
                            consumption_item_signature(iid,incomplete)
        with self.assertRaises(DataError):
            consumption_item_signature(0,{})

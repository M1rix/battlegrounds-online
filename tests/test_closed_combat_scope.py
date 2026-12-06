import unittest
from copy import deepcopy
from tools.import_data.closed_combat_scope import SIGNATURES,TRIGGERS,validate_dbc,validate_sql,DIRECT_LINKS,DIRECT_GROUPS,DIRECT_SCRIPTS
from tools.import_data.wdbc import DataError

def fixture():
    return [{"id":sid,"effects":[{"id":kind,"aura":aura,"misc":1 if sid in (168,7300) and i==0 else 0,
            "trigger":next(iter(TRIGGERS[sid])) if sid in TRIGGERS and aura in (42,23) else 0}
            for i,(kind,aura) in enumerate(signature)]} for sid,signature in SIGNATURES.items()]

class ClosedScopeTests(unittest.TestCase):
    def test_exact_signatures(self):
        validate_dbc(fixture())
    def test_unknown_absorb_and_reflect(self):
        for aura in (28,69,74,97,189,194,195):
            rows=fixture()
            rows[0]["effects"][0]["aura"]=aura
            with self.assertRaises(DataError):
                validate_dbc(rows)
    def test_unreviewed_trigger(self):
        rows=fixture()
        rows[0]["effects"][0]["trigger"]=36032
        with self.assertRaises(DataError):
            validate_dbc(rows)
    def test_missing_spell(self):
        with self.assertRaises(DataError):
            validate_dbc(fixture()[1:])
    def test_sql_group_scope(self):
        rules=[(1059,3),(1083,4),(1097,1)]
        members=list(DIRECT_GROUPS)+[(1083,-1072)]
        validate_sql(DIRECT_LINKS,DIRECT_GROUPS,rules,members,DIRECT_SCRIPTS)
        with self.assertRaises(DataError):
            validate_sql(DIRECT_LINKS,DIRECT_GROUPS,rules,members+[(1083,122)],DIRECT_SCRIPTS)
        with self.assertRaises(DataError):
            validate_sql(DIRECT_LINKS|{(-5143,70753,0)},DIRECT_GROUPS,rules,members,DIRECT_SCRIPTS)
        with self.assertRaises(DataError):
            validate_sql(DIRECT_LINKS,DIRECT_GROUPS,rules,members,DIRECT_SCRIPTS|{(205,"unknown_script")})

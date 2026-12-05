import unittest
from tools.audit_data import inventory

class AuditTest(unittest.TestCase):
    def test_case_and_candidates(self):
        result = inventory([
            {"type": "blob", "path": "ruRU/sPeLl.DBC", "sha": "a", "size": 7},
            {"type": "blob", "path": "Map.json", "sha": "b"},
            {"type": "tree", "path": "Item.dbc"},
            {"type": "blob", "path": "world.sql", "sha": "c"},
        ])
        self.assertEqual(result["blob_count"], 3)
        self.assertEqual(result["tables"]["Spell"]["paths"], ["ruRU/sPeLl.DBC"])
        self.assertEqual(result["tables"]["Map"]["status"], "CANDIDATE")
        self.assertEqual(result["tables"]["Item"]["status"], "NO_EXACT_BASENAME")
        self.assertEqual(result["sql_paths"], ["world.sql"])

if __name__ == "__main__":
    unittest.main()

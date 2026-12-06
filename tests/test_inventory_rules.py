import unittest
from server.persistence import inventory_rules as rules

class InventoryProjectionTests(unittest.TestCase):
    def test_stack_and_partial_capacity(self):
        bag=rules.empty_bag()
        code,n,next_bag=rules.project(bag,"conjure",5504)
        self.assertEqual((code,n,next_bag[0]),("OK",14,{"id":5350,"count":14}))
        self.assertFalse(any(bag))
        code,n,merged=rules.project(next_bag,"conjure",5504)
        self.assertEqual((code,n,merged[:2]),("OK",14,[{"id":5350,"count":20},{"id":5350,"count":8}]))
        full=[{"id":5349,"count":20} for _ in range(16)]
        full[0]["count"]=19
        code,n,filled=rules.project(full,"conjure",587)
        self.assertEqual((code,n),("OK",1))
        self.assertEqual(rules.project(filled,"conjure",587)[:2],("INVENTORY_FULL",0))

    def test_consumption_and_invalid_inputs(self):
        bag=rules.empty_bag()
        bag[0]={"id":2288,"count":1}
        self.assertEqual(rules.project(bag,"consume",2288),("OK",1,rules.empty_bag()))
        self.assertEqual(bag[0]["count"],1)
        self.assertEqual(rules.project(bag,"consume",5349)[:2],("ITEM_NOT_OWNED",0))
        self.assertEqual(rules.project(bag,"conjure",7268)[:2],("INVALID_ACTION",0))
        self.assertFalse(rules.valid_bag([{"id":2288,"count":True}]+[{}]*15))
        with self.assertRaises(ValueError):
            rules.project([{}],"conjure",587)

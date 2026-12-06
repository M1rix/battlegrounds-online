"""Closed inventory projection from the pinned Mage-10 utility audit.

Player.h slots 23..38; Spell::DoCreateItem partial stacking; TakeCastItem
negative one charge consumes one item. No equipment/vendor/trade.
"""
SOURCE_COMMIT="b21c94991a28d3fde14f2e73b993fa74492063b7"
UTILITY_SHA="6e4b58e1c9fdfb4dfd9521bed05c4f475fae4f95d08906386df53b53dcfd3a7d"
CAPACITY=16
CONJURE_RULES={587:(5349,10),5504:(5350,14),5505:(2288,2)}
STACK_LIMITS={5349:20,5350:20,2288:20}
# Player::_LoadInventory: timeDiff > 15 * MINUTE and ITEM_FLAG_CONJURED.
OFFLINE_EXPIRY_SECONDS=15*60

def empty_bag():
    return [{} for _ in range(CAPACITY)]

def valid_bag(bag):
    return (type(bag) is list and len(bag)==CAPACITY and all(
        type(row) is dict and (not row or
        (set(row)=={"id","count"} and type(row["id"]) is int
         and row["id"] in STACK_LIMITS and type(row["count"]) is int
         and 1<=row["count"]<=STACK_LIMITS[row["id"]])) for row in bag))

def project(bag,kind,source_id):
    if not valid_bag(bag):
        raise ValueError("Invalid authoritative bag")
    if type(source_id) is not int:
        return "INVALID_ACTION",0,bag
    result=[row.copy() for row in bag]
    if kind=="conjure" and source_id in CONJURE_RULES:
        item,remaining=CONJURE_RULES[source_id]
        requested=remaining
        for row in result:
            if row.get("id")==item:
                add=min(remaining,STACK_LIMITS[item]-row["count"])
                row["count"]+=add
                remaining-=add
        for i,row in enumerate(result):
            if remaining==0:
                break
            if not row:
                add=min(remaining,STACK_LIMITS[item])
                result[i]={"id":item,"count":add}
                remaining-=add
        return ("OK" if remaining<requested else "INVENTORY_FULL",
                requested-remaining,result)
    if kind=="consume" and source_id in STACK_LIMITS:
        for i,row in enumerate(result):
            if row.get("id")==source_id:
                row["count"]-=1
                if row["count"]==0:
                    result[i]={}
                return "OK",1,result
        return "ITEM_NOT_OWNED",0,result
    return "INVALID_ACTION",0,bag

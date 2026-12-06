extends RefCounted
## Restricted match-local backpack. SpellEffects.cpp DoCreateItem fills
## existing stacks, then free slots, allowing partial quantity on full bag.
## No equipment, bags, trade or arbitrary IDs. Durable cross-match state
## is committed separately by the private inventory adapter.
const Utility=preload("res://server/combat/CannibalizeController.gd")
const SourceRules=preload("res://server/combat/SourceRules.gd")
const Stats=preload("res://server/combat/StatCalculator.gd")
# Player.h INVENTORY_SLOT_ITEM_START=23, END=39.
const CAPACITY: int=16
var spells: Dictionary={}
var items: Dictionary={}
var use_spells: Dictionary={}

func load_pinned(base_mana: int) -> Error:
	spells.clear()
	items.clear()
	use_spells.clear()
	var file: FileAccess=FileAccess.open("res://data/generated/server/utility_audit.json",FileAccess.READ)
	if file==null or file.get_length()>256*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray=file.get_buffer(file.get_length())
	var hash: HashingContext=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=Utility.SHA:
		return ERR_FILE_CORRUPT
	var data: Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("audit_only")!=true:
		return ERR_INVALID_DATA
	var by_id: Dictionary={}
	for row: Dictionary in data["spells"]:
		by_id[int(row["id"])]=row
	var next_spells: Dictionary={}
	var next_items: Dictionary={}
	var next_uses: Dictionary={}
	for row: Dictionary in data["conjure"]:
		var sid: int=int(row["spell_id"])
		var item: int=int(row["item_id"])
		if sid not in [587,5504,5505] or item not in [5349,5350,2288] or next_spells.has(sid) or next_items.has(item) or not by_id.has(sid):
			return ERR_INVALID_DATA
		var spell: Dictionary=by_id[sid]
		var effects: Array=spell["effects"]
		var quantity: Array=row["quantity_level_10_before_specialization"]
		if effects.size()!=1 or int(effects[0]["id"])!=24 or int(effects[0]["target"][0])!=1 or int(spell["cast"])<=0 or quantity.size()!=2 or int(quantity[0])!=int(quantity[1]):
			return ERR_INVALID_DATA
		if int(row["stack_limit"])<=0 or int(quantity[0])<=0 or int(quantity[0])>int(row["stack_limit"]) or row["item_uses"].size()!=1:
			return ERR_INVALID_DATA
		var use: Dictionary=row["item_uses"][0]
		var use_id: int=int(use["id"])
		if int(use["trigger"])!=0 or int(use["charges"])!=-1 or not by_id.has(use_id):
			return ERR_INVALID_DATA
		next_spells[sid]={"id":sid,"name":str(spell["name"]),"item":item,"quantity":int(quantity[0]),"cost":Stats.mana_cost(base_mana,int(spell["cost"]),int(spell["pct"])),
			"cast":SourceRules.ticks(int(spell["cast"])),"gcd":SourceRules.ticks(int(spell["gcd"])),"cooldown":SourceRules.ticks(maxi(int(spell["cooldown"]),int(spell["category_cooldown"]))),
			"interrupt_flags":int(spell["interrupt"])}
		next_items[item]={"id":item,"name":str(row["item_name"]),"stack":int(row["stack_limit"]),"required_level":int(row["required_level"]),"use":use_id}
		next_uses[use_id]=by_id[use_id].duplicate(true)
	if next_items.size()!=3 or next_spells.size()!=3:
		return ERR_INVALID_DATA
	spells=next_spells
	items=next_items
	use_spells=next_uses
	return OK

func new_bag() -> Array:
	var bag: Array=[]
	for i: int in range(CAPACITY):
		bag.append({})
	return bag

func valid(bag: Array) -> bool:
	if bag.size()!=CAPACITY:
		return false
	for row: Variant in bag:
		if not row is Dictionary:
			return false
		if row.is_empty():
			continue
		if not row.has_all(["id","count"]) or not items.has(row["id"]) or typeof(row["count"])!=TYPE_INT or int(row["count"])<=0 or int(row["count"])>int(items[row["id"]]["stack"]):
			return false
	return true

func store_conjured(bag: Array,spell_id: int) -> int:
	if not valid(bag) or not spells.has(spell_id):
		return 0
	var definition: Dictionary=spells[spell_id]
	var item: int=int(definition["item"])
	var stack: int=int(items[item]["stack"])
	var remaining: int=int(definition["quantity"])
	var next: Array=bag.duplicate(true)
	for row: Dictionary in next:
		if row.get("id")==item:
			var add: int=mini(remaining,stack-int(row["count"]))
			row["count"]=int(row["count"])+add
			remaining-=add
	for i: int in range(CAPACITY):
		if remaining<=0:
			break
		if next[i].is_empty():
			var add: int=mini(remaining,stack)
			next[i]={"id":item,"count":add}
			remaining-=add
	for i: int in range(CAPACITY):
		bag[i]=next[i]
	return int(definition["quantity"])-remaining

func count(bag: Array,item: int) -> int:
	if not valid(bag) or not items.has(item):
		return 0
	var total: int=0
	for row: Dictionary in bag:
		if row.get("id")==item:
			total+=int(row["count"])
	return total

func take_one(bag: Array,item: int) -> bool:
	if not valid(bag) or not items.has(item):
		return false
	for i: int in range(CAPACITY):
		if bag[i].get("id")==item:
			bag[i]["count"]=int(bag[i]["count"])-1
			if int(bag[i]["count"])==0:
				bag[i]={}
			return true
	return false

func view(bag: Array) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not valid(bag):
		return result
	for item: Variant in items:
		var total: int=count(bag,int(item))
		if total>0:
			result.append({"id":int(item),"name":items[item]["name"],"count":total})
	return result

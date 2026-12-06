"""Final source applicability gate for the existing naked Mage-10 preview.

This is a scope proof, not a general combat implementation. Equipment, talents,
other classes, utility items, PvP trinkets and new aura sources are excluded.
The pinned loaders separately check their runtime definitions and hashes.
"""
from pathlib import Path
from .combat_audit import inspect_dbc
from .wdbc import DataError

# Exact ordered (effect, aura) signatures of every reachable spell, including
# passive racial sources, channel payload and shared-cooldown helper spells.
SIGNATURES = {
    116: ((6,33),(2,0),(6,118)), 205: ((6,33),(2,0),(6,118)),
    133: ((2,0),(6,3)), 143: ((2,0),(6,3)),
    168: ((6,22),(6,42)), 7300: ((6,22),(6,42)),
    2136: ((2,0),), 118: ((6,5),(6,56)), 122: ((2,0),(6,26)),
    6136: ((6,33),(6,138),(6,118)), 1459: ((6,29),),
    5143: ((6,4),(6,23)), 7268: ((2,0),),
    59752: ((6,77),), 7744: ((6,77),(6,77),(6,77)),
    20577: ((3,0),), 20578: ((6,20),),
    72752: ((3,0),), 72757: ((3,0),),
    20597: ((6,240),), 20598: ((6,137),), 20599: ((6,156),),
    20864: ((6,240),), 58985: ((6,17),), 5227: ((6,155),), 20579: ((6,186),),
}
# TriggerSpell references are verified independently from script-derived
# dependencies (Cannibalize and shared racial cooldown).
TRIGGERS = {168:{6136},7300:{6136},5143:{7268}}
FORBIDDEN_AURAS = {28,69,74,97,189,194,195}
DIRECT_LINKS = {(-5143,-36032,0)}
DIRECT_GROUPS = {(1059,6136),(1072,1459),(1097,122)}
DIRECT_SCRIPTS = {
    (-5143,"spell_mage_arcane_missiles"),(7744,"spell_wotf_shared_cd"),
    (20577,"spell_gen_cannibalize"),(59752,"spell_pvp_trinket_shared_cd"),
}
ROOTS = {205:116,143:133,7300:168}

def validate_dbc(rows):
    by_id={row["id"]:row for row in rows}
    if set(by_id)!=set(SIGNATURES) or len(rows)!=len(by_id):
        raise DataError("Incomplete closed combat DBC scope")
    for sid,row in by_id.items():
        effects=row["effects"]
        signature=tuple((effect["id"],effect["aura"]) for effect in effects)
        if signature!=SIGNATURES[sid]:
            raise DataError(f"Unreviewed effect signature {sid}: {signature}")
        if any(effect["aura"] in FORBIDDEN_AURAS for effect in effects):
            raise DataError(f"Unsupported mitigation aura {sid}")
        if {effect["trigger"] for effect in effects if effect["trigger"]} != TRIGGERS.get(sid,set()):
            raise DataError(f"Unreviewed DBC trigger {sid}")
        # Frost Armor increases physical armor only, not magic resistance.
        if sid in (168,7300) and effects[0]["misc"]!=1:
            raise DataError("Unexpected Frost Armor school")
    # Arcane Blast stack aura 36032 and T10 aura/effect 70752/70753
    # are excluded. See SpellAuras.cpp:1338 and spell_mage.cpp:111ff.
    if {36032,70752,70753,42292} & set(by_id):
        raise DataError("Unsupported source dependency entered closed scope")

def validate_sql(links,groups,group_rules,group_members,scripts):
    if set(links)!=DIRECT_LINKS or set(groups)!=DIRECT_GROUPS or set(scripts)!=DIRECT_SCRIPTS:
        raise DataError("Unreviewed direct SQL dependency")
    if dict(group_rules).get(1059)!=3 or dict(group_rules).get(1083)!=4 or dict(group_rules).get(1097)!=1:
        raise DataError("Unreviewed stack rule")
    roots={ROOTS.get(sid,sid) for sid in SIGNATURES}
    children={}
    for group,member in group_members:
        children.setdefault(group,set()).add(member)
    def members(group,visiting=frozenset()):
        if group in visiting:
            raise DataError("Cyclic spell group")
        result=set()
        for member in children.get(group,()):
            result |= {member} if member>0 else members(-member,visiting|{group})
        return result
    for group,rule in group_rules:
        applicable=members(group)&roots
        # No SQL group can introduce interaction between two distinct
        # executable rank chains within this scope. Same-chain replacement
        # and strongest movement slow are already handled by runtime.
        if len(applicable)>1:
            raise DataError(f"Unimplemented cross-chain stacking rule {group}: {applicable}")
    if not {6136}.issubset(members(1059)) or not {1459}.issubset(members(1083)) or not {122}.issubset(members(1097)):
        raise DataError("Expected expanded group membership absent")

def main():
    validate_dbc(inspect_dbc(Path("data/raw/dbc"),tuple(sorted(SIGNATURES))))
    print("M05_CLOSED_DBC_SCOPE_PASS",len(SIGNATURES),flush=True)

if __name__=="__main__":
    main()

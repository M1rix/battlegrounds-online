extends RefCounted
## Strict projection of pinned spell_proc rank chain -168 and DBC Proc fields.
## This is not a generic proc engine or a client-accessible melee action.
## SpellMgr.cpp:1589ff defaults; 501ff event matching.
static func derive(row: Dictionary,sql_rows: Array) -> Dictionary:
	var proc: Dictionary = {}
	for candidate: Dictionary in sql_rows:
		if int(candidate["SpellId"])==-168:
			if not proc.is_empty():
				return {}
			proc=candidate
	if proc.is_empty() or not row.has("proc") or row["proc"].size()!=3:
		return {}
	for field: String in ["ProcFlags","Charges","Chance","ProcsPerMinute","Cooldown","DisableEffectsMask","SchoolMask","SpellFamilyName","SpellFamilyMask0","SpellFamilyMask1","SpellFamilyMask2","SpellPhaseMask"]:
		if not proc.has(field) or float(proc[field])!=0.0:
			return {}
	if int(proc["AttributesMask"])!=2 or int(proc["HitMask"])!=1027 or int(proc["SpellTypeMask"])!=1:
		return {}
	var dbc: Array=row["proc"]
	if int(dbc[0])!=40 or int(dbc[1])!=100 or int(dbc[2])!=0:
		return {}
	return {"event_mask":int(dbc[0]),"chance_pct":int(dbc[1]),"hit_mask":int(proc["HitMask"]),
		"spell_type_mask":int(proc["SpellTypeMask"]),"triggered_allowed":true}

static func matches(rule: Dictionary,event_mask: int,hit_mask: int,spell_type_mask: int,triggered: bool) -> bool:
	if not rule.has_all(["event_mask","chance_pct","hit_mask","spell_type_mask","triggered_allowed"]):
		return false
	if int(rule["chance_pct"])!=100 or (event_mask & int(rule["event_mask"]))==0 or (hit_mask & int(rule["hit_mask"]))==0:
		return false
	# Auto attacks have no spell type; taken melee spell events do.
	if (event_mask & 32)!=0 and (spell_type_mask & int(rule["spell_type_mask"]))==0:
		return false
	return not triggered or bool(rule["triggered_allowed"])

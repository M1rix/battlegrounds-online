"""Private, server-authoritative inventory transaction boundary.

All mutations acquire the profile row lock before the inventory state.
Separate inventory revision avoids coupling cast operations to trainer
revision. No client-controlled quantity or arbitrary bag replacement.
"""
from datetime import datetime, timezone, timedelta
import uuid
try:
    from . import inventory_rules as rules, learned
except ImportError:
    import inventory_rules as rules
    import learned

# Technical single-writer lease, not a gameplay duration. A crashed
# process's last heartbeat conservatively marks the start of offline time.
LEASE_SECONDS=60

def _now(value):
    return value if value is not None else datetime.now(timezone.utc)

def _profile_and_state(db,account):
    profile=db.execute("SELECT race_id,class_id,level FROM profiles WHERE account_id=%s FOR UPDATE",(account,)).fetchone()
    if profile is None or profile["race_id"] not in (1,5) or profile["class_id"]!=8 or profile["level"]!=10:
        return None,None
    db.execute("INSERT INTO profile_inventory_state(account_id) VALUES (%s) ON CONFLICT DO NOTHING",(account,))
    state=db.execute("SELECT revision,session_id,last_seen,offline_since FROM profile_inventory_state WHERE account_id=%s FOR UPDATE",(account,)).fetchone()
    return profile,state

def _bag(db,account):
    bag=rules.empty_bag()
    for row in db.execute("SELECT slot,item_id,quantity,source_commit,utility_sha FROM profile_inventory_slots WHERE account_id=%s ORDER BY slot",(account,)).fetchall():
        slot=row["slot"]
        if (not 0<=slot<rules.CAPACITY or bag[slot] or row["source_commit"]!=rules.SOURCE_COMMIT
                or row["utility_sha"]!=rules.UTILITY_SHA):
            raise RuntimeError("Unverified inventory row")
        bag[slot]={"id":row["item_id"],"count":row["quantity"]}
    if not rules.valid_bag(bag):
        raise RuntimeError("Invalid inventory state")
    return bag

def _save(db,account,bag):
    if not rules.valid_bag(bag):
        raise RuntimeError("Invalid projected bag")
    db.execute("DELETE FROM profile_inventory_slots WHERE account_id=%s",(account,))
    for slot,row in enumerate(bag):
        if row:
            db.execute("INSERT INTO profile_inventory_slots(account_id,slot,item_id,quantity,source_commit,utility_sha) VALUES (%s,%s,%s,%s,%s,%s)",
                       (account,slot,row["id"],row["count"],rules.SOURCE_COMMIT,rules.UTILITY_SHA))

def _active(state,session,now):
    return (state["session_id"]==session and state["last_seen"] is not None
            and state["last_seen"]<=now<=state["last_seen"]+timedelta(seconds=LEASE_SECONDS))

def _snapshot(db,account,revision,**extra):
    return {"code":"OK","revision":revision,"bag":_bag(db,account),**extra}

def open_session(db,account,session,*,now=None):
    with db.transaction():
        profile,state=_profile_and_state(db,account)
        now=_now(now)
        if profile is None:
            return {"code":"UNSUPPORTED_PROFILE"}
        rev=state["revision"]
        # Inspect provenance before returning or replacing the bag.
        bag=_bag(db,account)
        if state["session_id"] is not None:
            if _active(state,session,now):
                db.execute("UPDATE profile_inventory_state SET last_seen=%s WHERE account_id=%s",(now,account))
                return {"code":"OK","revision":rev,"bag":bag}
            if state["last_seen"] is None or now<state["last_seen"]:
                return {"code":"STALE_SESSION"}
            if now<=state["last_seen"]+timedelta(seconds=LEASE_SECONDS):
                return {"code":"INVENTORY_BUSY"}
            if state["session_id"]==session:
                return {"code":"STALE_SESSION"}
            offline=state["last_seen"]
        else:
            offline=state["offline_since"]
        if offline is not None and now<offline:
            return {"code":"STALE_SESSION"}
        # Original timeDiff is whole seconds, strictly greater than 900.
        if offline is not None and int((now-offline).total_seconds())>rules.OFFLINE_EXPIRY_SECONDS and any(bag):
            bag=rules.empty_bag()
            _save(db,account,bag)
            rev+=1
        db.execute("UPDATE profile_inventory_state SET revision=%s,session_id=%s,last_seen=%s,offline_since=NULL WHERE account_id=%s",
                   (rev,session,now,account))
        return {"code":"OK","revision":rev,"bag":bag}

def touch_session(db,account,session,*,now=None):
    with db.transaction():
        profile,state=_profile_and_state(db,account)
        now=_now(now)
        if profile is None or not _active(state,session,now):
            return {"code":"STALE_SESSION"}
        db.execute("UPDATE profile_inventory_state SET last_seen=%s WHERE account_id=%s",(now,account))
        return {"code":"OK","revision":state["revision"]}

def close_session(db,account,session,*,now=None):
    with db.transaction():
        profile,state=_profile_and_state(db,account)
        now=_now(now)
        if profile is None or not _active(state,session,now):
            return {"code":"STALE_SESSION"}
        db.execute("UPDATE profile_inventory_state SET session_id=NULL,last_seen=NULL,offline_since=%s WHERE account_id=%s",(now,account))
        return {"code":"OK","revision":state["revision"]}

def mutate(db,account,session,operation,revision,kind,source_id,*,now=None):
    if (type(revision) is not int or revision<0 or type(source_id) is not int
            or not ((kind=="conjure" and source_id in rules.CONJURE_RULES)
                    or (kind=="consume" and source_id in rules.STACK_LIMITS))):
        return {"code":"INVALID_ACTION"}
    with db.transaction():
        profile,state=_profile_and_state(db,account)
        now=_now(now)
        if profile is None or not _active(state,session,now):
            return {"code":"STALE_SESSION"}
        # Receipts prevent a retry from granting a second stack or charge.
        receipt=db.execute("SELECT session_id,base_revision,kind,source_id,status,quantity,result_revision FROM profile_inventory_operations WHERE account_id=%s AND operation_id=%s",(account,operation)).fetchone()
        if receipt is not None:
            if (receipt["session_id"],receipt["base_revision"],receipt["kind"],receipt["source_id"])!=(session,revision,kind,source_id):
                return {"code":"OPERATION_CONFLICT"}
            return _snapshot(db,account,state["revision"],outcome=receipt["status"],quantity=receipt["quantity"],
                             result_revision=receipt["result_revision"],replayed=True)
        if state["revision"]!=revision:
            return {"code":"STALE_REVISION"}
        if kind=="conjure" and source_id not in learned.load(db,account,profile["race_id"]):
            return {"code":"NOT_LEARNED"}
        outcome,quantity,bag=rules.project(_bag(db,account),kind,source_id)
        next_revision=revision
        if outcome=="OK":
            _save(db,account,bag)
            next_revision+=1
        db.execute("UPDATE profile_inventory_state SET revision=%s,last_seen=%s WHERE account_id=%s",(next_revision,now,account))
        db.execute("INSERT INTO profile_inventory_operations(account_id,operation_id,session_id,base_revision,kind,source_id,status,quantity,result_revision) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",
                   (account,operation,session,revision,kind,source_id,outcome,quantity,next_revision))
        return {"code":"OK","outcome":outcome,"quantity":quantity,"revision":next_revision,
                "result_revision":next_revision,"replayed":False,"bag":bag}

def dispatch(db,payload):
    # Only the private token-protected adapter calls this dispatcher.
    if type(payload) is not dict:
        return {"code":"INVALID_INVENTORY"}
    op=payload.get("op")
    common={"op","account_id","session_id"}
    if op=="mutate":
        expected=common|{"operation_id","revision","kind","source_id"}
    elif op in ("open","touch","close"):
        expected=common
    else:
        return {"code":"INVALID_INVENTORY"}
    if set(payload)!=expected:
        return {"code":"INVALID_INVENTORY"}
    try:
        account=uuid.UUID(payload["account_id"])
        session=uuid.UUID(payload["session_id"])
        operation=uuid.UUID(payload["operation_id"]) if op=="mutate" else None
    except (ValueError,TypeError,AttributeError):
        return {"code":"INVALID_INVENTORY"}
    if op=="mutate":
        return mutate(db,account,session,operation,payload["revision"],payload["kind"],payload["source_id"])
    return {"open":open_session,"touch":touch_session,"close":close_session}[op](db,account,session)

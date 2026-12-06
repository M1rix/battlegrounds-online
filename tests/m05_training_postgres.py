"""Actual PostgreSQL transactions in a disposable schema; no live account writes."""
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import uuid
import psycopg
from psycopg import sql
from psycopg.rows import dict_row
from server.persistence import learned, training, trainer_rules, city_training

SCHEMA="m05_training_"+uuid.uuid4().hex
ACCOUNT=uuid.uuid4()

def connection():
    return psycopg.connect(os.environ["DATABASE_URL"],row_factory=dict_row,
                           options=f"-c search_path={SCHEMA} -c lock_timeout=5000")

def buy(spell,revision,**kwargs):
    with connection() as db:
        return training.purchase(db,ACCOUNT,16,spell,revision,**kwargs)

def state():
    with connection() as db:
        p=db.execute("SELECT gold,revision FROM profiles WHERE account_id=%s",(ACCOUNT,)).fetchone()
        return p["gold"],p["revision"],learned.load(db,ACCOUNT,1)

def main():
    with psycopg.connect(os.environ["DATABASE_URL"],autocommit=True) as admin:
        admin.execute(sql.SQL("CREATE SCHEMA {}").format(sql.Identifier(SCHEMA)))
        try:
            with connection() as db:
                schema=Path("server/persistence/schema.sql").read_text()
                db.execute(schema)
                db.execute(schema) # repeatable additive migration
                db.execute("INSERT INTO accounts(id,username,password_hash,password_salt) VALUES (%s,'training_test',%s,%s)",
                           (ACCOUNT,bytes(32),bytes(16)))
                db.execute("INSERT INTO profiles(account_id,race_id,gold) VALUES (%s,1,1710)",(ACCOUNT,))
                learned.seed(db,ACCOUNT,1)
            starter=sorted(learned.STARTER_IDS[1])
            assert buy(116,1)["code"]=="ECONOMY_NOT_VERIFIED"
            assert buy(205,1,wallet_is_copper=True)["code"]=="REQUIRES_SPELL"
            assert buy(7268,1,wallet_is_copper=True)["code"]=="INVALID_TRAINING"
            assert state()==(1710,1,starter)
            with ThreadPoolExecutor(max_workers=2) as pool:
                results=list(pool.map(lambda _: buy(116,1,wallet_is_copper=True),range(2)))
            assert sorted(r["code"] for r in results)==["KNOWN","OK"],results
            assert state()==(1610,2,sorted(starter+[116]))
            assert buy(205,1,wallet_is_copper=True)["code"]=="STALE_REVISION"
            # Force failure after wallet update and verify the whole unit rolls back.
            with connection() as db:
                db.execute("ALTER TABLE profile_trained_spells ADD CONSTRAINT force_failure CHECK(spell_id<>205)")
            try:
                buy(205,2,wallet_is_copper=True)
                raise AssertionError("expected insert failure")
            except psycopg.errors.CheckViolation:
                pass
            assert state()==(1610,2,sorted(starter+[116]))
            with connection() as db:
                db.execute("ALTER TABLE profile_trained_spells DROP CONSTRAINT force_failure")
            assert buy(205,2,wallet_is_copper=True)["code"]=="OK"
            for revision,spell in enumerate([143,1459,2136,118,5143,122,7300],start=3):
                assert buy(spell,revision,wallet_is_copper=True)["code"]=="OK"
            assert state()==(0,10,sorted(starter+list(trainer_rules.RULES)))
            assert buy(7300,10,wallet_is_copper=True)["code"]=="KNOWN"
            # Separate connection/restart-style read; invalid receipts fail closed.
            with connection() as db:
                db.execute("UPDATE profile_trained_spells SET paid_copper=1 WHERE account_id=%s AND spell_id=116",(ACCOUNT,))
            try:
                state()
                raise AssertionError("invalid receipt accepted")
            except RuntimeError:
                pass
            with connection() as db:
                db.execute("UPDATE profile_trained_spells SET paid_copper=100 WHERE account_id=%s AND spell_id=116",(ACCOUNT,))
                db.execute("DELETE FROM profile_trained_spells WHERE account_id=%s AND spell_id=116",(ACCOUNT,))
            try:
                state()
                raise AssertionError("missing rank accepted")
            except RuntimeError:
                pass
            # Second account with zero balance.
            with connection() as db:
                other=uuid.uuid4()
                db.execute("INSERT INTO accounts(id,username,password_hash,password_salt) VALUES (%s,'poor_test',%s,%s)",(other,bytes(32),bytes(16)))
                db.execute("INSERT INTO profiles(account_id,race_id) VALUES (%s,5)",(other,))
                learned.seed(db,other,5)
                assert training.purchase(db,other,16,116,1,wallet_is_copper=True)["code"]=="NOT_ENOUGH_MONEY"
                assert learned.load(db,other,5)==sorted(learned.STARTER_IDS[5])
            with connection() as db:
                # Fund only this disposable fixture. Legacy gold remains zero.
                db.execute("UPDATE profiles SET copper=285 WHERE account_id=%s",(other,))
                assert city_training.purchase(db,other,328,116,1)["code"]=="WRONG_TRAINER"
                assert city_training.purchase(db,other,2128,205,1)["code"]=="REQUIRES_SPELL"
                assert city_training.purchase(db,other,2128,116,1)["code"]=="OK"
                assert city_training.purchase(db,other,2128,205,1)["code"]=="STALE_REVISION"
                assert city_training.purchase(db,other,2128,205,2)["code"]=="OK"
                p=db.execute("SELECT copper,gold,revision FROM profiles WHERE account_id=%s",(other,)).fetchone()
                assert p=={"copper":0,"gold":0,"revision":3},p
                assert city_training.purchase(db,other,2128,587,3)["code"]=="NOT_ENOUGH_MONEY"
                assert learned.load(db,other,5)==sorted([*learned.STARTER_IDS[5],116,205])
            print("M05_CITY_TRAINING_POSTGRES_PASS",flush=True)
            print("M05_TRAINING_POSTGRES_PASS",flush=True)
        finally:
            admin.execute(sql.SQL("DROP SCHEMA {} CASCADE").format(sql.Identifier(SCHEMA)))

if __name__=="__main__":
    main()

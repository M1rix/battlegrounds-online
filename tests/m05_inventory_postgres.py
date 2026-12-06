"""Real PostgreSQL inventory transactions in an isolated disposable schema."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import os
from pathlib import Path
import uuid
import psycopg
from psycopg import sql
from psycopg.rows import dict_row
from server.persistence import inventory, inventory_rules as rules, learned, city_training

SCHEMA="m05_inventory_"+uuid.uuid4().hex
ACCOUNT=uuid.uuid4()
SESSION=uuid.uuid4()
NOW=datetime(2026,1,1,tzinfo=timezone.utc)

def connection():
    return psycopg.connect(os.environ["DATABASE_URL"],row_factory=dict_row,
                           options=f"-c search_path={SCHEMA} -c lock_timeout=5000")

def call(fn,*args,**kwargs):
    with connection() as db:
        return fn(db,ACCOUNT,*args,**kwargs)

def mutation(operation,revision,kind,source_id,session=SESSION,now=NOW):
    return call(inventory.mutate,session,operation,revision,kind,source_id,now=now)

def main():
    with psycopg.connect(os.environ["DATABASE_URL"],autocommit=True) as admin:
        admin.execute(sql.SQL("CREATE SCHEMA {}").format(sql.Identifier(SCHEMA)))
        try:
            with connection() as db:
                schema=Path("server/persistence/schema.sql").read_text()
                db.execute(schema)
                db.execute(schema)
                db.execute("INSERT INTO accounts(id,username,password_hash,password_salt) VALUES (%s,'inventory_test',%s,%s)",(ACCOUNT,bytes(32),bytes(16)))
                db.execute("INSERT INTO profiles(account_id,race_id,copper) VALUES (%s,1,570)",(ACCOUNT,))
                learned.seed(db,ACCOUNT,1)
            assert call(inventory.open_session,SESSION,now=NOW)=={"code":"OK","revision":0,"bag":rules.empty_bag()}
            assert call(inventory.open_session,uuid.uuid4(),now=NOW)["code"]=="INVENTORY_BUSY"
            assert mutation(uuid.uuid4(),0,"conjure",587)["code"]=="NOT_LEARNED"
            with connection() as db:
                assert city_training.purchase(db,ACCOUNT,328,587,1)["code"]=="OK"
            operations=[uuid.uuid4(),uuid.uuid4()]
            with ThreadPoolExecutor(max_workers=2) as pool:
                results=list(pool.map(lambda op:mutation(op,0,"conjure",587),operations))
            assert sorted(r["code"] for r in results)==["OK","STALE_REVISION"],results
            i=next(i for i,r in enumerate(results) if r["code"]=="OK")
            result=results[i]
            assert result["bag"][0]=={"id":5349,"count":10} and result["revision"]==1
            replay=mutation(operations[i],0,"conjure",587)
            assert replay["replayed"] and replay["bag"]==result["bag"] and replay["result_revision"]==1
            assert mutation(operations[i],1,"consume",5349)["code"]=="OPERATION_CONFLICT"
            consume=uuid.uuid4()
            used=mutation(consume,1,"consume",5349)
            assert used["bag"][0]["count"]==9 and used["revision"]==2
            assert mutation(consume,1,"consume",5349)["bag"][0]["count"]==9
            assert mutation(uuid.uuid4(),2,"consume",5349,session=uuid.uuid4())["code"]=="STALE_SESSION"
            # SQL error after the slot mutation must roll back both inventory and receipt.
            with connection() as db:
                db.execute("ALTER TABLE profile_inventory_operations ADD CONSTRAINT force_failure CHECK(result_revision<>3)")
            try:
                mutation(uuid.uuid4(),2,"consume",5349)
                raise AssertionError("expected transaction failure")
            except psycopg.errors.CheckViolation:
                pass
            assert call(inventory.open_session,SESSION,now=NOW)["bag"][0]["count"]==9
            with connection() as db:
                db.execute("ALTER TABLE profile_inventory_operations DROP CONSTRAINT force_failure")
            assert call(inventory.close_session,SESSION,now=NOW)["code"]=="OK"
            later=NOW+timedelta(seconds=900)
            second=uuid.uuid4()
            same=call(inventory.open_session,second,now=later)
            assert same["revision"]==2 and same["bag"][0]["count"]==9
            assert call(inventory.close_session,second,now=later)["code"]=="OK"
            third=uuid.uuid4()
            expired=call(inventory.open_session,third,now=later+timedelta(seconds=901))
            assert expired=={"code":"OK","revision":3,"bag":rules.empty_bag()}
            assert mutation(uuid.uuid4(),3,"consume",5349,session=second,now=later+timedelta(seconds=901))["code"]=="STALE_SESSION"
            print("M05_INVENTORY_POSTGRES_PASS",flush=True)
        finally:
            admin.execute(sql.SQL("DROP SCHEMA {} CASCADE").format(sql.Identifier(SCHEMA)))

if __name__=="__main__":
    main()

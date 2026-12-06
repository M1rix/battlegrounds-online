"""Isolated real-source match, two exported WASM clients over ordinary RPC."""
import os
import sys
import time
from pathlib import Path
from playwright.sync_api import sync_playwright, TimeoutError
import m02_browser as m02
import m03_browser as m03
import m04_browser as m04

def ready(page,name):
    m03.wait(page,"s.tick>=s.combat[arg].gcd && !s.wow_ui.cast_visible",name)

def aura(page,name,spell):
    return m03.wait(page,"s.combat[arg[0]].auras.some(x=>x.id===arg[1])",[name,spell],timeout=4500)

def poly(page,observer,source,target):
    for _ in range(3):
        ready(page,source)
        m04.cast(page,6)
        try:
            aura(observer,target,118)
            return
        except TimeoutError:
            pass
    raise AssertionError("Polymorph did not land in three valid casts")

def direct_combat(a,b,an,bn):
    """Ordinary RPC only, no stat/position injection. Start in fresh match."""
    a.bring_to_front()
    m04.target(a,bn)
    m04.target(b,an)
    # Source Frostbolt/Fireball flight and aura evidence. Re-try genuine
    # misses, never force RNG; allow enough time for cast + flight.
    for slot,spell in ((1,205),(2,143)):
        for _ in range(3):
            ready(a,an)
            before=m03.arena(a)["tick"]
            hp=m03.arena(b)["combat"][bn]["hp"]
            m04.cast(a,slot)
            m03.wait(a,"(s.cast_seen?.[String(arg[0])] ?? -1)>arg[1]",[spell,before])
            m03.wait(b,"(s.projectile_seen?.[String(arg[0])] ?? -1)>arg[1]",[spell,before])
            try:
                m03.wait(b,"s.combat[arg[0]].hp<arg[1] && s.combat[arg[0]].auras.some(x=>x.id===arg[2])",[bn,hp,spell],timeout=6500)
                break
            except TimeoutError:
                pass
        else:
            raise AssertionError(f"Spell {spell} failed to land")
    print("M05_DIRECT_PROJECTILES_WEB_PASS",flush=True)
    ready(a,an)
    # A direct cast that has already consumed GCD but is interrupted
    # by actual movement before completion must not launch a projectile.
    m04.target(a,bn)
    before=m03.settled(a)
    seq=m02.state(a)["result_seq"]+1
    # Both are existing ordinary reliable RPC paths. Send the action and
    # finite input intent in one JS evaluation, not two remote Playwright
    # round trips after observing an almost-completed cast.
    a.evaluate("() => { window.m02Command('send','action','',0,2,''); window.m03Command('drive',0,-1,6); }")
    m02.wait(a,"s.result_seq===arg && s.status==='OK'",seq)
    m03.wait(a,"s.drive_remaining===0 && s.drive_end_seq>arg && s.ack>=s.drive_end_seq",before["seq"])
    stopped=m03.wait(a,"s.combat[arg].cast===0 && s.combat[arg].event==='CAST_INTERRUPTED'",an)
    assert stopped.get("projectile_seen",{}).get("143",-1)==before.get("projectile_seen",{}).get("143",-1)
    assert abs(stopped["authoritative"][1]-before["authoritative"][1])>0.1
    print("M05_MOVEMENT_CANCEL_WEB_PASS",flush=True)
    # Fire Blast requires no cast; test cooldown even on a legitimate miss.
    ready(a,an)
    m04.target(a,bn)
    before=m03.arena(a)
    m04.cast(a,4)
    m03.wait(a,"s.combat[arg].cooldown_end['4']>s.tick && s.combat[arg].cast===0",an)
    assert m03.arena(a)["combat"][an]["mana"]<before["combat"][an]["mana"]
    ready(a,an)
    m04.cast(a,4,"COOLDOWN")
    print("M05_INSTANT_COOLDOWN_WEB_PASS",flush=True)
    # Close distance along the free x=-4 corridor; use acknowledged frames.
    # Slow on b does not affect a. Root can be resisted, so retry on
    # its actual source cooldown, not a shortened test timer.
    m03.invoke(a,"yaw",0)
    pos=m03.arena(b)["authoritative"][1]
    m04.move_z(a,pos+3.0)
    m04.target(a,bn)
    for _ in range(2):
        ready(a,an)
        m03.wait(a,"s.tick>=s.combat[arg].cooldown_end['5']",an,timeout=35000)
        m04.cast(a,5)
        try:
            aura(b,bn,122)
            break
        except TimeoutError:
            pass
    else:
        raise AssertionError("Frost Nova did not land")
    rooted=m03.arena(b)
    assert rooted["combat"][bn]["motion_scale"]==0
    print("M05_NOVA_WEB_PASS",flush=True)

def main():
    assert os.environ.get("M05_ACTIVE_TEST")=="1"
    os.environ["M05_PERSISTED_TEST"]="0"
    os.environ["M05_CANNIBALIZE_TEST"]="0"
    adapter=m02.start("m05-active-adapter",[sys.executable,"-u","server/persistence/adapter.py"])
    m02.wait_log(adapter,"m05-active-adapter","M02_ADAPTER_READY")
    server=m02.start("m05-active-server",[m02.GODOT,"--headless","--path",".","--script","res://tests/m05_active_server.gd"])
    m02.wait_log(server,"m05-active-server","M05_ACTIVE_TEST_SERVER_READY")
    m02.start("m05-active-nginx",["nginx","-c",str(Path("deploy/nginx-smoke.conf").resolve()),"-g","daemon off;"])
    time.sleep(.5)
    with sync_playwright() as p:
        browser=p.chromium.launch(args=["--ignore-certificate-errors","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
        ca,a,_=m02.page_for(browser)
        cb,b,_=m02.page_for(browser)
        m02.auth(a,"register","m05test_a",1)
        m02.auth(b,"register","m05test_b",5)
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        for page in (a,b):
            m03.wait(page,"s.ctf && s.ctf.ruleset==='SOURCE_PREVIEW' && s.ctf.test_training && s.wow_ui.enabled_slots===9")
        a.bring_to_front()
        a.locator("canvas").focus()
        a.keyboard.press("p")
        m03.wait(a,"s.wow_ui.spellbook_visible && s.wow_ui.spellbook_rows===9")
        a.keyboard.press("Escape")
        m03.wait(a,"!s.wow_ui.spellbook_visible")
        m04.target(a,"m05test_b")
        m04.target(b,"m05test_a")
        m04.cast(a,3)
        aura(a,"m05test_a",7300)
        ready(a,"m05test_a")
        before_channel=m03.arena(a)["tick"]
        m04.cast(a,7)
        m03.wait(a,"(s.cast_seen?.['5143'] ?? -1)>arg",before_channel)
        m03.wait(a,"(s.projectile_seen?.['7268'] ?? -1)>arg",before_channel)
        m03.wait(b,"(s.projectile_seen?.['7268'] ?? -1)>arg",before_channel)
        m03.wait(b,"s.combat.m05test_b.hp<197")
        print("M05_PROJECTILE_WEB_PASS",flush=True)
        ready(a,"m05test_a")
        m02.command(a,"action",value=7268,expected="INVALID_ACTION")
        print("M05_ACTIVE_CHANNEL_WEB_PASS",flush=True)
        poly(b,a,"m05test_b","m05test_a")
        m03.wait(a,"s.combat.m05test_a.motion_scale===0 && s.combat.m05test_a.forced_motion && s.combat.m05test_a.transform_entry===16372")
        m04.cast(a,9)
        m03.wait(a,"!s.combat.m05test_a.auras.some(x=>x.id===118) && s.combat.m05test_a.cooldown_end['9']>s.tick && s.combat.m05test_a.motion_scale===1 && !s.combat.m05test_a.forced_motion && s.combat.m05test_a.transform_entry===0")
        poly(a,b,"m05test_a","m05test_b")
        m04.cast(b,9,expected="CONTROLLED")
        m03.wait(b,"s.combat.m05test_b.auras.some(x=>x.id===118) && s.combat.m05test_b.cooldown_end['9']===0")
        print("M05_ACTIVE_CC_RACIAL_WEB_PASS",flush=True)
        ready(a,"m05test_a")
        m04.cast(a,8)
        aura(a,"m05test_a",1459)
        m03.wait(a,"s.combat.m05test_a.max_mana>456")
        print("M05_ACTIVE_BUFF_WEB_PASS",flush=True)
        before=m03.arena(a)
        racial_end=before["combat"]["m05test_a"]["cooldown_end"]["9"]
        m02.invoke(a,"disconnect")
        m03.wait(b,"s.combat.m05test_a.online===false")
        m02.invoke(a,"resume")
        m02.wait(a,"s.authenticated")
        m03.wait(a,"s.ctf && s.ctf.ruleset==='SOURCE_PREVIEW' && s.wow_ui.enabled_slots===9")
        after=m03.arena(a)
        assert after["match"]==before["match"]
        assert after["combat"]["m05test_a"]["cooldown_end"]["9"]==racial_end
        aura(a,"m05test_a",1459)
        print("M05_ACTIVE_RECONNECT_WEB_PASS",flush=True)
        m02.command(a,"leave")
        m02.wait(a,"s.snapshot.match===''",None)
        m02.command(b,"leave")
        m02.wait(b,"s.snapshot.match===''",None)
        # Fresh source match for independent direct casts, without training
        # or resource mutation. Reuse the same real authenticated clients.
        old_match=after["match"]
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        for page in (a,b):
            m03.wait(page,"s.match!==arg && s.ctf && s.ctf.test_training && s.wow_ui.enabled_slots===9",old_match)
        direct_combat(a,b,"m05test_a","m05test_b")
        m02.command(a,"leave")
        m02.wait(a,"s.snapshot.match===''",None)
        ca.close();cb.close()
        # Same authenticated accounts, only real persisted starter spells.
        m02.stop(server)
        if os.environ.get("M05_TRAINING_DB_FIXTURE")=="1":
            # These accounts were freshly registered above in the disposable
            # CI database. No public training API or production economy grant.
            import psycopg
            from psycopg.rows import dict_row
            with psycopg.connect(os.environ["DATABASE_URL"],row_factory=dict_row) as db:
                row=db.execute("SELECT p.account_id,p.gold,p.revision FROM profiles p JOIN accounts a ON a.id=p.account_id WHERE a.username=%s",("m05test_b",)).fetchone()
                assert row["gold"]==0 and row["revision"]==1
                db.execute("UPDATE profiles SET copper=855 WHERE account_id=%s",(row["account_id"],))
        os.environ["M05_PERSISTED_TEST"]="1"
        server=m02.start("m05-active-persisted-server",[m02.GODOT,"--headless","--path",".","--script","res://tests/m05_active_server.gd"])
        m02.wait_log(server,"m05-active-persisted-server","M05_ACTIVE_TEST_SERVER_READY")
        ca,a,_=m02.page_for(browser)
        cb,b,_=m02.page_for(browser)
        m02.auth(a,"login","m05test_a",1)
        m02.auth(b,"login","m05test_b",5)
        if os.environ.get("M05_TRAINING_DB_FIXTURE")=="1":
            m02.command(b,"train",room="328",value=116,message="1",expected="WRONG_TRAINER")
            m02.command(b,"train",room="2128",value=205,message="1",expected="REQUIRES_SPELL")
            for rev,spell in enumerate([116,205,587,5504,5505],start=1):
                m02.command(b,"train",room="2128",value=spell,message=str(rev))
                m02.wait(b,"s.snapshot.profile.revision===arg",rev+1)
            assert m02.state(b)["snapshot"]["profile"]["copper"]==0
            m02.command(b,"train",room="2128",value=1459,message="6",expected="NOT_ENOUGH_MONEY")
            m02.invoke(b,"disconnect")
            m02.wait(b,"!s.authenticated")
            cb.close()
            time.sleep(1)
            cb,b,_=m02.page_for(browser)
            m02.auth(b,"login","m05test_b",5)
            profile=m02.state(b)["snapshot"]["profile"]
            assert {116,205,587,5504,5505}.issubset(profile["known_ids"]) and profile["revision"]==6
            print("M05_CITY_TRAINING_WEB_PASS",flush=True)
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        m03.wait(a,"s.ctf && s.ctf.test_persisted && !s.ctf.test_training && s.wow_ui.enabled_slots===3")
        expected_b=4 if os.environ.get("M05_TRAINING_DB_FIXTURE")=="1" else 3
        m03.wait(b,"s.ctf && s.ctf.test_persisted && !s.ctf.test_training && s.wow_ui.enabled_slots===arg",expected_b)
        if expected_b==4:
            assert m03.arena(b)["combat"]["m05test_b"]["action_slots"]["1"]["id"]==205
            m02.command(a,"consume",value=5349,expected="ITEM_NOT_OWNED")
            m02.command(a,"conjure",value=587,expected="NOT_LEARNED")
            m02.command(b,"conjure",value=7268,expected="INVALID_ACTION")
            ready(b,"m05test_b")
            m02.command(b,"conjure",value=587)
            m03.wait(b,"s.combat.m05test_b.backpack.some(x=>x.id===5349 && x.count===10)")
            assert "backpack" not in m03.arena(a)["combat"]["m05test_b"]
            print("M05_CONJURE_WEB_PASS",flush=True)
            ready(b,"m05test_b")
            m02.command(b,"conjure",value=5504)
            m03.wait(b,"s.combat.m05test_b.backpack.some(x=>x.id===5350 && x.count===14)")
            m02.command(b,"consume",value=5349)
            m03.wait(b,"s.combat.m05test_b.backpack.some(x=>x.id===5349 && x.count===9)")
            aura(b,"m05test_b",433)
            m02.command(b,"consume",value=5350)
            m03.wait(b,"s.combat.m05test_b.backpack.some(x=>x.id===5350 && x.count===13)")
            aura(b,"m05test_b",430)
            assert any(x["id"]==433 for x in m03.arena(b)["combat"]["m05test_b"]["auras"])
            m03.drive(b,0,-1,6)
            m03.wait(b,"!s.combat.m05test_b.auras.some(x=>x.id===433 || x.id===430)")
            print("M05_CONSUMPTION_WEB_PASS",flush=True)
            ready(b,"m05test_b")
            m04.target(b,"m05test_a")
            before=m03.arena(b)["tick"]
            m04.cast(b,1)
            m03.wait(b,"(s.cast_seen?.['205'] ?? -1)>arg",before)
            print("M05_PAID_RANK_WEB_PASS",flush=True)
        m02.command(a,"action",value=7,expected="NOT_LEARNED")
        m04.cast(a,3)
        aura(a,"m05test_a",168)
        print("M05_PERSISTED_ONLY_WEB_PASS",flush=True)
        if expected_b==4:
            # Verify the actual persisted rows independently of the game snapshot.
            import psycopg
            with psycopg.connect(os.environ["DATABASE_URL"]) as db:
                actual=db.execute("SELECT i.item_id,sum(i.quantity) FROM profile_inventory_slots i JOIN accounts a ON a.id=i.account_id WHERE a.username=%s GROUP BY i.item_id ORDER BY i.item_id",("m05test_b",)).fetchall()
                assert actual==[(5349,9),(5350,13)],actual
                revision=db.execute("SELECT s.revision FROM profile_inventory_state s JOIN accounts a ON a.id=s.account_id WHERE a.username=%s",("m05test_b",)).fetchone()
                assert revision==(4,),revision
            # Close and reopen a match. Only committed persisted counts may survive.
            m02.command(a,"leave")
            m02.wait(a,"s.snapshot.match===''",None)
            m02.command(b,"leave")
            m02.wait(b,"s.snapshot.match===''",None)
            m02.command(a,"create",team=1,value=1,message="CTF")
            m02.wait(b,"s.snapshot.rooms.length===1")
            room=m02.state(b)["snapshot"]["rooms"][0]["id"]
            m02.command(b,"join",room=room,team=2)
            m02.command(a,"ready",value=1)
            m02.command(b,"ready",value=1)
            m02.command(a,"start")
            m03.wait(b,"s.ctf && s.ctf.test_persisted && s.combat.m05test_b.backpack.some(x=>x.id===5349 && x.count===9) && s.combat.m05test_b.backpack.some(x=>x.id===5350 && x.count===13)")
            print("M05_INVENTORY_PERSISTED_WEB_PASS",flush=True)
        ca.close();cb.close();browser.close()
    assert not m02.errors,m02.errors
    print("M05_ACTIVE_WEB_E2E_PASS",flush=True)

if __name__=="__main__":
    try:
        main()
    finally:
        for proc in reversed(m02.PROCESSES):
            m02.stop(proc)
        for file in m02.FILES:
            file.close()
        for path in m02.LOGS.glob("m05-active-*.log"):
            data=path.read_text(errors="replace")
            print(f"--- {path.name}\n"+data[-4000:])
            if "SCRIPT ERROR" in data or "Parse Error" in data:
                m02.errors.append(path.name)
        if m02.errors:
            raise SystemExit(1)

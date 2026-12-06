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

def main():
    assert os.environ.get("M05_ACTIVE_TEST")=="1"
    os.environ["M05_PERSISTED_TEST"]="0"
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
        m04.cast(a,7)
        m03.wait(a,"s.combat.m05test_a.channel.id===5143 && s.wow_ui.cast_visible")
        m03.wait(b,"s.combat.m05test_b.hp<197")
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
        m02.command(a,"leave")
        m02.wait(a,"s.snapshot.match===''",None)
        ca.close();cb.close()
        # Same authenticated accounts, only real persisted starter spells.
        m02.stop(server)
        os.environ["M05_PERSISTED_TEST"]="1"
        server=m02.start("m05-active-persisted-server",[m02.GODOT,"--headless","--path",".","--script","res://tests/m05_active_server.gd"])
        m02.wait_log(server,"m05-active-persisted-server","M05_ACTIVE_TEST_SERVER_READY")
        ca,a,_=m02.page_for(browser)
        cb,b,_=m02.page_for(browser)
        m02.auth(a,"login","m05test_a",1)
        m02.auth(b,"login","m05test_b",5)
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        for page in (a,b):
            m03.wait(page,"s.ctf && s.ctf.test_persisted && !s.ctf.test_training && s.wow_ui.enabled_slots===3")
        m02.command(a,"action",value=7,expected="NOT_LEARNED")
        m04.cast(a,3)
        aura(a,"m05test_a",168)
        print("M05_PERSISTED_ONLY_WEB_PASS",flush=True)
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

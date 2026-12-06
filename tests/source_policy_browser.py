"""Real catalog, strict server, real two WASM clients. No synthetic combat fallback."""
import time
from pathlib import Path
from playwright.sync_api import sync_playwright
import m02_browser as m02
import m03_browser as m03

def main():
    m02.start_stack("source",fixture=False)
    m02.start("source-nginx",["nginx","-c",str(Path("deploy/nginx-smoke.conf").resolve()),"-g","daemon off;"])
    time.sleep(.5)
    with sync_playwright() as p:
        browser=p.chromium.launch(args=["--ignore-certificate-errors","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
        ca,a,_=m02.page_for(browser)
        m02.auth(a,"register","source_a",1)
        cb,b,_=m02.page_for(browser)
        m02.auth(b,"register","source_b",5)
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        m03.wait(a,"s.ctf && s.ctf.ruleset==='SOURCE_LOCKED' && s.wow_ui.player_visible && s.wow_ui.hp===187 && s.wow_ui.mana===456 && s.wow_ui.enabled_slots===0 && s.wow_ui.player_auras===0")
        m03.wait(b,"s.ctf && s.ctf.ruleset==='SOURCE_LOCKED' && s.wow_ui.player_visible && s.wow_ui.hp===197 && s.wow_ui.mana===426 && s.wow_ui.enabled_slots===0 && s.wow_ui.player_auras===0")
        entries=m02.state(a)["snapshot"]["source_spellbook"]
        assert len(entries)==9
        by_id={x["id"]:x for x in entries}
        assert by_id[122]["required_level"]==10 and by_id[122]["cost"]==13
        assert by_id[118]["required_level"]==8 and by_id[118]["duration_ms"]==20000
        assert by_id[2139]["required_level"]==24 and "cost" not in by_id[2139]
        assert all(not row["available"] for row in entries)
        a.bring_to_front()
        a.locator("canvas").focus()
        a.keyboard.press("p")
        m03.wait(a,"s.wow_ui.spellbook_visible && s.wow_ui.spellbook_rows===9")
        a.keyboard.press("Escape")
        m03.wait(a,"!s.wow_ui.spellbook_visible")
        print("M05_SOURCE_SPELLBOOK_WEB_PASS",flush=True)
        m02.command(a,"target",room="source_b")
        m03.wait(a,"s.target==='source_b'")
        for slot in (1,2,3,4):
            m02.command(a,"action",value=slot,expected="SOURCE_NOT_VERIFIED")
        m02.command(a,"action",value=9,expected="UNSUPPORTED_SPELL")
        m02.command(a,"consume",value=5349,expected="SOURCE_NOT_VERIFIED")
        m03.wait(a,"s.combat.source_a.gcd===0 && s.combat.source_a.cast===0 && s.combat.source_a.mana===456 && s.combat.source_b.hp===197")
        m03.wait(b,"s.combat.source_b.hp===197 && s.combat.source_a.mana===456")
        m02.command(a,"leave")
        m02.wait(a,"s.snapshot.match===''")
        ca.close(); cb.close(); browser.close()
    assert not m02.errors,m02.errors
    print("SOURCE_POLICY_WEB_E2E_PASS",flush=True)

if __name__=="__main__":
    try:
        main()
    finally:
        for proc in reversed(m02.PROCESSES):
            m02.stop(proc)
        for file in m02.FILES:
            file.close()
        for path in m02.LOGS.glob("*source*.log"):
            data=path.read_text(errors="replace")
            print(f"--- {path.name}\n"+data[-4000:])
            if "SCRIPT ERROR" in data or "Parse Error" in data:
                m02.errors.append(path.name)
        if m02.errors:
            raise SystemExit(1)

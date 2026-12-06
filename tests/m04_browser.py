"""Two actual WASM clients; play CTF using normal RPC input/commands, no state injection."""
import math
import time
from pathlib import Path
from playwright.sync_api import sync_playwright
import m02_browser as m02
import m03_browser as m03

def flag(page, team):
    return m03.arena(page)["ctf"]["flags"][team-1]

def flag_state(page,team,status):
    return m03.wait(page,"s.ctf.flags[arg[0]-1].state===arg[1]",[team,status],timeout=40000)

def move_z(page,z,finish_allowed=False):
    # Keep x=-4, a free corridor. Use finite ordinary input frames with ACK.
    page.bring_to_front()
    state=m03.settled(page)
    delta=z-state["authoritative"][1]
    if abs(delta)>0.12:
        m03.invoke(page,"yaw",0 if delta<0 else math.pi)
        m03.drive(page,0,-1,max(1,round(abs(delta)/(7*0.9144/30))))
    final=m03.settled(page)
    pos=final["authoritative"]
    if finish_allowed and final["ctf"]["phase"]=="FINISHED":
        assert final["ctf"]["winner"]==1 and final["ctf"]["score_a"]==3
        assert math.dist(pos,[-4,z])<=1.5001,(pos,z)
    else:
        assert abs(pos[0]+4)<0.4 and abs(pos[1]-z)<0.5,(pos,z)

def cast(page,slot,expected="OK"):
    m02.command(page,"action",value=slot,expected=expected)

def target(page,name):
    m02.command(page,"target",room=name)
    m03.wait(page,"s.target===arg",name)

def main():
    m02.start_stack("m04")
    m02.start("m04-nginx",["nginx","-c",str(Path("deploy/nginx-smoke.conf").resolve()),"-g","daemon off;"])
    time.sleep(.5)
    with sync_playwright() as p:
        browser=p.chromium.launch(args=["--ignore-certificate-errors","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
        ca,a,_=m02.page_for(browser)
        m02.auth(a,"register","ctf_a",1)
        cb,b,_=m02.page_for(browser)
        m02.auth(b,"register","ctf_b",5)
        m02.command(a,"create",team=1,value=1,message="CTF")
        m02.wait(b,"s.snapshot.rooms.length===1")
        room=m02.state(b)["snapshot"]["rooms"][0]["id"]
        m02.command(b,"join",room=room,team=2)
        m02.command(a,"ready",value=1)
        m02.command(b,"ready",value=1)
        m02.command(a,"start")
        m03.wait(a,"s.ctf && s.ctf.phase==='ACTIVE'")
        m03.wait(b,"s.ctf && s.ctf.phase==='ACTIVE'")
        m03.wait(a,"s.wow_ui.player_visible && s.wow_ui.minimap_visible && s.wow_ui.action_count===9 && s.wow_ui.layout_clear && s.wow_ui.hp===100 && s.wow_ui.mana===250")
        m02.command(a,"interact",expected="FLAG_NOT_IN_RANGE")
        move_z(a,-12)
        # Actual F key on the canvas for the initial pickup.
        a.locator("canvas").focus()
        a.keyboard.press("f")
        flag_state(a,2,"CARRIED")
        assert flag(a,2)["carrier"]=="ctf_a"
        flag_state(b,2,"CARRIED")
        b.bring_to_front()
        target(b,"ctf_a")
        m03.wait(b,"s.wow_ui.target_visible && s.wow_ui.layout_clear")
        cast(b,3,"UNSUPPORTED_SPELL")
        cast(b,4)
        m03.wait(a,"s.combat.ctf_a.hp===45 && s.wow_ui.hp===45")
        m03.wait(b,"s.wow_ui.cooldown4!=='' && s.wow_ui.mana<250")
        # Wait on server tick/GCD, not wall clock.
        m03.wait(b,"s.tick>=s.combat.ctf_b.gcd")
        cast(b,4,"COOLDOWN")
        # Stand at the future drop site before lethal cast; never race the 10s return timer.
        move_z(b,-12)
        # Observe actual rendered cast state on snapshots, even if it ended
        # before Playwright returned from the command acknowledgement.
        before_cast=m03.arena(b)["tick"]
        cast(b,2)
        m03.wait(b,"(s.cast_seen?.['133'] ?? -1)>arg",before_cast)
        m03.wait(a,"s.combat.ctf_a.hp===0")
        flag_state(b,2,"DROPPED")
        assert m03.arena(b)["combat"]["ctf_b"]["kills"]==1
        print("M04_CARRIER_KILL_PASS",flush=True)
        print("WOW_HUD_SNAPSHOT_PASS",flush=True)
        m02.command(b,"interact")
        flag_state(a,2,"AT_BASE")
        m03.wait(a,"s.combat.ctf_a.hp===100",timeout=30000)
        print("M04_RETURN_RESPAWN_PASS",flush=True)
        # Both flags stolen. Own flag requirement enforced until opponent disconnects.
        move_z(a,-12)
        m02.command(a,"interact")
        flag_state(a,2,"CARRIED")
        move_z(b,12)
        m02.command(b,"interact")
        flag_state(a,1,"CARRIED")
        move_z(a,12)
        assert m03.arena(a)["ctf"]["score_a"]==0
        m02.invoke(b,"disconnect")
        flag_state(a,1,"DROPPED")
        m02.invoke(b,"resume")
        m02.wait(b,"s.authenticated")
        m03.wait(b,"s.ctf && s.ctf.phase==='ACTIVE'")
        # Drop is not restored by reconnect.
        assert flag(b,1)["state"]=="DROPPED"
        m02.command(a,"interact")
        m03.wait(a,"s.ctf.score_a===1")
        flag_state(b,2,"RESPAWNING")
        print("M04_OWN_FLAG_DISCONNECT_CAPTURE_PASS",flush=True)
        for score in (2,3):
            flag_state(a,2,"AT_BASE")
            move_z(a,-12)
            m02.command(a,"interact")
            flag_state(b,2,"CARRIED")
            move_z(a,12,finish_allowed=(score==3))
            m03.wait(a,"s.ctf.score_a===arg",score)
            m03.wait(b,"s.ctf.score_a===arg",score)
        s=m03.wait(a,"s.ctf.phase==='FINISHED'")
        assert s["ctf"]["winner"]==1 and s["ctf"]["score_a"]==3 and s["ctf"]["score_h"]==0
        m03.wait(b,"s.ctf.phase==='FINISHED' && s.ctf.winner===1")
        m03.wait(a,"s.result_visible && s.result_text.startsWith(\'VICTORY\')")
        m03.wait(b,"s.result_visible && s.result_text.startsWith(\'DEFEAT\')")
        cast(a,4,"MATCH_FINISHED")
        print("M04_THREE_CAPTURES_RESULT_PASS",flush=True)
        m02.wait(a,"s.snapshot.match==='' && s.snapshot.rooms.length===0")
        m02.wait(b,"s.snapshot.match==='' && s.snapshot.rooms.length===0")
        print("M04_AUTO_RETURN_LOBBY_PASS",flush=True)
        ca.close();cb.close();browser.close()
    assert not m02.errors,m02.errors
    print("M04_WEB_E2E_PASS",flush=True)

if __name__=="__main__":
    try:
        main()
    finally:
        for proc in reversed(m02.PROCESSES):
            m02.stop(proc)
        for file in m02.FILES:
            file.close()
        for path in m02.LOGS.glob("*m04*.log"):
            data=path.read_text(errors="replace")
            print(f"--- {path.name}\n"+data[-4000:])
            if "SCRIPT ERROR" in data or "Parse Error" in data:
                m02.errors.append(path.name)
        if m02.errors:
            raise SystemExit(1)

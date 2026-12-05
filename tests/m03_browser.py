"""Real WASM multiplayer, TCP delay relay, authoritative snapshots and input tests."""
import asyncio
import json
import math
import threading
import time
from pathlib import Path
from playwright.sync_api import sync_playwright
import m02_browser as m02

class Relay:
    """Bounded bidirectional stream relay. Delay each read chunk, preserve ordering."""
    def __init__(self):
        self.delay = 0.0
        self.loop = asyncio.new_event_loop()
        self.ready = threading.Event()
        self.thread = threading.Thread(target=self.run, daemon=True)

    async def pipe(self, reader, writer):
        queue = asyncio.Queue(maxsize=128)
        async def receive():
            while True:
                data = await reader.read(32768)
                await queue.put((self.loop.time() + self.delay, data))
                if not data:
                    return
        async def transmit():
            while True:
                release, data = await queue.get()
                if not data:
                    return
                await asyncio.sleep(max(0, release - self.loop.time()))
                writer.write(data)
                await writer.drain()
        tasks = [asyncio.create_task(receive()), asyncio.create_task(transmit())]
        try:
            await asyncio.gather(*tasks)
        finally:
            for task in tasks:
                task.cancel()

    async def connection(self, reader, writer):
        remote_writer = None
        tasks = []
        try:
            remote_reader, remote_writer = await asyncio.open_connection("127.0.0.1", 9081)
            tasks = [asyncio.create_task(self.pipe(reader, remote_writer)),
                     asyncio.create_task(self.pipe(remote_reader, writer))]
            await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        except (ConnectionError, OSError):
            pass
        finally:
            for task in tasks:
                task.cancel()
            writer.close()
            if remote_writer:
                remote_writer.close()

    def run(self):
        asyncio.set_event_loop(self.loop)
        server = self.loop.run_until_complete(asyncio.start_server(self.connection, "127.0.0.1", 9083))
        self.ready.set()
        self.loop.run_forever()
        server.close()
        self.loop.run_until_complete(server.wait_closed())
        pending = asyncio.all_tasks(self.loop)
        for task in pending:
            task.cancel()
        self.loop.run_until_complete(asyncio.gather(*pending, return_exceptions=True))
        self.loop.close()

    def start(self):
        self.thread.start()
        assert self.ready.wait(10)

    def close(self):
        self.loop.call_soon_threadsafe(self.loop.stop)
        self.thread.join(timeout=5)

def arena(page):
    return json.loads(page.evaluate("window.m03State"))

def wait(page, expression, arg=None, timeout=20000):
    try:
        page.wait_for_function("(arg) => {const s=JSON.parse(window.m03State || '{}');return ("+expression+");}", arg=arg, timeout=timeout)
    except Exception:
        print("M03_WAIT_DIAGNOSTIC",expression,arg,arena(page),flush=True)
        raise
    return arena(page)

def invoke(page, *args):
    page.evaluate("args => window.m03Command(...args)", list(args))

def settled(page):
    page.wait_for_timeout(700)
    return wait(page,"s.pending <= 24 && Math.hypot(s.predicted[0]-s.authoritative[0],s.predicted[1]-s.authoritative[1])<0.12")

def drive(page, x, z, frames):
    before=arena(page)["seq"]
    invoke(page,"drive",x,z,frames)
    return wait(page,"s.drive_remaining===0 && s.drive_end_seq>arg && s.ack>=s.drive_end_seq",before,timeout=30000)

def click_actor(page, actor):
    s=arena(page)
    target=s["actors"][actor]
    assert not target["behind"],target
    box=page.locator("canvas").bounding_box()
    x,y=target["screen"]
    w,h=s["viewport"]
    assert 0<x<w and 0<y<h,(x,y,w,h)
    page.mouse.click(box["x"]+x*box["width"]/w,box["y"]+y*box["height"]/h)

def main():
    adapter,server=m02.start_stack("m03")
    relay=Relay()
    relay.start()
    try:
        config=Path("artifacts/m03-nginx.conf").resolve()
        config.write_text(Path("deploy/nginx-smoke.conf").read_text().replace("127.0.0.1:9081","127.0.0.1:9083"))
        m02.start("m03-nginx",["nginx","-c",str(config),"-g","daemon off;"])
        time.sleep(.5)
        with sync_playwright() as p:
            browser=p.chromium.launch(args=["--ignore-certificate-errors","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
            ca,a,_=m02.page_for(browser)
            m02.auth(a,"register","arena_a",1)
            cb,b,_=m02.page_for(browser)
            m02.auth(b,"register","arena_b",5)
            m02.command(a,"create",team=1,value=1)
            m02.wait(b,"s.snapshot.rooms.length===1")
            room=m02.state(b)["snapshot"]["rooms"][0]["id"]
            m02.command(b,"join",room=room,team=2)
            m02.command(a,"start",expected="NOT_READY")
            m02.command(a,"ready",value=1)
            m02.command(b,"ready",value=1)
            m02.command(b,"start",expected="NOT_ROOM_OWNER")
            m02.command(a,"start")
            s=wait(a,"s.actors && Object.keys(s.actors).length===2")
            match=s["match"]
            wait(b,"s.match===arg && Object.keys(s.actors).length===2",match)
            print("M03_TWO_BROWSERS_ARENA_PASS",flush=True)
            # Actual WASD input via Chromium, not the test bridge.
            a.bring_to_front()
            a.locator("canvas").focus()
            start=arena(a)["authoritative"]
            a.keyboard.down("d")
            wait(a,"s.axis[0]===1")
            wait(a,"s.authoritative[0]>arg+1.0",start[0])
            a.keyboard.up("d")
            stop=settled(a)["authoritative"]
            assert stop[0]>start[0]+1.0
            wait(b,"Math.abs(s.actors.arena_a.position[0]-arg)<0.35",stop[0])
            # Turn with actual RMB and mouse movement; Escape must release and stop.
            box=a.locator("canvas").bounding_box()
            a.mouse.move(box["x"]+box["width"]*.7,box["y"]+box["height"]*.45)
            old_yaw=arena(a)["yaw"]
            a.mouse.down(button="right")
            a.mouse.move(box["x"]+box["width"]*.7+60,box["y"]+box["height"]*.45,steps=4)
            wait(a,"Math.abs(s.yaw-arg)>0.05",old_yaw)
            a.mouse.up(button="right")
            a.keyboard.press("Escape")
            invoke(a,"yaw",0)
            a.keyboard.press("Tab")
            wait(a,"s.target==='arena_b'")
            a.keyboard.press("1")
            wait(a,"s.slot===1")
            m02.wait(a,"s.status==='ACTION_NOT_IMPLEMENTED'")
            invoke(a,"target","arena_a")
            m02.wait(a,"s.status==='INVALID_TARGET'")
            invoke(a,"target","")
            wait(a,"s.target===''")
            # Move remote actor laterally to ensure it is not occluded by self.
            b.bring_to_front()
            drive(b,1,0,10)
            settled(b)
            a.bring_to_front()
            a.locator("canvas").focus()
            wait(a,"s.actors.arena_b.position[0]<-5.5 && !s.looking")
            a.wait_for_timeout(300)
            click_actor(a,"arena_b")
            wait(a,"s.target==='arena_b'")
            assert arena(a)["last_pick"]=="arena_b"
            print("M03_WASD_RMB_TAB_CLICK_ACTION_PASS",flush=True)
            # At x=0 approach center wall. Use controlled input for repeatable motor test.
            invoke(a,"yaw",0)
            x=settled(a)["authoritative"][0]
            if abs(x)>0.1:
                drive(a,1 if x<0 else -1,0,max(1,round(abs(x)/(7*0.9144/30))))
            wall_start=settled(a)["authoritative"]
            assert abs(wall_start[0])<0.4,wall_start
            wall=drive(a,0,-1,60)["authoritative"]
            assert 1.399<wall[1]<1.614,wall
            invoke(a,"stop")
            settled(a)
            print("M03_SERVER_WALL_PASS",flush=True)
            # Invalid vector through actual RPC cannot move server-authoritative entity.
            pos=arena(a)["authoritative"]
            for _ in range(4):
                invoke(a,"bad_frame")
                a.wait_for_timeout(40)
            a.wait_for_timeout(400)
            assert math.dist(arena(a)["authoritative"],pos)<0.02
            print("M03_INVALID_FRAME_PASS",flush=True)
            # Focus loss clears both movement and mouse capture; no held-key resume.
            a.keyboard.down("s")
            wait(a,"s.axis[1]===1")
            invoke(a,"blur")
            wait(a,"s.axis[1]===0")
            a.keyboard.up("s")
            pos=settled(a)["authoritative"]
            a.wait_for_timeout(500)
            assert math.dist(arena(a)["authoritative"],pos)<0.02
            print("M03_FOCUS_STOP_PASS",flush=True)
            a.bring_to_front()
            a.locator("canvas").focus()
            a.keyboard.press("Enter")
            wait(a,"s.wow_ui.chat_focus")
            old_slot=arena(a)["slot"]
            pos=settled(a)["authoritative"]
            a.keyboard.type("wasd123 ui",delay=40)
            wait(a,"s.wow_ui.chat_focus && s.axis[0]===0 && s.axis[1]===0 && s.slot===arg",old_slot)
            a.keyboard.press("Enter")
            wait(a,"!s.wow_ui.chat_focus")
            m02.wait(b,"s.snapshot.chat.general.some(x=>x.text===\'wasd123 ui\')")
            wait(b,"s.wow_ui.chat_text.includes(\'wasd123 ui\')")
            assert math.dist(settled(a)["authoritative"],pos)<0.02
            print("WOW_CHAT_FOCUS_PASS",flush=True)
            # Real delayed TCP relay, 75 ms per direction, no invented RTT claim.
            relay.delay=.075
            a.wait_for_timeout(400)
            start=arena(a)["authoritative"]
            before=arena(a)["seq"]
            invoke(a,"drive",0,1,45)
            moving=wait(a,"s.pending>=3 && s.predicted[1]>s.authoritative[1]+0.15")
            assert moving["pending"]<=24
            wait(a,"s.drive_remaining===0 && s.drive_end_seq>arg && s.ack>=s.drive_end_seq",before,timeout=30000)
            end=settled(a)
            assert end["authoritative"][1]>start[1]+1
            assert math.dist(end["predicted"],end["authoritative"])<0.12
            wait(b,"Math.hypot(s.actors.arena_a.position[0]-arg[0],s.actors.arena_a.position[1]-arg[1])<0.4",end["authoritative"])
            print("M03_LATENCY_PASS one_way_ms=75 pending=",moving["pending"]," correction_count=",end["corrections"]," max_error_m=",round(end["max_error"],4),flush=True)
            relay.delay=0.0
            saved=settled(b)["authoritative"]
            m02.invoke(b,"disconnect")
            m02.wait(a,"s.snapshot.rooms[0].members.some(x=>x.name==='arena_b'&&!x.online)")
            m02.invoke(b,"resume")
            m02.wait(b,"s.authenticated && s.snapshot.match===arg",match)
            resumed=wait(b,"s.match===arg && s.ack>0",match)
            assert math.dist(saved,resumed["authoritative"])<0.05
            print("M03_RECONNECT_PASS",flush=True)
            # Explicit leave removes entity and returns to lobby; room stays locked until empty.
            m02.command(b,"leave")
            wait(a,"!s.actors.arena_b")
            m02.wait(b,"s.snapshot.match===''")
            m02.command(a,"leave")
            m02.wait(a,"s.snapshot.rooms.length===0 && s.snapshot.match===''")
            print("M03_RETURN_LOBBY_PASS",flush=True)
            ca.close();cb.close();browser.close()
        assert not m02.errors,m02.errors
        print("M03_WEB_E2E_PASS",flush=True)
    finally:
        relay.close()

if __name__=="__main__":
    try:
        main()
    finally:
        for proc in reversed(m02.PROCESSES):
            m02.stop(proc)
        for file in m02.FILES:
            file.close()
        for path in m02.LOGS.glob("*m03*.log"):
            data=path.read_text(errors="replace")
            print(f"--- {path.name}\n"+data[-4000:])
            if "SCRIPT ERROR" in data or "Parse Error" in data:
                m02.errors.append(path.name)
        if m02.errors:
            raise SystemExit(1)

"""Real exported Godot WASM, TLS/WSS, independent browser clients and PostgreSQL."""
import json
import os
from pathlib import Path
import subprocess
import ssl
import sys
import time
from urllib.request import urlopen, Request
from urllib.error import HTTPError
import psycopg
from playwright.sync_api import sync_playwright

ROOT=Path.cwd()
LOGS=ROOT/"artifacts"
LOGS.mkdir(exist_ok=True)
GODOT=os.environ.get("GODOT",str(ROOT/".tools/godot"))
URL="https://127.0.0.1:8443/?m02test=1"
PASSWORD="CI-test-password-123"
PROCESSES=[]
FILES=[]
errors=[]

def start(name,args):
    output=(LOGS/f"{name}.log").open("wb")
    FILES.append(output)
    proc=subprocess.Popen(args,stdout=output,stderr=subprocess.STDOUT,env=os.environ.copy())
    PROCESSES.append(proc)
    return proc

def stop(proc):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()

def wait_log(proc,name,marker):
    deadline=time.monotonic()+45
    while time.monotonic()<deadline:
        if proc.poll() is not None:
            raise RuntimeError(f"{name} exited {proc.returncode}")
        if marker in (LOGS/f"{name}.log").read_text(errors="replace"):
            return
        time.sleep(.2)
    raise RuntimeError(f"{name}: missing {marker}")

def start_stack(suffix,fixture=True):
    adapter=start("m02-adapter-"+suffix,[sys.executable,"-u","server/persistence/adapter.py"])
    wait_log(adapter,"m02-adapter-"+suffix,"M02_ADAPTER_READY")
    deadline=time.monotonic()+20
    while True:
        try:
            with urlopen("http://127.0.0.1:9082/health",timeout=2) as response:
                assert response.status==200
            break
        except OSError:
            if time.monotonic()>deadline:
                raise
            time.sleep(.2)
    server=start("m02-server-"+suffix,[GODOT,"--headless","--path",".","--","--lobby-server"]+(["--dev-fixture"] if fixture else []))
    wait_log(server,"m02-server-"+suffix,"M02_SERVER_READY")
    return adapter,server

def state(page):
    return json.loads(page.evaluate("window.m02State"))

def wait(page,expression,arg=None):
    page.wait_for_function("(arg) => { const s=JSON.parse(window.m02State || '{}'); return ("+expression+"); }",
                           arg=arg,timeout=20000)
    return state(page)

def invoke(page,*args):
    page.evaluate("args => window.m02Command(...args)",list(args))

def page_for(browser):
    context=browser.new_context(ignore_https_errors=True,viewport={"width":1200,"height":675})
    page=context.new_page()
    page.on("pageerror",lambda error:errors.append(str(error)))
    page.on("console",lambda msg:errors.append(msg.text) if "SCRIPT ERROR" in msg.text or "M02_SERVER_ERROR" in msg.text else None)
    sockets=[]
    page.on("websocket",lambda ws:sockets.append(ws.url))
    response=page.goto(URL,wait_until="load",timeout=60000)
    assert response and response.ok
    assert page.evaluate("window.isSecureContext")
    assert not page.evaluate("window.crossOriginIsolated")
    try:
        page.wait_for_function("typeof window.m02Command === 'function'",timeout=60000)
    except Exception:
        print("BROWSER_BRIDGE_DIAGNOSTIC",page.url,errors,flush=True)
        raise
    return context,page,sockets

def ui_register(page,name):
    # Drive actual Godot controls via mouse/keyboard, not the intent bridge.
    page.bring_to_front()
    page.wait_for_function("window.m02UI && JSON.parse(window.m02UI).register[1] > 0",timeout=20000)
    layout=json.loads(page.evaluate("window.m02UI"))
    canvas=page.locator("canvas")
    canvas.wait_for(state="visible",timeout=20000)
    box=canvas.bounding_box()
    assert box
    def click(field):
        x,y=layout[field]
        w,h=layout["viewport"]
        page.mouse.click(box["x"]+x*box["width"]/w,box["y"]+y*box["height"]/h)
    click("username")
    page.wait_for_timeout(150)
    page.keyboard.type(name,delay=35)
    click("password")
    page.wait_for_timeout(150)
    page.keyboard.type(PASSWORD,delay=35)
    page.wait_for_timeout(150)
    click("register")
    try:
        wait(page,"s.authenticated && s.status==='OK'")
    except Exception:
        current=state(page)
        print("M02_UI_DIAGNOSTIC",current["status"],current["authenticated"],layout,flush=True)
        raise
    print("M02_UI_REGISTER_PASS",flush=True)

def auth(page,mode,name,race,expected="OK",password=PASSWORD):
    invoke(page,mode,name,password,race)
    wait(page,"s.status===arg",expected)
    if expected=="OK":
        assert state(page)["authenticated"]

def command(page,op,room="",team=0,value=0,message="",expected="OK"):
    seq=state(page)["result_seq"]+1
    invoke(page,"send",op,room,team,value,message)
    try:
        wait(page,"s.result_seq===arg[0] && s.status===arg[1]",[seq,expected])
    except Exception:
        print("COMMAND_DIAGNOSTIC",op,expected,state(page),flush=True)
        raise

def main():
    adapter,server=start_stack("a")
    try:
        urlopen(Request("http://127.0.0.1:9082/auth",data=b"{}"),timeout=3)
        raise AssertionError("Private adapter allowed unauthenticated HTTP")
    except HTTPError as exc:
        assert exc.code==403
    proxy=start("m02-nginx",["nginx","-c",str(ROOT/"deploy/nginx-smoke.conf"),"-g","daemon off;"])
    time.sleep(.5)
    try:
        urlopen(Request("https://127.0.0.1:8443/lobby", headers={"Origin":"https://wrong.example"}), context=ssl._create_unverified_context(), timeout=3)
        raise AssertionError("Untrusted origin accepted")
    except HTTPError as exc:
        assert exc.code==403
    print("M02_ORIGIN_GATE_PASS",flush=True)
    with sync_playwright() as p:
        browser=p.chromium.launch(args=["--ignore-certificate-errors","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
        ca,a,sa=page_for(browser)
        ui_register(a,"alice")
        cb,b,sb=page_for(browser)
        auth(b,"register","bob",5)
        alice_id=state(a)["snapshot"]["profile"]["id"]
        assert state(a)["snapshot"]["profile"]["class_id"]==8
        assert state(a)["snapshot"]["profile"]["known_ids"]==[133,168,20597,20598,20599,20864,58985,59752]
        assert state(b)["snapshot"]["profile"]["known_ids"]==[133,168,5227,7744,20577,20579]
        assert "wss://127.0.0.1:8443/lobby" in sa and "wss://127.0.0.1:8443/lobby" in sb
        command(a,"create",team=1,value=1)
        wait(b,"s.snapshot.rooms.length===1")
        room=state(b)["snapshot"]["rooms"][0]["id"]
        command(b,"join",room="bogus",team=2,expected="ROOM_NOT_FOUND")
        command(b,"join",room=room,team=1,expected="INVALID_TEAM")
        command(b,"join",room=room,team=2)
        wait(a,"s.snapshot.rooms[0].horde===1")
        command(a,"ready",value=1)
        command(b,"ready",value=1)
        wait(a,"s.snapshot.rooms[0].ready===true")
        wait(b,"s.snapshot.rooms[0].ready===true")
        print("M02_TWO_BROWSERS_ROOM_PASS",flush=True)
        command(a,"chat",room="general",message="hello lobby")
        wait(b,"s.snapshot.chat.general.some(x=>x.text==='hello lobby')")
        command(a,"chat",room="lfg",message="group")
        wait(b,"s.snapshot.chat.lfg.some(x=>x.text==='group')")
        command(a,"chat",room="general",message="third")
        command(a,"chat",room="general",message="flood",expected="CHAT_RATE_LIMIT")
        command(a,"chat",room="news",message="blocked",expected="CHANNEL_READ_ONLY")
        print("M02_CHAT_GATES_PASS",flush=True)
        cc,c,_=page_for(browser)
        invoke(c,"bad_version","alice",PASSWORD)
        wait(c,"s.status==='VERSION_MISMATCH'")
        assert not state(c)["authenticated"]
        auth(c,"login","alice",1,"INVALID_CREDENTIALS",password="wrong-password-123")
        auth(c,"login","alice",1,"ACCOUNT_CONNECTED")
        auth(c,"register","charlie",1)
        command(c,"join",room=room,team=1,expected="TEAM_FULL")
        print("M02_AUTH_VERSION_CAPACITY_PASS",flush=True)
        invoke(b,"disconnect")
        wait(a,"s.snapshot.rooms[0].members.some(x=>x.name==='bob' && !x.online)")
        invoke(b,"resume")
        wait(b,"s.authenticated && s.snapshot.room===arg",room)
        wait(a,"s.snapshot.rooms[0].members.some(x=>x.name==='bob' && x.online)")
        assert not state(b)["snapshot"]["ready"]
        print("M02_RECONNECT_PASS",flush=True)
        command(b,"leave")
        wait(a,"s.snapshot.rooms[0].horde===0")
        ca.close(); cb.close(); cc.close()
        stop(server); stop(adapter)
        adapter,server=start_stack("b")
        cd,d,_=page_for(browser)
        auth(d,"login","alice",1)
        persisted=state(d)["snapshot"]["profile"]
        assert persisted["id"]==alice_id and persisted["race_id"]==1 and persisted["level"]==10
        assert persisted["rating"]==0 and persisted["honor"]==0 and persisted["gold"]==0
        assert persisted["known_ids"]==[133,168,20597,20598,20599,20864,58985,59752]
        assert state(d)["snapshot"]["rooms"]==[]
        with psycopg.connect(os.environ["DATABASE_URL"]) as db:
            record=db.execute("SELECT password_hash,password_salt FROM accounts WHERE username='alice'").fetchone()
            assert len(record[0])==32 and len(record[1])==16 and PASSWORD.encode() not in bytes(record[0])
            assert db.execute("SELECT count(*) FROM profiles").fetchone()[0]==3
            assert db.execute("SELECT count(*) FROM profile_spells").fetchone()[0]==22
            assert db.execute("SELECT count(*) FROM profile_spells WHERE provenance=\'STARTING_SKILL\' AND source_commit=\'b21c94991a28d3fde14f2e73b993fa74492063b7\'").fetchone()[0]==22
        print("M05_PERSISTED_STARTER_RESTART_PASS",flush=True)
        print("M02_POSTGRES_RESTART_PASS",flush=True)
        cd.close()
        browser.close()
    assert not errors,errors
    print("M02_WEB_E2E_PASS",flush=True)

if __name__=="__main__":
    try:
        main()
    finally:
        for proc in reversed(PROCESSES):
            stop(proc)
        for file in FILES:
            file.close()
        for path in LOGS.glob("m02-*.log"):
            data=path.read_text(errors="replace")
            print(f"--- {path.name}\n"+data[-4000:])
            if "SCRIPT ERROR" in data or "Parse Error" in data or "M02_SERVER_ERROR" in data:
                errors.append(path.name)
        if errors:
            raise SystemExit(1)

"""Private M02 persistence boundary. No gameplay authority or public HTTP exposure."""
import hashlib
import hmac
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import re
import secrets
import time
import uuid
import psycopg
from psycopg.rows import dict_row
try:
    from . import learned, city_training, inventory
except ImportError:
    import learned
    import city_training
    import inventory

NAME = re.compile(r"[a-z0-9_]{3,24}\Z")
MAX_BODY = 2048
DUMMY_SALT = bytes(16)
ATTEMPTS = {}
ATTEMPT_LIMIT = 4096

def password_hash(password, salt):
    return hashlib.scrypt(password.encode("utf-8"), salt=salt, n=32768, r=8, p=1,
                          maxmem=64*1024*1024, dklen=32)

def connect():
    return psycopg.connect(os.environ["DATABASE_URL"], connect_timeout=4, row_factory=dict_row,
                           options="-c statement_timeout=4000 -c lock_timeout=2000")

def migrate():
    with connect() as db:
        db.execute(Path(__file__).with_name("schema.sql").read_text(encoding="utf-8"))
        # Backfill only verified default skills for existing profiles.
        for row in db.execute("SELECT account_id,race_id FROM profiles").fetchall():
            learned.seed(db,row["account_id"],row["race_id"])

def allowed(username):
    now = time.monotonic()
    for key in list(ATTEMPTS):
        if now - ATTEMPTS[key][0] >= 60:
            del ATTEMPTS[key]
    if username not in ATTEMPTS and len(ATTEMPTS) >= ATTEMPT_LIMIT:
        return False
    stamp, count = ATTEMPTS.get(username, (now, 0))
    if count >= 8:
        return False
    ATTEMPTS[username] = (stamp, count+1)
    return True

def auth(payload):
    if not isinstance(payload, dict) or set(payload) != {"mode","username","password","race"}:
        return {"code":"INVALID_AUTH"}
    mode, name, password, race = (payload[k] for k in ("mode","username","password","race"))
    if (mode not in ("register","login") or not isinstance(name,str) or not NAME.fullmatch(name)
            or not isinstance(password,str) or not 10 <= len(password.encode("utf-8")) <= 128
            or any(ord(c)<32 for c in password) or type(race) is not int or race not in (1,5)):
        return {"code":"INVALID_AUTH"}
    if not allowed(name):
        return {"code":"AUTH_RATE_LIMIT"}
    with connect() as db:
        if mode == "register":
            salt = secrets.token_bytes(16)
            digest = password_hash(password,salt)
            account_id = uuid.uuid4()
            result = db.execute(
                "INSERT INTO accounts(id,username,password_hash,password_salt) VALUES (%s,%s,%s,%s) "
                "ON CONFLICT(username) DO NOTHING RETURNING id",
                (account_id,name,digest,salt)).fetchone()
            if result is None:
                return {"code":"INVALID_CREDENTIALS"}
            db.execute("INSERT INTO profiles(account_id,race_id) VALUES (%s,%s)", (account_id,race))
            learned.seed(db,account_id,race)
        else:
            row = db.execute("SELECT id,password_hash,password_salt FROM accounts WHERE username=%s",(name,)).fetchone()
            digest = password_hash(password, bytes(row["password_salt"]) if row else DUMMY_SALT)
            if not row or not hmac.compare_digest(digest, bytes(row["password_hash"])):
                return {"code":"INVALID_CREDENTIALS"}
            account_id = row["id"]
        profile = db.execute(
            "SELECT p.account_id::text AS id,a.username,p.race_id,p.class_id,p.level,p.rating,p.honor,p.gold,p.copper,p.revision "
            "FROM profiles p JOIN accounts a ON a.id=p.account_id WHERE p.account_id=%s",(account_id,)).fetchone()
        if not profile:
            raise RuntimeError("Missing profile invariant")
        profile["known_ids"]=learned.load(db,account_id,profile["race_id"])
        profile["trainer"]=city_training.view(profile,profile["known_ids"])
    return {"code":"OK","profile":profile}

def train(payload):
    if not isinstance(payload,dict) or set(payload)!={"account_id","npc_id","spell_id","revision"}:
        return {"code":"INVALID_TRAINING"}
    try:
        account=uuid.UUID(payload["account_id"])
    except (ValueError,TypeError,AttributeError):
        return {"code":"INVALID_TRAINING"}
    with connect() as db:
        return city_training.purchase(db,account,payload["npc_id"],payload["spell_id"],payload["revision"])

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    def log_message(self,*_args):
        pass
    def setup(self):
        super().setup()
        self.connection.settimeout(5)
    def reply(self,status,payload):
        data=json.dumps(payload,separators=(",",":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Content-Length",str(len(data)))
        self.send_header("Cache-Control","no-store")
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        if self.path != "/health":
            self.reply(404,{"code":"NOT_FOUND"})
            return
        try:
            with connect() as db:
                db.execute("SELECT 1")
            self.reply(200,{"code":"OK"})
        except psycopg.Error:
            self.reply(503,{"code":"UNAVAILABLE"})
    def do_POST(self):
        if self.path not in ("/auth","/train","/inventory"):
            self.reply(404,{"code":"NOT_FOUND"})
            return
        token=self.headers.get("X-Adapter-Token","")
        if not hmac.compare_digest(token.encode("utf-8"),os.environ["LOBBY_ADAPTER_TOKEN"].encode("utf-8")):
            self.reply(403,{"code":"FORBIDDEN"})
            return
        try:
            size=int(self.headers.get("Content-Length","0"))
            if not 0<size<=MAX_BODY:
                self.reply(400,{"code":"INVALID_AUTH"})
                return
            payload=json.loads(self.rfile.read(size))
            if self.path=="/inventory":
                with connect() as db:
                    response=inventory.dispatch(db,payload)
            else:
                response=auth(payload) if self.path=="/auth" else train(payload)
            self.reply(200,response)
        except (ValueError,UnicodeError):
            self.reply(400,{"code":"INVALID_AUTH"})
        except (psycopg.Error,RuntimeError):
            # Never log request, password, token, DSN or raw SQL errors.
            self.reply(503,{"code":"PERSISTENCE_UNAVAILABLE"})

def main():
    if len(os.environ.get("LOBBY_ADAPTER_TOKEN",""))<32:
        raise SystemExit("LOBBY_ADAPTER_TOKEN must contain at least 32 characters")
    migrate()
    host=os.environ.get("ADAPTER_BIND","127.0.0.1")
    port=int(os.environ.get("ADAPTER_PORT","9082"))
    print("M02_ADAPTER_READY",flush=True)
    HTTPServer((host,port),Handler).serve_forever()

if __name__=="__main__":
    main()

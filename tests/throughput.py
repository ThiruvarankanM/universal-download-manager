"""Run repeatable single, dual and adaptive HTTP/1.1 measurements."""
import hashlib, http.server, json, pathlib, random, re, subprocess, sys, tempfile, threading, time
engine = pathlib.Path(sys.argv[1]).resolve()
count = int(sys.argv[2]) if len(sys.argv)>2 else 5
mib = int(sys.argv[3]) if len(sys.argv)>3 else 100
unit = bytes(range(256))*4096
size = len(unit)*mib
sha = hashlib.sha256()
for _ in range(mib): sha.update(unit)
lock=threading.Lock()
class Server(http.server.BaseHTTPRequestHandler):
    protocol_version="HTTP/1.1"
    def log_message(self,*args): pass
    def do_GET(self):
        global next_send
        span=self.headers.get("Range")
        a,b=0,size
        if span:
            a,last=map(int,re.findall(r"\d+",span))
            b=min(size,last+1)
        requests.append((a,b))
        self.send_response(206 if span else 200)
        if span:self.send_header("Content-Range",f"bytes {a}-{b-1}/{size}")
        self.send_header("ETag",'"fixed"')
        self.send_header("Content-Length",str(b-a))
        self.end_headers()
        for _ in range(a,b,len(unit)):
            if self.path=="/request":time.sleep(.075)
            if self.path=="/origin":
                with lock:
                    next_send=max(next_send,time.monotonic())+.075
                    at=next_send
                time.sleep(max(0,at-time.monotonic()))
            self.wfile.write(unit)
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Server)
threading.Thread(target=server.serve_forever,daemon=True).start()
fast_only = "--fast-only" in sys.argv[4:]
modes = ("fast",) if fast_only else ("fast","request","origin")
ceilings = (1,4) if fast_only else (1,2,4)
order=[(mode,n) for _ in range(count) for mode in modes for n in ceilings]
random.Random(13).shuffle(order)
for mode,n in order:
    with tempfile.TemporaryDirectory() as folder:
        requests=[]
        next_send=0
        path=pathlib.Path(folder)/"data"
        proc=subprocess.Popen([engine,"serve",folder],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
        def send(**msg):
            proc.stdin.write(json.dumps(msg)+"\n")
            proc.stdin.flush()
        def snapshot():
            s=json.loads(proc.stdout.readline())
            assert "error" not in s,s
            return s
        try:
            policy=snapshot()["policy"]
            send(op="policy",policy=dict(policy,streams=n))
            assert snapshot()["policy"]["streams"]==n
            started=time.monotonic()
            send(op="add",url=f"http://127.0.0.1:{server.server_port}/{mode}",path=str(path),hash=sha.hexdigest())
            while True:
                job=snapshot()["jobs"][0]
                if job["state"] in ("failed","complete"):break
            took=time.monotonic()-started
            with path.open("rb") as f:ok=hashlib.file_digest(f,"sha256").hexdigest()==sha.hexdigest()
            print(json.dumps(dict(mode=mode,streams=n,mib=mib,seconds=round(took,3),verify=round(time.monotonic()-started-took,3),protocol=job["protocol"],requests=len(requests),extra=sum(b-a for a,b in requests)-size,ok=ok)),flush=True)
            assert ok
        finally:
            send(op="quit")
            proc.communicate(timeout=15)
server.shutdown()

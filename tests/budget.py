import http.server, json, subprocess, tempfile, threading, time, sys
from pathlib import Path

block = b"a"*65536
class Server(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", str(len(block)*2048))
        self.end_headers()
        try:
            for _ in range(2048):
                self.wfile.write(block)
        except OSError:
            pass

server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Server)
threading.Thread(target=server.serve_forever,daemon=True).start()
with tempfile.TemporaryDirectory() as folder:
    proc=subprocess.Popen([sys.argv[1],"serve",folder],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    def read():
        snap=json.loads(proc.stdout.readline())
        assert "error" not in snap,snap
        return snap
    def send(**cmd):
        proc.stdin.write(json.dumps(cmd)+"\n")
        proc.stdin.flush()
    cap=5_000_000
    policy=read()['policy']
    policy.update(limit=cap,slots=5)
    send(op="policy",policy=policy)
    for i in range(5):
        send(op="add",url=f"http://127.0.0.1:{server.server_port}/{i}",path=str(Path(folder)/str(i)))
    start=time.monotonic()
    before=None
    while True:
        jobs=read()["jobs"]
        if len(jobs)!=5 or min(j["done"] for j in jobs)<500000: continue
        now=time.monotonic()
        if before is None:
            before=[j['done'] for j in jobs]
            start=now
        if now-start>=60:break
    delta=[j['done']-prev for j,prev in zip(jobs,before)]
    send(op="quit")
    proc.communicate(timeout=10)
    rate=sum(delta)/(now-start)
    print("Bytes per file",delta,"aggregate B/s",round(rate),"elapsed",now-start)
    assert min(delta)>0 and abs(rate-cap)<.05*cap
server.shutdown()

"""Exercise the special crash-tests binary. Never ship this binary."""
import hashlib, http.server, os, pathlib, re, subprocess, sys, tempfile, threading

binary = pathlib.Path(sys.argv[1]).resolve()
block = 1024**2
payload = bytes(range(256)) * 12289
digest = hashlib.sha256(payload).hexdigest()
requests = []
class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args): pass
    def do_GET(self):
        start, last = map(int, re.findall(r"\d+", self.headers["Range"]))
        end = min(last+1, len(payload))
        requests.append(start)
        self.send_response(206)
        self.send_header("ETag", '"original"')
        self.send_header("Content-Length", str(end-start))
        self.send_header("Content-Range", f"bytes {start}-{end-1}/{len(payload)}")
        self.end_headers()
        self.wfile.write(payload[start:end])

server = http.server.ThreadingHTTPServer(("127.0.0.1",0),Handler)
threading.Thread(target=server.serve_forever,daemon=True).start()
for point in ("before-sync","after-sync","after-commit","before-link","after-link","after-unlink","collision","missing","damaged"):
    with tempfile.TemporaryDirectory() as tmp:
        path = pathlib.Path(tmp)/"result.bin"
        cmd = [binary,"get",f"http://127.0.0.1:{server.server_port}/fixture",path,digest]
        event = {"collision":"before-link","missing":"after-commit","damaged":"after-commit"}.get(point,point)
        run = subprocess.run(cmd,env=dict(os.environ,UDM_CRASH_AT=event),timeout=45)
        assert run.returncode==77, (point,run.returncode)
        assert path.exists()==(event in ("after-link","after-unlink"))
        if path.exists(): assert path.read_bytes()==payload
        if point=="collision": path.write_bytes(b"mine")
        if point in ("missing","damaged"):
            part=next(path.parent.glob(".udm-*.part"))
            if point=="missing":part.unlink()
            else:part.write_bytes(b"corruption")
        requests.clear()
        retry = subprocess.run(cmd,capture_output=True,timeout=45)
        if point=="collision":
            assert retry.returncode and path.read_bytes()==b"mine"
        else:
            assert retry.returncode==0 and path.read_bytes()==payload,(point,retry.stderr)
            assert not list(path.parent.glob(".udm-*.part"))
            if point in ("before-link","after-link","after-unlink"):assert not requests
            if point=="after-commit":assert 0 not in requests
            if point in ("missing","damaged"):assert 0 in requests
        print("PASS",point,flush=True)
server.shutdown()

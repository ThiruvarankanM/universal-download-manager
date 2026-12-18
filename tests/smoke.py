from pathlib import Path
import subprocess, http.server, os, threading, tempfile
root=Path(tempfile.mkdtemp(prefix="udm-window-"))
print(root,flush=True)
class Fixture(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length","65536")
        self.end_headers()
        self.wfile.write(b"x"*65536)
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Fixture)
threading.Thread(target=server.serve_forever,daemon=True).start()
subprocess.run([".build/Smoke.app/Contents/MacOS/UniversalDownloadManager"],
    env=dict(os.environ,UDM_TEST_DIR=str(root),UDM_TEST_URL=f"http://127.0.0.1:{server.server_port}/example.zip"),
    timeout=35,check=True)
assert (root/"Example.zip").read_bytes()==b"x"*65536
assert (root/"complete.png").is_file()
print("PASS Swift app smoke")

"""Exercise a signed-in browser download with a synthetic HttpOnly cookie."""
import http.server, json, os, shutil, tempfile, threading
from pathlib import Path
from playwright.sync_api import sync_playwright

class Site(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/":
            self.send_response(200)
            self.send_header("Content-Type","text/html")
            self.send_header("Set-Cookie","fixture=yes; HttpOnly; SameSite=Strict; Path=/")
            self.end_headers()
            self.wfile.write(b'<a href="/private.zip">Private archive</a>')
        elif self.path == "/private.zip" and self.headers.get("Cookie")=="fixture=yes":
            self.send_response(200)
            self.send_header("Content-Disposition","attachment; filename=private.zip")
            self.end_headers()
            self.wfile.write(b"session-only")
        else:
            self.send_error(403)

with tempfile.TemporaryDirectory() as tmp, sync_playwright() as pw, http.server.ThreadingHTTPServer(("127.0.0.1",0),Site) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    folder=shutil.copytree("browser/chromium",Path(tmp)/"extension")
    manifest=folder/"manifest.json"
    config=json.loads(manifest.read_text())
    config["host_permissions"]=["http://127.0.0.1/*"]
    manifest.write_text(json.dumps(config))
    context=pw.chromium.launch_persistent_context(str(Path(tmp)/"profile"), executable_path=os.getenv("CHROME"),
        args=["--disable-extensions-except="+str(folder),"--load-extension="+str(folder)])
    try:
        worker=context.service_workers[0] if context.service_workers else context.wait_for_event("serviceworker")
        page=context.new_page()
        page.goto(f"http://127.0.0.1:{server.server_port}/")
        tab=worker.evaluate("async()=> (await chrome.tabs.query({active:true,currentWindow:true}))[0].id")
        popup=context.new_page()
        popup.add_init_script(f"chrome.tabs.query=async()=>[{{id:{tab},url:'{page.url}'}}]")
        popup.goto(worker.url.replace("worker.js","popup.html"))
        popup.locator("#all").check(timeout=5000)
        with page.expect_download(timeout=7000) as download:
            popup.locator("#browserSave").click(timeout=5000)
        assert download.value.path().read_bytes()==b"session-only"
        print("PASS browser session save")
    finally:
        context.close()
        server.shutdown()

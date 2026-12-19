from pathlib import Path
import subprocess, http.server, os, threading, tempfile, time, json
from playwright.sync_api import sync_playwright

folder = Path("browser/chromium").resolve()
app = Path(".build/Smoke.app/Contents/MacOS").resolve()
origin = "chrome-extension://gmdbaifeaaiecjapifhmgcjimfdenlci/"
host = "io.github.thiruvarankanm.udm"


class Fixture(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "65536")
        self.end_headers()
        self.wfile.write(b"x" * 65536)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_port}/example.zip"
with sync_playwright() as pw, tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    directory = root / "chrome/NativeMessagingHosts"
    directory.mkdir(parents=True)
    (directory / (host + ".json")).write_text(
        json.dumps(
            dict(
                name=host,
                description="UDM smoke",
                path=str(app / "udm-browser"),
                type="stdio",
                allowed_origins=[origin],
            )
        )
    )
    context = pw.chromium.launch_persistent_context(
        str(root / "chrome"),
        executable_path=os.environ["CHROME"],
        headless=True,
        args=[
            "--disable-extensions-except=" + str(folder),
            "--load-extension=" + str(folder),
        ],
    )
    p = subprocess.Popen(
        [app / "UniversalDownloadManager"],
        env=dict(os.environ, UDM_BROWSER_TEST="1", UDM_BATCH_TEST="1", UDM_TEST_DIR=tmp, UDM_TEST_URL=url),
    )
    try:
        worker = (
            context.service_workers[0]
            if context.service_workers
            else context.wait_for_event("serviceworker", timeout=12000)
        )
        for _ in range(100):
            if (root / "empty.png").exists():
                break
            time.sleep(0.1)
        assert worker.url == origin + "worker.js"
        page=context.new_page()
        page.set_content(f"""<a href="https://example.org/guide">Article</a>
          <a href="{url}#first">ZIP</a><a href="{url}#last">Duplicate</a>
          <a href="{url}?a=b&c=d">Variant</a>
          <a href="https://user:pw@example.org/private">Invalid</a>
          <a href="https://example.org/model.gguf">Model</a>
          <a href="https://example.org/movie.m3u8">Stream</a>""")
        page.add_script_tag(path=str(folder/"discover.js"))
        scan=page.evaluate("inspectPage('scan')")
        assert [x["type"] for x in scan["items"]]==["Archives","Archives","Models","Media","Other"]
        # Supply the isolated page snapshot as the activeTab result.
        # The popup, runtime message, worker, native host and app run unchanged.
        popup=context.new_page()
        popup.add_init_script("""if(location.protocol==='chrome-extension:'){
          chrome.tabs.query=async()=>[{id:1,url:'https://example.org'}];
          chrome.scripting.executeScript=async()=>[{result:"""+json.dumps(scan)+"""}];
        }""")
        popup.goto(origin+"popup.html")
        popup.locator("#kind").select_option("Archives",timeout=5000)
        popup.locator("#all").check()
        assert popup.locator("#links li").count()==2
        assert "?a=b" not in popup.locator("body").inner_text()
        popup.locator("#send").click()
        popup.get_by_text("Review in UDM before starting.",exact=True).wait_for(timeout=6000)
        assert (
            p.wait(timeout=15) == 0
            and (root / "Example.zip").read_bytes() == b"x" * 65536
        )
        print(
            "PASS isolated Chromium extension to native host to Mac review and download"
        )
    finally:
        if p.poll() is None:
            p.terminate()
            p.wait(timeout=8)
        context.close()

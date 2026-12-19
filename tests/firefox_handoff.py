from pathlib import Path
import subprocess, http.server, os, threading, tempfile, time, json, zipfile, uuid
from selenium import webdriver

app = Path(".build/Smoke.app/Contents/MacOS").resolve()
host = "io.github.thiruvarankanm.udm"
addon = "udm@thiruvarankanm.github.io"


class Fixture(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "65536")
        self.end_headers()
        self.wfile.write(b"x" * 65536)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_port}/example.zip"
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    home = Path(".build/firefox-test-home").resolve()
    for lib in ("Application Support", "Caches"):
        (home / "Library" / lib / "Firefox" / "Profiles").mkdir(
            parents=True, exist_ok=True
        )
    options = webdriver.FirefoxOptions()
    options.binary_location = str(Path(os.environ["FIREFOX"]).resolve())
    options.add_argument("-headless")
    with zipfile.ZipFile(root / "addon.xpi", "w") as pack:
        for file in Path("dist/Browser/firefox").iterdir():
            if file.name == "worker.js":
                pack.writestr(
                    file.name,
                    file.read_text()
                    + '\nbrowser.runtime.onInstalled.addListener(()=>browser.tabs.create({url:browser.runtime.getURL("trigger.html")}));',
                )
            elif file.is_file():
                pack.write(file, file.name)
        pack.writestr(
            "trigger.html",
            '<html><body><script src="trigger.js"></script></body></html>',
        )
        pack.writestr(
            "trigger.js",
            'browser.runtime.sendMessage({op:"send",url:'
            + json.dumps(url)
            + ",media:false}).then(value=>document.body.textContent=String(value),err=>document.body.textContent=String(err));",
        )
    identifier = str(uuid.uuid4())
    options.set_preference(
        "extensions.webextensions.uuids", json.dumps({addon: identifier})
    )
    config = (
        (home)
        / "Library/Application Support/Mozilla/NativeMessagingHosts"
        / (host + ".json")
    )
    config.parent.mkdir(parents=True, exist_ok=True)
    spec = json.dumps(
        dict(
            name=host,
            description="UDM smoke",
            path=str(app / "udm-browser"),
            type="stdio",
            allowed_extensions=[addon],
        )
    )
    driver = webdriver.Firefox(
        options=options,
        service=webdriver.FirefoxService(
            env=dict(os.environ, HOME=str((home)), CFFIXED_USER_HOME=str((home))),
            service_args=["--profile-root", str(root)],
            log_output=str(root / "gecko.log"),
        ),
    )
    try:
        print("Firefox", driver.capabilities["browserVersion"], flush=True)
        with config.open("x") as out:
            out.write(spec)
        try:
            p = subprocess.Popen(
                [app / "UniversalDownloadManager"],
                env=dict(
                    os.environ, UDM_BROWSER_TEST="1", UDM_TEST_DIR=tmp, UDM_TEST_URL=url
                ),
            )
            try:
                for _ in range(150):
                    if (root / "empty.png").exists():
                        break
                    time.sleep(0.1)
                assert (
                    driver.install_addon(str(root / "addon.xpi"), temporary=True)
                    == addon
                )
                for _ in range(100):
                    if len(driver.window_handles) > 1:
                        break
                    time.sleep(0.1)
                assert (
                    p.wait(timeout=15) == 0
                    and (root / "Example.zip").read_bytes() == b"x" * 65536
                )
                print("PASS Firefox to native host to Mac review and download")
            finally:
                if p.poll() is None:
                    p.terminate()
                    p.wait(timeout=8)
        finally:
            if config.read_text() == spec:
                config.unlink()
    finally:
        driver.quit()

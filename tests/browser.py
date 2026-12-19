import hashlib,base64,struct,json,pathlib,subprocess,uuid,os,tempfile
from playwright.sync_api import sync_playwright
folder=pathlib.Path("browser/chromium").resolve()
manifest=json.loads((folder/"manifest.json").read_text())
extension="".join(chr(ord("a")+int(ch,16)) for ch in hashlib.sha256(base64.b64decode(manifest['key'])).hexdigest()[:32])
origin="chrome-extension://"+extension+"/"
host=pathlib.Path(".build/Smoke.app/Contents/MacOS/udm-browser").resolve()
def check(url,source=origin):
    message=json.dumps(dict(version=1,url=url,request=str(uuid.uuid4()),media=False)).encode()
    reply=subprocess.check_output([host,source],input=struct.pack("<I",len(message))+message,timeout=10)
    assert struct.unpack("<I",reply[:4])[0]==len(reply)-4
    assert "error" in json.loads(reply[4:])
check("file:///tmp/secret")
check("http://user:pass@example.com")
check("https://example.com","chrome-extension://unknown/")
print("PASS native boundary",flush=True)
with sync_playwright() as pw,tempfile.TemporaryDirectory() as tmp:
    context=pw.chromium.launch_persistent_context(tmp,executable_path=os.environ["CHROME"],headless=True,args=["--disable-extensions-except="+str(folder),"--load-extension="+str(folder)])
    try:
        worker=context.service_workers[0] if context.service_workers else context.wait_for_event("serviceworker",timeout=12000)
        assert worker.url==origin+"worker.js",worker.url
        page=context.new_page()
        page.goto(origin+"review.html#https%3A%2F%2Fexample.org%2Ffile.zip")
        assert page.locator("#open").get_attribute("href",timeout=3000)=="udm://add?url=https%3A%2F%2Fexample.org%2Ffile.zip"
        assert "file.zip" in page.locator("#item").inner_text()
        assert "#" not in page.url
        print("PASS Chromium extension identity and review fallback")
    finally:
        context.close()

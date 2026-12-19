"""Swap two disposable APFS volumes at one path across a service restart."""

import http.server, json, subprocess, tempfile, threading, pathlib, os


class Fixture(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "7")
        self.end_headers()
        self.wfile.write(b"testing")


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = pathlib.Path(tempfile.mkdtemp(prefix="udm-apfs-"))
mount = base / "test-disk"


def disk(*args):
    subprocess.run(
        ["hdiutil", *args], check=True, stdout=subprocess.DEVNULL, timeout=40
    )


for name in ["A", "B"]:
    disk(
        "create",
        "-size",
        "128m",
        "-fs",
        "APFS",
        "-volname",
        "UDMTest" + name,
        base / (name + ".dmg"),
    )
mounted = False


def attach(name):
    global mounted
    mount.mkdir(exist_ok=True)
    disk("attach", "-nobrowse", "-mountpoint", mount, base / (name + ".dmg"))
    mounted = True
    print("attached", name, mount.stat().st_dev, mount.stat().st_ino, flush=True)


def detach():
    global mounted
    if mounted:
        disk("detach", mount)
        mounted = False


def launch():
    return subprocess.Popen(
        ["target/release/udm", "serve", base / "queue"],
        text=True,
        stdout=subprocess.PIPE,
        stdin=subprocess.PIPE,
    )


def send(**data):
    p.stdin.write(json.dumps(data) + "\n")
    p.stdin.flush()


def until(check):
    for line in p.stdout:
        item = json.loads(line)
        assert "error" not in item, item
        if check(item):
            return item
    raise RuntimeError("Unexpected exit")


def close():
    send(op="quit")
    p.communicate(timeout=10)


p = launch()
try:
    attach("A")
    policy = until(lambda s: True)["policy"]
    send(op="policy", policy=dict(policy, hold=True))
    until(lambda s: not s["allowed"])
    send(
        op="add",
        url=f"http://127.0.0.1:{server.server_port}/example",
        path=str(mount / "fixture"),
    )
    jid = until(lambda s: s["jobs"])["jobs"][0]["id"]
    close()
    detach()
    attach("B")
    p = launch()
    until(lambda s: True)
    send(op="policy", policy=policy)
    result = until(lambda s: s["jobs"][0]["state"] in ("complete", "failed"))["jobs"][0]
    print("replacement", result["state"], result["note"], flush=True)
    assert (
        result["state"] == "failed"
        and "volume changed" in result["note"]
        and not (mount / "fixture").exists()
    )
    detach()
    attach("A")
    send(op="resume", id=jid)
    until(lambda s: s["jobs"][0]["state"] != "failed")
    result = until(lambda s: s["jobs"][0]["state"] in ("complete", "failed"))["jobs"][0]
    print("original", result["state"], result["note"], flush=True)
    assert (mount / "fixture").read_bytes() == b"testing"
finally:
    if p.poll() is None:
        close()
    detach()
    server.shutdown()
    import shutil

    assert not os.path.ismount(mount)
    shutil.rmtree(base)

import http.server, runpy, threading, pathlib, tempfile, tkinter as tk
from tkinter import messagebox
with tempfile.TemporaryDirectory() as tmp:
    path=pathlib.Path(tmp)
    ui=runpy.run_path("UDM.pyw")
    root=tk.Tk()
    desktop=ui["Desktop"](root,path/"profile")
    class Fixture(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.send_header("Content-Length","3")
            self.end_headers()
            self.wfile.write(b"UDM")
    server=http.server.ThreadingHTTPServer(("127.0.0.1",0),Fixture)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    desktop.send(op="add",url=f"http://127.0.0.1:{server.server_port}/file",path=str(path/"result"))
    def check():
        if any(j["state"]=="complete" for j in desktop.jobs.values()):desktop.close()
        else:root.after(100,check)
    root.after(250,check)
    root.after(12000,desktop.close)
    root.mainloop()
    assert (path/"result").read_bytes()==b"UDM" and any(j["state"]=="complete" for j in desktop.jobs.values())
    server.shutdown()
    print("PASS portable client")

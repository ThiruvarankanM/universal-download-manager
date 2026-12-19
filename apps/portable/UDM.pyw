"""Windows and Linux desktop client for the UDM engine."""
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import threading
import tkinter as tk
from tkinter import ttk, filedialog, messagebox
from urllib.parse import unquote, urlsplit

import re
import secrets
import struct
import uuid
from multiprocessing.connection import Listener, Client
from multiprocessing import AuthenticationError
from urllib.parse import urldefrag

HOST="io.github.thiruvarankanm.udm"
ORIGIN="chrome-extension://gmdbaifeaaiecjapifhmgcjimfdenlci/"
FIREFOX="udm@thiruvarankanm.github.io"

def profile_dir():
    return Path(os.environ.get("LOCALAPPDATA") or os.environ.get("XDG_DATA_HOME") or (Path.home()/".local/share"))/"UDM"

def review_links(values):
    if not isinstance(values,list) or not 1<=len(values)<=100:
        raise ValueError
    result={}
    size=0
    for value in values:
        if not isinstance(value,str) or re.search(r"[\s\x00-\x1f\x7f\\]",value):
            raise ValueError
        size+=len(value.encode())
        if size>24576 or len(value.encode())>8192:
            raise ValueError
        link=urldefrag(value).url
        parsed=urlsplit(link)
        if parsed.scheme not in ("http","https") or not parsed.hostname or parsed.username is not None or parsed.port==0:
            raise ValueError
        result[link]=parsed
    return result

def decode_review(payload):
    data=json.loads(payload)
    if not isinstance(data,dict) or data.get("media") is not False or type(data.get("version")) is not int:
        raise ValueError
    request=data.get("request")
    if not isinstance(request,str) or str(uuid.UUID(request))!=request:
        raise ValueError
    if data["version"]==1 and "urls" not in data:
        values=[data.get("url")]
    elif data["version"]==2 and "url" not in data:
        values=data.get("urls")
    else:
        raise ValueError
    return request,review_links(values)

def relay(profile,source,sink):
    reply={"error":"Open UDM and connect your browser first."}
    try:
        length,=struct.unpack("=I",source.read(4))
        if not 1<=length<=32768: raise ValueError
        payload=source.read(length)
        if len(payload)!=length: raise ValueError
        request,_=decode_review(payload)
        address,key=json.loads((profile/"browser-session.json").read_text())
        with Client(address,authkey=bytes.fromhex(key)) as channel:
            channel.send_bytes(payload)
            if channel.poll(4) and channel.recv_bytes(40)==request.encode():
                reply={"review":request}
    except Exception:
        pass
    encoded=json.dumps(reply).encode()
    sink.write(struct.pack("=I",len(encoded))+encoded)
    sink.flush()

def register(profile,helper):
    if not helper.is_file(): raise OSError("Use the Windows installer or Debian package to connect.")
    base=dict(name=HOST,description="Review links in UDM",type="stdio",path=str(helper))
    chromium=dict(base,allowed_origins=[ORIGIN])
    firefox=dict(base,allowed_extensions=[FIREFOX])
    if os.name=="nt":
        import winreg
        for vendor in (r"Google\Chrome",r"Microsoft\Edge",r"BraveSoftware\Brave-Browser","Mozilla"):
            dest=profile/("firefox.json" if vendor=="Mozilla" else "chromium.json")
            dest.write_text(json.dumps(firefox if vendor=="Mozilla" else chromium))
            with winreg.CreateKey(winreg.HKEY_CURRENT_USER,"Software\\"+vendor+"\\NativeMessagingHosts\\"+HOST) as key:
                winreg.SetValueEx(key,"",0,winreg.REG_SZ,str(dest))
    else:
        config=Path(os.getenv("XDG_CONFIG_HOME") or Path.home()/".config")
        for path in ("google-chrome","chromium","BraveSoftware/Brave-Browser","microsoft-edge","firefox"):
            directory=Path.home()/".mozilla/native-messaging-hosts" if path=="firefox" else config/path/"NativeMessagingHosts"
            directory.mkdir(parents=True,exist_ok=True)
            (directory/(HOST+".json")).write_text(json.dumps(firefox if path=="firefox" else chromium))

def listen_browser(profile,inbox):
    key=secrets.token_bytes(32)
    address=(r"\\.\pipe\UDM-"+secrets.token_hex(16) if os.name=="nt" else str(profile/("b-"+secrets.token_hex(5))))
    server=Listener(address,authkey=key)
    session=profile/"browser-session.json"
    try:
        with open(session,"w",opener=lambda path,flags:os.open(path,flags,0o600)) as output:
            json.dump([address,key.hex()],output)
    except Exception:
        server.close()
        raise
    stopped=threading.Event()
    def serve():
        while not stopped.is_set():
            try:
                with server.accept() as channel:
                    if not channel.poll(3):continue
                    request,links=decode_review(channel.recv_bytes(32768))
                    inbox.put_nowait(links)
                    channel.send_bytes(request.encode())
            except (OSError,EOFError,ValueError,queue.Full,RecursionError,AuthenticationError):
                continue
            except Exception:
                break
    threading.Thread(target=serve,daemon=True).start()
    def disconnect():
        stopped.set()
        server.close()
        session.unlink(missing_ok=True)
    return disconnect

def suggestions(links,directory):
    used=set()
    for link,parsed in links.items():
        leaf=unquote(parsed.path.split("/")[-1])
        name=re.sub(r'[\x00-\x1f\x7f<>:"/\\|?*\u202a-\u202e\u2066-\u2069]',"_",leaf).strip(". ") or "Download"
        if len(name.encode())>190 or re.match(r"^(aux|prn|con|nul|com\d|lpt\d)(?:\.|$)",name,re.I):
            name="Download"
        candidate=Path(name)
        index=1
        while candidate.name.casefold() in used or os.path.lexists(directory/candidate):
            index+=1
            candidate=Path(f"{Path(name).stem} ({index}){Path(name).suffix}")
        used.add(candidate.name.casefold())
        yield link,parsed.hostname,directory/candidate

def executable():
    name="udm.exe" if os.name=="nt" else "udm"
    base = sys.executable if getattr(sys, "frozen", False) else __file__
    return Path(base).resolve().with_name(name)

class Desktop:
    def __init__(self,root,profile):
        self.root=root
        self.profile=profile
        self.reviews=queue.Queue(maxsize=4)
        self.session=None
        root.title("Universal Download Manager")
        root.geometry("930x540")
        self.inbox=queue.Queue()
        self.jobs={}
        self.closing=False
        self.status=tk.StringVar(value="Connecting…")
        self.link=tk.StringVar()
        self.digest=tk.StringVar()
        self.policy={}
        outer=ttk.Frame(root,padding=18)
        outer.pack(fill="both",expand=True)
        ttk.Label(outer,text="Downloads",font=("TkDefaultFont",18,"bold")).pack(anchor="w")
        entry=ttk.Frame(outer)
        entry.pack(fill="x",pady=10)
        ttk.Entry(entry,textvariable=self.link).pack(side="left",fill="x",expand=True)
        ttk.Button(entry,text="Save link as…",command=self.add).pack(side="left",padx=5)
        ttk.Button(entry,text="Review clipboard",command=self.clipboard).pack(side="left",padx=4)
        self.browser_button=ttk.Button(entry,text="Connect browser",command=self.connect)
        self.browser_button.pack(side="left")
        check=ttk.Frame(outer)
        check.pack(fill="x")
        ttk.Label(check,text="Expected SHA-256 (optional)").pack(side="left")
        ttk.Entry(check,textvariable=self.digest).pack(side="left",fill="x",expand=True,padx=8)
        self.tree=ttk.Treeview(outer,show="headings",columns=("File","Host","Status","Progress","Speed"),selectmode="browse")
        for title,width in zip(self.tree["columns"],[230,170,110,130,100]):
            self.tree.heading(title,text=title)
            self.tree.column(title,width=width,anchor="w")
        self.tree.pack(fill="both",expand=True,pady=12)
        actions=ttk.Frame(outer)
        actions.pack(fill="x")
        for text,op in [("Pause","pause"),("Resume","resume"),("Prioritize","first"),("Details","details"),("Remove…","remove"),("Hold / continue queue","hold")]:
            ttk.Button(actions,text=text,command=lambda op=op:self.action(op)).pack(side="left",padx=3)
        ttk.Label(outer,textvariable=self.status).pack(anchor="w",pady=10)
        self.proc=subprocess.Popen([str(executable()),"serve",str(profile)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,encoding="utf-8",creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        threading.Thread(target=self.listen,daemon=True).start()
        root.protocol("WM_DELETE_WINDOW",self.close)
        root.after(100,self.update)

    def listen(self):
        for line in self.proc.stdout:
            self.inbox.put(json.loads(line))
        self.inbox.put(None)

    def send(self,**msg):
        if self.proc.poll() is None:
            self.proc.stdin.write(json.dumps(msg)+"\n")
            self.proc.stdin.flush()

    def connect(self):
        if self.session or not self.policy:return
        helper=executable().with_name("UDMBrowser.exe" if os.name=="nt" else "udm-browser")
        try:
            register(self.profile,helper)
            self.session=listen_browser(self.profile,self.reviews)
            self.browser_button.configure(text="Browser connected",state="disabled")
        except OSError as e:
            messagebox.showerror("Browser connector",str(e))

    def clipboard(self):
        try:
            text=self.root.clipboard_get()
            links=review_links([line.strip() for line in text.splitlines() if line.strip()])
            self.review(links)
        except (tk.TclError,ValueError):
            messagebox.showerror("UDM","Copy up to 100 HTTP or HTTPS links, one per line (24 KiB total).")

    def review(self,links):
        if len(links)==1:
            if not messagebox.askokcancel("Review download",f"Use the link from {next(iter(links.values())).hostname} in the download field?"):
                return
            self.link.set(next(iter(links)))
            self.digest.set("")
            self.root.deiconify()
            self.root.lift()
            return
        directory=filedialog.askdirectory(title=f"Choose a folder to review {len(links)} downloads",mustexist=True)
        if not directory:return
        plan=list(suggestions(links,Path(directory)))
        dialog=tk.Toplevel(self.root)
        dialog.title("Review downloads")
        ttk.Label(dialog,text=f"{len(plan)} files in {directory}",wraplength=620).pack(padx=14,pady=10)
        files=tk.Listbox(dialog,width=85,height=min(16,len(plan)))
        files.pack(fill="both",expand=True,padx=14)
        for _,host,path in plan:files.insert("end",f"{host}   —   {path.name}")
        def submit():
            dialog.destroy()
            for link,_,path in plan:self.send(op="add",url=link,path=str(path),hash="")
        ttk.Button(dialog,text="Cancel",command=dialog.destroy).pack(side="left",padx=14,pady=10)
        ttk.Button(dialog,text="Download",command=submit).pack(side="right",padx=14,pady=10)
        dialog.transient(self.root)
        dialog.grab_set()
        self.root.wait_window(dialog)

    def add(self):
        link=self.link.get().strip()
        try:
            links=review_links([link])
        except ValueError:
            messagebox.showerror("UDM","Paste a direct HTTP or HTTPS link.")
            return
        suggestion=next(suggestions(links,Path.home()))[2].name
        path=filedialog.asksaveasfilename(initialfile=suggestion)
        if path:
            self.send(op="add",url=link,path=path,hash=self.digest.get().strip())
            self.link.set("")
            self.digest.set("")

    def action(self,op):
        if op=="hold" and self.policy:
            self.send(op="policy",policy=dict(self.policy,hold=not self.policy["hold"]))
            return
        selected=self.tree.selection()
        if not selected:return
        job=self.jobs[selected[0]]
        if op=="details":
            messagebox.showinfo("Transfer",job["path"]+"\n"+job["note"]+"\n"+job["digest"])
            return
        if op=="remove" and not messagebox.askokcancel("Remove","Remove history and discard any unfinished bytes? Completed files are kept."):return
        self.send(op=op,id=job["id"])

    def update(self):
        if not self.closing and not self.reviews.empty():
            self.review(self.reviews.get_nowait())
        while not self.inbox.empty():
            msg=self.inbox.get()
            if msg is None:
                if self.closing:self.root.destroy()
                else:self.status.set("Service stopped. Check for another open window.")
                return
            if "error" in msg:
                messagebox.showerror("UDM",msg["error"])
                continue
            self.policy=msg["policy"]
            self.jobs={j["id"]:j for j in msg["jobs"]}
            for key in set(self.tree.get_children())-self.jobs.keys():self.tree.delete(key)
            for index,(key,j) in enumerate(self.jobs.items()):
                progress=f'{j["done"]*100/j["total"]:.1f}%' if j["total"] else f'{j["done"]:,} B'
                values=[Path(j["path"]).name,j["host"],j["state"],progress,f'{j["speed"]/1e6:.2f} MB/s']
                if self.tree.exists(key):
                    self.tree.item(key,values=values)
                    self.tree.move(key,"",index)
                else:self.tree.insert("","end",iid=key,values=values)
            self.status.set(f"{len(self.jobs)} files · "+("Queue enabled" if msg["allowed"] else "Queue on hold"))
        self.root.after(100,self.update)

    def close(self):
        if self.session:
            self.session()
            self.session=None
        if self.proc.poll() is not None:self.root.destroy()
        elif not self.closing:
            self.closing=True
            self.send(op="quit")

def self_test():
    """Exercise the installed Tk runtime and engine without opening a real profile."""
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        root = tk.Tk()
        root.withdraw()
        desktop = Desktop(root, Path(tmp) / "profile")
        helper=executable().with_name("UDMBrowser.exe" if os.name=="nt" else "udm-browser")
        if getattr(sys,"frozen",False) or executable().parent==Path("/usr/lib/udm"):
            test_profile=Path(tmp)/"UDM"
            test_profile.mkdir(mode=0o700)
            inbox=queue.Queue()
            session=listen_browser(test_profile,inbox)
            request=str(uuid.uuid4())
            link="https://example.org/archive.zip"
            payload=json.dumps(dict(version=1,media=False,url=link,request=request)).encode()
            reply=subprocess.run([str(helper),ORIGIN],input=struct.pack("=I",len(payload))+payload,
                capture_output=True,timeout=20,check=True,env=dict(os.environ,LOCALAPPDATA=tmp,
                XDG_DATA_HOME=tmp,PYINSTALLER_RESET_ENVIRONMENT="1")).stdout
            assert json.loads(reply[4:])=={"review":request} and list(inbox.get(timeout=3))==[link]
            session()
        def check():
            if desktop.policy:
                desktop.close()
            else:
                root.after(100, check)
        root.after(100, check)
        root.after(15000, root.destroy)
        root.mainloop()
        if desktop.proc.poll() is None:
            desktop.proc.terminate()
            desktop.proc.wait(timeout=5)
        return 0 if desktop.policy and desktop.proc.returncode == 0 else 1

if __name__=="__main__" and (Path(sys.executable).name=="UDMBrowser.exe" or sys.argv[1:2]==["--browser"]):
    if os.name=="nt":
        import msvcrt
        for stream in (sys.stdin,sys.stdout):msvcrt.setmode(stream.fileno(),os.O_BINARY)
    relay(profile_dir(),sys.stdin.buffer,sys.stdout.buffer)
    sys.exit(0)

if __name__=="__main__" and sys.argv[1:] == ["--self-test"]:
    sys.exit(self_test())

if __name__=="__main__":
    root=tk.Tk()
    folder=profile_dir()
    client=Desktop(root,folder)
    root.mainloop()

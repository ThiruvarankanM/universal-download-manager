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

def executable():
    name="udm.exe" if os.name=="nt" else "udm"
    base = sys.executable if getattr(sys, "frozen", False) else __file__
    return Path(base).resolve().with_name(name)

class Desktop:
    def __init__(self,root,profile):
        self.root=root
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

    def add(self):
        link=self.link.get().strip()
        try:
            u=urlsplit(link)
            if not u.hostname or u.scheme not in ("http","https") or u.username is not None:raise ValueError
        except ValueError:
            messagebox.showerror("UDM","Paste a direct HTTP or HTTPS link.")
            return
        suggestion=Path(unquote(u.path).replace("\\","/")).name.strip(". ") or "Download"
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

if __name__=="__main__" and sys.argv[1:] == ["--self-test"]:
    sys.exit(self_test())

if __name__=="__main__":
    root=tk.Tk()
    folder=Path(os.environ.get("LOCALAPPDATA") or os.environ.get("XDG_DATA_HOME") or (Path.home()/".local/share"))/"UDM"
    client=Desktop(root,folder)
    root.mainloop()

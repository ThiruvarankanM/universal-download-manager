import hashlib, http.server, pathlib, tempfile, threading, subprocess, time, sys, re, json, sqlite3

engine = pathlib.Path(sys.argv[1]).resolve()
data = bytes(range(256)) * 4096
size = 100 * len(data)
tag = '"version1"'
requests = []
# Bound the first process to 80 MiB even when the test thread is descheduled.
allow_tail = threading.Event()
allow_tail.set()
class Server(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_GET(self):
        n = size if self.path.startswith('/big') else 3*len(data)+111
        if self.path == '/empty': n=0
        a,b = 0,n
        if self.path == '/login':
            self.send_response(200)
            self.send_header('Content-Type','text/html')
            self.end_headers()
            return
        if self.path == '/expired':
            self.send_error(403)
            return
        if self.path == '/throttle':
            self.send_response(429)
            self.send_header('Retry-After','60')
            self.end_headers()
            return
        ranged = n and self.path not in ['/whole','/unknown'] and self.headers.get('Range') and self.headers.get('If-Range',tag)==tag
        if ranged:
            a,last=map(int,re.findall(r'\d+',self.headers['Range']))
            b=min(n,last+1)
            self.send_response(206)
            self.send_header('Content-Range',f'bytes {a}-{b-1}/{n}' if self.path!='/bad' else 'bytes 5-8/8')
        else: self.send_response(200)
        if self.path!='/unknown': self.send_header('Content-Length',str(b-a))
        self.send_header('ETag',tag if self.path!='/weak' else 'W/"weak"')
        self.end_headers()
        requests.append((a,b))
        if self.path.startswith('/big'):
            if a >= 80 * len(data) and not allow_tail.wait(90):
                return
            time.sleep(.035)
        try:
            while a<b:
                chunk=data[:min(b-a,len(data))]
                self.wfile.write(chunk)
                a+=len(chunk)
        except (BrokenPipeError,ConnectionResetError):pass

server=http.server.ThreadingHTTPServer(('127.0.0.1',0),Server)
threading.Thread(target=server.serve_forever,daemon=True).start()
base='http://127.0.0.1:'+str(server.server_port)
with tempfile.TemporaryDirectory() as directory:
    root=pathlib.Path(directory)
    def start(route,filename,expected=''):
        return subprocess.Popen([engine,'get',base+route,root/filename,expected],stderr=subprocess.PIPE,stdout=subprocess.PIPE)
    def finish(proc,ok=True):
        out,err=proc.communicate(timeout=45)
        assert (proc.returncode==0)==ok,(err,out,proc.returncode)
    for route in ['whole','small','weak','unknown','empty','bad','expired','login','hash']:
        ok=route not in ['bad','expired','login','hash']
        finish(start('/'+route,route,'0'*64 if route=='hash' else ''),ok)
        file=root/route
        assert file.exists()==ok,route
        if ok:assert file.read_bytes()==(b'' if route=='empty' else data*3+data[:111])
        print('PASS',route,flush=True)
    def interrupt(name):
        allow_tail.clear()
        p=start('/big?'+name,name)
        db=sqlite3.connect(root/'.udm'/'downloads.sqlite')
        deadline=time.monotonic()+60
        while time.monotonic()<deadline:
            if db.execute("select count(*) from pieces join queue using(id) where job like ?",('%'+name+'"%',)).fetchone()[0]>=80: break
            time.sleep(.005)
        else:
            p.kill()
            p.wait()
            allow_tail.set()
            raise AssertionError('checkpoint missing')
        p.kill()
        p.wait()
        allow_tail.set()
        saved=set(db.execute("select start,stop from pieces join queue using(id) where job like ?",('%'+name+'"%',)))
        db.close()
        time.sleep(.1)
        requests.clear()
        assert len(saved)==80 and not (root/name).exists(), (name,len(saved))
        print('PASS interrupted',name,len(saved),'MiB committed',flush=True)
        return saved
    saved=interrupt('resume')
    target=hashlib.sha256(data*100).hexdigest()
    finish(start('/big?resume','resume'))
    assert hashlib.sha256((root/'resume').read_bytes()).hexdigest()==target
    assert not saved.intersection(requests)
    assert sum(b-a for a,b in requests)==size-len(saved)*len(data)
    print('PASS resume',len(saved),'MiB reused,',len(requests),'requests',flush=True)
    interrupt('changed')
    tag='"version2"'
    data=bytes(reversed(data))
    finish(start('/big?changed','changed'),False)
    assert not (root/'changed').exists()
    print('PASS changed source',flush=True)
    profile=root/'queue'
    def launch():
        return subprocess.Popen([engine,'serve',profile],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    p=launch()
    def send(**cmd):
        p.stdin.write(json.dumps(cmd)+'\n')
        p.stdin.flush()
    def until(check):
        for _ in range(200):
            line=p.stdout.readline()
            assert line
            row=json.loads(line)
            assert 'sensitive_query' not in line
            if check(row):return row
        raise AssertionError(row)
    policy=until(lambda x:True)['policy']
    policy.update(hold=True,limit=5_000_000)
    send(op='policy',policy=policy)
    until(lambda s:not s['allowed'])
    link=base+'/big?sensitive_query'
    send(op='add',url=link,path=str(root/'private.bin'))
    jid=until(lambda s:s['jobs'])['jobs'][0]['id']
    send(op='add',url=link,path=str(root/'other.bin'))
    until(lambda s:'error' in s)
    assert b'sensitive_query' not in (profile/'downloads.sqlite').read_bytes()
    print('PASS hold, duplicate and redaction',flush=True)
    policy.update(hold=False)
    send(op='policy',policy=policy)
    until(lambda s:s['jobs'][0]['saved']>=4*len(data))
    send(op='pause',id=jid)
    until(lambda s:s['jobs'][0]['state']=='paused')
    send(op='quit')
    assert p.wait(timeout=5)==0
    p=launch()
    snap=until(lambda s:True)
    assert snap['policy']==policy and snap['jobs'][0]['state']=='paused'
    # Corrupt a previously saved piece. A separate transfer must retrieve that
    # piece and skip all other validated ranges except its identity probe.
    db=sqlite3.connect(profile/'downloads.sqlite')
    saved=set(db.execute("select start, stop from pieces where id=?",(jid,)))
    db.close()
    assert len(saved)>=2
    broken=max(saved)
    part=root/('.udm-'+jid+'.part')
    with part.open('r+b') as f:
        f.seek(broken[0])
        f.write(b"broken")
    requests.clear()
    policy.update(limit=0)
    send(op='policy',policy=policy)
    digest=hashlib.sha256(data*100).hexdigest()
    send(op='replace',id=jid,url=base+'/big?fresh',path=str(root/'fresh.bin'),hash=digest)
    finished=until(lambda s:len(s["jobs"])==2 and s["jobs"][1]["state"] in ["failed","complete"])['jobs'][1]
    assert finished["digest"]==digest and finished["state"]=="complete",finished
    assert set(requests).intersection(saved)=={(0,len(data)),broken}, requests
    assert part.exists()
    print("PASS trusted link replacement and selective repair",flush=True)
    with (root/'fresh.bin').open('r+b') as f:
        f.seek(5*len(data))
        f.write(b"broken")
    requests.clear()
    send(op='repair',id=finished['id'],path=str(root/'repaired.bin'))
    copy=until(lambda s:len(s["jobs"])==3 and s["jobs"][2]["state"] in ["failed","complete"])["jobs"][2]
    assert copy["state"]=="complete" and copy["digest"]==digest,copy
    assert sorted(requests)==[(0,len(data)),(5*len(data),6*len(data))],requests
    assert hashlib.sha256((root/'repaired.bin').read_bytes()).hexdigest()==digest
    with (root/'fresh.bin').open('rb') as f:
        f.seek(5*len(data))
        assert f.read(6)==b"broken"
    send(op='remove',id=copy['id'])
    until(lambda s:len(s["jobs"])==2)
    print("PASS verified file repair with only two requests")
    send(op='remove',id=finished['id'])
    until(lambda s:len(s['jobs'])==1)
    send(op='remove',id=jid)
    until(lambda s:not s['jobs'])
    assert not (root/('.udm-'+jid+'.part')).exists()
    print('PASS pause, relaunch and discard',flush=True)
    send(op='network',hold=True)
    until(lambda s:not s['allowed'])
    send(op='add',url=base+'/whole',path=str(root/'network'))
    queued=until(lambda s:s['jobs'])['jobs'][0]
    assert queued['state']=='queued'
    send(op='network',hold=False)
    until(lambda s:s['jobs'][0]['state']=='complete')
    send(op='remove',id=queued['id'])
    until(lambda s:not s['jobs'])
    assert (root/'network').is_file()
    print("PASS metered network hold and history cleanup")
    if sys.platform!='win32':
        folder=root/'destination'
        folder.mkdir()
        send(op='network',hold=True)
        until(lambda s:not s['allowed'])
        send(op='add',url=base+'/small',path=str(folder/'test.bin'))
        item=until(lambda s:s['jobs'])['jobs'][0]
        folder.rename(root/'original')
        folder.mkdir()
        send(op='network',hold=False)
        failed=until(lambda s:s['jobs'][0]['state']=='failed')['jobs'][0]
        assert 'folder changed' in failed['note'] and not list(folder.iterdir())
        folder.rmdir()
        (root/'original').rename(folder)
        send(op='resume',id=item['id'])
        until(lambda s:s['jobs'][0]['state']=='complete')
        send(op='remove',id=item['id'])
        until(lambda s:not s['jobs'])
        print("PASS switched destination refusal and recovery")
    send(op='add',url=base+'/throttle',path=str(root/'later'))
    job=until(lambda s:s['jobs'][0]['state']=='waiting')['jobs'][0]
    assert job['retry_at']>=int(time.time())+55
    send(op='quit')
    p.communicate(timeout=5)
    db=sqlite3.connect(profile/'downloads.sqlite')
    db.execute("PRAGMA user_version=0")
    db.close()
    p=launch()
    assert until(lambda s:True)["jobs"][0]["state"]=="waiting"
    send(op='quit')
    p.communicate(timeout=5)
    backup=sqlite3.connect(profile/'before-v1.sqlite')
    assert backup.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
    backup.close()
    print("PASS database migration and backup")
    server.shutdown()
    print('PASS Retry-After')

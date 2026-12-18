import hashlib, http.server, pathlib, tempfile, threading, subprocess, time, sys, re, json, sqlite3

engine = pathlib.Path(sys.argv[1]).resolve()
data = bytes(range(256)) * 4096
size = 100 * len(data)
tag = '"version1"'
requests = []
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
        if self.path.startswith('/big'):time.sleep(.035)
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
        p=start('/big?'+name,name)
        db=sqlite3.connect(root/'.udm'/'downloads.sqlite')
        for _ in range(1000):
            if db.execute("select count(*) from pieces join queue using(id) where job like ?",('%/'+name+'"%',)).fetchone()[0]>=80: break
            time.sleep(.005)
        else: raise AssertionError('checkpoint missing')
        p.kill()
        p.wait()
        saved=set(db.execute("select start,stop from pieces join queue using(id) where job like ?",('%/'+name+'"%',)))
        db.close()
        time.sleep(.1)
        requests.clear()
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
    until(lambda s:s['jobs'][0]['done']>2_000_000)
    send(op='pause',id=jid)
    until(lambda s:s['jobs'][0]['state']=='paused')
    send(op='quit')
    assert p.wait(timeout=5)==0
    p=launch()
    snap=until(lambda s:True)
    assert snap['policy']==policy and snap['jobs'][0]['state']=='paused'
    send(op='remove',id=jid)
    until(lambda s:not s['jobs'])
    assert not (root/('.udm-'+jid+'.part')).exists()
    print('PASS pause, relaunch and discard',flush=True)
    send(op='add',url=base+'/throttle',path=str(root/'later'))
    job=until(lambda s:s['jobs'][0]['state']=='waiting')['jobs'][0]
    assert job['retry_at']>=int(time.time())+55
    send(op='quit')
    p.communicate(timeout=5)
    server.shutdown()
    print('PASS Retry-After')

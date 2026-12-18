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

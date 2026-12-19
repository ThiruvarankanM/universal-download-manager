import http.server, threading, subprocess

seen=[]
class Server(http.server.BaseHTTPRequestHandler):
    def do_HEAD(self):
        seen.append((self.path,self.headers.get('Cookie')))
        if self.path == '/redirect':
            self.send_response(302)
            self.send_header('Location','/unexpected')
        else:
            self.send_response(200)
            self.send_header('Content-Disposition','attachment; filename="sample.zip"')
            self.send_header('Set-Cookie','fixture=yes')
            self.send_header('Accept-Ranges','bytes')
            self.send_header('Content-Length','12345')
            self.send_header('ETag','"fixture"')
        self.end_headers()

with http.server.ThreadingHTTPServer(('127.0.0.1',0),Server) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    subprocess.run(['.build/link-check',f'http://127.0.0.1:{server.server_port}'],check=True,timeout=30)
    server.shutdown()
assert seen==[('/file',None),('/redirect',None)],seen
print('PASS explicit HEAD without cookies or redirects')

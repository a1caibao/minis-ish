"""Local HTTP/1.1 test server for the curl / wget workloads (TLS or plain).
usage: net_server.py <port> <tls|plain> [site dir]
Endpoints: /json /api/<n> /blob/<n MB> /gzip /redirect/<n> /auth (basic user:pw) /cookie /chunked
           /status/<code> POST|PUT /echo, Range on /blob, any other path is served from the site dir."""
import base64, gzip, http.server, json, os, ssl, sys
port, mode = int(sys.argv[1]), sys.argv[2]
site = sys.argv[3] if len(sys.argv) > 3 else None
blob = os.urandom(1 << 20)
JSON = json.dumps({'ok': True, 'items': [{'id': i, 'name': f'item {i}', 'tags': ['a', 'b']} for i in range(200)]}).encode()


class H(http.server.SimpleHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def __init__(self, *a, **k):
        super().__init__(*a, directory=site or '/tmp', **k)

    def log_message(self, *a):
        pass

    def send(self, body, ctype='application/json', code=200, headers=()):
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        for k, v in headers:
            self.send_header(k, v)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        if self.command != 'HEAD':
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        p = self.path.split('?')[0]
        if p == '/json' or p.startswith('/api/'):
            return self.send(JSON)
        if p.startswith('/blob/'):
            data = blob * int(p.split('/')[2])
            rng = self.headers.get('Range')
            if rng and rng.startswith('bytes='):
                a, _, b = rng[6:].partition('-')
                a = int(a); b = int(b) if b else len(data) - 1
                return self.send(data[a:b + 1], 'application/octet-stream', 206,
                                 [('Content-Range', f'bytes {a}-{b}/{len(data)}'), ('Accept-Ranges', 'bytes')])
            return self.send(data, 'application/octet-stream', headers=[('Accept-Ranges', 'bytes'),
                             ('Last-Modified', 'Mon, 01 Jan 2024 00:00:00 GMT')])
        if p == '/gzip':
            if 'gzip' in self.headers.get('Accept-Encoding', ''):
                return self.send(gzip.compress(JSON * 20), headers=[('Content-Encoding', 'gzip')])
            return self.send(JSON * 20)
        if p.startswith('/redirect/'):
            n = int(p.split('/')[2])
            self.send_response(302)
            self.send_header('Location', f'/redirect/{n - 1}' if n > 1 else '/json')
            self.send_header('Content-Length', '0'); self.end_headers(); return
        if p == '/auth':
            if self.headers.get('Authorization') == 'Basic ' + base64.b64encode(b'user:pw').decode():
                return self.send(b'{"auth": true}')
            return self.send(b'no', 'text/plain', 401, [('WWW-Authenticate', 'Basic realm="t"')])
        if p == '/cookie':
            got = self.headers.get('Cookie', '')
            return self.send(json.dumps({'cookie': got}).encode(), headers=[('Set-Cookie', 'sid=abc123; Path=/')])
        if p == '/chunked':
            self.send_response(200); self.send_header('Transfer-Encoding', 'chunked'); self.end_headers()
            for i in range(200):
                c = (b'chunk %d ' % i) * 50
                self.wfile.write(b'%x\r\n%s\r\n' % (len(c), c))
            self.wfile.write(b'0\r\n\r\n'); return
        if p.startswith('/status/'):
            return self.send(b'status', 'text/plain', int(p.split('/')[2]))
        return super().do_GET()

    def do_POST(self):
        n = int(self.headers.get('Content-Length') or 0)
        data = self.rfile.read(n) if n else b''
        if self.headers.get('Transfer-Encoding') == 'chunked':
            while True:
                size = int(self.rfile.readline().strip(), 16)
                if not size:
                    self.rfile.readline(); break
                data += self.rfile.read(size); self.rfile.readline()
        self.send(json.dumps({'len': len(data), 'type': self.headers.get('Content-Type')}).encode())

    do_PUT = do_POST

    def do_DELETE(self):
        self.send(b'{"deleted": true}')


srv = http.server.ThreadingHTTPServer(('127.0.0.1', port), H)
if mode == 'tls':
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain('/tmp/aojit/net/rsa.crt', '/tmp/aojit/net/rsa.key')
    ctx.set_alpn_protocols(['http/1.1'])
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
open(f'/tmp/aojit/net/server_{port}.ready', 'w').close()
srv.serve_forever()

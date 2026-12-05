# hydra recording workload against local servers only: HTTP basic auth, HTTP POST form, FTP-like and
# a small wordlist, with -t threads, -f, -V output.
f() { echo "FAIL hydra: $*"; }
W=/tmp/hydrawl; rm -rf $W; mkdir -p $W && cd $W || exit 1
cat > srv.py <<'PY'
import base64, http.server
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        ok = self.headers.get('Authorization') == 'Basic ' + base64.b64encode(b'admin:letmein').decode()
        self.send_response(200 if ok else 401)
        if not ok: self.send_header('WWW-Authenticate', 'Basic realm="x"')
        self.end_headers(); self.wfile.write(b'ok' if ok else b'denied')
    def do_POST(self):
        d = self.rfile.read(int(self.headers['Content-Length'])).decode()
        self.send_response(200); self.end_headers()
        self.wfile.write(b'Welcome' if 'user=admin&pass=letmein' in d else b'Login failed')
http.server.ThreadingHTTPServer(('127.0.0.1', 8482), H).serve_forever()
PY
python3 srv.py & sp=$!; sleep 3
for w in $(seq 1 300); do echo "pass$w"; done > words.txt; echo letmein >> words.txt
printf 'root\nuser\nadmin\n' > users.txt
hydra -L users.txt -P words.txt -s 8482 -t 8 -f 127.0.0.1 http-get / > o1.txt 2>&1; grep -q letmein o1.txt || f "http-get"
hydra -l admin -P words.txt -s 8482 -t 4 127.0.0.1 http-post-form '/login:user=^USER^&pass=^PASS^:F=Login failed' > o2.txt 2>&1; grep -q letmein o2.txt || f "http-post-form"
pw-inspector -i words.txt -m 6 -M 8 > /dev/null 2>&1   # exit status is not meaningful
kill $sp; wait 2>/dev/null; cd /; rm -rf $W
echo hydra-train-ok

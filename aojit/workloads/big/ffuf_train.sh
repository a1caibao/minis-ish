# ffuf recording workload against a local HTTP server: directory, parameter and vhost fuzzing with
# matchers / filters, JSON output, rate and thread options.
f() { echo "FAIL ffuf: $*"; }
W=/tmp/ffufwl; rm -rf $W; mkdir -p $W/site/admin $W/site/api && cd $W || exit 1
echo ok > site/admin/index.html; echo '{"v":1}' > site/api/index.html; echo hi > site/robots.txt
cat > srv.py <<'PY'
import http.server, os, sys
os.chdir(sys.argv[1])
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path.startswith('/search?q=secret') or self.headers.get('Host', '').startswith('dev.'):
            self.send_response(200); self.end_headers(); self.wfile.write(b'found it'); return
        return super().do_GET()
http.server.ThreadingHTTPServer(('127.0.0.1', 8483), H).serve_forever()
PY
python3 srv.py site & sp=$!; sleep 3
for w in $(seq 1 1500); do echo "dir$w"; done > words.txt; printf 'admin\napi\nrobots.txt\nsecret\ndev\n' >> words.txt
ffuf -s -w words.txt -u http://127.0.0.1:8483/FUZZ -mc 200,301 -t 20 > o1.txt || f dirs; grep -q admin o1.txt || f "dirs result"
ffuf -s -w words.txt -u 'http://127.0.0.1:8483/search?q=FUZZ' -fs 0 -fc 404 -t 10 > o2.txt; grep -q secret o2.txt || f params
ffuf -s -w words.txt -u http://127.0.0.1:8483/ -H 'Host: FUZZ.local' -mr 'found it' -t 10 > o3.txt; grep -q dev o3.txt || f vhost
ffuf -s -w words.txt -u http://127.0.0.1:8483/FUZZ -mc all -fc 404 -o out.json -of json -rate 500 > /dev/null && grep -q '"results"' out.json || f json
kill $sp; wait 2>/dev/null; cd /; rm -rf $W
echo ffuf-train-ok

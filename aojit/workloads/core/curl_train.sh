# libcurl / nghttp2 / curl recording workload, offline: HTTPS (HTTP/1.1, certificate verified against
# a CA bundle), HTTP/2 over TLS (ALPN) and h2c, plain HTTP; the options agents use: JSON APIs, -L,
# -u, cookies, POST/PUT/-F, -I, ranges/-C -, gzip, parallel transfers, -w, config files, file://.
. /tmp/aojit/core/net_common.sh
start_srv 8460 /tmp/aojit/core/net_server.py 8460 tls $SITE
start_srv 8461 /tmp/aojit/core/h2_server.py 8461 tls
start_srv 8462 /tmp/aojit/core/h2_server.py 8462 plain
start_srv 8463 /tmp/aojit/core/net_server.py 8463 plain $SITE
f() { echo "FAIL curl: $*"; }
H=https://localhost:8460; H2=https://localhost:8461; C="curl -sS --fail --cacert $CA --max-time 120"
W=/tmp/curlwl; rm -rf $W; mkdir -p $W; cd $W
for i in 1 2 3 4 5 6 7 8; do $C -o /dev/null -w '%{http_code}' $H/api/$i | grep -q 200 || f "api $i"; done
$C -H 'Accept: application/json' $H/json | python3 -c 'import json,sys; assert len(json.load(sys.stdin)["items"]) == 200' || f json
$C --compressed $H/gzip -o gz.json && [ $(wc -c < gz.json) -gt 100000 ] || f gzip
$C -L $H/redirect/4 | grep -q items || f redirect
$C -u user:pw $H/auth | grep -q true || f auth
curl -sS --cacert $CA -o /dev/null -w '%{http_code}' $H/auth | grep -q 401 || f "auth 401"
$C -c jar -b jar $H/cookie > /dev/null && $C -c jar -b jar $H/cookie | grep -q sid=abc123 || f cookie
seq 1 50000 > body.txt
$C -X POST -H 'Content-Type: application/json' -d '{"a": [1, 2, 3]}' $H/echo | grep -q '"len": 16' || f post
$C --data-binary @body.txt $H/echo | grep -q '"len": 288894' || f data-binary
$C -F file=@body.txt -F name=agent $H/echo | grep -q multipart || f multipart
$C -T body.txt $H/echo | grep -q 288894 || f put
$C -H 'Transfer-Encoding: chunked' --data-binary @body.txt $H/echo | grep -q 288894 || f "chunked upload"
$C -X DELETE $H/x | grep -q deleted || f delete
$C -I $H/blob/1 | grep -qi 'content-length: 1048576' || f head
[ $($C $H/chunked | wc -c) -gt 50000 ] || f chunked
$C -r 0-999 $H/blob/2 -o part && [ $(wc -c < part) = 1000 ] || f range
$C $H/blob/8 -o big && [ $(wc -c < big) = 8388608 ] || f "8 MB download"
head -c 3000000 big > resume && $C -C - -o resume $H/blob/8 && cmp -s resume big || f resume
$C -Z $H/api/1 $H/api/2 $H/api/3 $H/api/4 -o /dev/null -o /dev/null -o /dev/null -o /dev/null || f parallel
$C -w '%{json}' -o /dev/null $H/json | python3 -c 'import json,sys; assert json.load(sys.stdin)["http_code"] == 200' || f write-out
printf 'url = "%s/json"\noutput = "cfg.json"\nsilent\n' $H > curl.cfg; $C -K curl.cfg && grep -q items cfg.json || f config
$C --tlsv1.2 --tls-max 1.2 $H/json > /dev/null || f tls12
$C --ciphers ECDHE-RSA-AES128-GCM-SHA256 --tls-max 1.2 $H/json > /dev/null || f ciphers
curl -sS -k --fail $H/json > /dev/null || f insecure
curl -sS --fail -o /dev/null https://localhost:8460/json 2>/dev/null && f "unverified certificate accepted"
for i in 1 2 3 4 5 6; do $C --http2 -o /dev/null -w '%{http_version}' $H2/json | grep -q 2 || f "h2 $i"; done
$C --http2 $H2/blob/40 -o h2big && [ $(wc -c < h2big) = 2621440 ] || f "h2 download"
$C --http2 --data-binary @body.txt $H2/echo | grep -q 288894 || f "h2 post"
$C --http2 -Z $H2/json $H2/blob/2 $H2/json $H2/blob/3 -o /dev/null -o /dev/null -o /dev/null -o /dev/null || f "h2 multiplex"
curl -sS --fail --max-time 60 --http2-prior-knowledge http://127.0.0.1:8462/json | grep -q items || f h2c
curl -sS --fail --max-time 60 http://127.0.0.1:8463/p3.html | grep -q 'page 3' || f http
curl -sS --fail --max-time 60 --retry 2 http://127.0.0.1:8463/docs/d5.txt -o /dev/null || f retry
curl -sS --fail file:///etc/os-release | grep -q Alpine || f file
curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1:8463/status/503 | grep -q 503 || f status
curl --version | head -1
stop_all; cd /; rm -rf $W
echo curl-train-ok

# GNU wget recording workload, offline: HTTPS with a CA bundle, a recursive mirror of a local site,
# -c resume, -N, --post-data, headers, auth, -i url list, --spider, quiet/progress output.
. /tmp/aojit/core/net_common.sh
start_srv 8470 /tmp/aojit/core/net_server.py 8470 tls $SITE
start_srv 8471 /tmp/aojit/core/net_server.py 8471 plain $SITE
f() { echo "FAIL wget: $*"; }
G="wget --ca-certificate=$CA -T 60 -t 2"; H=https://localhost:8470; P=http://127.0.0.1:8471
W=/tmp/wgetwl; rm -rf $W; mkdir -p $W; cd $W
for i in 1 2 3 4 5 6; do $G -q -O - $H/api/$i | grep -q items || f "api $i"; done
$G -q -O blob $H/blob/6 && [ $(wc -c < blob) = 6291456 ] || f download
head -c 2000000 blob > part; mv part blob.c; $G -q -c -O blob.c $H/blob/6 && cmp -s blob blob.c || f continue
$G -q -O - --post-data 'a=1&b=2' $H/echo | grep -q '"len": 7' || f post
$G -q -O - --post-file=blob.c $H/echo | grep -q 6291456 || f post-file
$G -q -O - --header 'Accept: application/json' --header 'X-Agent: wl' $H/json > /dev/null || f header
$G -q -O - --user=user --password=pw --auth-no-challenge $H/auth | grep -q true || f auth
$G -q -O - --save-cookies jar --keep-session-cookies $H/cookie > /dev/null && $G -q -O - --load-cookies jar $H/cookie | grep -q sid || f cookies
$G -q -O - $H/redirect/3 | grep -q items || f redirect
$G -q --spider $H/json || f spider
$G -q -O - --compression=auto $H/gzip | grep -q items || f compression
$G -q -S -O /dev/null $H/blob/1 2> hdr.txt; grep -qi 'content-length' hdr.txt || f "server response"
$G --progress=dot:mega -O /dev/null $H/blob/4 2> prog.txt || f progress
wget -q -O /dev/null https://localhost:8470/json 2>/dev/null && f "unverified certificate accepted"
for i in 1 2 3 4 5 6 7 8; do echo "$P/docs/d$i.txt"; done > urls.txt; wget -q -T 60 -i urls.txt -P list && [ $(ls list | wc -l) = 8 ] || f "url list"
wget -q -T 60 -r -np -l inf -k -p -P mirror $P/index.html; [ $(find mirror -type f | wc -l) -gt 60 ] || f "recursive mirror ($(find mirror -type f | wc -l) files)"
$G -q -r -np -l 2 -P mirror2 $H/index.html; [ $(find mirror2 -type f | wc -l) -gt 5 ] || f "https mirror"
wget -q -T 60 -N $P/docs/d1.txt && wget -q -T 60 -N $P/docs/d1.txt || f timestamping
wget -q -T 60 -O - $P/status/404 2>/dev/null && f "404 accepted"
wget --version | head -1
stop_all; cd /; rm -rf $W
echo wget-train-ok

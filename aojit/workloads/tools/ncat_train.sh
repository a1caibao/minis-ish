# nmap-ncat (ncat) recording workload over loopback: listen/connect, file transfer, HTTP by hand,
# --exec, keep-open broker, -z.
f() { echo "FAIL ncat: $*"; }
W=/tmp/ncatwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
head -c 3000000 /dev/urandom > blob
python3 -m http.server 8480 --bind 127.0.0.1 > /dev/null 2>&1 & hp=$!; sleep 3
for i in 1 2 3; do
    ncat -l 127.0.0.1 9002 > ngot$i & lp=$!; sleep 1; ncat --send-only 127.0.0.1 9002 < blob; wait $lp; cmp -s blob ngot$i || f "transfer $i"
done
printf 'GET / HTTP/1.0\r\nHost: x\r\n\r\n' | ncat -w 5 127.0.0.1 8480 | head -1 | grep -q 200 || f "http"
ncat -l 127.0.0.1 9004 --exec '/bin/cat' & ep=$!; sleep 1; echo echoed | ncat -w 3 127.0.0.1 9004 | grep -q echoed || f "exec"; kill $ep 2>/dev/null
ncat -l 127.0.0.1 9005 --keep-open --broker & bp=$!; sleep 1
for i in 1 2 3 4 5; do echo "msg $i" | ncat -w 1 --send-only 127.0.0.1 9005; done; kill $bp 2>/dev/null
ncat -z 127.0.0.1 8480 || f "-z"
kill $hp; wait 2>/dev/null; cd /; rm -rf $W
echo ncat-train-ok

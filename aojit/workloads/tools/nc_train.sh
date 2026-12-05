# netcat-openbsd (nc) and nmap-ncat (ncat) recording workload over loopback: listen/connect, file
# transfer, -z port scans, UDP, HTTP by hand, -e/--exec, keep-open broker.
f() { echo "FAIL nc: $*"; }
W=/tmp/ncwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
head -c 3000000 /dev/urandom > blob
python3 -m http.server 8480 --bind 127.0.0.1 > /dev/null 2>&1 & hp=$!; sleep 3
for i in 1 2 3; do
    nc -l 127.0.0.1 9001 > got$i & lp=$!; sleep 1; nc -N 127.0.0.1 9001 < blob; wait $lp; cmp -s blob got$i || f "nc transfer $i"
    ncat -l 127.0.0.1 9002 > ngot$i & lp=$!; sleep 1; ncat --send-only 127.0.0.1 9002 < blob; wait $lp; cmp -s blob ngot$i || f "ncat transfer $i"
done
nc -z -w 2 127.0.0.1 8480 || f "nc -z open"; nc -z -w 1 127.0.0.1 9 && f "nc -z closed port"
nc -zv -w 1 127.0.0.1 8470-8490 2>&1 | grep -q succeeded || f "nc range scan"
printf 'GET / HTTP/1.0\r\nHost: x\r\n\r\n' | nc -w 5 127.0.0.1 8480 | head -1 | grep -q 200 || f "nc http"
printf 'GET / HTTP/1.0\r\nHost: x\r\n\r\n' | ncat -w 5 127.0.0.1 8480 | head -1 | grep -q 200 || f "ncat http"
nc -u -l 127.0.0.1 9003 > udp & up=$!; sleep 1; echo udp-data | nc -u -w 1 127.0.0.1 9003; sleep 1; kill $up 2>/dev/null; grep -q udp-data udp || f "nc udp"
ncat -l 127.0.0.1 9004 --exec '/bin/cat' & ep=$!; sleep 1; echo echoed | ncat -w 3 127.0.0.1 9004 | grep -q echoed || f "ncat exec"; kill $ep 2>/dev/null
ncat -l 127.0.0.1 9005 --keep-open --broker & bp=$!; sleep 1
for i in 1 2 3 4 5; do echo "msg $i" | ncat -w 1 --send-only 127.0.0.1 9005; done; kill $bp 2>/dev/null
ncat -z 127.0.0.1 8480 || f "ncat -z"
kill $hp; wait 2>/dev/null; cd /; rm -rf $W
echo nc-train-ok

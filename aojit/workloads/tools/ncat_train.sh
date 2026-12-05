# nmap-ncat (ncat) recording workload over loopback, listen side: receive a file, --exec, --sh-exec
# as a tiny HTTP server, keep-open / broker with several clients, UDP listen. Clients are
# OpenBSD nc and python3.
# Connect mode does not work on ish: every outgoing ncat connection ends with
# "Ncat: Bad file descriptor." (the nsock connect event errors with EBADF) whatever the nsock engine
# (epoll, poll, select), so connect-mode runs are only tried once each, unchecked. Listen mode does
# not use nsock's connect path and works.
f() { echo "FAIL ncat: $*"; }
W=/tmp/ncatwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
head -c 3000000 /dev/urandom > blob
# send <port> <file|-> [keep]: connect (retrying), send, then read the reply until EOF. With "keep"
# the write side stays open (ncat --exec / --sh-exec close the session on a half-close) and the reply
# is read until EOF or 3 s of silence.
send() { python3 -c "
import socket, sys, time
for t in range(20):
    try: s = socket.create_connection(('127.0.0.1', int(sys.argv[1]))); break
    except OSError: time.sleep(0.5)
s.sendall(open(sys.argv[2], 'rb').read() if sys.argv[2] != '-' else sys.stdin.buffer.read())
if len(sys.argv) > 3: s.settimeout(3)
else: s.shutdown(socket.SHUT_WR)
out = b''
try:
    while True:
        b = s.recv(65536)
        if not b: break
        out += b
except socket.timeout: pass
sys.stdout.buffer.write(out)" "$@"; }
for i in 1 2 3; do
    ncat -l --recv-only 127.0.0.1 9002 > ngot$i & lp=$!
    send 9002 blob > /dev/null; wait $lp; cmp -s blob ngot$i || f "receive $i"
done
ncat -l 127.0.0.1 9003 --recv-only > ngot4 & lp=$!; sleep 1
nc -N -w 5 127.0.0.1 9003 < blob; wait $lp; cmp -s blob ngot4 || f "receive from nc"
ncat -l 127.0.0.1 9004 --exec /bin/cat & ep=$!
echo echoed | send 9004 - keep | grep -q echoed || f exec; kill $ep 2>/dev/null
ncat -l 127.0.0.1 9006 --keep-open --sh-exec 'read l; printf "HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\nhello %s\n" "$l"' & hp=$!
for i in 1 2 3; do printf 'GET /%s HTTP/1.0\r\n\r\n' $i | send 9006 - keep | head -1 | grep -q 200 || f "sh-exec $i"; done
kill $hp 2>/dev/null
ncat -l 127.0.0.1 9005 --keep-open --broker > /dev/null & bp=$!; sleep 1
for i in 1 2 3 4 5; do echo "msg $i" | nc -N -w 2 127.0.0.1 9005 > /dev/null; done; kill $bp 2>/dev/null
ncat -l 127.0.0.1 9007 --keep-open --max-conns 4 --allow 127.0.0.1 --recv-only > keep.txt & kp=$!; sleep 1
for i in 1 2 3; do echo "line $i" | nc -N -w 2 127.0.0.1 9007; done; sleep 1; kill $kp 2>/dev/null
grep -q 'line 3' keep.txt || f keep-open
ncat -u -l 127.0.0.1 9008 --recv-only > udp.txt & up=$!; sleep 1
echo udp-hello | nc -u -w 1 127.0.0.1 9008; sleep 1; kill $up 2>/dev/null
grep -q udp-hello udp.txt || echo "WARN ncat: udp listen"
python3 -m http.server 8480 --bind 127.0.0.1 > /dev/null 2>&1 & sp=$!; sleep 2
printf 'GET / HTTP/1.0\r\n\r\n' | ncat -w 5 127.0.0.1 8480 > /dev/null 2>&1 || echo "WARN ncat: connect mode (unchecked, EBADF on ish)"
ncat -z 127.0.0.1 8480 > /dev/null 2>&1 || echo "WARN ncat: -z (unchecked)"
kill $sp 2>/dev/null; wait 2>/dev/null; cd /; rm -rf $W
echo ncat-train-ok

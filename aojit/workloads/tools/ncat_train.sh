# nmap-ncat (ncat) recording workload over loopback. Only the listen modes that work on ish:
# --exec, --sh-exec, --keep-open and --broker. Clients are OpenBSD nc and python3.
# Not used, because they fail on ish (2026-12-05):
# - connect mode: every outgoing ncat connection ends with "Ncat: Bad file descriptor." (the nsock
#   connect event errors with EBADF) under every nsock engine (epoll, poll, select);
# - a single-connection listen (ncat -l without --keep-open/--exec/--broker): the connection is reset
#   and nothing is received (receive 1-3 / receive from nc in run 47526105073).
f() { echo "FAIL ncat: $*"; }
W=/tmp/ncatwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
head -c 200000 /dev/urandom | base64 > text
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

# --exec: an echo server through /bin/cat, one session per client (--keep-open)
ncat -l 127.0.0.1 9004 --keep-open --exec /bin/cat & ep=$!
for i in 1 2 3 4 5; do echo "echoed $i" | send 9004 - keep | grep -q "echoed $i" || f "exec $i"; done
kill $ep 2>/dev/null

# --exec with a filter that transforms the stream (tr), plus --max-conns / --allow
ncat -l 127.0.0.1 9010 --keep-open --max-conns 4 --allow 127.0.0.1 --exec '/usr/bin/tr a-z A-Z' & tp=$!
for i in 1 2 3; do echo "upper $i" | send 9010 - keep | grep -q "UPPER $i" || f "exec tr $i"; done
kill $tp 2>/dev/null

# --sh-exec: a tiny HTTP server
ncat -l 127.0.0.1 9006 --keep-open --sh-exec 'read l; printf "HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\nhello %s\n" "$l"' & hp=$!
for i in 1 2 3 4 5 6; do printf 'GET /%s HTTP/1.0\r\n\r\n' $i | send 9006 - keep | head -1 | grep -q 200 || f "sh-exec $i"; done
kill $hp 2>/dev/null

# --sh-exec: line counter over a larger text body (unchecked size, checked reply)
ncat -l 127.0.0.1 9011 --keep-open --sh-exec 'head -n 50 | wc -l' & wp=$!
for i in 1 2 3; do head -n 50 text | send 9011 - keep | grep -q 50 || f "sh-exec wc $i"; done
kill $wp 2>/dev/null

# --broker: several clients through the connection broker
ncat -l 127.0.0.1 9005 --keep-open --broker > /dev/null & bp=$!; sleep 1
for i in 1 2 3 4 5 6 7 8; do echo "msg $i" | nc -N -w 2 127.0.0.1 9005 > /dev/null; done; kill $bp 2>/dev/null

# --keep-open receive: lines and text from several nc clients
ncat -l 127.0.0.1 9007 --keep-open --max-conns 4 --allow 127.0.0.1 --recv-only > keep.txt & kp=$!; sleep 1
for i in 1 2 3 4 5; do echo "line $i" | nc -N -w 2 127.0.0.1 9007; done
nc -N -w 5 127.0.0.1 9007 < text; sleep 2; kill $kp 2>/dev/null
grep -q 'line 5' keep.txt || f keep-open
[ "$(wc -c < keep.txt)" -gt 200000 ] || echo "WARN ncat: keep-open text body short (unchecked)"

wait 2>/dev/null; cd /; rm -rf $W
echo ncat-train-ok

# nmap recording workload over loopback (unprivileged TCP connect scans): port ranges, top ports,
# NSE scripts (http-title, http-headers, banner), output formats, timing, ping-only.
# No -sV / -A: service detection fails on ish ("Unexpected error in NSE_TYPE_READ callback.
# Error code: 22 (Invalid argument)" from nsock, then QUITTING!), so it is only tried once, unchecked.
f() { echo "FAIL nmap: $*"; }
W=/tmp/nmapwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
python3 -m http.server 8481 --bind 127.0.0.1 > /dev/null 2>&1 & p1=$!
python3 -c "
import socket
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(('127.0.0.1', 2121)); s.listen(8)
while True:
    c, _ = s.accept()
    try: c.sendall(b'220 test FTP server ready\r\n')
    except OSError: pass
    c.close()" 2>/dev/null & p2=$!
sleep 3
nmap -sT -Pn -p 1-2000 127.0.0.1 > o1.txt || f "connect scan"
grep -q '2121/tcp *open' o1.txt || f "connect scan result"
nmap -sT -Pn -p 8481,2121,9 -T4 127.0.0.1 > o2.txt || f "port list"; grep -q '8481/tcp *open' o2.txt || f "port list result"
nmap -sT -Pn -p 8481 --script http-title,http-headers 127.0.0.1 > o3.txt 2>&1 || echo "WARN nmap: nse http (unchecked)"
nmap -sT -Pn -p 2121 --script banner 127.0.0.1 > /dev/null 2>&1 || echo "WARN nmap: nse banner (unchecked)"
nmap -sT -Pn -T4 --top-ports 200 -oX o.xml -oN o.nmap -oG o.gnmap 127.0.0.1 > /dev/null && grep -q '<nmaprun' o.xml || f outputs
nmap -sT -Pn -p 1-1000 --open -v --reason 127.0.0.1 > /dev/null || f verbose
nmap -sT -Pn -p 8481,2121 -sV --version-light 127.0.0.1 > /dev/null 2>&1 || echo "WARN nmap: -sV (unchecked, fails on ish)"
nmap --nsock-engine poll -sT -Pn -p 8481 -sV --version-light 127.0.0.1 > /dev/null 2>&1 || echo "WARN nmap: -sV poll engine (unchecked)"
nmap -sn -Pn 127.0.0.1 > /dev/null || f "-sn"
nmap -n -sL 127.0.0.0/30 > /dev/null || f "-sL"
nmap --iflist > /dev/null 2>&1
kill $p1 $p2 2>/dev/null; wait 2>/dev/null; cd /; rm -rf $W
echo nmap-train-ok

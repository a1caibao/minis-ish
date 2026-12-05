# nmap recording workload over loopback (unprivileged connect scans): port ranges, -sV service
# detection, scripts (NSE: http-title, banner, ssl-cert), output formats, timing.
f() { echo "FAIL nmap: $*"; }
W=/tmp/nmapwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
python3 -m http.server 8481 --bind 127.0.0.1 > /dev/null 2>&1 & p1=$!
python3 -c "
import socket, threading
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(('127.0.0.1', 2121)); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b'220 test FTP server ready\r\n'); c.close()" & p2=$!
sleep 3
nmap -sT -Pn -p 1-2000 127.0.0.1 > o1.txt || f "connect scan"
nmap -sT -Pn -p 8481,2121 -sV 127.0.0.1 > o2.txt || f "-sV"; grep -qi http o2.txt || f "-sV result"
nmap -sT -Pn -p 8481 --script http-title,http-headers 127.0.0.1 > o3.txt || f nse
nmap -sT -Pn -p 2121 --script banner 127.0.0.1 > /dev/null || f banner
nmap -sT -Pn -T4 --top-ports 200 -oX o.xml -oN o.nmap -oG o.gnmap 127.0.0.1 > /dev/null && grep -q '<nmaprun' o.xml || f outputs
nmap -sT -Pn -p 8481 -A 127.0.0.1 > /dev/null 2>&1
nmap -sn -Pn 127.0.0.1 > /dev/null || f "-sn"
nmap --iflist > /dev/null 2>&1
kill $p1 $p2; wait 2>/dev/null; cd /; rm -rf $W
echo nmap-train-ok

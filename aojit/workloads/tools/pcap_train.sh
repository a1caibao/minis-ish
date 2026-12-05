# libpcap / tcpdump recording workload, offline: tcpdump reads generated pcap files (TCP/HTTP, UDP/DNS,
# ICMP, IPv6) with filters (BPF compile), -n/-v/-X/-A/-e, -w/-r round trips, -c, and live capture on lo
# when the kernel allows it.
f() { echo "FAIL pcap: $*"; }
W=/tmp/pcapwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
python3 - <<'PY' || f gen
import random, struct
random.seed(4)
def csum(b):
    if len(b) % 2: b += b'\0'
    s = sum(struct.unpack('!%dH' % (len(b) // 2), b)); s = (s >> 16) + (s & 0xffff); return ~(s + (s >> 16)) & 0xffff
def ip(src, dst, proto, payload):
    h = struct.pack('!BBHHHBBH4s4s', 0x45, 0, 20 + len(payload), random.randint(0, 65535), 0, 64, proto, 0, bytes(src), bytes(dst))
    return h[:10] + struct.pack('!H', csum(h)) + h[12:] + payload
def eth(p, t=0x0800): return b'\x02\0\0\0\0\x01\x02\0\0\0\0\x02' + struct.pack('!H', t) + p
pk = []
for i in range(3000):
    a, b = [10, 0, 0, 1 + i % 20], [93, 184, 216, 34]
    k = i % 4
    if k == 0:
        data = (b'GET /api/%d HTTP/1.1\r\nHost: example.com\r\nUser-Agent: curl\r\n\r\n' % i)
        seg = struct.pack('!HHIIBBHHH', 40000 + i % 1000, 80, i, 0, 0x50, 0x18, 65535, 0, 0) + data
        pk.append(eth(ip(a, b, 6, seg)))
    elif k == 1:
        q = struct.pack('!HHHHHH', i, 0x0100, 1, 0, 0, 0) + b'\x07example\x03com\x00' + struct.pack('!HH', 1, 1)
        pk.append(eth(ip(a, [8, 8, 8, 8], 17, struct.pack('!HHHH', 50000 + i % 100, 53, 8 + len(q), 0) + q)))
    elif k == 2:
        pk.append(eth(ip(a, b, 1, struct.pack('!BBHHH', 8, 0, 0, i, 1) + b'ping' * 8)))
    else:
        seg = struct.pack('!HHIIBBHHH', 443, 40000 + i % 1000, i * 7, i, 0x50, 0x10 | (0x02 if i % 40 == 3 else 0), 65535, 0, 0) + bytes(random.getrandbits(8) for _ in range(200))
        pk.append(eth(ip(b, a, 6, seg)))
with open('t.pcap', 'wb') as f:
    f.write(struct.pack('<IHHiIII', 0xa1b2c3d4, 2, 4, 0, 0, 65535, 1))
    for n, p in enumerate(pk):
        f.write(struct.pack('<IIII', 1700000000 + n // 100, (n % 100) * 10000, len(p), len(p)) + p)
PY
for opt in "-n" "-nn -v" "-nn -e" "-X" "-A" "-tttt -q" "-vvv -c 200"; do tcpdump $opt -r t.pcap > /dev/null 2>&1 || f "tcpdump $opt"; done
for flt in "tcp port 80" "udp and port 53" "icmp" "host 10.0.0.5" "net 10.0.0.0/24 and not port 443" "tcp[tcpflags] & tcp-syn != 0" \
           "greater 200" "src port 443 and dst net 10.0.0.0/8" "ip proto 17 or ip proto 1" "tcp and (port 80 or port 8080)"; do
    tcpdump -nn -r t.pcap "$flt" 2>/dev/null | wc -l > /dev/null || f "filter $flt"
done
tcpdump -nn -r t.pcap -w http.pcap 'tcp port 80' 2>/dev/null && tcpdump -nn -r http.pcap 2>/dev/null | grep -c HTTP > /dev/null || f "write/read"
tcpdump -d 'tcp port 80 and host 1.2.3.4' > /dev/null || f "bpf dump"
tcpdump -D > /dev/null 2>&1
timeout 5 tcpdump -nn -i lo -c 5 > /dev/null 2>&1 & sleep 1; ping -c 3 127.0.0.1 > /dev/null 2>&1; wait
cd /; rm -rf $W
echo pcap-train-ok

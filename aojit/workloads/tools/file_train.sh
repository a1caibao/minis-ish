# libmagic recording workload: file(1) over the system tree (ELF, scripts, text, archives, images,
# compressed data), with -i/--mime, -z, -b, -L and many files per call.
f() { echo "FAIL file: $*"; }
W=/tmp/filewl; rm -rf $W; mkdir -p $W && cd $W || exit 1
python3 -c "
import gzip, io, json, struct, zipfile, zlib
open('a.json', 'w').write(json.dumps({'a': list(range(100))}))
open('a.gz', 'wb').write(gzip.compress(b'x' * 10000))
z = zipfile.ZipFile('a.zip', 'w'); z.writestr('x.txt', 'hello'); z.close()
png = b'\x89PNG\r\n\x1a\n' + struct.pack('>I', 13) + b'IHDR' + struct.pack('>IIBBBBB', 16, 16, 8, 2, 0, 0, 0)
open('a.png', 'wb').write(png + struct.pack('>I', zlib.crc32(png[12:29])) + b'\x00' * 20)
open('a.html', 'w').write('<!DOCTYPE html><html><body>x</body></html>')
open('a.py', 'w').write('#!/usr/bin/env python3\nprint(1)\n')
open('a.xml', 'w').write('<?xml version=\"1.0\"?><r/>')" || f gen
tar cf a.tar a.json a.py; xz -k -c a.tar > a.tar.xz
for i in 1 2 3; do file * > /dev/null || f "local files"; done
file -i * > /dev/null; file -b --mime-type a.png | grep -q image/png || f mime
file -z a.gz a.tar.xz > /dev/null || f "-z"
file /usr/bin/* /usr/lib/*.so* 2>/dev/null | grep -c ELF > /dev/null || f elf
file -L /bin/sh /usr/bin/python3 > /dev/null || f "-L"
find /usr/lib/python3.12 -type f | head -1500 | xargs file -b | sort | uniq -c | sort -rn | head -5 > /dev/null || f tree
find /etc /usr/share -type f 2>/dev/null | head -1500 | xargs file > /dev/null 2>&1
python3 -c "import subprocess; print(subprocess.run(['file', '-b', '-'], input=b'\x7fELF\x02\x01\x01' + b'\x00' * 60, capture_output=True).stdout)" > /dev/null
cd /; rm -rf $W
echo file-train-ok

# liblzma recording workload: the xz CLI (levels, -e, threads, lzma/raw formats, list, test, pipes)
# and python's lzma module.
f() { echo "FAIL xz: $*"; }
W=/tmp/xzwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
tar -C /usr/lib/python3.12 -cf src.tar json email http logging
head -c 3000000 /dev/urandom > rand.bin
for lvl in 0 2 6 9; do xz -k -c -$lvl src.tar > s$lvl.xz && xz -dc s$lvl.xz | cmp -s - src.tar || f "level $lvl"; done
xz -k -c -6e src.tar > se.xz && xz -t se.xz && xz -l se.xz > /dev/null || f "extreme/test/list"
xz -k -c -T0 -6 src.tar > st.xz && xz -dc -T0 st.xz | cmp -s - src.tar || f threads
xz -k -c -1 rand.bin | xz -dc | cmp -s - rand.bin || f random
xz -k -c --format=lzma src.tar > s.lzma && unlzma -c s.lzma | cmp -s - src.tar || f lzma
xz -c --format=raw --lzma2=preset=3,dict=1MiB src.tar | xz -dc --format=raw --lzma2=dict=1MiB | cmp -s - src.tar || f raw
xz -c --x86 --lzma2 src.tar | xz -dc | cmp -s - src.tar || f bcj
cat src.tar | xz -3 | xz -d | wc -c | grep -q "$(wc -c < src.tar)" || f pipe
python3 - <<'PY' || f python
import lzma, os
d = open('src.tar', 'rb').read()
for fmt, kw in ((lzma.FORMAT_XZ, {'preset': 6}), (lzma.FORMAT_ALONE, {'preset': 2}),
                (lzma.FORMAT_RAW, {'filters': [{'id': lzma.FILTER_DELTA, 'dist': 4}, {'id': lzma.FILTER_LZMA2, 'preset': 1}]})):
    c = lzma.compress(d, format=fmt, **kw)
    assert lzma.decompress(c, format=fmt, **({'filters': kw['filters']} if 'filters' in kw else {})) == d
with lzma.open('p.xz', 'wb', check=lzma.CHECK_SHA256) as w:
    for i in range(0, len(d), 65536): w.write(d[i:i + 65536])
with lzma.open('p.xz') as r: assert r.read() == d
dec = lzma.LZMADecompressor(); c = lzma.compress(d)
out = b''.join(dec.decompress(c[i:i + 4096]) for i in range(0, len(c), 4096)); assert out == d
PY
cd /; rm -rf $W
echo xz-train-ok

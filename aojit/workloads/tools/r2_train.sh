# radare2 recording workload: analysis and disassembly of system ELF files the way agents script r2
# (r2 -q -c ...): aaa, afl, pdf, iz/ii/iE/iS, search, xrefs, rabin2/rasm2/rahash2/radiff2.
f() { echo "FAIL r2: $*"; }
for b in /bin/busybox /usr/lib/libr_util.so.5.9.8 /lib/ld-musl-aarch64.so.1; do
    r2 -q -e scr.color=0 -e bin.cache=true -c 'aaa; afl~?; s main; pdf @ main~?; afl,; izq~?; iiq~?; iE~?; iS; pd 200 @ entry0 > /dev/null; /x 1f2003d5; axt @ sym.imp.malloc~?; agf @ entry0 > /dev/null' $b > /dev/null 2>&1 || f "r2 $b"
done
r2 -q -c 'aa; afl' /usr/bin/r2 > /dev/null 2>&1 || f "r2 aa"
rabin2 -I -i -e -z /bin/busybox > /dev/null || f rabin2
rabin2 -j -s /lib/ld-musl-aarch64.so.1 | head -c 1000 > /dev/null || f "rabin2 json"
rasm2 -a arm -b 64 'mov x0, 1; add x1, x0, x2; ret' > /dev/null && rasm2 -a arm -b 64 -d 'e0031faa' > /dev/null || f rasm2
rahash2 -a md5,sha256,crc32 /bin/busybox > /dev/null || f rahash2
radiff2 -s /bin/busybox /bin/busybox > /dev/null 2>&1
echo r2-train-ok

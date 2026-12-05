# lld recording workload. On Alpine /usr/bin/lld and /usr/bin/ld.lld are small separate drivers
# (68-138 KB, not symlinks); the ELF linker itself is /usr/lib/liblldELF.so.19.1 (lld-libs), so the
# image is of liblldELF. The input objects are made with llc (libLLVM) and kept in
# /var/tmp/aojit-lld, which survives from the dry run to the recording run on the same rootfs:
# the recording run then mostly runs ld.lld, not libLLVM, which would otherwise fill ish's fixed
# 120 MB JIT code region first (llvm_train.sh).
f() { echo "FAIL lld: $*"; }
P=/var/tmp/aojit-lld; mkdir -p $P/obj && cd $P || exit 1
B=/usr/lib/llvm19/bin; export PATH=$B:$PATH
if [ ! -s obj/done ]; then
    python3 - <<'PY' || f gen
for m in range(24):
    fns = []
    for k in range(100):
        fns.append(f'''
@g{m}_{k} = global [16 x i64] zeroinitializer, align 8
@s{m}_{k} = private unnamed_addr constant [12 x i8] c"m{m:02d}f{k:02d}xxxxx\\00"
define i64 @f{m}_{k}(i64 %n) {{
entry:
  %p = getelementptr [16 x i64], ptr @g{m}_{k}, i64 0, i64 {k % 16}
  %v = load i64, ptr %p
  %q = ptrtoint ptr @s{m}_{k} to i64
  %a = add i64 %v, %n
  %b = xor i64 %a, %q
  store i64 %b, ptr %p
  %c = call i64 @f{m}_{(k + 7) % 100}x(i64 %b)
  %d = call i64 @f{(m + 1) % 24}_{k}x(i64 %c)
  ret i64 %d
}}
define weak i64 @f{m}_{k}x(i64 %n) {{
  %r = mul i64 %n, {k + 3}
  ret i64 %r
}}''')
    decl = '\n'.join(f'declare i64 @f{(m + 1) % 24}_{k}x(i64)' for k in range(100))
    start = ''
    if m == 0:
        start = '''
define void @_start() {
  %r = call i64 @f0_0(i64 7)
  ret void
}'''
    open(f'obj/m{m}.ll', 'w').write('target triple = "aarch64-unknown-linux-musl"\n' + decl + '\n' + '\n'.join(fns) + start)
PY
    for m in $(seq 0 23); do llc -O1 -filetype=obj -function-sections -data-sections obj/m$m.ll -o obj/m$m.o || f "llc $m"; done
    llvm-ar rcs obj/libm.a obj/m1[0-9].o || f ar
    ls obj/*.o | wc -l > obj/done
fi
O="obj/m0.o obj/m1.o obj/m2.o obj/m3.o obj/m4.o obj/m5.o obj/m6.o obj/m7.o obj/m8.o obj/m9.o obj/m2[0-3].o"
for i in 1 2 3; do
    ld.lld -o app$i $O obj/libm.a -e _start --gc-sections || f "static link $i"
done
ld.lld -o app-pie -pie $O obj/libm.a -e _start --icf=all --print-gc-sections -Map app.map > /dev/null || f "pie link"
ld.lld -shared -o libm.so obj/m*.o --hash-style=gnu --build-id=sha1 -soname libm.so || f "shared link"
ld.lld -o app-dyn $O obj/libm.a -e _start -pie --as-needed libm.so -rpath /tmp > /dev/null 2>&1 || echo "WARN lld: dynamic link"
ld.lld -r -o merged.o obj/m1[0-9].o || f "relocatable link"
ld.lld -o app-s $O merged.o -e _start -s -O2 --gc-sections --threads=1 || f "stripped link"
printf 'SECTIONS { . = 0x200000; .text : { *(.text*) } .data : { *(.data*) *(.bss*) } }\n' > t.lds
ld.lld -T t.lds -o app-lds $O obj/libm.a -e _start || f "linker script"
llvm-readelf -h app1 > /dev/null && llvm-readelf -d libm.so | grep -q SONAME || f "linked elf"
rm -f app* libm.so merged.o t.lds
echo lld-train-ok

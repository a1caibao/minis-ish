# libLLVM / lld recording workload: generate LLVM IR, optimize with opt (O1-O3), compile with llc,
# assemble/disassemble with llvm-mc / llvm-objdump, link ELF objects with ld.lld, inspect with
# llvm-nm / llvm-readelf / llvm-dwarfdump.
f() { echo "FAIL llvm: $*"; }
W=/tmp/llvmwl; rm -rf $W; mkdir -p $W && cd $W || exit 1
B=/usr/lib/llvm19/bin; export PATH=$B:$PATH
python3 - <<'PY' || f gen
fns = []
for k in range(60):
    fns.append(f'''
define i64 @f{k}(i64 %n) {{
entry:
  br label %loop
loop:
  %i = phi i64 [0, %entry], [%i.next, %body]
  %acc = phi i64 [{k}, %entry], [%acc.next, %body]
  %c = icmp slt i64 %i, %n
  br i1 %c, label %body, label %exit
body:
  %m = mul i64 %i, {k + 3}
  %x = xor i64 %acc, %m
  %r = urem i64 %x, 1000003
  %acc.next = add i64 %r, %i
  %i.next = add i64 %i, 1
  br label %loop
exit:
  ret i64 %acc
}}''')
calls = '\n'.join(f'  %v{k} = call i64 @f{k}(i64 %n)\n  %s{k + 1} = add i64 %s{k}, %v{k}' for k in range(60))
main = f'''
define i64 @entry(i64 %n) {{
  %s0 = add i64 0, 0
{calls}
  ret i64 %s60
}}
define void @_start() {{
  %r = call i64 @entry(i64 1000)
  ret void
}}'''
open('m.ll', 'w').write('target triple = "aarch64-unknown-linux-musl"\n' + '\n'.join(fns) + main)
PY
for o in O1 O2 O3 Os; do opt -$o m.ll -S -o m.$o.ll || f "opt $o"; done
opt -passes='default<O2>' -print-after-all m.ll -disable-output 2> /dev/null; opt -O2 m.ll -o m.bc || f bitcode
llvm-dis m.bc -o - | head -5 > /dev/null; llvm-as m.O2.ll -o m2.bc || f "as/dis"
for t in aarch64 x86_64 riscv64; do llc -O2 -mtriple=$t-unknown-linux m.O2.ll -o m.$t.s || f "llc $t"; done
llc -O3 -filetype=obj m.O3.ll -o m.o && llc -O0 -filetype=obj m.ll -o m0.o || f "llc obj"
llvm-mc -triple=aarch64 -filetype=obj m.aarch64.s -o mc.o && llvm-objdump -d mc.o | wc -l > /dev/null || f "mc/objdump"
llvm-nm m.o > /dev/null && llvm-readelf -a m.o > /dev/null && llvm-size m.o > /dev/null || f inspect
for i in 1 2 3; do ld.lld -o app$i m.o m0.o --gc-sections -e _start 2>/dev/null || ld.lld -o app$i m.o -e _start || f "lld link $i"; done
ld.lld -shared -o libm.so m.o --hash-style=gnu || f "lld shared"
ld.lld -r -o merged.o m.o mc.o 2>/dev/null
llvm-readelf -h app1 > /dev/null || f "linked elf"
cd /; rm -rf $W
echo llvm-train-ok

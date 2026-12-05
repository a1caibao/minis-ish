#!/bin/sh
# SPDX-License-Identifier: MIT
# In a fresh alpine:3.21 aarch64 container: install radare2 5.9.8 from Alpine,
# unpack rea-r2ghidra-*.tar.zst at /, and check that `pdg` (Ghidra decompiler)
# produces C for a gcc-built aarch64 ELF and for clang-built x86-64, x86 (i386)
# and ARM Thumb-2 objects (one per shipped SLEIGH family). Writes
# $OUT/r2ghidra-test.txt.
# usage: test-r2ghidra.sh <rea-r2ghidra-...tar.zst>
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/UPSTREAM"
TARBALL=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
OUT=${OUT:-$(dirname "$TARBALL")}
mkdir -p "$OUT"
LOG=$OUT/r2ghidra-test.txt
: > "$LOG"
say() { echo "$*" | tee -a "$LOG"; }
fail() { say "FAIL: $*"; exit 1; }

apk add --no-cache "radare2=$R2_ALPINE_PKG" zstd tar file gcc musl-dev clang >/dev/null
zstd -dc "$TARBALL" | tar -C / -xf -
say "== radare2 $(r2 -H R2_VERSION), plugins $(r2 -H R2_LIBR_PLUGINS)"
r2 -q -c 'Lc' malloc://16 | tee -a "$LOG"
r2 -q -c 'Lc' malloc://16 | grep -qi ghidra || fail "radare2 does not list the r2ghidra core plugin"
say "sleigh languages: $(r2 -q -c 'pdgs' malloc://16 | wc -l)"
r2 -q -c 'pdgs' malloc://16 | tr '\n' ' ' | tee -a "$LOG"; echo | tee -a "$LOG"

T=$(mktemp -d)
cat > "$T/t.c" <<'C'
#include <stdio.h>
#include <string.h>
int helper(int x) { return x * 3 + 1; }
int check(const char *s) { return strcmp(s, "rea-ish-secret") == 0; }
int sum(const int *a, int n) { int s = 0; for (int i = 0; i < n; i++) if (a[i] > 0) s += a[i]; return s; }
int main(int c, char **v) {
  printf("Hello from REA ish %d\n", helper(c));
  if (c > 1 && check(v[1])) puts("access granted");
  return 0;
}
C
gcc -O0 -o "$T/aarch64" "$T/t.c"

# a header-free variant for the cross targets (no libc headers for them)
sed '/#include/d' "$T/t.c" > "$T/x.c"
sed -i '1i int printf(const char *, ...); int strcmp(const char *, const char *); int puts(const char *);' "$T/x.c"
clang --target=x86_64-linux-gnu -O1 -c -o "$T/x86_64.o" "$T/x.c"
clang --target=i386-linux-gnu -O1 -c -o "$T/i386.o" "$T/x.c"
clang --target=thumbv7-linux-gnueabihf -O1 -c -o "$T/thumb.o" "$T/x.c"

# pdg <file> <function>: expect C-like output from the Ghidra decompiler
pdg() {
  bin=$1; fn=$2
  say "== $(file -b "$bin" | cut -d, -f1-2)  ($(basename "$bin"): $fn)"
  out=$(r2 -q -e scr.color=0 -e bin.relocs.apply=true -c "aaa; s $fn; pdg" "$bin" 2>"$T/err") || true
  printf '%s\n' "$out" | head -40 | tee -a "$LOG"
  grep -v '^WARN' "$T/err" | head -5 | tee -a "$LOG"
  printf '%s' "$out" | grep -q 'Ghidra Decompiler Error' && fail "pdg error on $bin $fn"
  printf '%s' "$out" | grep -q '{' && printf '%s' "$out" | grep -q '}' && printf '%s' "$out" | grep -Eq 'return|if *\(' \
    || fail "pdg produced no C on $bin $fn"
}
pdg "$T/aarch64" main
pdg "$T/aarch64" sym.check
pdg "$T/aarch64" sym.sum
pdg "$T/x86_64.o" sym.main
pdg "$T/x86_64.o" sym.sum
pdg "$T/i386.o" sym.sum
pdg "$T/thumb.o" sym.sum
say "ALL R2GHIDRA CHECKS PASSED"

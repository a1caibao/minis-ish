#!/bin/bash
# Build the recorder: a CLI ish with the emitting JIT from the pinned
# OpenMinis/ish-arm64 commit (images.json "ish") plus the patch series Minis
# Root ships (aojit/ish-patches = MinisRoot deps/ish-patches), plus fakefsify
# built the way MinisRoot's deps/prepare_alpine_rootfs.sh builds it. macOS
# arm64 only.
#
# usage: build_recorder.sh <out dir>
#   <out dir>/ish           the CLI (-Djit=true), ad-hoc signed with the JIT entitlements
#   <out dir>/fakefsify
#   <out dir>/jit_aot/      tools/jit_aot of the same commit (gen.py, compact.py, record.sh)
#   <out dir>/ish.commit    the commit it was built from, then the patch series' sha256
#
# Build flags follow MinisRoot deps/aot/README.md ("Re-recording") plus the two
# fixes the MinisRoot aojit-pilot workflow needed on GitHub's macOS runners:
#   -Dc_args=-U_FORTIFY_SOURCE  (fortify aborts in sys_uname on long host names;
#                                the jobs also set a short host name)
#   codesign with allow-jit / allow-unsigned-executable-memory / disable-library-validation
# The ish sources get exactly the app's patch series (applied in name order with
# git apply, as MinisRoot deps/build_ish.sh does), so the recorder is the
# kernel the app ships and its abi is the app's.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
SRC="${ISH_SRC:-$HERE/.ish-src}"
COMMIT=$(python3 -c "import json; print(json.load(open('$HERE/images.json'))['ish']['commit'])")
REPO=$(python3 -c "import json; print(json.load(open('$HERE/images.json'))['ish']['repo'])")

echo "==> ish $REPO @ $COMMIT"
rm -rf "$SRC"; mkdir -p "$SRC"
git -C "$SRC" init -q
git -C "$SRC" remote add origin "$REPO"
git -C "$SRC" fetch -q --depth 1 origin "$COMMIT"
git -C "$SRC" checkout -q FETCH_HEAD
test "$(git -C "$SRC" rev-parse HEAD)" = "$COMMIT"

PDIR="$HERE/ish-patches"
WANT_SUM=$(python3 -c "import json; print(json.load(open('$HERE/images.json'))['ish'].get('patches_sha256', ''))")
PSUM=""
if ls "$PDIR"/*.patch >/dev/null 2>&1; then
    PSUM=$(cat "$PDIR"/*.patch | shasum -a 256 | cut -d' ' -f1)
    for p in "$PDIR"/*.patch; do
        git -C "$SRC" apply --whitespace=nowarn "$p" || { echo "❌ ish patch does not apply: $(basename "$p")"; exit 1; }
        echo "==> ish patch applied: $(basename "$p")"
    done
fi
[ "$PSUM" = "$WANT_SUM" ] || { echo "❌ ish-patches sha256 $PSUM != images.json ish.patches_sha256 $WANT_SUM"; exit 1; }

export PATH="/opt/homebrew/opt/llvm/bin:/opt/homebrew/opt/lld/bin:$PATH"

echo "==> recorder (CLI, -Djit=true)"
( cd "$SRC"
  meson setup build-rec --buildtype=release -Db_ndebug=true \
      -Dkernel=ish -Dengine=asbestos -Dguest_arch=arm64 -Djit=true \
      -Dc_args=-U_FORTIFY_SOURCE > /tmp/meson-rec.log 2>&1 || { cat /tmp/meson-rec.log; exit 1; }
  # main.c can miss the generated offsets on the first pass
  ninja -C build-rec ish || ninja -C build-rec ish )

echo "==> fakefsify (native build, guest x86, as deps/prepare_alpine_rootfs.sh does)"
( cd "$SRC"
  meson setup build-native --buildtype=release -Dlog="" -Dkernel=ish -Dengine=asbestos -Dguest_arch=x86 \
      > /tmp/meson-native.log 2>&1 || { cat /tmp/meson-native.log; exit 1; }
  ninja -C build-native tools/fakefsify )

cp "$SRC/build-rec/ish" "$OUT/ish"
cp "$SRC/build-native/tools/fakefsify" "$OUT/fakefsify"
rm -rf "$OUT/jit_aot"; cp -R "$SRC/tools/jit_aot" "$OUT/jit_aot"
printf '%s\n%s\n' "$COMMIT" "${PSUM:-no-patches}" > "$OUT/ish.commit"

cat > /tmp/jit.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>com.apple.security.cs.allow-jit</key><true/>
  <key>com.apple.security.cs.allow-unsigned-executable-memory</key><true/>
  <key>com.apple.security.cs.disable-library-validation</key><true/>
</dict></plist>
EOF
codesign --force --sign - --entitlements /tmp/jit.plist --options runtime "$OUT/ish"
codesign -d --entitlements - "$OUT/ish" 2>&1 | grep -c allow-jit
ls -la "$OUT"

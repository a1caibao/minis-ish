#!/bin/bash
# Record the AOJIT images of one group (images.json) on one copy of the app's
# rootfs. Follows MinisRoot deps/aot/tools/record_local.sh: every gate stops
# that image (a silent partial recording is worse than none).
#
# usage: record_group.sh <group> [image...]      (default: every image of the group)
#   REC=<dir>     recorder from build_recorder.sh (ish, jit_aot/)
#   BASE=<dir>    fakefs rootfs from prepare_rootfs.sh (<dir>/alpine-rootfs)
#   OUT=<dir>     results: <image>/aot_*.S, logs, stats.json  (default ./out)
#   WORK=<dir>    scratch (default ./work)
#
# Gates per image:
#   * the recorder's abi is read from /proc/ish/jit and must match the image header;
#   * the rootfs is first upgraded to the current repo (apk upgrade --available; nothing older left);
#   * bundled-rootfs modules ("bundled": true) keep the upgraded base version after apk add;
#   * a dry run of the workload prints every ok marker and no FAIL;
#   * the recording run prints no FAIL and has at least "min" translations;
#   * guest time limit ("timeout", default 1800 s, workloads/_limit.sh): when a run reaches it, the
#     guest's other processes are killed, pid 1 exits and ish writes the recording made so far; the
#     image is kept as partial ("partial": true) if it has at least min/4 translations (a dry run
#     that reached the limit skips the ok-marker check). A host limit (timeout + 900 s) is the backstop;
#   * the recorded module is owned by the declared package (apk info -W);
#   * the .S assembles for iOS (xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -c).
set -o pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
GROUP=$1; shift
REC="$(cd "${REC:?}" && pwd)"; BASE="$(cd "${BASE:?}" && pwd)"
OUT="$(mkdir -p "${OUT:-out}" && cd "${OUT:-out}" && pwd)"
WORK="$(mkdir -p "${WORK:-work}" && cd "${WORK:-work}" && pwd)"
I="$REC/ish"; ROOT="$WORK/rootfs"
J() { python3 "$HERE/scripts/aojit.py" "$@"; }

step() { echo; echo "==> $*"; }
die() { echo "❌ $*" >&2; echo "$*" > "$OUT/group-error.txt"; exit 1; }
# Run in the guest; drop ish's NETDIAG noise. grep exits 1 on empty output: not an error here.
g() { ISH_JIT_PIC=1 "$I" -f "$ROOT" /bin/sh -c "$1" 2>&1 | { grep -v '^NETDIAG' || true; }; }

IMAGES=("$@"); [ ${#IMAGES[@]} -gt 0 ] || IMAGES=($(J group-images "$GROUP"))
APK=$(J group "$GROUP" apk); SETUP=$(J group "$GROUP" setup); CERTS=$(J group "$GROUP" certs)
echo "group $GROUP: ${IMAGES[*]}"; echo "apk add: $APK"

step "📦 rootfs: copy of the app rootfs ($(cat "$BASE/alpine-rootfs.source" 2>/dev/null))"
rm -rf "$ROOT"; cp -R "$BASE/alpine-rootfs" "$ROOT"
ABI=$(g 'grep -o "abi [0-9a-f]*" /proc/ish/jit' | awk '/^abi /{print $2}' | head -1)
[ -n "$ABI" ] || { g 'cat /proc/ish/jit; uname -a'; die "could not read the recorder's abi"; }
echo "recorder abi $ABI"; echo "$ABI" > "$OUT/abi.txt"
g 'cat /proc/ish/jit' > "$OUT/proc-ish-jit.txt"
g 'apk info -v 2>/dev/null | sort' > "$OUT/apk-minirootfs.txt"
g "printf 'nameserver 8.8.8.8\nnameserver 1.1.1.1\n' > /etc/resolv.conf"

# Upgrade the whole rootfs to the current Alpine v3.21 repo first. Any apk add on a device upgrades
# musl / busybox / openssl too, and Alpine keeps only the latest revision, so images of the
# minirootfs revisions would never match a user's libraries. Every image, bundled ones included,
# is recorded against the repo of the day (alpine_snapshot in manifest.json).
step "⬆️  apk update && apk upgrade --available"
for try in 1 2 3; do
    g "apk update > /tmp/apk-update.log 2>&1; apk upgrade --available --no-progress > /tmp/apk-upgrade.log 2>&1; echo upgrade-rc=\$?;
       cat /tmp/apk-update.log; tail -8 /tmp/apk-upgrade.log" | tee "$WORK/upgrade.out"
    grep -q 'upgrade-rc=0' "$WORK/upgrade.out" && break
    [ $try = 3 ] && die "apk upgrade --available failed"
    sleep 20
done
cp "$WORK/upgrade.out" "$OUT/apk-upgrade.log"
STALE=$(g "apk version -l '<' 2>/dev/null" | grep '<' || true)
[ -z "$STALE" ] || { echo "$STALE"; die "rootfs still has packages older than the repo after apk upgrade"; }
g 'apk info -v 2>/dev/null | sort' > "$OUT/apk-base.txt"
python3 - "$OUT/apk-base.txt" "$WORK/upgrade.out" "$OUT/snapshot.json" "$GROUP" <<'PY'
import json, re, sys, time
base = [l.strip() for l in open(sys.argv[1]) if l.strip()]
repos = sorted({l.strip() for l in open(sys.argv[2]) if re.match(r'^v\d+\.\d+.*\[', l.strip())})
json.dump({'group': sys.argv[4], 'date': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
           'repositories': repos, 'packages': base}, open(sys.argv[3], 'w'), indent=1)
PY
echo "base after upgrade: $(grep -E '^(musl|busybox|libcrypto3|libssl3|zlib)-[0-9]' "$OUT/apk-base.txt" | tr '\n' ' ')"

step "📥 apk add $APK"
for try in 1 2 3; do
    g "apk update >/dev/null 2>&1; apk add --no-progress $APK > /tmp/apk.log 2>&1; echo apk-rc=\$?; tail -5 /tmp/apk.log" | tee "$WORK/apk.out"
    grep -q 'apk-rc=0' "$WORK/apk.out" && break
    [ $try = 3 ] && die "apk add failed"
    sleep 20
done
g 'apk info -v 2>/dev/null | sort' > "$OUT/apk-installed.txt"
echo "installed: $(wc -l < "$OUT/apk-installed.txt") packages"

step "📂 workloads -> /tmp/aojit"
S="$WORK/stage"; rm -rf "$S"; mkdir -p "$S"
cp -R "$HERE/workloads/." "$S/"
if [ "$CERTS" = 1 ]; then
    ( cd "$S/net"
      openssl req -x509 -newkey rsa:2048 -nodes -keyout rsa.key -out rsa.crt -days 365 -subj /CN=localhost \
          -addext subjectAltName=DNS:localhost,IP:127.0.0.1 2>/dev/null
      openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout ec.key -out ec.crt -days 365 \
          -subj /CN=localhost -addext subjectAltName=DNS:localhost,IP:127.0.0.1 2>/dev/null
      test -s rsa.crt && test -s ec.crt ) || die "host certificate generation failed"
fi
( cd "$S" && COPYFILE_DISABLE=1 tar cf "$WORK/stage.tar" . )
ISH_JIT_PIC=1 "$I" -f "$ROOT" /bin/sh -c 'rm -rf /tmp/aojit; mkdir -p /tmp/aojit && tar xf - -C /tmp/aojit &&
    chown -R root:root /tmp/aojit && if [ -s /tmp/aojit/net/rsa.crt ]; then
    cat /etc/ssl/certs/ca-certificates.crt /tmp/aojit/net/rsa.crt /tmp/aojit/net/ec.crt > /tmp/aojit/net/ca_bundle.pem; fi;
    ls /tmp/aojit | wc -l' < "$WORK/stage.tar" 2>&1 | { grep -v '^NETDIAG' || true; }
if [ -n "$SETUP" ]; then
    step "🧰 setup: $SETUP"
    g "$SETUP; echo setup-rc=\$?" > "$OUT/setup.log"; tail -20 "$OUT/setup.log"
    grep -q 'setup-rc=0' "$OUT/setup.log" || die "group setup failed (setup.log)"
    grep -q FAIL "$OUT/setup.log" && die "group setup printed FAIL (setup.log)"
fi

# Run a guest command with a host-side time limit (macOS has no timeout(1)): a hung workload
# fails its image instead of holding the job for hours.
with_limit() {
    local limit=$1; shift
    "$@" & local pid=$!
    ( sleep "$limit"; echo "FAIL timeout: guest run exceeded ${limit}s"; pkill -9 -P $pid 2>/dev/null; kill -9 $pid 2>/dev/null ) & local w=$!
    wait $pid; local rc=$?
    kill $w 2>/dev/null; wait $w 2>/dev/null
    return $rc
}

ver_of() {  # installed version of an apk package
    awk -v p="$1" 'index($0, p "-") == 1 { v = substr($0, length(p) + 2); if (v ~ /^[0-9][^-]*-r[0-9]+$/) print v }' "$2" | head -1
}

OKS=(); FAILS=()
DRY_DONE=" "
for img in "${IMAGES[@]}"; do
    t0=$(date +%s)
    D="$OUT/$img"; rm -rf "$D"; mkdir -p "$D"
    PKG=$(J image "$img" pkg); MOD=$(J image "$img" module); WL=$(J image "$img" workload)
    OK=$(J image "$img" ok); MIN=$(J image "$img" min); BUNDLED=$(J image "$img" bundled); NAME=$(J image "$img" name)
    LIMIT=$(J image "$img" timeout)
    fail() { echo "❌ $img: $*"; echo "$*" > "$D/error.txt"; FAILS+=("$img"); }
    step "🎯 $img: $PKG / module '$MOD' / /tmp/aojit/$WL"
    VER=$(ver_of "$PKG" "$OUT/apk-installed.txt")
    [ -n "$VER" ] || { fail "package $PKG not installed"; continue; }
    if [ "$BUNDLED" = 1 ]; then
        BV=$(ver_of "$PKG" "$OUT/apk-base.txt")
        [ "$BV" = "$VER" ] || { fail "bundled $PKG changed: base $BV, now $VER"; continue; }
    fi
    F="aot_${NAME}_${VER}.S"; SYM=$(echo "${NAME}_${VER}" | tr '.-' '__')
    echo "package $PKG-$VER -> $F"

    if [[ "$DRY_DONE" != *" $WL "* ]]; then
        step "🧪 dry run /tmp/aojit/$WL"
        s=$(date +%s)
        dry_run() { ISH_JIT_PIC=1 "$I" -f "$ROOT" /bin/sh /tmp/aojit/_limit.sh "$LIMIT" "/tmp/aojit/$WL" 2>&1 |
            { grep -v '^NETDIAG' || true; }; echo "workload-rc=${PIPESTATUS[0]}"; }
        with_limit $((LIMIT + 900)) dry_run > "$WORK/dry_${WL//\//_}.log" 2>&1
        echo "dry run $(( $(date +%s) - s ))s"; tail -5 "$WORK/dry_${WL//\//_}.log"
        DRY_DONE="$DRY_DONE$WL "
    fi
    cp "$WORK/dry_${WL//\//_}.log" "$D/dry.log"
    grep -n FAIL "$D/dry.log" | head -20 && { fail "dry run printed FAIL"; continue; }
    miss=""; for k in $OK; do grep -q -- "$k" "$D/dry.log" || miss="$miss $k"; done
    if grep -q '^AOJIT-PARTIAL' "$D/dry.log"; then
        echo "dry run reached the guest limit (${LIMIT}s); ok markers not checked${miss:+ (missing:$miss)}"
    else
        [ -z "$miss" ] || { fail "dry run missing ok marker(s):$miss"; continue; }
    fi

    step "📼 recording $img"
    rec="$WORK/$img.jsonl"; rm -f "$rec"; s=$(date +%s)
    rec_run() { ISH_JIT_PIC=1 ISH_JIT_RECORD="$rec" ISH_JIT_RECORD_MOD="$MOD" "$I" -f "$ROOT" \
        /bin/sh /tmp/aojit/_limit.sh "$LIMIT" "/tmp/aojit/$WL" 2>&1 | { grep -v '^NETDIAG' || true; }; }
    with_limit $((LIMIT + 900)) rec_run > "$D/record.log" 2>&1
    REC_S=$(( $(date +%s) - s )); echo "recording run ${REC_S}s"
    PARTIAL=0; grep -q '^AOJIT-PARTIAL' "$D/record.log" && PARTIAL=1
    grep -n FAIL "$D/record.log" | head -20 && { fail "recording run printed FAIL"; continue; }
    [ -s "$rec" ] || { fail "no recording written (module '$MOD' never translated?)"; continue; }
    N=$(( $(wc -l < "$rec") - 1 ))
    FLOOR=$MIN; [ $PARTIAL = 1 ] && FLOOR=$(( MIN / 4 ))
    echo "translations: $N (floor $FLOOR)$([ $PARTIAL = 1 ] && echo ", PARTIAL: guest limit ${LIMIT}s reached")"
    [ "$N" -ge "$FLOOR" ] || { fail "only $N translations (floor $FLOOR$([ $PARTIAL = 1 ] && echo ', partial run'))"; continue; }

    step "🛠  gen.py -> $F"
    python3 "$REC/jit_aot/gen.py" "$rec" "$I" "$ROOT/data" "$D/$F" --name "$SYM" > "$D/gen.log" 2>&1 ||
        { tail -20 "$D/gen.log"; fail "gen.py failed"; continue; }
    grep '✅' "$D/gen.log" | tail -2
    python3 "$HERE/scripts/image_info.py" --json "$D/$F" > "$D/info.json" || { fail "image_info failed"; continue; }
    H_ABI=$(python3 -c "import json; print(json.load(open('$D/info.json'))[0]['abi'])")
    MPATH=$(python3 -c "import json; print(json.load(open('$D/info.json'))[0]['module'])")
    [ "$H_ABI" = "$ABI" ] || { fail "image abi $H_ABI != recorder abi $ABI"; continue; }
    OWNER=$(g "apk info -W '$MPATH' 2>/dev/null" | sed -n 's/.* is owned by //p' | head -1)
    echo "module $MPATH owned by $OWNER"
    [ "$OWNER" = "$PKG-$VER" ] || { fail "module $MPATH is owned by '$OWNER', expected $PKG-$VER"; continue; }

    step "📱 assemble for iOS"
    s=$(date +%s)
    xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -c "$D/$F" -o "$WORK/$img.o" 2> "$D/assemble.log" ||
        { tail -20 "$D/assemble.log"; fail "iOS assembly failed"; continue; }
    OSIZE=$(stat -f %z "$WORK/$img.o"); rm -f "$WORK/$img.o"
    echo "iOS object $OSIZE bytes ($(( $(date +%s) - s ))s)"

    python3 - "$D/info.json" "$D/stats.json" <<EOF
import json, hashlib, os, sys
info = json.load(open(sys.argv[1]))[0]
p = "$D/$F"
h = hashlib.sha256()
with open(p, 'rb') as f:
    for b in iter(lambda: f.read(1 << 20), b''): h.update(b)
json.dump({
    'image': "$img", 'group': "$GROUP", 'batch': "$(J image "$img" batch)", 'file': "$F",
    'package': "$PKG", 'version': "$VER", 'bundled': "$BUNDLED" == '1',
    'module_match': "$MOD", 'module': info['module'], 'build_id': info['build_id'], 'family': info['family'],
    'symbol': info['symbol'], 'abi': info['abi'], 'translations': $N, 'recorded_lines': $N,
    'header_translations': info['translations'], 'min': $MIN,
    's_size': os.path.getsize(p), 'sha256': h.hexdigest(), 'ios_o_size': $OSIZE,
    'workload': "$WL", 'record_seconds': $REC_S, 'partial': $PARTIAL == 1, 'timeout': $LIMIT, 'seconds': $(( $(date +%s) - t0 )),
}, open(sys.argv[2], 'w'), indent=1)
EOF
    echo "✅ $img: $N translations, $(du -h "$D/$F" | cut -f1) .S$([ $PARTIAL = 1 ] && echo ' (partial)')"
    OKS+=("$img")
done

step "📋 group $GROUP: ${#OKS[@]} ok, ${#FAILS[@]} failed"
echo "ok: ${OKS[*]:-}"; echo "failed: ${FAILS[*]:-}"
[ ${#FAILS[@]} -eq 0 ]

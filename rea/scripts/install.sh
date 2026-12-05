#!/bin/sh
# SPDX-License-Identifier: MIT
# rea-ish installer for Minis Root's ish (Alpine 3.21 aarch64, musl).
#
#   sh install.sh                      download the release bundle and install
#   sh install.sh --bundle FILE        install an already downloaded bundle (offline)
#   sh install.sh --with-frida         also install Frida 16.1.4 (release frida-v16.1.4)
#   sh install.sh --no-apk             skip `apk add` (packages already present)
#
# Installs to /opt/rea-ish and links /usr/local/bin/rea-ish.
set -eu

REA_ISH_VERSION=7.0.0-ish.1
REPO=doimty/minis-ish
TAG=rea-v$REA_ISH_VERSION
NAME=rea-ish-$REA_ISH_VERSION-alpine3.21-aarch64.tar.zst
BASE=https://github.com/$REPO/releases/download/$TAG
FRIDA_TAG=frida-v16.1.4

bundle=
with_frida=
use_apk=1
while [ $# -gt 0 ]; do
  case $1 in
    --bundle) bundle=$2; shift 2 ;;
    --with-frida) with_frida=1; shift ;;
    --no-apk) use_apk=; shift ;;
    --yes|-y) shift ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

say() { printf '[rea-ish] %s\n' "$*"; }
die() { printf '[rea-ish] ERROR: %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = Linux ] || die "Linux (ish) required"
[ "$(uname -m)" = aarch64 ] || die "aarch64 required (ish-arm64), found $(uname -m)"
[ -f /etc/alpine-release ] || die "Alpine Linux required"
case $(cat /etc/alpine-release) in 3.21*) ;; *) say "warning: built for Alpine 3.21, found $(cat /etc/alpine-release)" ;; esac
[ "$(id -u)" = 0 ] || die "run as root"

if [ -n "$use_apk" ]; then
  say "apk add runtime dependencies"
  apk add --no-cache nodejs npm python3 radare2 procps-ng file binutils jq libstdc++ \
    zstd tar ca-certificates curl >/dev/null
fi
node -e 'const [a,b]=process.versions.node.split(".").map(Number); process.exit(a===22&&b>=23||a===24||a>=26?0:1)' \
  || die "Node.js $(node -v) is too old; REA needs 22.23+ (Alpine 3.21 nodejs)"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT INT TERM
if [ -z "$bundle" ]; then
  here=$(cd "$(dirname "$0")" && pwd)
  if [ -f "$here/$NAME" ]; then
    bundle=$here/$NAME
  else
    say "download $BASE/$NAME"
    curl -fL --retry 3 -o "$tmp/$NAME" "$BASE/$NAME"
    curl -fsSL --retry 3 -o "$tmp/SHA256SUMS" "$BASE/SHA256SUMS"
    (cd "$tmp" && grep " $NAME\$" SHA256SUMS | sha256sum -c -) || die "checksum mismatch"
    bundle=$tmp/$NAME
  fi
elif [ -f "$(dirname "$bundle")/SHA256SUMS" ]; then
  (cd "$(dirname "$bundle")" && grep " $(basename "$bundle")\$" SHA256SUMS | sha256sum -c -) || die "checksum mismatch"
fi
[ -f "$bundle" ] || die "bundle not found: $bundle"

if [ -d /opt/rea-ish ]; then
  say "replace existing /opt/rea-ish"
  rm -rf /opt/rea-ish.old && mv /opt/rea-ish /opt/rea-ish.old
fi
say "extract $(basename "$bundle")"
if ! zstd -dc "$bundle" | tar -C / -xf -; then
  [ -d /opt/rea-ish.old ] && rm -rf /opt/rea-ish && mv /opt/rea-ish.old /opt/rea-ish
  die "extraction failed"
fi
rm -rf /opt/rea-ish.old
mkdir -p /usr/local/bin
ln -sf /opt/rea-ish/bin/rea-ish /usr/local/bin/rea-ish

if [ -n "$with_frida" ]; then
  if python3 -P -c 'import frida, sys; sys.exit(0 if frida.__version__.startswith("16.1.4") else 1)' 2>/dev/null; then
    say "frida 16.1.4 Python bindings already installed"
  else
    say "fetch Frida 16.1.4 client from release $FRIDA_TAG"
    fz=frida-16.1.4-ish-musl-aarch64-global.zip
    command -v unzip >/dev/null 2>&1 || apk add --no-cache unzip >/dev/null
    curl -fL --retry 3 -o "$tmp/$fz" "https://github.com/$REPO/releases/download/$FRIDA_TAG/$fz"
    curl -fsSL --retry 3 -o "$tmp/$fz.sha256" "https://github.com/$REPO/releases/download/$FRIDA_TAG/$fz.sha256"
    (cd "$tmp" && sha256sum -c "$fz.sha256") || die "frida checksum mismatch"
    mkdir -p "$tmp/frida"
    unzip -q "$tmp/$fz" -d "$tmp/frida"
    inst=$(find "$tmp/frida" -name install.sh | head -1)
    [ -n "$inst" ] || die "frida bundle has no install.sh; install Frida per https://github.com/$REPO/tree/main/frida"
    sh "$inst"
  fi
fi

say "install the REA skill (~/.agents/skills/reverse-engineer-anything)"
rea-ish setup --yes --skill --json > "$tmp/setup.json" 2>/dev/null || say "warning: skill installation failed (see: rea-ish setup --yes --skill)"

say "installed: $(cat /opt/rea-ish/BUILD-INFO.json | jq -r '.rea_ish_version + " (upstream " + .upstream.tag + ")"')"
say "doctor:"
if rea-ish doctor --json > "$tmp/doctor.json" 2>/dev/null || true; then
  jq -r '"  healthy=\(.healthy)  scope: " + ([.scope_checks[]? // empty | "\(.name)=\(if .ok then "ok" else "FAIL" end)"] | join(" "))' "$tmp/doctor.json" || true
fi
if ! python3 -P -c 'import importlib.util,sys; s=importlib.util.find_spec("frida"); sys.exit(0 if s and s.origin else 1)' 2>/dev/null; then
  say "Frida tools are hidden until the frida 16.1.4 Python client is installed (sh install.sh --with-frida)."
fi
cat <<EOF

Minis MCP server (stdio):
  command: /usr/local/bin/rea-ish
  args:    ["mcp"]
  env:     {"REA_FRIDA_REMOTE": "127.0.0.1:27042"}   # frida-server 16.1.4 on the phone

Minis MCP server (local HTTP):
  rea-ish mcp --http --port 8765      ->  http://127.0.0.1:8765/mcp
EOF

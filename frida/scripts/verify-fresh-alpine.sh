#!/bin/sh
# 在全新 alpine:3.21 容器里验证刚打出来的 zip：解压 → install.sh → import frida → VERIFY_OK
set -eux
DIST="$1"
V="$2"
ZIP="$DIST/frida-$V-ish-musl-aarch64-global.zip"
[ -f "$ZIP" ] || { echo "no zip: $ZIP"; exit 1; }

apk add --no-cache python3 py3-pip unzip binutils

rm -rf /tmp/v && mkdir -p /tmp/v
unzip -q "$ZIP" -d /tmp/v
cd /tmp/v
sh install.sh

python3 - <<'PY'
import frida, sys
d = frida.get_device_manager()
print("devices:", [x.id for x in d.enumerate_devices()])
assert frida.__version__
print("import ok")
PY
echo VERIFY_OK

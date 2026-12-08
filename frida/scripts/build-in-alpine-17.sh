#!/bin/sh
# 在 alpine:3.21 (linux/arm64) 容器内运行：用 meson 路线编译 Frida >=17 的 Python 绑定（musl）。
# 用法：FRIDA_VERSION=17.25.1 TOOLS_VERSION=14.13.2 sh /w/frida/scripts/build-in-alpine-17.sh
set -eux
set -o pipefail

FRIDA_VERSION="${FRIDA_VERSION:-17.25.1}"
TOOLS_VERSION="${TOOLS_VERSION:-14.13.2}"
W=/w
OUT="$W/frida-out"
WHEELS="$OUT/wheels"
mkdir -p "$WHEELS" "$OUT/logs"

cat /etc/alpine-release
uname -a

apk add --no-cache \
    build-base linux-headers git bash perl curl coreutils findutils file \
    python3 python3-dev py3-pip py3-setuptools py3-wheel \
    nodejs npm pkgconf binutils xz bzip2 tar unzip zip \
    meson ninja vala glib-dev libffi-dev zlib-dev openssl-dev

apk add --no-cache py3-meson-python 2>/dev/null || python3 -m pip install --no-cache-dir --break-system-packages meson-python
python3 -c 'import mesonpy; print("mesonpy ok")'

python3 --version
gcc --version | head -1
meson --version
ninja --version
pkg-config --version

git config --global advice.detachedHead false
git config --global --add safe.directory '*'

mkdir -p /src && cd /src
[ -d frida ] || git clone --depth 1 --branch "$FRIDA_VERSION" https://github.com/frida/frida.git frida
cd frida
git rev-parse HEAD

python3 tools/ensure-submodules.py 2>&1 | tee "$OUT/logs/submodules.log" || true
ls -la subprojects | head -20

cat > /usr/local/bin/frida-gcc <<'WRAP'
#!/bin/sh
exec /usr/bin/gcc -Wno-error=incompatible-pointer-types -Wno-error=implicit-function-declaration -Wno-error=int-conversion -Wno-error=return-mismatch -Wno-error=implicit-int "$@"
WRAP
chmod +x /usr/local/bin/frida-gcc
export CC=/usr/local/bin/frida-gcc
export CXX=g++

./configure --host=linux-arm64-musl 2>&1 | tee "$OUT/logs/configure.log"

make -j"$(nproc)" 2>&1 | tee "$OUT/logs/make.log"

echo "--- build tree"
find build -maxdepth 4 -name '*frida*' -type d | head -30

EXT=$(find build -name '_frida*.so' | head -1 || true)
if [ -z "$EXT" ]; then echo "no _frida.so produced"; find build -name '*.so' | head -30; exit 1; fi
EXT_ABS=$(cd "$(dirname "$EXT")" && pwd)/$(basename "$EXT")
ls -la "$EXT_ABS"
file "$EXT_ABS"
readelf -d "$EXT_ABS" | grep -E 'NEEDED|SONAME' || true
strip --strip-unneeded "$EXT_ABS" || true
ls -la "$EXT_ABS"

PY=/usr/bin/python3
PYDIR=$(ls -d subprojects/frida-python 2>/dev/null || true)
[ -n "$PYDIR" ] || PYDIR=frida-python
cd "$PYDIR"
rm -rf build dist *.egg-info
FRIDA_VERSION="$FRIDA_VERSION" FRIDA_EXTENSION="$EXT_ABS" \
    $PY -m pip wheel --no-build-isolation --no-deps --no-cache-dir -w "$WHEELS" . \
    2>&1 | tee "$OUT/logs/frida-python-wheel.log"
cd /src/frida

ls -la "$WHEELS"
$PY -m pip wheel --no-build-isolation --no-deps --no-cache-dir --no-binary frida-tools \
    -w "$WHEELS" "frida-tools==$TOOLS_VERSION"
$PY -m pip download --no-deps --only-binary=:all: --dest "$WHEELS" \
    colorama prompt_toolkit pygments websockets typing_extensions || true
ls -la "$WHEELS"
echo "BUILD_OK"

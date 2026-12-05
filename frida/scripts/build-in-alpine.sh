#!/bin/sh
# 在 alpine:3.21 (linux/arm64) 容器内运行：编译 Frida Python 绑定（musl），
# 打出 frida wheel、frida-tools wheel，下载其余纯 Python 依赖，并在干净 venv 中自检。
# 用法：FRIDA_VERSION=16.1.4 TOOLS_VERSION=12.2.1 sh /w/scripts/build-in-alpine.sh
set -eux
set -o pipefail

FRIDA_VERSION="${FRIDA_VERSION:-16.1.4}"
TOOLS_VERSION="${TOOLS_VERSION:-12.2.1}"
W=/w
OUT="$W/frida-out"
WHEELS="$OUT/wheels"
mkdir -p "$WHEELS" "$OUT/logs"

cat /etc/alpine-release
uname -a

apk add --no-cache \
    build-base linux-headers git bash perl curl coreutils findutils file \
    python3 python3-dev py3-pip py3-setuptools py3-wheel \
    nodejs npm pkgconf binutils xz bzip2 tar unzip zip

python3 --version
gcc --version | head -1
node --version
npm --version

git config --global advice.detachedHead false
git config --global --add safe.directory '*'

mkdir -p /src && cd /src
if [ ! -d frida ]; then
    git clone --depth 1 --branch "$FRIDA_VERSION" https://github.com/frida/frida.git frida
fi
cd frida
git submodule update --init --depth 1 frida-gum frida-core frida-python frida-tools releng/meson
FRIDA_COMMIT=$(git rev-parse HEAD)

BUILD_MACHINE="linux-arm64-$(releng/detect-variant.sh)"
echo "build machine: $BUILD_MACHINE"
[ "$BUILD_MACHINE" = linux-arm64-musl ]

# GCC 14（Alpine 3.21）把若干旧警告升级为错误；Vala 生成的 C 代码和 2023 年的
# Frida 源码会触发，降级回警告即可。releng/setup-env.sh 只取 CC 的第一个词，
# 所以用包装脚本传入这些选项。
cat > /usr/local/bin/frida-gcc <<'WRAP'
#!/bin/sh
exec /usr/bin/gcc -Wno-error=incompatible-pointer-types -Wno-error=implicit-function-declaration -Wno-error=int-conversion -Wno-error=return-mismatch "$@"
WRAP
chmod +x /usr/local/bin/frida-gcc
export CC=/usr/local/bin/frida-gcc
export CXX=g++

PY=/usr/bin/python3
PYVER=$($PY -c 'import sys; print("%d.%d" % sys.version_info[:2])')

make "build/tmp_thin-$BUILD_MACHINE/frida-python$PYVER/.frida-stamp" \
    PYTHON="$PY" \
    PYTHON_INCDIR="/usr/include/python$PYVER" \
    2>&1 | tee "$OUT/logs/make.log"
EXT="$PWD/build/frida_thin-$BUILD_MACHINE/lib/python$PYVER/site-packages/_frida.so"
ls -la "$EXT"
file "$EXT"
readelf -d "$EXT" | grep -E 'NEEDED|SONAME' || true

# ---- frida wheel（abi3，cp37 有限 API，源码中 Py_LIMITED_API=0x03070000）----
cd frida-python
rm -rf build dist *.egg-info
FRIDA_VERSION="$FRIDA_VERSION" FRIDA_EXTENSION="$EXT" \
    $PY -m pip wheel --no-build-isolation --no-deps --no-cache-dir -w "$WHEELS" .
cd ..
ls -la "$WHEELS"
FRIDA_WHL="$WHEELS/frida-$FRIDA_VERSION-cp37-abi3-linux_aarch64.whl"
[ -f "$FRIDA_WHL" ]

# ---- frida-tools wheel（PyPI 上 12.2.1 只有 sdist，本地打成纯 Python wheel）----
$PY -m pip wheel --no-build-isolation --no-deps --no-cache-dir --no-binary frida-tools \
    -w "$WHEELS" "frida-tools==$TOOLS_VERSION"

# ---- 其余依赖：只取 wheel，frida/frida-tools 固定为本地产物 ----
$PY -m pip download --no-cache-dir --only-binary=:all: \
    --find-links "$WHEELS" -d "$WHEELS" \
    "frida==$FRIDA_VERSION" "frida-tools==$TOOLS_VERSION"
ls -la "$WHEELS"

# ---- 干净 venv 自检（不使用系统 site-packages）----
rm -rf /tmp/venv
$PY -m venv --without-pip /tmp/venv
VPIP="$PY -m pip --python /tmp/venv/bin/python"
$VPIP install --no-index --no-cache-dir --only-binary=:all: \
    --find-links "$WHEELS" "frida==$FRIDA_VERSION" "frida-tools==$TOOLS_VERSION"
{
    /tmp/venv/bin/python -c "import frida, sys; print('python', sys.version.split()[0]); print('frida.__version__', frida.__version__); print('frida module', frida.__file__); assert frida.__version__ == '$FRIDA_VERSION'; m = frida.get_device_manager(); print('devices', [d.type for d in frida.enumerate_devices()])"
    /tmp/venv/bin/frida --version
    /tmp/venv/bin/frida-ps --help
    /tmp/venv/bin/frida-ps --version
    /tmp/venv/bin/frida-ls-devices
    $VPIP check
    $VPIP list
} 2>&1 | tee "$OUT/logs/venv-selftest.log"
grep -q "^frida.__version__ $FRIDA_VERSION" "$OUT/logs/venv-selftest.log"
grep -q "No broken requirements found." "$OUT/logs/venv-selftest.log"

# ---- 构建信息 ----
cat > "$OUT/build-info.env" <<EOF
FRIDA_VERSION=$FRIDA_VERSION
TOOLS_VERSION=$TOOLS_VERSION
FRIDA_COMMIT=$FRIDA_COMMIT
FRIDA_DEPS_VERSION=$(sed -n 's/^frida_deps_version = //p' releng/deps.mk)
BUILD_MACHINE=$BUILD_MACHINE
ALPINE_RELEASE=$(cat /etc/alpine-release)
MUSL_VERSION=$(apk info -v 2>/dev/null | grep '^musl-[0-9]' | head -1)
GCC_VERSION=$(gcc -dumpfullversion)
PYTHON_VERSION=$($PY -c 'import platform; print(platform.python_version())')
NODE_VERSION=$(node --version)
EOF
cat "$OUT/build-info.env"
readelf -d "$EXT" | grep NEEDED > "$OUT/frida-ext-needed.txt" || true
readelf -l "$EXT" | grep -i interpreter >> "$OUT/frida-ext-needed.txt" || true
chmod -R a+rwX "$OUT"

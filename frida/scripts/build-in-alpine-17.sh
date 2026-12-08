#!/bin/sh
# 在 alpine:3.21 (linux/arm64) 容器内运行：编译 Frida >=17（meson）的 Python 绑定（musl），
# 手工组装 frida wheel（17 的 pyproject 用 meson-python，会去重编 frida-core，故不用它），
# frida-tools 用 hatchling 打纯 Python wheel，其余依赖直接下载 wheel。
set -eux
set -o pipefail

FRIDA_VERSION="${FRIDA_VERSION:-17.25.1}"
TOOLS_VERSION="${TOOLS_VERSION:-14.10.0}"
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

python3 -m pip install --no-cache-dir --break-system-packages hatchling

python3 --version
gcc --version | head -1
meson --version
ninja --version

git config --global advice.detachedHead false
git config --global --add safe.directory '*'

mkdir -p /src && cd /src
[ -d frida ] || git clone --depth 1 --branch "$FRIDA_VERSION" https://github.com/frida/frida.git frida
cd frida
git rev-parse HEAD
python3 tools/ensure-submodules.py 2>&1 | tee "$OUT/logs/submodules.log" || true

cat > /usr/local/bin/frida-gcc <<'WRAP'
#!/bin/sh
exec /usr/bin/gcc -Wno-error=incompatible-pointer-types -Wno-error=implicit-function-declaration -Wno-error=int-conversion -Wno-error=return-mismatch -Wno-error=implicit-int "$@"
WRAP
chmod +x /usr/local/bin/frida-gcc
export CC=/usr/local/bin/frida-gcc
export CXX=g++

./configure --host=linux-arm64-musl 2>&1 | tee "$OUT/logs/configure.log"
make -j"$(nproc)" 2>&1 | tee "$OUT/logs/make.log"

EXT=$(find build -name '_frida*.so' | head -1 || true)
[ -n "$EXT" ] || { echo "no _frida.so"; find build -name '*.so' | head -30; exit 1; }
EXT_ABS=$(cd "$(dirname "$EXT")" && pwd)/$(basename "$EXT")
ls -la "$EXT_ABS"
file "$EXT_ABS"
readelf -d "$EXT_ABS" | grep -E 'NEEDED|SONAME' || true
strip --strip-unneeded "$EXT_ABS" || true
ls -la "$EXT_ABS"

# ---- 手工组装 frida wheel ----
FRIDA_EXT="$EXT_ABS" FRIDA_VERSION="$FRIDA_VERSION" python3 - <<'PY' | tee "$OUT/logs/wheel.log"
import base64, hashlib, os, shutil, zipfile

V = os.environ["FRIDA_VERSION"]
SO = os.environ["FRIDA_EXT"]
PKG = os.path.dirname(SO)  # 17.x 的 __init__.py 等是构建期生成的，和 .so 同目录
OUT = "/w/frida-out/wheels"
STAGE = "/tmp/stage"

shutil.rmtree(STAGE, ignore_errors=True)
dst = os.path.join(STAGE, "frida")
os.makedirs(dst)
for n in sorted(os.listdir(PKG)):
    p = os.path.join(PKG, n)
    if not os.path.isfile(p):
        continue
    if n.endswith((".py", ".pyi")) or n == "py.typed":
        shutil.copy2(p, dst)
shutil.copy2(SO, os.path.join(dst, "_frida.abi3.so"))

di = os.path.join(STAGE, f"frida-{V}.dist-info")
os.makedirs(di)
open(os.path.join(di, "METADATA"), "w").write(
    "Metadata-Version: 2.1\n"
    "Name: frida\n"
    f"Version: {V}\n"
    "Summary: Dynamic instrumentation toolkit for developers, reverse-engineers, and security researchers\n"
    "Requires-Python: >=3.7\n"
    "License: wxWindows Library Licence 3.1\n")
open(os.path.join(di, "WHEEL"), "w").write(
    "Wheel-Version: 1.0\nGenerator: manual\nRoot-Is-Purelib: false\nTag: cp37-abi3-linux_aarch64\n")

records = []
for root, _dirs, files in os.walk(STAGE):
    for f in files:
        p = os.path.join(root, f)
        rel = os.path.relpath(p, STAGE)
        h = base64.urlsafe_b64encode(hashlib.sha256(open(p, "rb").read()).digest()).rstrip(b"=").decode()
        records.append(f"{rel},sha256={h},{os.path.getsize(p)}")
records.append(f"frida-{V}.dist-info/RECORD,,")
open(os.path.join(di, "RECORD"), "w").write("\n".join(records) + "\n")

name = f"frida-{V}-cp37-abi3-linux_aarch64.whl"
with zipfile.ZipFile(os.path.join(OUT, name), "w", zipfile.ZIP_DEFLATED) as z:
    for root, _dirs, files in os.walk(STAGE):
        for f in files:
            p = os.path.join(root, f)
            z.write(p, os.path.relpath(p, STAGE))
print("built", name, os.path.getsize(os.path.join(OUT, name)))
PY

# ---- frida-tools（纯 Python，hatchling）+ 依赖 wheel ----
python3 -m pip wheel --no-build-isolation --no-deps --no-cache-dir -w "$WHEELS" \
    "frida-tools==$TOOLS_VERSION" 2>&1 | tee "$OUT/logs/frida-tools-wheel.log"

python3 -m pip download --no-deps --only-binary=:all: --dest "$WHEELS" \
    "colorama<1.0.0,>=0.2.7" "prompt-toolkit<4.0.0,>=2.0.0" "pygments<3.0.0,>=2.0.2" \
    "websockets<14.0.0,>=13.0.0" "typing_extensions" "wcwidth" 2>&1 | tail -5 || true

ls -la "$WHEELS"
echo "BUILD_OK"

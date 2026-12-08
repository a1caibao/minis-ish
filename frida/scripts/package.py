import glob, hashlib, json, os, shutil, subprocess, sys, zipfile

WS = sys.argv[1]
RUN_ID = sys.argv[2] if len(sys.argv) > 2 else "0"
V = os.environ.get("FRIDA_VERSION", "17.25.1")
T = os.environ.get("TOOLS_VERSION", "14.13.2")

OUT = os.path.join(WS, "frida-out")
WHEELS = os.path.join(OUT, "wheels")
DIST = os.path.join(OUT, "dist")
os.makedirs(DIST, exist_ok=True)

wheels = sorted(glob.glob(os.path.join(WHEELS, "*.whl")))
assert wheels, "no wheels built"
assert any(f"frida-{V}-" in w for w in wheels), f"frida {V} wheel missing: {[os.path.basename(w) for w in wheels]}"

install = f"""#!/bin/sh
# Frida {V} + frida-tools {T}（musl aarch64）离线全局安装
set -eu
V="{V}"; T="{T}"
cd "$(dirname "$0")"
python3 -c 'import sys; assert sys.version_info[:2]==(3,12), "need CPython 3.12"' || exit 1
python3 -m pip install --break-system-packages --no-index --no-deps --find-links wheels "frida==$V"
python3 -m pip install --break-system-packages --no-index --no-deps --find-links wheels "frida-tools==$T"
python3 -m pip install --break-system-packages --no-index --find-links wheels colorama prompt-toolkit pygments websockets wcwidth
python3 - <<'PY'
import frida, shutil
print("frida", frida.__version__)
for c in ("frida", "frida-ps", "frida-trace"):
    print(c, shutil.which(c))
PY
"""
open(os.path.join(OUT, "install.sh"), "w").write(install)
os.chmod(os.path.join(OUT, "install.sh"), 0o755)

zip_name = f"frida-{V}-ish-musl-aarch64-global.zip"
zip_path = os.path.join(DIST, zip_name)
with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
    z.write(os.path.join(OUT, "install.sh"), "install.sh")
    for w in wheels:
        z.write(w, "wheels/" + os.path.basename(w))

digest = hashlib.sha256(open(zip_path, "rb").read()).hexdigest()
open(zip_path + ".sha256", "w").write(f"{digest}  {zip_name}\n")

json.dump({"version": V, "tools": T, "sha256": digest,
           "wheels": [{"file": os.path.basename(w), "size": os.path.getsize(w)} for w in wheels]},
          open(os.path.join(DIST, "summary.json"), "w"), indent=1)

open(os.path.join(OUT, "build-info.env"), "w").write(
    f"FRIDA_VERSION={V}\nTOOLS_VERSION={T}\nRUN_ID={RUN_ID}\nSHA256={digest}\n")

print("packaged", zip_name, os.path.getsize(zip_path), digest)

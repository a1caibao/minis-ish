#!/bin/sh
# 在全新 alpine:3.21 (linux/arm64) 容器内，按部署说明第 5.2 节主代码块从头部署并验收。
# 用法：sh /w/frida/scripts/verify-fresh-alpine.sh <dist_dir> <frida_version>
set -eu
set -o pipefail
DIST=$1
FV=$2
cat /etc/alpine-release
mkdir -p /tmp/deploy && cd /tmp/deploy
cp "$DIST/frida-$FV-ish-musl-aarch64-global.zip" "$DIST/frida-$FV-minis-global-deploy.md" .
# 提取说明中的主部署代码块（以 sh <<'FRIDA_DEPLOY_SH' 开头、FRIDA_DEPLOY_SH 结束）
awk '/^sh <<'"'"'FRIDA_DEPLOY_SH'"'"'$/{f=1} f{print} /^FRIDA_DEPLOY_SH$/{if(f){exit}}' \
    "frida-$FV-minis-global-deploy.md" > deploy-main.sh
wc -l deploy-main.sh
sh deploy-main.sh
echo '==== 新终端确认（7.2）===='
hash -r 2>/dev/null || true
command -v frida
/usr/bin/python3 -I -B -m pip --isolated check
/usr/bin/python3 -I -B -c "import frida; d = frida.get_local_device(); print('local device:', d.name, d.type)"
echo '==== check_global.py 重跑 ===='
/usr/bin/python3 -I -B "$(ls -d /tmp/deploy/frida-$FV-deploy.*/frida-$FV-ish-musl-aarch64-global)/check_global.py"
echo VERIFY_OK

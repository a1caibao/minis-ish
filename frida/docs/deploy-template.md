# Minis 全局 Frida @FRIDA_VERSION@ 自动部署说明

> 构建与发布：<https://github.com/doimty/minis-ish/releases/tag/frida-v@FRIDA_VERSION@>（源码在仓库 `frida/` 目录）。客户端 @FRIDA_VERSION@ 必须配合手机上同为 @FRIDA_VERSION@ 的 frida-server 使用。

本文与 `frida-@FRIDA_VERSION@-ish-musl-aarch64-global.zip` 配套使用。目标是先准备并验证部署工具、系统依赖和全部离线 wheel，再将 Frida 安装到 Minis 的系统 Python，最后完成本地验收。

**交付方式：把本文和上述 ZIP 一起交给 Minis 中能够读取文件、执行终端命令的助手，并要求它按本文执行。** Markdown 本身不会运行命令；如果没有可执行命令的助手，可人工在 Minis 终端执行第 5 节的完整代码块。

本说明不依赖固定的导入目录，不包含个人路径、设备标识、账号、密码、SSH 别名或个人设备配置。

## 1. 给执行助手的任务指令

请部署随附的 Frida 全局安装包。先完整阅读本文，再按阶段执行；不要跳过准备阶段直接安装 Frida。

1. 在用户提供的两个文件所在目录定位指定 ZIP。若当前附件只在其他宿主系统可见，先通过现有文件导入能力将文件交给 Minis；不要把宿主系统路径直接当作 Minis 路径。路径不明确时只核对本次导入位置，不扫描整台设备。
2. 确认当前终端是 Minis 的 Alpine Linux 用户空间，满足第 2 节要求。全部安装命令在该终端执行。
3. 核验指定 ZIP 的 SHA256，准备第 3 节的系统工具，验证系统 Python、pip、既有依赖、归档内容和离线依赖解析。
4. 只有准备检查全部通过，才运行包内原版 `install.sh`。不创建虚拟环境，不修改 Python 或 pip 的全局配置来绕过检查。
5. 保留阶段状态和错误原文。某阶段失败即停止后续部署；不得把“文件解压成功”“pip 安装结束”或“已有同版本包”直接报告为验收通过。
6. 全局安装和必要的 APK 依赖准备属于本任务执行范围。环境不兼容、包哈希错误或有既有依赖冲突时，报告具体原因，不擅自迁移 Alpine 版本或重编译核心。
7. 本任务只完成本地客户端部署。完成后输出第 7 节的验收结果；不自动连接设备、枚举进程、attach、spawn、加载脚本或操作任何服务端进程。
8. 不在报告中输出环境变量全集、凭据、完整仓库认证 URL 或与部署无关的用户文件。仅记录必要的版本、路径、阶段、退出状态和经脱敏的错误。

## 2. 适用环境与安装结果

### 2.1 必须满足的条件

| 项目 | 要求 | 不符合时的处理 |
| --- | --- | --- |
| 执行位置 | Minis 内的 Alpine Linux 终端 | 回到 Minis 终端；不在 iOS 原生 shell 或桌面终端安装 |
| 系统内核接口 | `uname -s` 返回 `Linux` | 停止 |
| CPU 架构 | `uname -m` 返回 `aarch64` | 停止；不适用于 x86/i686 的普通 iSH 环境 |
| Alpine 分支 | `/etc/alpine-release` 为 `3.21.*` | 停止；不混用其他分支软件源 |
| C 运行库 | musl；现有产物验证基准为 1.2.5 | glibc 环境停止；其他运行库版本需独立验证 |
| 安装权限 | Minis 内的 root，即 `id -u` 为 `0` | 停止；不把 iOS 原生系统的 root 当作 Minis 环境 |
| Python | `/usr/bin/python3`，CPython 3.12，`sys.prefix == sys.base_prefix == '/usr'` | 可先通过本分支 APK 准备 Python；准备后仍不匹配则停止 |
| 可用空间 | 完整脚本要求 ZIP 所在分区与 `/usr` 所在分区各有至少 512 MiB 可用 | 这是保守部署门槛，不是精确占用值；建议留出 1 GiB，避免安装峰值空间不足 |
| 执行方式 | 在可保持运行的 Minis 会话中同步执行 | 不把部署丢到后台后立即关闭应用 |

包内 `cp37-abi3` 标签是 Python 扩展的有限 API 标签，不代表这个安装流程允许任意 Python 版本。当前安装器明确检查 CPython 3.12；`linux_aarch64` 文件名也不代表支持所有 Linux 运行库。

### 2.2 最终应得到的全局安装

| 项目 | 预期值 |
| --- | --- |
| Frida 核心 | `@FRIDA_VERSION@` |
| frida-tools | `@TOOLS_VERSION@` |
| 安装解释器 | `/usr/bin/python3` |
| Python 模块 | `/usr/lib/python3.12/site-packages/frida/__init__.py` |
| CLI | `/usr/bin/frida`、`/usr/bin/frida-ps` 等 |
| 虚拟环境 | `False`，不创建或激活虚拟环境 |
| 包内安装来源 | `wheels/` 中的@WHEEL_COUNT_ZH@个固定版本 wheel |
| iOS 服务端 | 不包含；本地安装和自检不要求服务端在线 |

这是系统 Python 全局安装。@WHEEL_COUNT_ZH@个锁定包中已有不同版本的包，可能被升级或降级；它们可能同时被其他 Python 程序使用。流程会在安装前和安装后检查依赖，但它不是系统快照，也不提供完整事务回滚。

## 3. 安装前需要下载和准备什么

### 3.1 部署端的基础工具

| 工具或 APK 包 | 作用 | 来源及准备方式 |
| --- | --- | --- |
| `apk` | 安装 Alpine 系统包 | Minis 的 Alpine 基础环境自带；缺失时停止，先修复基础环境 |
| BusyBox 基础命令 | 提供 `sh`、`uname`、`id`、`cat`、`grep`、`awk`、`df`、`mktemp`、`sha256sum` 等 | 正常 Alpine 基础环境已有；完整脚本会先检查 |
| `musl` 与 `ldd` | 目标运行库和运行库识别 | 基础环境已有；不替换为 glibc，也不使用兼容层冒充 musl |
| `python3` | 运行安装器、Frida Python 和 CLI | 通过 Alpine v3.21 的 APK 仓库安装；要求最终仍为 CPython 3.12 |
| `py3-pip` | 向系统 Python 安装包内 wheel | 通过 Alpine v3.21 `community` 仓库安装 |
| `unzip` | 校验并解压 ZIP | 通过 Alpine v3.21 `main` 仓库安装 |
| `ca-certificates` | 提供正常 HTTPS 证书信任材料 | 通过 Alpine v3.21 `main` 仓库安装；连同 APK 依赖自动准备 |

在线准备的统一命令是：

```sh
apk add --no-cache python3 py3-pip unzip ca-certificates
```

APK 会解析并安装这些包的传递依赖，例如 Python 运行库和 pip 所需的 `py3-setuptools`。不需要逐个手工下载这些底层依赖。`py3-pip` 在 v3.21 属于 `community`，其 Python 依赖限定在 3.12 系列，见 [Alpine 官方包信息](https://pkgs.alpinelinux.org/package/v3.21/community/aarch64/py3-pip)。

执行前应确保当前可信软件源同时提供 **v3.21/main** 与 **v3.21/community**。使用当前已配置且可用的镜像即可，不要求某个特定镜像。不要混入 `edge`、`testing` 或其他 Alpine 版本，不自动改写 `/etc/apk/repositories`；Alpine 对分支、仓库及混用风险的说明见 [官方 APK 手册](https://docs.alpinelinux.org/user-handbook/0.1a/Working/apk.html)。

上述 APK 操作可能补充缺包或调整必要的依赖版本，但不运行整机 `apk upgrade`，不主动升级 pip 到 PyPI 最新版。Python 的补丁版本可能随 v3.21 仓库变化，安装后必须重新确认仍是 3.12。

### 3.2 ZIP 已包含的 Python 依赖

这些包已经在 ZIP 内，**准备好系统工具后，不需要从 PyPI 另行下载**。

| 包 | 固定版本 | wheel 文件 |
| --- | --- | --- |
@WHEEL_TABLE@

实际版本以包内 `requirements.lock` 和 `manifest.json` 为准，二者应与此表一致。Frida CLI 的 `--version` 显示核心版本；检查 `frida-tools` 自身版本需读取 Python 包元数据。

### 3.3 这里不需要重新集结编译工具链

本任务部署的是已经构建好的 wheel。核心使用 musl 构建，接收方不需要再编译 Frida，因此不需要为了此安装下载 `build-base`、GCC、Clang、Zig、Rust、Meson、Ninja、`python3-dev`、Core devkit 或源码仓库。

也不需要 `py3-virtualenv`、`venv`、`gcompat`、glibc manylinux wheel，或 Linux 版 `frida-server`。如果 pip 开始下载源码、构建 native 扩展或联网查找其他 Frida 包，说明流程已经偏离本文，应停止并检查命令及包内容。

### 3.4 联网边界

| 阶段 | 是否需要网络 |
| --- | --- |
| 两个交付文件已经导入后的 SHA256 校验 | 不需要 |
| 在线准备 APK 工具与依赖 | 需要访问当前 APK 仓库 |
| ZIP 解压、内部哈希校验 | 不需要 |
| 从 `wheels/` 解析和安装@WHEEL_COUNT_ZH@个 Python 包 | 不需要；命令明确使用 `--no-index` |
| 导入、CLI、版本、依赖验收 | 不需要；不连接 Frida 服务端 |

**只有 MD 和 ZIP，不代表一台缺少 Python/pip 的环境可以完全断网安装。** 第一次准备 APK 仍需网络，或者按第 9 节另备 APK 离线材料。若全部系统工具已备齐，可启用完整脚本的跳过 APK 模式。

## 4. 确认收到的是本说明对应的包

| 项目 | 固定值 |
| --- | --- |
| ZIP 文件名 | `frida-@FRIDA_VERSION@-ish-musl-aarch64-global.zip` |
| ZIP 大小 | `@ZIP_SIZE@` 字节，约 @ZIP_MIB@ MiB |
| ZIP SHA256 | `@ZIP_SHA256@` |
| 解压后顶层目录 | `frida-@FRIDA_VERSION@-ish-musl-aarch64-global/` |
| 归档内文件数 | @FILE_COUNT@ 个 |

解压目录应含 `install.sh`、`check_global.py`、`requirements.lock`、`manifest.json`、`SHA256SUMS`、`README.md`、`static-validation.json`、`upstream-inputs.json`，以及 `wheels/` 内的@WHEEL_COUNT_ZH@个文件。

外层固定 SHA256 检查整个交付版本；内部 `SHA256SUMS` 检查解压后的文件。不要只看文件名就运行脚本，也不要在哈希不符时自行修改校验文件。

如果 ZIP 将来被重新打包，整个 ZIP 的 SHA256 通常会改变；届时需要随新包重新发布对应的说明。本说明只对应此处列出的精确 ZIP。

## 5. 完整自动部署流程

### 5.1 执行前的目录与会话

将终端工作目录切换到已导入 ZIP 的目录。本文不写死该目录；助手应使用本次真实导入位置。以下完整代码块从当前目录读取指定文件，支持目录名包含空格。

默认进行在线 APK 准备。若已经提前准备并验证系统工具，或按第 9 节完成了离线 APK 安装，可先执行：

```sh
export FRIDA_DEPLOY_SKIP_APK=1
```

该开关只跳过 APK 下载/安装，后续工具、Python、pip 和依赖检查仍会执行。在线默认流程不需要设置此变量。恢复默认行为可执行 `unset FRIDA_DEPLOY_SKIP_APK`。

以下代码会新建独立工作目录，保存解压包、安装前元数据、解析报告及安装日志；不会复用或覆盖另一个已有解压目录。成功和失败均先保留工作目录，便于核验。

### 5.2 按顺序执行的完整代码

这是主部署代码块，只执行一次即可。不要把本文所有代码块无差别顺序执行：第 8 节是按错误选择的处理方式，第 9 节是可选离线分支。

```sh
sh <<'FRIDA_DEPLOY_SH'
set -eu
umask 077

frida_step='检查执行环境'
frida_work_dir=''
frida_fail() {
    printf '停止：%s\n' "$1" >&2
    exit 1
}
frida_on_exit() {
    frida_exit_status=$1
    if [ "$frida_exit_status" -ne 0 ]; then
        printf '部署失败，阶段：%s；退出码：%s\n' "$frida_step" "$frida_exit_status" >&2
        if [ -n "$frida_work_dir" ]; then
            printf '保留工作目录：%s\n' "$frida_work_dir" >&2
        fi
    fi
}
trap 'frida_on_exit $?' 0
trap 'exit 130' INT
trap 'exit 143' TERM

[ "$(uname -s)" = Linux ] || frida_fail '需要 Minis 内的 Linux 终端'
[ "$(uname -m)" = aarch64 ] || frida_fail '需要 aarch64 架构'
[ "$(id -u)" = 0 ] || frida_fail '需要 Minis 内的 root 用户'
for frida_tool in uname id cat grep awk df mktemp sha256sum ldd apk; do
    command -v "$frida_tool" >/dev/null 2>&1 || frida_fail "缺少基础命令：$frida_tool"
done
case "$(cat /etc/alpine-release 2>/dev/null)" in
    3.21.*) ;;
    *) frida_fail '需要 Alpine 3.21；不自动切换系统分支' ;;
esac
ldd --version 2>&1 | grep -qi musl || frida_fail '需要 musl 运行库'

frida_step='核验输入文件与空间'
frida_input_dir=$(pwd -P)
frida_zip_name='frida-@FRIDA_VERSION@-ish-musl-aarch64-global.zip'
frida_archive="$frida_input_dir/$frida_zip_name"
[ -f "$frida_archive" ] || frida_fail "当前目录缺少 $frida_zip_name"
printf '%s  %s\n' \
    '@ZIP_SHA256@' \
    "$frida_zip_name" | sha256sum -c -
for frida_partition_path in "$frida_input_dir" /usr; do
    frida_available_kib=$(df -Pk "$frida_partition_path" | awk 'END {print $4}')
    case "$frida_available_kib" in
        ''|*[!0-9]*) frida_fail '无法读取可用空间' ;;
    esac
    [ "$frida_available_kib" -ge 524288 ] || frida_fail '建议至少保留 512 MiB 可用空间'
done
frida_work_dir=$(mktemp -d "$frida_input_dir/frida-@FRIDA_VERSION@-deploy.XXXXXX")
printf '工作目录：%s\n' "$frida_work_dir"

frida_step='准备全部系统工具与依赖'
case "${FRIDA_DEPLOY_SKIP_APK:-0}" in
    0) apk add --no-cache python3 py3-pip unzip ca-certificates ;;
    1) printf '跳过 APK 下载，继续核验已经准备的工具。\n' ;;
    *) frida_fail 'FRIDA_DEPLOY_SKIP_APK 只允许为 0 或 1' ;;
esac
for frida_tool in sh unzip sha256sum; do
    command -v "$frida_tool" >/dev/null 2>&1 || frida_fail "工具准备后仍缺少：$frida_tool"
done
[ -x /usr/bin/python3 ] || frida_fail '缺少 /usr/bin/python3'
[ -s /etc/ssl/certs/ca-certificates.crt ] || frida_fail '缺少系统 CA 证书集合'
/usr/bin/python3 -I -B - <<'FRIDA_PYTHON_CHECK'
import importlib.util
import platform
import sys
import sysconfig

assert sys.platform == 'linux' and platform.machine() == 'aarch64', 'Python 运行环境不匹配'
assert sys.implementation.name == 'cpython', '需要 CPython'
assert sys.version_info[:2] == (3, 12), '需要 CPython 3.12'
assert sys.prefix == sys.base_prefix == '/usr', '需要 /usr 下的系统 Python'
assert sysconfig.get_path('scripts') == '/usr/bin', '系统命令目录不匹配'
assert sysconfig.get_path('platlib') == '/usr/lib/python3.12/site-packages', '系统模块目录不匹配'
assert importlib.util.find_spec('pip') is not None, '系统 Python 缺少 pip'
print('系统工具检查通过。Python:', sys.version.split()[0])
FRIDA_PYTHON_CHECK
/usr/bin/python3 -I -B -m pip --isolated --version
/usr/bin/python3 -I -B -m pip --isolated check
/usr/bin/python3 -I -B -m pip --isolated list --format=json \
    > "$frida_work_dir/global-packages-before.json"
apk info -v python3 py3-pip unzip ca-certificates \
    > "$frida_work_dir/apk-tools-prepared.txt"

frida_step='校验并展开部署材料'
unzip -t "$frida_archive"
unzip -q "$frida_archive" -d "$frida_work_dir"
frida_bundle_dir="$frida_work_dir/frida-@FRIDA_VERSION@-ish-musl-aarch64-global"
[ -d "$frida_bundle_dir" ] || frida_fail 'ZIP 顶层目录不匹配'
cd "$frida_bundle_dir"
sha256sum -c SHA256SUMS
/usr/bin/python3 -I -B - <<'FRIDA_PAYLOAD_CHECK'
import json
from pathlib import Path

expected = {
@EXPECTED_SET@
}
manifest = json.loads(Path('manifest.json').read_text())
assert manifest['frida_core'] == '@FRIDA_VERSION@', '核心版本不匹配'
assert manifest['frida_tools'] == '@TOOLS_VERSION@', 'CLI 包版本不匹配'
assert manifest['installation']['mode'] == 'global', '不是全局安装包'
assert manifest['installation']['interpreter'] == '/usr/bin/python3', '解释器不匹配'
assert manifest['installation']['creates_virtual_environment'] is False, '不允许创建虚拟环境'
actual = {line.strip() for line in Path('requirements.lock').read_text().splitlines() if line.strip()}
assert actual == expected, '锁定依赖与说明不一致'
wheels = {path.name for path in Path('wheels').glob('*.whl')}
assert len(wheels) == @WHEEL_COUNT@ and wheels == set(manifest['artifacts']), 'wheel 不完整或存在多余候选'
print('@WHEEL_COUNT_ZH@个 wheel、版本锁及全局安装标记检查通过。')
FRIDA_PAYLOAD_CHECK

frida_step='安装前验证离线依赖闭包'
/usr/bin/python3 -I -B -m pip --isolated install \
    --dry-run --ignore-installed \
    --break-system-packages --prefix /usr --root-user-action=ignore \
    --no-index --no-cache-dir --only-binary=:all: \
    --find-links "$frida_bundle_dir/wheels" \
    --report "$frida_work_dir/offline-dependency-plan.json" \
    -r "$frida_bundle_dir/requirements.lock"
printf '\n准备阶段全部通过；现在开始部署 Frida。\n'

frida_step='执行原版全局安装器并完成自检'
if sh "$frida_bundle_dir/install.sh" > "$frida_work_dir/install.log" 2>&1; then
    cat "$frida_work_dir/install.log"
else
    frida_install_status=$?
    cat "$frida_work_dir/install.log" >&2
    printf '安装器原始退出码：%s\n' "$frida_install_status" >&2
    exit "$frida_install_status"
fi

frida_step='生成部署结果'
/usr/bin/python3 -I -B - <<'FRIDA_RESULT'
from importlib.metadata import version
import sys
import sysconfig

assert sys.prefix == sys.base_prefix == '/usr'
assert version('frida') == '@FRIDA_VERSION@'
assert version('frida-tools') == '@TOOLS_VERSION@'
print('\n部署完成：系统全局 Frida @FRIDA_VERSION@ / frida-tools @TOOLS_VERSION@')
print('虚拟环境:', sys.prefix != sys.base_prefix)
print('命令目录:', sysconfig.get_path('scripts'))
print('请新开终端直接使用 frida、frida-ps。')
FRIDA_RESULT
printf '本地安装和自检已完成；未进行设备连接或注入测试。\n'
printf '安装日志：%s/install.log\n' "$frida_work_dir"
printf '保留工作目录：%s\n' "$frida_work_dir"
FRIDA_DEPLOY_SH
```

### 5.3 各阶段实际做了什么

| 阶段 | 修改范围 | 通过标准 |
| --- | --- | --- |
| 环境、ZIP 哈希和空间检查 | 不安装包 | 平台、架构、Alpine、权限、运行库、SHA256、空间全部通过 |
| 系统工具准备 | 通过 APK 安装或补全系统依赖 | Python 3.12、系统 pip、解压工具和证书可用 |
| 安装前依赖检查 | 只读取 Python 包元数据；写本次工作目录 | `pip check` 无错误，保存安装前包列表 |
| 材料检查 | 解压到新的工作目录 | ZIP CRC、内部 SHA256、manifest 和@WHEEL_COUNT_ZH@个 wheel 完整 |
| 离线解析 | 不安装 Frida；只写解析报告 | `pip --dry-run` 仅使用包内 wheel 成功解析全部锁定依赖 |
| 正式安装 | 向系统 Python 写入@WHEEL_COUNT_ZH@个锁定包和 CLI | 原版 `install.sh` 返回 0 |
| 自动验收 | 导入并运行本地 CLI，自检使用独立临时目录 | 包版本、模块路径、CLI 版本/帮助、依赖检查全部通过 |

pip 的 `--dry-run` 用于解析而不安装；`--no-index` 配合 `--find-links` 指向本地 wheel；`--break-system-packages` 允许本次调用写入系统 Python。这些选项的定义见 [pip 官方安装命令文档](https://pip.pypa.io/en/stable/cli/pip_install/)。这里的系统安装选项只对命令本次调用生效，不写入 pip 配置文件。

准备阶段的 `--ignore-installed` 用于确认包内材料可以独立满足@WHEEL_COUNT_ZH@个锁定包的依赖，不表示正式安装会忽略或强制覆盖已有系统包。全局包之间是否存在兼容问题，还要以正式解析和安装后的 `pip check` 为准。

## 6. 包内安装器的行为

完整流程在所有准备项通过后调用 `install.sh`。安装器还会重复检查平台、CPython、文件哈希与既有依赖，再用 `/usr/bin/python3` 执行离线安装。

- 系统 Python 由绝对路径选择，`-I` 忽略 Python 用户站点及相关 Python 环境变量，避免误用当前激活的虚拟环境。
- pip 使用 `--isolated`、`--prefix /usr`、`--no-index` 和 `--no-cache-dir`；不使用 `--user`，不永久修改安装策略。
- 完整流程已提前准备 pip，因此正常不会进入安装器内部的缺 pip 补装分支。仅直接运行 `install.sh` 时，它仍能在缺 pip 时调用 APK。
- 已安装且满足相同版本的包可能显示 `Requirement already satisfied`，这是正常行为；仍须完成末尾自检。
- 自检运行 `pip check`、Frida 原生导入、两个 CLI 的版本及 `frida --help`，并确认系统模块和 CLI 解释器路径。
- 自检的 Frida 子进程使用本次自检专属临时根目录。正常结束或被处理的异常退出时清理该目录；强制杀进程、系统中断等情况不能承诺一定清理。

安装器不会删除旧虚拟环境、任意 `/tmp` 文件、用户缓存或其他项目目录。日后普通 Frida 命令仍可能生成自己的运行时临时文件，不应把“全局安装”解释为“永远没有临时文件”。

## 7. 安装验收与结果报告

### 7.1 必须出现的验收结果

`install.log` 中应包含以下内容或等价的成功结果：

```text
frida: @FRIDA_VERSION@
frida-tools: @TOOLS_VERSION@
No broken requirements found.
/usr/bin/frida: @FRIDA_VERSION@
/usr/bin/frida-ps: @FRIDA_VERSION@
全局安装验证通过。
虚拟环境: False
Python 模块: /usr/lib/python3.12/site-packages/frida/__init__.py
命令目录: /usr/bin
```

执行助手应逐项报告：执行环境是否匹配、APK 工具准备是否完成、ZIP 哈希是否匹配、离线依赖解析是否通过、安装器退出码、核心及工具版本、模块和命令目录、虚拟环境状态、`pip check` 结果以及本次工作目录。

任何一步失败，应将状态写成“失败”或“未执行”，不可沿用上面的预期文本冒充本机实测输出。已有包列表只是版本记录，不是可直接恢复系统的备份。

### 7.2 新终端中的简短确认

安装完成后新开 Minis 终端，或先退出已激活的旧环境。然后执行：

```sh
hash -r
command -v frida
/usr/bin/python3 -I -B -m pip --isolated check
/usr/bin/python3 -I -B - <<'FRIDA_METADATA'
from importlib.metadata import version
import sys
print('虚拟环境:', sys.prefix != sys.base_prefix)
print('frida:', version('frida'))
print('frida-tools:', version('frida-tools'))
FRIDA_METADATA
```

预期命令路径为 `/usr/bin/frida`，虚拟环境为 `False`，核心和 CLI 包版本分别为 `@FRIDA_VERSION@`、`@TOOLS_VERSION@`，依赖检查无错误。以上补充检查不再导入 Frida 原生扩展；原生导入与 CLI 功能已由安装器自检覆盖。

若需要重跑完整本地自检，在本次实际解压目录执行：

```sh
/usr/bin/python3 -I -B check_global.py
```

### 7.3 本地部署与设备使用分别验收

全局客户端安装成功，不代表 iOS 服务端已安装、端点可达或注入一定成功。进程枚举、attach、脚本加载应按后续任务分别验证，不属于本自动部署过程。

只有后续确实需要连接设备时，才核对目标服务端的实际版本和端点。客户端与服务端按完整核心版本 `@FRIDA_VERSION@` 匹配；`frida-tools` 的 `@TOOLS_VERSION@` 是另一个包的版本号。本文不假定任何监听地址或端口，也不配置、重启或安装 iOS 服务端。

## 8. 常见失败与处理顺序

| 现象 | 意味着什么 | 处理 |
| --- | --- | --- |
| ZIP SHA256 不符 | 传输损坏、文件选错或归档版本已变 | 停止；重新取得对应交付，不改校验值 |
| `uname -m` 是 `i686`、`x86_64` 等 | 当前用户空间不是本包目标 | 停止；需相应架构的产物 |
| 系统显示 Darwin / iPhone 原生终端 | 执行位置错误 | 回到 Minis 的 Linux 终端 |
| Alpine 不是 3.21 或 Python 不是 3.12 | 超出当前安装器范围 | 停止；不删除检查、不跨分支换库 |
| `apk` 找不到 `py3-pip` | 通常缺少匹配的 `community` 源或索引不可用 | 核对 v3.21 仓库配置及连通性；修复后重跑准备阶段 |
| APK HTTPS 或证书失败 | 网络、时间、证书或仓库问题 | 检查系统时间、网络及可信证书；不禁用签名或 TLS 校验 |
| `No module named pip` | 系统 pip 没准备完成，或检查的不是系统 Python | 通过 APK 准备 `py3-pip`，用绝对路径复核 |
| `externally-managed-environment` | 命令缺少本流程的系统安装选项 | 使用原版脚本；不删除 `EXTERNALLY-MANAGED` 标记或永久改 pip 配置 |
| 安装前 `pip check` 报错 | 原有全局 Python 依赖已损坏 | 停止 Frida 安装，按具体包与约束处理；不绕过预检 |
| 离线解析找不到包 | wheel 缺失、版本不符、目录错或平台不匹配 | 重查 SHA256、@WHEEL_COUNT_ZH@个 wheel 和解释器；不临时联网拉最新依赖 |
| `not a supported wheel` | Python、架构、平台标签或文件不匹配 | 记录完整错误并停止；不随意改 wheel 文件名 |
| 导入提示符号缺失或加载失败 | 原生扩展与实际运行环境不兼容或文件异常 | 记录原错误和阶段；不伪造符号或用 glibc 兼容层掩盖问题 |
| 安装后 `pip check` 失败 | 新版本组合与其他全局包有冲突 | 报告安装已发生但验收失败；保留日志及安装前列表，按实际冲突制定修复方案 |
| 命令仍指向旧环境 | 当前 shell 的 PATH、别名或缓存仍引用旧环境 | 新开终端，执行 `hash -r` 再查；不直接删除旧环境 |
| 进程被系统回收、安装中断或空间不足 | 可能存在不完整安装 | 保留工作目录和错误；恢复空间/会话后核验实际状态，再重跑，不能假设自动回滚 |

正式安装前失败，Frida 尚未由该次正式安装步骤写入；但工具准备阶段已经可能安装 APK。正式安装开始后失败，不能保证全局 Python 完全未变。

排查时只收集所需版本、命令退出码、工作目录和错误。不要输出 `env` 全集、SSH 配置、认证令牌或无关目录内容。

## 9. 可选：提前收集 APK，实现断网部署

如果接收环境允许联网，优先使用第 5 节默认流程。仅当接收环境必须断网且缺少系统工具时，才需要本节额外材料。

### 9.1 在匹配环境准备 APK 依赖包

在一套能联网、使用可信 v3.21 `main` 和 `community` 仓库的 **Alpine 3.21 aarch64** 环境执行。不要在不匹配的桌面系统直接下载本机架构包后交给 Minis。

```sh
sh <<'FRIDA_APK_COLLECT'
set -eu
[ "$(uname -s)" = Linux ]
[ "$(uname -m)" = aarch64 ]
case "$(cat /etc/alpine-release)" in 3.21.*) ;; *) exit 1 ;; esac
frida_apk_dir=$(mktemp -d "$(pwd -P)/frida-minis-apk-deps.XXXXXX")
apk update
apk fetch --recursive --output "$frida_apk_dir" \
    python3 py3-pip unzip ca-certificates
cd "$frida_apk_dir"
sha256sum ./*.apk > APK-SHA256SUMS
printf 'APK 离线材料目录：%s\n' "$frida_apk_dir"
FRIDA_APK_COLLECT
```

`--recursive` 用于一起收集依赖，`--output` 指定下载目录，见 [APK 官方 fetch 命令说明](https://github.com/alpinelinux/apk-tools/blob/v2.14.4/doc/apk-fetch.8.scd)。应将**整个输出目录**连同校验表一起传给接收方，不只传四个顶层 APK；原 ZIP 不包含这些 APK。使用与接收方相同的分支、架构和可信签名体系，并保留包签名。

### 9.2 在接收方先装齐工具，再运行主流程

接收方进入本次 APK 材料目录，执行：

```sh
sh <<'FRIDA_APK_INSTALL'
set -eu
sha256sum -c APK-SHA256SUMS
apk --no-network add ./*.apk
FRIDA_APK_INSTALL
```

本地 APK 仍必须通过接收方已有可信 APK 密钥的签名验证。若签名不受信任、包版本与接收方已安装版本冲突、依赖不全或 APK 尝试取网，停止处理；不使用 `--allow-untrusted`、`--force-*` 或删除签名检查来硬装。此处的 SHA256 表仅验证传输完整性，不替代可信签名与来源核验。

工具准备成功后，切回 ZIP 所在目录，设置 `FRIDA_DEPLOY_SKIP_APK=1`，再执行第 5 节主代码块。主流程会重复核对所有工具和全局 Python 依赖，之后才部署 Frida。

离线 APK 与原环境的包状态之间可能存在版本约束，不能保证任意一批同分支 APK 都可装入所有现有环境；先在实际接收环境通过工具准备检查，再承诺后续阶段可以离线完成。

## 10. 重复执行、留档和清理

完整主流程每次创建一个新工作目录，避免误把上一次部分解压或中断后的目录当作本次输入。重复运行安装器时，符合锁定版本的已安装包可以复用，所有自检仍要重新通过。

建议至少保留以下文件直到确认正常使用：原 ZIP、本文、原 ZIP 的 SHA256 记录，以及本次工作目录中的 `install.log`、`global-packages-before.json`、`offline-dependency-plan.json`、`apk-tools-prepared.txt`。

验收后可以按空间需要移走或删除**本次确认过的**解压包和部署工作目录。这些是安装材料，删除它们不会卸载 `/usr` 下已经安装的 Python 包；若希望以后离线恢复，仍应另留一份原 ZIP。

不要自动删除 `/usr/lib/python3.12/site-packages/`、`/usr/bin/frida*`、Python 或 pip，也不要清空 `/tmp`、其他项目目录或历史虚拟环境。不提供通配整个设备的清理命令，避免将运行时文件或其他项目数据误当作安装残留。

## 11. 证据依据与验证范围

| 依据 | 可得出的结论 | 本次部署应做的动作 |
| --- | --- | --- |
| 精确 ZIP SHA256 与内部 `SHA256SUMS` | 收到的是对应归档，文件未发生意外变化 | 安装前逐项校验 |
| `manifest.json`、锁定依赖和@WHEEL_COUNT_ZH@个 wheel | 包版本及全局安装目标明确，部署不需要重新构建核心 | 校验后使用原安装器及离线材料 |
| 核心 ELF 与 wheel 的静态验证（`static-validation.json`） | 原生扩展为 aarch64 ELF、不依赖任何 glibc 库，动态依赖（NEEDED）：@NEEDED@ | 仍核对接收方平台并实际执行导入验收 |
| 相同 ZIP 的 CI 运行验证 | GitHub Actions run @RUN_ID@ 中，在全新 `alpine:3.21` aarch64 容器（musl @MUSL@、Python @PYVER@）执行本文第 5.2 节主代码块与 `check_global.py`，全部通过 | 不替代接收设备实测，不推断所有 App 或长期挂载都可用 |
| 构建来源（`upstream-inputs.json`） | frida@@FRIDA_VERSION@（commit `@FRIDA_COMMIT@`），deps @DEPS_VERSION@，Alpine @ALPINE@ 原生 arm64 runner 编译，GCC @GCC@ | 接收方完整运行第 5 节并以实际自检为准 |

本文主代码块已在 CI 的全新 Alpine 3.21 aarch64 容器中从头执行通过，但尚未在 Minis 接收设备上执行。已有验证不等同于这份完整准备脚本已在每台接收设备执行成功。最终交付状态必须由本次真实安装退出码、全局路径、CLI 和依赖验收共同决定。

完成后，用户直接在 Minis 终端使用 `frida`、`frida-ps` 等命令，无需激活任何环境。

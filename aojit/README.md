# AOJIT 镜像录制

本目录在 GitHub Actions（macOS arm64 runner，公开仓库免费）上为 Minis Root 录制 AOJIT 镜像，
并以 Release `aojit-<abi>` 发布。

AOJIT 镜像是 iSH ARM64 JIT 对某个 guest 模块（ELF 可执行文件或 .so）的翻译结果，事先录好，
以汇编 `aot_<名>_<版本>.S` 的形式链接进 App。Minis Root 的 libish 以 AOT-only 方式构建
（`-Djit=true -Djit_emit=false`），运行时不翻译、不映射可执行内存，所以没有镜像的模块只能解释执行。

## 固定的 ish 与 abi

- 录制器：从 [OpenMinis/ish-arm64](https://github.com/OpenMinis/ish-arm64)
  `c5c264da19148512167aa493d7bd4e50aae1b74e`（= MinisRoot 的 `deps/ish`，2026-12-05 起为上游 master）构建的 CLI ish，`-Djit=true`，运行时 `ISH_JIT_PIC=1`。
  ish 源码打上与 App 相同的补丁系列 `aojit/ish-patches/`（= MinisRoot `deps/ish-patches/`，按文件名顺序 `git apply`，同 `deps/build_ish.sh`），
  `images.json` 的 `ish.patches_sha256` 是这些补丁按顺序拼接后的 sha256（= MinisRoot `deps/ish/.minis-ish-patches`），不一致则构建失败。
  **MinisRoot 改了 `deps/ish-patches` 就要同步复制到这里并更新 `patches_sha256`。**
  只改 JIT 以外代码的补丁不改变 abi，已发布的镜像仍然有效，不必重录：例如 0003（`/dev/fd`、`/proc/<pid>/fd/<n>` 魔法链接，
  2026-12-06）只动 fs/ 和 main.c，aojit-bd14aa62 是用 0001+0002（sha256 3a109c0f…）录的，release 的 `manifest.json` 仍记 3a109c0f，
  与新内核（af883380…）同 abi。0003 起录制器的根文件系统也有 `/dev/fd`，`core/bash_script.sh` 的探测会走进程替换分支（降级分支保留）。
  另外为适应 GitHub runner，只加了 `-Dc_args=-U_FORTIFY_SOURCE`、把 runner 主机名改短、
  并用 allow-jit 等 entitlement 对 CLI 做 ad-hoc 签名（来自 MinisRoot 的 aojit-pilot 经验）。
- abi：`/proc/ish/jit` 的 `abi xxxxxxxx`，每个任务都会读取并与镜像头比对，写进 `manifest.json` 和 Release 名。
  **镜像与 deps/ish 必须一起变**：abi 不同的 ish 会把镜像全部列为 `rejected`。MinisRoot 升级 `deps/ish` 后，
  改 `images.json` 的 `ish.commit` 重新录制即可得到新的 `aojit-<新abi>`。

## 根文件系统与包版本

- 每组任务都从 App 自带的 rootfs 开始：`scripts/prepare_rootfs.sh` 照搬 MinisRoot `deps/prepare_alpine_rootfs.sh`
  （Alpine 3.21.0 aarch64 minirootfs → fakefsify → 同样的 configure 步骤，配置段逐字复制）。
- 然后在 guest 里 `apk update && apk upgrade --available`，把整个 rootfs 升级到录制当天的 Alpine v3.21 仓库版本，
  再用 `apk version -l '<'` 确认没有比仓库旧的包。原因：设备上任何一次 `apk add` 都会顺带升级 musl / busybox / openssl，
  而 Alpine 只保留每个包的最新修订版，按 minirootfs 3.21.0 旧版本录的镜像永远对不上用户的库。
  升级时间与升级后的基础包版本写进 `manifest.json` 的 `alpine_snapshot`（`date`、`repositories`、`core`、`base`）。
- 自带模块（musl、busybox、zlib、libcrypto3、libssl3）仍标为 `bundled`（App 里没有安装按钮），但版本 = 当天仓库版本；
  `apk add` 之后版本必须不变，否则该镜像失败。
- 其余模块为录制当天 `apk add` 安装的版本（Alpine v3.21 main/community）。版本写进文件名和 manifest。
  仓库更新后重新录制（`replace`）即可跟上。
- 其他版本的同一模块仍可通过 family 匹配（文件名模式，如 `libz.so.1*`）获得部分加速。

## 清单 `images.json`

- `groups`：一组 = 一个任务 = 一份 rootfs 副本（`split: true` 的重型组例外：每个镜像一个任务，各有约 5.5 小时预算）。字段：`batch`（core/tools/big）、`apk`（要装的包）、
  `setup`（在 guest 里执行一次的准备命令）、`certs`（在宿主机生成 localhost 证书并放进 `/tmp/aojit/net`）。
- `images`：一个 ELF 模块一个镜像。字段：`group`、`pkg`（拥有该模块的 apk 包，用来取版本并校验 `apk info -W`）、
  `module`（`ISH_JIT_RECORD_MOD`，模块路径的子串，必须只匹配一个 ELF）、`workload`（`/tmp/aojit/` 下的 guest 脚本）、
  `ok`（dry run 必须打印的标记）、`min`（翻译数下限）、`bundled`、`timeout`（guest 内每次运行的时限，默认 1800 秒）。
- 时限（`workloads/_limit.sh`，作为 guest 的 pid 1 运行）：到时杀掉 guest 里其余进程，pid 1 正常退出，ish 写出到此为止的录制，
  镜像作为部分镜像保留（manifest 里 `"partial": true`，翻译数下限降为 min/4）；dry run 到时则不检查 ok 标记。
  宿主机上另有 timeout + 900 秒的硬上限兜底。重型镜像（go*、libllvm、lld、nodejs、numpy、pillow*、perl）时限 7200 秒，
  workload 也改轻（go 只编译一个小模块，不碰 net/http、不交叉编译、不 -a 重编标准库；llvm 只编译一个小模块；node 只做启动、小脚本和一次 npm 安装）。
- JIT 代码区：ish 的 JIT 代码区固定 120 MB，整个 guest 运行期间不回收（上游 99effcae 起录制时只翻译被录制的模块，代码区满了 gen.py 会拒绝该录制）。一次运行里先跑的模块（例如从空 GOCACHE 编译标准库的 go compile、
  或 libLLVM）会把代码区占满，之后才运行的模块就录不到翻译。所以 `go_link`、`lld` 各有自己的 workload：输入（GOCACHE、llc 生成的 .o）
  放在 `/var/tmp/aojit-*`，dry run 生成，录制运行沿用（同一份 rootfs），录制时主要只跑链接器。`lld` 镜像录的是 `liblldELF.so`（lld-libs），
  因为 Alpine 的 `/usr/bin/ld.lld` 只是 68 KB 的驱动。
- 文件名 `aot_<名>_<版本>.S`，符号 `_ish_aot_module_<名>_<版本>`（`.` `-` 换成 `_`），与 MinisRoot `deps/aot` 的命名一致。

## workloads

`workloads/` 整体复制到 guest 的 `/tmp/aojit`：

- 来自 ish-arm64 `benchmark/aojit/guest/`（原样保留，GPLv3）：busybox、charts、doc、measure、net、node、pil、py、pyext、rg、shell、ssh、zlib、`setup.sh`。
- `minis/pcre_train.sh`：来自 MinisRoot `deps/aot/workloads`。
- `core/`、`tools/`、`big/`：本仓库新写或给上游脚本加检查的包装。要求：覆盖 AI agent 常走的真实路径，尽量离线
  （网络工具用本机 loopback 服务器：`core/net_server.py` HTTPS/HTTP、`core/h2_server.py` HTTP/2、本机 sshd），
  几分钟内结束，结尾打印 ok 标记，任何失败打印 `FAIL`。

## 每个镜像的关卡

1. 读取录制器 abi；2. `bundled` 模块版本不变；3. dry run 打印全部 ok 标记且没有 `FAIL`；
4. 录制运行没有 `FAIL`，翻译数 ≥ `min`；5. `gen.py` 生成 `.S`，镜像头 abi 与录制器一致；
6. 模块属于声明的包（`apk info -W`）；7. `xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -c` 能汇编。
任一关卡失败只让该镜像失败，其余照常发布；失败原因写进 Release 说明。

## 运行

Actions → **AOJIT record** → Run workflow：

- `batch`：`core` | `tools` | `big` | `all`
- `images`：可选，只录这些镜像（空格分隔，覆盖 batch），例如 `libssl python3`
- `publish`：是否更新 Release
- `replace`：用本次结果整体替换 Release 内容（同一个 tag，旧镜像、旧压缩包和旧 manifest 全部丢弃）；
  全量重录（`batch=all`）时打开，否则会混入旧快照的镜像

流程：`plan`（按组拆矩阵）→ `recorder`（构建录制器 + App rootfs，按 ish 提交缓存）→ `record`（每组一个 macOS 任务，最多并行 5 个，单任务上限 5.5 小时）
→ `publish`（汇总，创建/更新 Release）。只录部分镜像时，会叠加到 Release 中已有的同批次压缩包上，不会丢掉其他镜像。

## Release `aojit-<abi>`

| 附件 | 内容 |
|---|---|
| `aojit-<abi>-core-S.tar.zst` | core 批次全部 `.S`（`zstd -19`）；tools、big 各一个同名格式的包 |
| `manifest.json` | 每个镜像：文件名、包与版本、模块路径、build-id、family、abi、翻译数、`.S` 大小、sha256、录制时间；`alpine_snapshot`：rootfs 升级日期与基础包版本 |
| `SHA256SUMS` | 以上附件的 sha256 |

单个附件超过 1.9 GB 时拆成 `…-S.tar.zst.part00`、`.part01`…，按顺序 `cat` 拼接后再解压。
所有批次录齐之前 Release 标为预发布（prerelease），不会成为 latest。

## MinisRoot 如何使用

在 `deps/build_ish.sh`（或单独的 `deps/build_aot.sh`）之前把镜像放进 `deps/aot/`：

```sh
ABI=<abi>                                   # 与 deps/ish 的 abi 一致
BASE=https://github.com/doimty/minis-ish/releases/download/aojit-$ABI
mkdir -p deps/aot
curl -fsSL -o /tmp/SHA256SUMS "$BASE/SHA256SUMS"
for b in core tools big; do
  f=aojit-$ABI-$b-S.tar.zst
  curl -fsSL -o /tmp/$f "$BASE/$f" || continue          # 尚未发布的批次跳过
  (cd /tmp && grep " $f\$" SHA256SUMS | shasum -a 256 -c -)
  zstd -dc /tmp/$f | tar -xf - -C deps/aot
done
deps/build_ish.sh
```

下载地址模式：`https://github.com/doimty/minis-ish/releases/download/aojit-<abi>/aojit-<abi>-<batch>-S.tar.zst`，
以及同目录下的 `manifest.json`、`SHA256SUMS`。App 的 AOJIT 页面目录（`AOJITImage.catalog`）可以由 `manifest.json` 生成。

## 不录制的包

frida*、class-dump、ldid（用户自己的 ish 构建）；ca-certificates、py3-pip、py3-setuptools、musl-dev、python3-dev（没有值得录的 ELF）；
sqlmap、nikto（纯脚本，nikto 由 perl 镜像覆盖）；gobuster、hashcat（Alpine 3.21 main/community 中没有，只在 edge/testing）；
sqlite3 CLI（很薄，libsqlite3 已有镜像）。

readline、bash：2026-12-05 22:04 +08 起按用户要求恢复录制（term 组，guest 时限 2400 s）。旧内核 0fd17a13 上录制超过 1800 秒不结束而一度放弃；现在即使再卡住，也会按时限保留不少于 min/4 的部分镜像。

## 来源与许可

GPL-3.0。ish、`tools/jit_aot`（gen.py 等，构建时从固定提交取用）和 `workloads/` 中的上游脚本来自
[OpenMinis/ish-arm64](https://github.com/OpenMinis/ish-arm64)；`scripts/prepare_rootfs.sh` 的配置段、
`scripts/image_info.py`、`workloads/minis/` 和录制关卡的做法来自 MinisRoot（`deps/prepare_alpine_rootfs.sh`、
`deps/aot/tools/record_local.sh`）。

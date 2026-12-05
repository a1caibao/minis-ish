# minis-ish

[Minis Root](https://github.com/doimty/MinisRoot) 内置 ish（Alpine Linux aarch64）环境的附加组件，全部在公开的 GitHub Actions 上构建并以 Release 附件发布。

| 目录 | 内容 | 工作流 | Release |
|---|---|---|---|
| [`aojit/`](aojit/) | AOJIT（AOT）镜像：Alpine 常用模块的 JIT 翻译预先录好，随 App 链接 | `.github/workflows/aojit-record.yml` | `aojit-<abi>` |
| [`frida/`](frida/README.md) | Frida 16.1.4 客户端（Python 绑定 + frida-tools） | `.github/workflows/frida-build.yml` | `frida-v16.1.4` |
| [`rea/`](rea/README.md) | REA 逆向工程智能体（MCP 服务器，radare2 + Frida 16.1.4） | `.github/workflows/rea-build.yml` | `rea-v7.0.0-ish.1` |

许可证：GPL-3.0（见 [LICENSE](LICENSE)）。ish 及 AOJIT 工具链来自 [OpenMinis/ish-arm64](https://github.com/OpenMinis/ish-arm64)（GPLv3，附加条款见其 LICENSE.IOS）。

## AOJIT 镜像

Minis Root 的 libish 以 AOT-only 方式构建（`-Djit=true -Djit_emit=false`），运行时不生成可执行内存；
模块的 ARM64 翻译要预先在 Mac 上用同一 ish 提交录制成 `aot_<名>_<版本>.S`，再链接进 App。
本仓库在 GitHub 的 macOS arm64 runner 上完成录制：

- ish 固定为 OpenMinis/ish-arm64 `0fd17a135e78b7a0cf08a4f5831217bbb76ed22f`（即 MinisRoot 的 `deps/ish`）。镜像只会被 abi 相同的 ish 加载，abi 写在 Release 名 `aojit-<abi>` 和 `manifest.json` 里。
- 根文件系统与 App 自带的完全一致（`deps/prepare_alpine_rootfs.sh` 的流程：Alpine 3.21.0 minirootfs → fakefsify → 同样的配置），其余包为录制当天 `apk add` 的版本。
- 三批：`core`（musl、busybox、OpenSSL、Python、curl、git、ssh 等）、`tools`（node、numpy、Pillow、perl、nmap 等）、`big`（Go、LLVM、john、ffuf）。

详见 [aojit/README.md](aojit/README.md)（运行方法、清单格式、MinisRoot 如何下载使用）。

## Frida 客户端

Frida 16.1.4 客户端（Python 绑定 + frida-tools 12.2.1），musl aarch64，供 Minis Root 的 ish（Alpine 3.21，CPython 3.12）离线全局安装。源码与说明见 [`frida/`](frida/README.md)，工作流 `.github/workflows/frida-build.yml`，发布在 Release [`frida-v16.1.4`](https://github.com/doimty/minis-ish/releases/tag/frida-v16.1.4)。客户端 16.1.4 必须配合手机上的 frida-server 16.1.4。

## REA

[REA](https://github.com/morluto/rea)（rea-agents 7.0.0，MIT）的 ish 适配版，在 Minis 中作为 MCP 服务器（stdio 或本地 HTTP）提供逆向分析工具：静态分析由 radare2 代替 Ghidra/Hopper/IDA，动态分析通过 Frida 16.1.4（配合手机上的 frida-server 16.1.4），在 ish 上必然失败的工具自动隐藏。不 fork 上游：构建时拉取上游 tag 再打补丁。`rea/` 目录单独采用 MIT 许可证。安装、Minis 配置、工具可用性与限制见 [`rea/`](rea/README.md)，工作流 `.github/workflows/rea-build.yml`，发布在 Release [`rea-v7.0.0-ish.1`](https://github.com/doimty/minis-ish/releases/tag/rea-v7.0.0-ish.1)。

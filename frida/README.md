# Frida 16.1.4 客户端（musl aarch64）— Minis Root / iSH Alpine

在 GitHub Actions 免费 arm64 runner（`ubuntu-24.04-arm`）上的 `alpine:3.21` 容器里，从 `frida/frida@16.1.4` 源码编出 musl 版 Python 绑定，连同 frida-tools 12.2.1 及全部依赖打成离线全局安装包，供 Minis Root 的 ish（Alpine 3.21 aarch64，musl 1.2.5，CPython 3.12 `/usr/bin/python3`）使用。

PyPI 上 frida 16.1.4 只有 manylinux（glibc）wheel，ish 的 musl 环境无法使用，所以必须自编。

## 版本对应

| 组件 | 版本 |
| --- | --- |
| Frida 核心 / Python 绑定 | 16.1.4（`frida-16.1.4-cp37-abi3-linux_aarch64.whl`，musl） |
| frida-tools | 12.2.1（PyPI 只有 sdist，构建时打成纯 Python wheel） |
| 目标环境 | Alpine 3.21 aarch64、musl 1.2.5、CPython 3.12 |

**客户端 16.1.4 必须配合手机上的 frida-server 16.1.4**；版本不一致时连接会失败或行为异常。

## 安装（在 Minis 的 ish 终端里）

从 [Release `frida-v16.1.4`](https://github.com/doimty/minis-ish/releases/tag/frida-v16.1.4) 下载：

- `frida-16.1.4-ish-musl-aarch64-global.zip`（离线安装包）
- `frida-16.1.4-ish-musl-aarch64-global.zip.sha256`
- `frida-16.1.4-minis-global-deploy.md`（部署说明，ZIP 的 SHA256、wheel 列表都是实测值）

推荐把 ZIP 和部署说明一起交给 Minis 中能执行终端命令的助手，按说明第 5 节执行；也可以在 ZIP 所在目录手工运行说明第 5.2 节的完整代码块。已备好 `python3`/`py3-pip`/`unzip` 时，最简方式：

```sh
sha256sum -c frida-16.1.4-ish-musl-aarch64-global.zip.sha256
unzip frida-16.1.4-ish-musl-aarch64-global.zip
sh frida-16.1.4-ish-musl-aarch64-global/install.sh
```

`install.sh` 会检查 Linux / aarch64 / musl / Alpine 3.21 / CPython 3.12 / root，校验 `SHA256SUMS`，用 `pip --isolated --prefix /usr --no-index --only-binary=:all: --break-system-packages` 从包内 `wheels/` 离线装到系统 Python（不建虚拟环境），最后运行 `check_global.py` 自检（版本、`pip check`、原生导入、`frida`/`frida-ps` 版本与帮助、模块与命令路径）。自检不连接任何设备。

## 构建方法

工作流：[`.github/workflows/frida-build.yml`](../.github/workflows/frida-build.yml)，手动触发（`workflow_dispatch`，输入 `frida_version` 默认 16.1.4、`tools_version` 默认 12.2.1、`release` 默认 true）。

1. `scripts/build-in-alpine.sh`（`alpine:3.21` 容器内）：apk 装构建依赖 → 浅克隆 frida@16.1.4 及 frida-gum / frida-core / frida-python / frida-tools / releng/meson 子模块 → 旧 Makefile 构建 `make build/tmp_thin-linux-arm64-musl/frida-python3.12/.frida-stamp`（`releng/detect-variant.sh` 在 musl 上返回 `musl`，自动下载 `build.frida.re/deps/20230622` 预编译的 `toolchain-linux-arm64-musl` 和 `sdk-linux-arm64-musl`）→ 用 frida-python 的 `setup.py`（`FRIDA_EXTENSION` 指向编好的 `_frida.so`）打 abi3 wheel → 把 frida-tools 12.2.1 sdist 打成 wheel → `pip download` 其余依赖（仅 wheel）→ 干净 venv 自检。
2. `scripts/package.py`：组装 ZIP（`install.sh`、`check_global.py`、`requirements.lock`、`manifest.json`、`SHA256SUMS`、`README.md`、`static-validation.json`、`upstream-inputs.json`、`wheels/`），按 `docs/deploy-template.md` 生成填入实测值的部署说明。
3. `scripts/verify-fresh-alpine.sh`：在**全新** `alpine:3.21` 容器中从部署说明里提取第 5.2 节主代码块原样执行，再跑 `check_global.py`。
4. 上传 artifact，并在 tag `frida-v16.1.4` 上发布 Release。

GCC 14（Alpine 3.21）把若干旧警告升级成了错误，构建脚本用 `-Wno-error=incompatible-pointer-types` 等选项降级回警告。

## 目录

```
frida/
  scripts/build-in-alpine.sh     容器内构建 + venv 自检
  scripts/package.py             组装 ZIP、生成部署说明
  scripts/verify-fresh-alpine.sh 全新容器内按说明部署验收
  bundle/install.sh              包内全局安装器
  bundle/check_global.py         包内自检
  bundle/README.md               包内说明
  docs/deploy-template.md        部署说明模板
```

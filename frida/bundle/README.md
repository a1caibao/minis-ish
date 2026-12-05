# Frida @FRIDA_VERSION@ 全局离线安装包（ish / Minis Root，musl aarch64）

- 目标：Minis Root 内的 Alpine 3.21 aarch64（musl 1.2.5）系统 Python `/usr/bin/python3`（CPython 3.12）
- Frida 核心：@FRIDA_VERSION@；frida-tools：@TOOLS_VERSION@
- **客户端 @FRIDA_VERSION@ 必须配合手机上的 frida-server @FRIDA_VERSION@ 使用。**

## 内容

- `install.sh`：检查环境（Linux / aarch64 / musl / Alpine 3.21 / CPython 3.12 / root），校验 `SHA256SUMS`，用 `pip --isolated --prefix /usr --no-index --only-binary=:all: --break-system-packages` 从 `wheels/` 离线装到系统 Python，然后运行 `check_global.py`
- `check_global.py`：本地自检（版本、`pip check`、原生导入、`frida`/`frida-ps` 版本与帮助、模块和命令路径），不连接设备
- `requirements.lock`、`manifest.json`、`SHA256SUMS`、`static-validation.json`、`upstream-inputs.json`
- `wheels/`：

@WHEEL_LIST@

## 安装

推荐按配套的 `frida-@FRIDA_VERSION@-minis-global-deploy.md` 执行完整流程。已具备 python3 / py3-pip 时也可直接：

```sh
sh install.sh
```

构建来源：<https://github.com/doimty/minis-ish/tree/main/frida>

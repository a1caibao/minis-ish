# minis-aojit
AOJIT (AOT) images for Minis Root, recorded on GitHub Actions from OpenMinis/ish-arm64 and published as release assets

## Frida

Frida 16.1.4 客户端（Python 绑定 + frida-tools 12.2.1），musl aarch64，供 Minis Root 的 ish（Alpine 3.21，CPython 3.12）离线全局安装。源码与说明见 [`frida/`](frida/README.md)，工作流 `.github/workflows/frida-build.yml`，发布在 Release [`frida-v16.1.4`](https://github.com/doimty/minis-ish/releases/tag/frida-v16.1.4)。客户端 16.1.4 必须配合手机上的 frida-server 16.1.4。

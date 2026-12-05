# rea-ish 版本变化

发布时工作流把当前版本的一节放进 Release 说明。

## 7.0.0-ish.2

变化（相对 rea-v7.0.0-ish.1）：

- 新增 **r2ghidra**（radareorg/r2ghidra 5.9.8，Ghidra 的 C++ 反编译器做成 radare2 原生插件，无 JVM）：附件 `rea-r2ghidra-5.9.8-alpine3.21-aarch64.tar.zst`，针对 Alpine 3.21 的 `radare2 5.9.8-r0` 编译，只带 AARCH64、ARM（含 Thumb）、x86（32/64）的 SLEIGH 规格。插件装在 radare2 系统插件目录（`/usr/lib/radare2/5.9.8/core_ghidra.so`，规格在同目录 `r2ghidra_sleigh/`），所有用户可用。
- `install.sh` 默认下载、校验（`SHA256SUMS`）并解压 r2ghidra；`--no-r2ghidra` 或 `REA_ISH_NO_R2GHIDRA=1` 跳过，`--r2ghidra FILE` 用已下载的包；radare2 不是 5.9.8 时自动跳过。
- `rea-ish`：装了 r2ghidra 且未设置 `R2IDA_DECOMPILER` 时伪代码用 `pdg`，否则 `pdc`；`rea-ish doctor` 和 `rea-ish --ish-env` 会显示当前伪代码引擎。
- radare2 引擎（`r2_ida_mcp.py`）：`pdg` 报错、无输出或让 radare2 崩溃时自动改用 `pdc`，结果开头注明回退原因。
- CI：新增 r2ghidra 构建 + 测试（aarch64 ELF 及 x86-64、x86、Thumb 目标文件上的 `pdg`），MCP 反编译路径测试 `pdg` / 回退 / `pdc` 三种情况。
- 其余附件按 ish.2 重新生成（内容同 ish.1 外加上述改动）。

## 7.0.0-ish.1

首个版本：radare2 引擎（`pdc` 伪代码）、Frida 16.1.4 shim、stdio / HTTP MCP。

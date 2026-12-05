#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Decompile path of r2_ida_mcp.py (REA's radare2 engine) over MCP stdio.

usage: r2-decompiler.test.py <r2_ida_mcp.py> <elf> <function> <mode>
  mode pdg       R2IDA_DECOMPILER=pdg, r2ghidra installed: expect Ghidra output
  mode fallback  R2IDA_DECOMPILER=pdg with a broken SLEIGHHOME: expect the pdc
                 fallback (decompiler=pdc, fallback_reason set)
  mode pdc       R2IDA_DECOMPILER=pdc: expect radare2 pdc output
Prints the decompiler result and exits non-zero on failure.
"""
import json
import os
import subprocess
import sys

server, elf, func, mode = sys.argv[1:5]
env = dict(os.environ)
env["R2IDA_DECOMPILER"] = "pdc" if mode == "pdc" else "pdg"
if mode == "fallback":
    env["SLEIGHHOME"] = "/nonexistent-sleigh-home"
proc = subprocess.Popen([sys.executable, server], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                        env=env, text=True)
seq = 0


def call(method, params=None):
    global seq
    seq += 1
    proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": seq, "method": method, "params": params or {}}) + "\n")
    proc.stdin.flush()
    while True:
        line = proc.stdout.readline()
        if not line:
            raise SystemExit("FAIL: server exited")
        msg = json.loads(line)
        if msg.get("id") == seq:
            if "error" in msg:
                raise SystemExit("FAIL: %s: %s" % (method, msg["error"]))
            return msg["result"]


def tool(name, args):
    res = call("tools/call", {"name": name, "arguments": args})
    text = res["content"][0]["text"]
    if res.get("isError"):
        raise SystemExit("FAIL: %s: %s" % (name, text))
    return json.loads(text)


call("initialize", {"protocolVersion": "2025-06-18"})
opened = tool("idb_open", {"input_path": elf})
if opened.get("error"):
    raise SystemExit("FAIL: idb_open: %s" % opened["error"])
out = tool("decompile", {"addr": func, "max_lines": 200})
proc.stdin.close()
proc.wait(timeout=60)
code = out.get("code") or ""
print("decompiler=%s fallback_reason=%s" % (out.get("decompiler"), out.get("fallback_reason")))
print(code)
ok = bool(code.strip()) and "{" in code
if mode == "pdg":
    ok = ok and out.get("decompiler") == "pdg" and not out.get("fallback_reason") \
        and "Ghidra Decompiler Error" not in code
elif mode == "fallback":
    ok = ok and out.get("decompiler") == "pdc" and bool(out.get("fallback_reason"))
else:
    ok = ok and out.get("decompiler") == "pdc" and not out.get("fallback_reason")
if not ok:
    raise SystemExit("FAIL: decompile (%s)" % mode)
print("OK: decompile (%s)" % mode)

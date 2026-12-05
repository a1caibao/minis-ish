#!/usr/bin/env node
// SPDX-License-Identifier: MIT
// MCP smoke test for rea-ish: start `rea mcp` over stdio, list tools, open a
// binary through the radare2 backend and call the core engine-backed tools.
//
// usage: node mcp-smoke.mjs --cmd "<server command>" --binary /path/to/elf
//          [--probe] [--json out.json]
// --probe additionally calls every advertised tool with best-effort arguments
// and reports ok/error per tool (used to build the hidden-tools list).
import { spawn } from "node:child_process";
import { writeFileSync } from "node:fs";

const argv = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : fallback;
};
const command = opt("--cmd", "rea-ish mcp");
const binary = opt("--binary");
const probe = argv.includes("--probe");
const jsonOut = opt("--json");
const timeoutMs = Number(opt("--timeout", "600000"));
if (!binary) {
  console.error("--binary is required");
  process.exit(2);
}

const child = spawn("/bin/sh", ["-c", command], { stdio: ["pipe", "pipe", "inherit"] });
let buffer = "";
let nextId = 0;
const pending = new Map();
child.stdout.on("data", (chunk) => {
  buffer += chunk;
  let i;
  while ((i = buffer.indexOf("\n")) >= 0) {
    const line = buffer.slice(0, i);
    buffer = buffer.slice(i + 1);
    if (!line.trim()) continue;
    let msg;
    try {
      msg = JSON.parse(line);
    } catch {
      continue;
    }
    if (msg.id !== undefined && pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
    }
  }
});
child.on("exit", (code) => {
  for (const resolve of pending.values()) resolve({ error: { message: `server exited ${code}` } });
});
const request = (method, params) =>
  new Promise((resolve) => {
    const id = ++nextId;
    pending.set(id, resolve);
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, ...(params ? { params } : {}) }) + "\n");
  });
const notify = (method) => child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method }) + "\n");
const timer = setTimeout(() => {
  console.error(`TIMEOUT after ${timeoutMs} ms`);
  process.exit(3);
}, timeoutMs);

const textOf = (res) =>
  (res?.result?.content ?? []).map((c) => (c.type === "text" ? c.text : `[${c.type}]`)).join("\n");
const summarize = (res) => {
  if (res.error) return { ok: false, error: res.error.message };
  const text = textOf(res);
  if (res.result?.isError) return { ok: false, error: text.slice(0, 400) };
  const structured = res.result?.structuredContent;
  return { ok: true, text, structured };
};
const call = async (name, args) => summarize(await request("tools/call", { name, arguments: args }));

const results = {};
const record = (name, r, extra) => {
  results[name] = { ok: r.ok, ...(r.ok ? {} : { error: r.error }), ...(extra ?? {}) };
  const tag = r.ok ? "PASS" : "FAIL";
  console.log(`[${tag}] ${name}${r.ok ? "" : `: ${String(r.error).replace(/\s+/g, " ").slice(0, 300)}`}`);
};

const init = await request("initialize", {
  protocolVersion: "2025-06-18",
  capabilities: {},
  clientInfo: { name: "rea-ish-smoke", version: "1" },
});
console.log("server:", JSON.stringify(init.result?.serverInfo ?? init.error));
notify("notifications/initialized");

let tools = [];
let cursor;
do {
  const page = await request("tools/list", cursor ? { cursor } : {});
  tools.push(...(page.result?.tools ?? []));
  cursor = page.result?.nextCursor;
} while (cursor);
console.log(`tools/list: ${tools.length} tools`);
const names = new Set(tools.map((t) => t.name));

const open = await call("open_binary", { path: binary });
record("open_binary", open);

const overview = await call("binary_overview", {});
record("binary_overview", overview);

const has = (needle, r) => r.ok && JSON.stringify(r.structured ?? r.text).includes(needle);
const core = [
  ["list_procedures", {}, (r) => has("main", r)],
  ["search_procedures", { pattern: "check" }, (r) => has("check", r)],
  ["procedure_address", { procedure: "main" }, (r) => r.ok],
  ["procedure_assembly", { procedure: "main" }, (r) => /bl\b|call/.test(JSON.stringify(r.structured ?? r.text))],
  ["procedure_pseudo_code", { procedure: "main" }, (r) => has("main", r)],
  ["list_strings", {}, (r) => has("rea-ish-secret", r)],
  ["search_strings", { pattern: "secret" }, (r) => has("rea-ish-secret", r)],
  ["procedure_callees", { procedure: "main" }, (r) => has("check", r) || has("0x", r)],
  ["analyze_function", { procedure: "check" }, (r) => r.ok],
  ["read_function_instructions", { procedure: "check" }, (r) => r.ok],
];
for (const [name, args, verify] of core) {
  if (!names.has(name)) {
    record(name, { ok: false, error: "not advertised" });
    continue;
  }
  const r = await call(name, args);
  record(name, r.ok && !verify(r) ? { ok: false, error: `unexpected result: ${(r.text ?? "").slice(0, 300)}` } : r);
}
// xrefs to check(): resolve its address first
const addr = await call("procedure_address", { procedure: "check" });
const checkAddress = /0x[0-9a-f]+/i.exec(JSON.stringify(addr.structured ?? addr.text ?? ""))?.[0];
if (checkAddress) {
  const r = await call("xrefs", { address: checkAddress });
  record("xrefs", r.ok && !has("0x", r) ? { ok: false, error: "no references" } : r, { address: checkAddress });
  const c = await call("resolve_containing_procedure", { address: checkAddress });
  record("resolve_containing_procedure", c);
}
if (names.has("execute_rizin_command")) {
  const r = await call("execute_rizin_command", { path: binary, command: "iI" });
  record("execute_rizin_command", r.ok && !has("arm", r) && !has("bits", r) ? { ok: false, error: "no info" } : r);
}
for (const [name, args] of [
  ["inspect_elf_dependencies", { path: binary }],
  ["inspect_binary_hardening", { path: binary }],
  ["inspect_artifact", { path: binary }],
]) {
  if (names.has(name)) record(name, await call(name, args));
}

// Optional (reported, not fatal): PTY process capture with the musl node-pty.
if (names.has("capture_process_scenario")) {
  const r = await call("capture_process_scenario", { executable: binary, arguments: ["rea-ish-secret"], timeout_ms: 60000 });
  const ok = r.ok && JSON.stringify(r.structured ?? r.text).includes("access granted");
  console.log(`[${ok ? "PASS" : "WARN"}] capture_process_scenario (optional)${ok ? "" : `: ${String(r.error ?? r.text).replace(/\s+/g, " ").slice(0, 300)}`}`);
  results.capture_process_scenario = { ok, optional: true };
}

if (probe) {
  const skip = new Set(Object.keys(results));
  for (const tool of tools) {
    if (skip.has(tool.name)) continue;
    const props = tool.inputSchema?.properties ?? {};
    const required = tool.inputSchema?.required ?? [];
    const args = {};
    for (const key of required) {
      const p = props[key] ?? {};
      if (key === "path" || key === "file") args[key] = binary;
      else if (key === "procedure") args[key] = "main";
      else if (key === "address") args[key] = checkAddress ?? "0x0";
      else if (p.type === "integer" || p.type === "number") args[key] = p.minimum ?? 1;
      else if (p.type === "boolean") args[key] = false;
      else if (p.type === "array") args[key] = [];
      else if (p.type === "object") args[key] = {};
      else if (Array.isArray(p.enum)) args[key] = p.enum[0];
      else args[key] = key.includes("pattern") ? "main" : "x";
    }
    let r = await call(tool.name, args);
    if (!r.ok && /No app is open/.test(String(r.error))) {
      await call("open_binary", { path: binary });
      r = await call(tool.name, args);
    }
    const code = /"code":"([a-z_]+)"/.exec(String(r.error ?? ""))?.[1];
    results[tool.name] = {
      ok: r.ok,
      probe: true,
      ...(r.ok ? {} : { code, error: String(r.error).slice(0, 500) }),
    };
  }
}

const failedCore = Object.entries(results).filter(([, v]) => !v.ok && !v.probe && !v.optional);
console.log(`core: ${Object.values(results).filter((v) => !v.probe && !v.optional && v.ok).length} passed, ${failedCore.length} failed`);
if (jsonOut) writeFileSync(jsonOut, JSON.stringify({ tools: [...names], results }, null, 2));
clearTimeout(timer);
child.stdin.end();
child.kill();
process.exit(failedCore.length === 0 ? 0 : 1);

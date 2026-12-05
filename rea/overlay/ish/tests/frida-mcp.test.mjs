#!/usr/bin/env node
// SPDX-License-Identifier: MIT
// REA's Frida MCP tools through the rea-ish shim, against tests/fake_frida
// (set PYTHONPATH to it and REA_FRIDA_REMOTE=127.0.0.1:27042).
// usage: node frida-mcp.test.mjs "<server command>"
import { connect } from "./mcp-client.mjs";

const server = await connect(process.argv[2] ?? "rea-ish mcp");
let failed = 0;
const check = (name, cond, detail) => {
  console.log(`[${cond ? "PASS" : "FAIL"}] ${name}${cond ? "" : `: ${String(detail).slice(0, 400)}`}`);
  if (!cond) failed++;
};
const devices = await server.call("list_frida_devices", {});
check("list_frida_devices shows REA_FRIDA_REMOTE", devices.ok && devices.text.includes("socket@127.0.0.1:27042"), devices.text);
const procs = await server.call("list_frida_processes", { device_id: "socket@127.0.0.1:27042" });
check("list_frida_processes on the remote device", procs.ok && procs.text.includes("SpringBoard"), procs.text);
const start = await server.call("start_frida_session", { mode: "attach", pid: 4242 });
const sessionId = start.json?.session_id ?? start.structured?.session_id;
check("start_frida_session (default device -> remote alias)", start.ok && sessionId && start.text.includes("socket@127.0.0.1:27042"), start.text);
if (sessionId) {
  const load = await server.call("load_frida_script", { session_id: sessionId, source_kind: "inline", source: "send({hello:1})" });
  check("load_frida_script", load.ok, load.text);
  await new Promise((r) => setTimeout(r, 1500));
  const status = await server.call("frida_session_status", { session_id: sessionId, detail: "complete" });
  check("frida_session_status captured the agent message", status.ok && status.text.includes("hello"), status.text);
  const close = await server.call("close_frida_session", { session_id: sessionId });
  check("close_frida_session", close.ok, close.text);
}
server.close();
console.log(`frida MCP: ${failed === 0 ? "all passed" : `${failed} failed`}`);
process.exit(failed === 0 ? 0 : 1);

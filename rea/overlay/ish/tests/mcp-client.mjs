// SPDX-License-Identifier: MIT
// Tiny MCP stdio client used by the rea-ish tests.
import { spawn } from "node:child_process";

export const connect = async (command, { timeoutMs = 300000 } = {}) => {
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
  const timer = setTimeout(() => {
    console.error(`TIMEOUT after ${timeoutMs} ms`);
    child.kill();
    process.exit(3);
  }, timeoutMs);
  const request = (method, params) =>
    new Promise((resolve) => {
      const id = ++nextId;
      pending.set(id, resolve);
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, ...(params ? { params } : {}) }) + "\n");
    });
  const init = await request("initialize", {
    protocolVersion: "2025-06-18",
    capabilities: {},
    clientInfo: { name: "rea-ish-test", version: "1" },
  });
  child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n");
  const call = async (name, args) => {
    const res = await request("tools/call", { name, arguments: args });
    const text = (res.result?.content ?? []).map((c) => c.text ?? "").join("\n");
    let json;
    try {
      json = JSON.parse(text);
    } catch {
      json = undefined;
    }
    return { ok: !res.error && !res.result?.isError, text, json, structured: res.result?.structuredContent };
  };
  const close = () => {
    clearTimeout(timer);
    child.stdin.end();
    child.kill();
  };
  return { init, request, call, close };
};

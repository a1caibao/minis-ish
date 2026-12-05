#!/usr/bin/env node
// SPDX-License-Identifier: MIT
// Streamable-HTTP check: initialize + tools/list against `rea-ish mcp --http`.
// usage: node mcp-http.test.mjs http://127.0.0.1:18765/mcp
const url = process.argv[2];
const headers = { "content-type": "application/json", accept: "application/json, text/event-stream" };
const parse = async (res) => {
  const body = await res.text();
  if ((res.headers.get("content-type") ?? "").includes("text/event-stream")) {
    const data = body.split("\n").filter((l) => l.startsWith("data:")).map((l) => l.slice(5).trim());
    return JSON.parse(data[data.length - 1]);
  }
  return JSON.parse(body);
};
const init = await fetch(url, {
  method: "POST",
  headers,
  body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "http-test", version: "1" } } }),
});
const session = init.headers.get("mcp-session-id");
const initBody = await parse(init);
console.log(`[${init.ok ? "PASS" : "FAIL"}] HTTP initialize: ${init.status} ${JSON.stringify(initBody.result?.serverInfo ?? initBody.error)}`);
const h2 = { ...headers, ...(session ? { "mcp-session-id": session } : {}), "mcp-protocol-version": initBody.result?.protocolVersion ?? "2025-06-18" };
await fetch(url, { method: "POST", headers: h2, body: JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) });
const list = await fetch(url, { method: "POST", headers: h2, body: JSON.stringify({ jsonrpc: "2.0", id: 2, method: "tools/list" }) });
const listBody = await parse(list);
const count = listBody.result?.tools?.length ?? 0;
console.log(`[${count > 0 ? "PASS" : "FAIL"}] HTTP tools/list: ${count} tools`);
if (session) await fetch(url, { method: "DELETE", headers: h2 });
process.exit(init.ok && count > 0 ? 0 : 1);

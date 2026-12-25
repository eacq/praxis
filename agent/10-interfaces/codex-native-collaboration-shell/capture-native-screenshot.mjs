// Capture a screenshot of the running overlay via CDP and write a PNG.
// Usage: node capture-native-screenshot.mjs [port] [outPng]
import { writeFile } from "node:fs/promises";

const port = process.argv[2] || "9334";
const outPng = process.argv[3] || "F:/codex/.codex/project/agent-collaboration-workspace/evidence/native-overlay-26.810.png";

function rpc(ws) {
  let next = 1;
  const pending = new Map();
  ws.addEventListener("message", (event) => {
    const msg = JSON.parse(event.data);
    if (msg.id && pending.has(msg.id)) {
      const { resolve, reject } = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) reject(new Error(msg.error.message));
      else resolve(msg.result);
    }
  });
  return (method, params = {}) =>
    new Promise((resolve, reject) => {
      const id = next++;
      pending.set(id, { resolve, reject });
      ws.send(JSON.stringify({ id, method, params }));
    });
}

const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = list.find((t) => t.type === "page" && t.url.startsWith("app://-/index.html"));
if (!page) throw new Error("native target missing");

const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((resolve, reject) => {
  ws.addEventListener("open", resolve, { once: true });
  ws.addEventListener("error", reject, { once: true });
});

await rpc(ws)("Emulation.setDeviceMetricsOverride", {
  width: 1440,
  height: 900,
  deviceScaleFactor: 1,
  mobile: false,
});
await rpc(ws)("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: "light" }] });
const shot = await rpc(ws)("Page.captureScreenshot", { format: "png", fromSurface: true });
if (!shot || !shot.data) throw new Error("screenshot capture failed");
await writeFile(outPng, Buffer.from(shot.data, "base64"));
console.log(JSON.stringify({ ok: true, out: outPng, bytes: Buffer.from(shot.data, "base64").length, captured_at: new Date().toISOString() }, null, 2));
ws.close();

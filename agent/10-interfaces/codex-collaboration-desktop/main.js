// 智能体协作工作台 — 独立桌面端（Electron）。
//
// 融合模型：桌面窗口与网络端口端运行完全相同的后端（web-service.mjs）、
// 相同的前端核心（codex-multica-shell/ui）和相同的 GEA 投影/动作适配器。
// 这里把 web-service 直接嵌入 Electron 主进程，再让窗口加载同一个
// http://127.0.0.1:<port>/?token=... 地址 —— 没有第二个控制器，也不复制状态。

"use strict";

const { app, BrowserWindow, shell } = require("electron");
const path = require("node:path");
const fs = require("node:fs");
const net = require("node:net");
const crypto = require("node:crypto");
const { pathToFileURL } = require("node:url");

const repositoryRoot = process.env.GEA_COLLAB_ROOT || "F:\\codex";
const shellDir = path.join(repositoryRoot, "agent", "10-interfaces", "codex-multica-shell");
const webServicePath = path.join(shellDir, "web-service.mjs");
const uiHtmlPath = path.join(shellDir, "ui", "dist", "index.html");
const stateDir = path.join(repositoryRoot, ".codex", "project", "agent-collaboration-workspace");
const tokenPath = path.join(stateDir, "web-bridge-token.txt");

function loadOrCreateToken() {
  try {
    if (fs.existsSync(tokenPath)) {
      const existing = fs.readFileSync(tokenPath, "utf8").trim();
      if (/^[a-f0-9]{64}$/i.test(existing)) return existing.toLowerCase();
    }
  } catch {
    // regenerate below
  }
  const token = crypto.randomBytes(32).toString("hex");
  fs.mkdirSync(stateDir, { recursive: true });
  fs.writeFileSync(tokenPath, token, { encoding: "utf8" });
  return token;
}

function getFreePort() {
  return new Promise((resolve, reject) => {
    const probe = net.createServer();
    probe.unref();
    probe.on("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => resolve(port));
    });
  });
}

async function startEmbeddedWebService(port, token) {
  if (!fs.existsSync(webServicePath)) throw new Error(`web service is missing: ${webServicePath}`);
  if (!fs.existsSync(uiHtmlPath)) throw new Error(`workspace UI is not built: ${uiHtmlPath} (run npm run build:ui in ${shellDir})`);

  // Set the web-service environment before importing it so its top-level
  // constants resolve to this desktop instance.
  process.env.NODE_ENV = "test"; // suppress the standalone auto-listen branch
  process.env.GEA_WEB_PORT = String(port);
  process.env.GEA_WEB_TOKEN = token;
  process.env.GEA_WEB_ROOT = repositoryRoot;
  process.env.GEA_WEB_WORKSPACE = path.join(stateDir, "latest.json");
  process.env.GEA_WEB_PROJECTOR = path.join(repositoryRoot, "scripts", "Open-AgentCollaborationWorkspace.ps1");
  process.env.GEA_WEB_ACTION = path.join(repositoryRoot, "scripts", "Invoke-AgentCollaborationWorkspaceAction.ps1");
  process.env.GEA_WEB_UI = uiHtmlPath;
  process.env.GEA_WEB_IDLE_EXIT_MS = "0";

  const module = await import(pathToFileURL(webServicePath).href);
  const server = module.createWebService();
  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(port, "127.0.0.1", resolve);
  });
  return server;
}

let mainWindow = null;
let server = null;

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on("second-instance", () => {
    if (mainWindow) {
      if (mainWindow.isMinimized()) mainWindow.restore();
      mainWindow.focus();
    }
  });

  app.whenReady().then(async () => {
    try {
      const token = loadOrCreateToken();
      const port = await getFreePort();
      server = await startEmbeddedWebService(port, token);

      try {
        fs.mkdirSync(stateDir, { recursive: true });
        fs.writeFileSync(path.join(stateDir, "desktop-status.json"), JSON.stringify({
          status: "ready",
          pid: process.pid,
          port,
          url: `http://127.0.0.1:${port}/?token=${token}`,
          localhost_only: true,
          shared_backend: "agent/10-interfaces/codex-multica-shell/web-service.mjs",
          source_of_truth: "global-experience-agent",
          started_at: new Date().toISOString(),
        }, null, 2), { encoding: "utf8" });
      } catch {
        // status file is diagnostics-only; a write failure must not block launch
      }

      mainWindow = new BrowserWindow({
        width: 1440,
        height: 900,
        minWidth: 1024,
        minHeight: 640,
        title: "智能体协作工作台",
        autoHideMenuBar: true,
        webPreferences: {
          contextIsolation: true,
          nodeIntegration: false,
          sandbox: true,
        },
      });

      mainWindow.webContents.setWindowOpenHandler(({ url }) => {
        if (/^https?:\/\//i.test(url)) shell.openExternal(url);
        return { action: "deny" };
      });

      await mainWindow.loadURL(`http://127.0.0.1:${port}/?token=${token}`);
    } catch (error) {
      if (mainWindow) {
        mainWindow.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(`<h2>智能体协作工作台启动失败</h2><pre>${String(error && error.message || error)}</pre>`)}`);
      }
      console.error(error);
    }
  });

  app.on("window-all-closed", () => {
    app.quit();
  });

  app.on("before-quit", () => {
    if (server) {
      try { server.close(); } catch { /* best-effort */ }
    }
  });

  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0 && mainWindow) mainWindow.show();
  });
}

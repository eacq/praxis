#!/usr/bin/env node
/**
 * Dependency-free CDP verification harness for the Agent Collaboration Workspace.
 *
 * Launch order per owner contract:
 *   1. demo attempt  -> open the built React shell without a bridge (demo snapshot)
 *   2. real-machine  -> open a real projection view (latest.html / overlay route)
 *   3. feature implementation after verification passes
 *
 * Usage:
 *   node cdp-verify.mjs <url> [--out <dir>] [--viewport <w>x<h>] [--scale-check <w1>x<h1>] [--cdp-port <port>] [--markdown-fixture-check] [--real-note-check]
 *
 * Examples:
 *   node cdp-verify.mjs file:///F:/codex/agent/10-interfaces/codex-multica-shell/ui/dist/index.html
 *   node cdp-verify.mjs file:///F:/codex/.codex/project/agent-collaboration-workspace/latest.html --viewport 1440x900
 */

import { spawn } from "node:child_process";
import { mkdir, readFile, writeFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const CHROME =
  process.env.CHROME_PATH ||
  "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe";

function parseArgs(argv) {
  const args = { url: null, out: null, viewport: null, scaleCheck: null, shortcutCheck: false, optimizationCheck: false, capabilityCheck: false, markdownFixtureCheck: false, realNoteCheck: false, theme: "light", cdpPort: null };
  for (let i = 0; i < argv.length; i += 1) {
    const value = argv[i];
    if (value === "--out") args.out = argv[++i];
    else if (value === "--viewport") args.viewport = argv[++i];
    else if (value === "--scale-check") args.scaleCheck = argv[++i];
    else if (value === "--shortcut-check") args.shortcutCheck = true;
    else if (value === "--optimization-check") args.optimizationCheck = true;
    else if (value === "--capability-check") args.capabilityCheck = true;
    else if (value === "--markdown-fixture-check") args.markdownFixtureCheck = true;
    else if (value === "--real-note-check") args.realNoteCheck = true;
    else if (value === "--theme") args.theme = argv[++i];
    else if (value === "--cdp-port") args.cdpPort = Number(argv[++i]);
    else if (!value.startsWith("--")) args.url = value;
  }
  return args;
}

async function loadMarkdownFixture(url) {
  const workspaceUrl = new URL("/api/workspace", url);
  const response = await fetch(workspaceUrl);
  if (!response.ok) throw new Error(`Markdown fixture projection returned ${response.status}.`);
  const snapshot = await response.json();
  const successImage = "https://fixture.agent-workbench.invalid/markdown-image.png";
  const failedImage = "https://fixture.agent-workbench.invalid/markdown-image-missing.png";
  snapshot.vault_file = {
    path: snapshot.vault_file?.path || "knowledge-vault/fixtures/Markdown Assets.md",
    content: `# Desktop Markdown visibility fixture\n\nRelated note: [[Agent Memory System]]\n\n![Remote image loaded](${successImage})\n\n![Remote image fallback](${failedImage})`,
  };
  return snapshot;
}

function parseViewport(value) {
  if (!value) return null;
  const match = /^(\d+)x(\d+)$/.exec(value);
  if (!match) throw new Error(`Invalid viewport: ${value}`);
  return { width: Number(match[1]), height: Number(match[2]) };
}

async function launchChrome(userDataDir) {
  const args = [
    "--headless=new",
    "--remote-debugging-port=0",
    `--user-data-dir=${userDataDir}`,
    "--no-first-run",
    "--disable-gpu",
    "--disable-extensions",
    "--no-default-browser-check",
    "about:blank",
  ];
  const chrome = spawn(CHROME, args, { stdio: ["ignore", "ignore", "pipe"] });

  let port = null;
  for (let attempt = 0; attempt < 120; attempt += 1) {
    try {
      const content = await readFile(join(userDataDir, "DevToolsActivePort"), "utf8");
      port = Number(content.split(/\r?\n/)[0].trim());
      if (port > 0) break;
    } catch {
      // DevToolsActivePort is written shortly after startup.
    }
    await new Promise((resolveDelay) => setTimeout(resolveDelay, 250));
  }
  if (!port) {
    chrome.kill();
    throw new Error("Chrome CDP port was not published.");
  }
  return { chrome, port };
}

async function waitForTarget(port, url, preferredPrefix = null) {
  for (let attempt = 0; attempt < 80; attempt += 1) {
    try {
      const response = await fetch(`http://127.0.0.1:${port}/json/list`);
      const targets = await response.json();
      const pages = targets.filter((target) => target.type === "page");
      const page = (preferredPrefix ? pages.find((target) => target.url === preferredPrefix) : null) || (preferredPrefix ? pages.find((target) => target.url.startsWith(preferredPrefix) && !target.url.includes("avatar-overlay")) : null) || pages.find((target) => target.url.includes("about:blank") === false && !target.url.includes("avatar-overlay")) || pages.find((target) => target.type === "page");
      if (page?.webSocketDebuggerUrl) return page;
    } catch {
      // CDP endpoint not ready yet.
    }
    await new Promise((resolveDelay) => setTimeout(resolveDelay, 250));
  }
  throw new Error("No page target appeared.");
}

class CdpSession {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
  }

  async open() {
    await new Promise((resolveOpen, rejectOpen) => {
      this.ws.addEventListener("open", resolveOpen, { once: true });
      this.ws.addEventListener("error", () => rejectOpen(new Error("WebSocket error")), { once: true });
    });
    this.ws.addEventListener("message", (event) => {
      const message = JSON.parse(String(event.data));
      if (!message.id) {
        for (const listener of this.listeners.get(message.method) || []) {
          Promise.resolve(listener(message.params)).catch(() => {});
        }
        return;
      }
      const waiter = this.pending.get(message.id);
      if (!waiter) return;
      this.pending.delete(message.id);
      if (message.error) waiter.reject(new Error(message.error.message));
      else waiter.resolve(message.result);
    });
  }

  send(method, params = {}) {
    const id = this.nextId;
    this.nextId += 1;
    return new Promise((resolveSend, rejectSend) => {
      this.pending.set(id, { resolve: resolveSend, reject: rejectSend });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  on(method, listener) {
    const listeners = this.listeners.get(method) || [];
    listeners.push(listener);
    this.listeners.set(method, listeners);
  }

  close() {
    try {
      this.ws.close();
    } catch {
      // Already closed.
    }
  }
}

function delay(ms) {
  return new Promise((resolveDelay) => setTimeout(resolveDelay, ms));
}

async function clickCdpElement(session, selector) {
  const scrollResult = await session.send("Runtime.evaluate", {
    expression: `(() => { const element = document.querySelector(${JSON.stringify(selector)}); if (!element) return false; element.scrollIntoView({ block: "center", inline: "nearest", behavior: "instant" }); return true; })()`,
    returnByValue: true,
  });
  if (!scrollResult.result.value) return false;
  await delay(100);
  const pointResult = await session.send("Runtime.evaluate", {
    expression: `(() => { const element = document.querySelector(${JSON.stringify(selector)}); if (!element) return null; const rect = element.getBoundingClientRect(); const x = Math.round(rect.left + rect.width / 2); const candidates = [Math.round(rect.top + Math.min(5, rect.height / 2)), Math.round(rect.top + rect.height / 2), Math.round(rect.bottom - Math.min(5, rect.height / 2))]; for (const y of candidates) { if (y < 0 || y > innerHeight) continue; const hit = document.elementFromPoint(x, y); if (hit && (hit === element || element.contains(hit))) return { x, y, top: rect.top, bottom: rect.bottom, visible: true, hit: true, hitTag: hit.tagName, hitClass: hit.className || null }; } const y = candidates[1]; const hit = document.elementFromPoint(x, y); return { x, y, top: rect.top, bottom: rect.bottom, visible: rect.width > 0 && rect.height > 0 && rect.bottom > 0 && rect.top < innerHeight, hit: false, hitTag: hit?.tagName || null, hitClass: hit?.className || null }; })()`,
    returnByValue: true,
  });
  const point = pointResult.result.value;
  if (!point || !point.visible) return false;
  if (!point.hit) throw new Error(`CDP target was obstructed after scroll: ${selector} ${JSON.stringify(point)}`);
  await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: point.x, y: point.y, button: "left", clickCount: 1 });
  await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: point.x, y: point.y, button: "left", clickCount: 1 });
  return true;
}

async function waitForApp(session) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const result = await session.send("Runtime.evaluate", {
      expression: `document.readyState === "complete" && !!document.querySelector(".app-shell, .app")`,
      returnByValue: true,
    });
    if (result.result.value) return;
    await delay(250);
  }
  throw new Error("Workspace app did not finish loading.");
}

async function runShortcutCheck(session) {
  const stateExpr = `(() => ({
    activeTab: document.querySelector(".view-tabs button[data-active]")?.textContent.trim() || null,
    inspectorOpen: !!document.querySelector(".execution-inspector"),
    inspectorRail: !!document.querySelector(".inspector-rail"),
    inboxOpen: !!document.querySelector(".inbox-panel"),
    dockOpen: !!document.querySelector(".bottom-panel[data-open]"),
    dockTabs: document.querySelectorAll(".bottom-panel-tabs button").length,
    menuOpen: !!document.querySelector(".workspace-context-menu"),
    menuItems: document.querySelectorAll(".workspace-context-menu button").length,
    taskFocus: !!document.querySelector(".app-shell[data-task-focus]"),
    maximized: document.querySelector(".app-shell")?.getAttribute("data-maximized") || null,
    restoreBtn: !!document.querySelector(".panel-restore"),
    centerSplit: !!document.querySelector(".center-split"),
    hubOpen: !!document.querySelector(".hub-view"),
    zoom: (() => { const a = document.querySelector(".app-shell"); return a ? getComputedStyle(a).zoom : null; })(),
  }))()`;
  const readState = async () => (await session.send("Runtime.evaluate", { expression: stateExpr, returnByValue: true })).result.value;
  const key = async (keyName, code, vk, ctrl = false, type = "keyDown") => {
    await session.send("Input.dispatchKeyEvent", {
      type,
      key: keyName,
      code,
      windowsVirtualKeyCode: vk,
      modifiers: ctrl ? 2 : 0,
    });
  };
  const rightClick = async (selector) => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const el = document.querySelector(${JSON.stringify(selector)}); if (!el) return null; const b = el.getBoundingClientRect(); return { x: Math.round(b.left + b.width / 2), y: Math.round(b.top + b.height / 2) }; })()`,
      returnByValue: true,
    });
    const point = result.result.value;
    if (!point) return false;
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: point.x, y: point.y, button: "right", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: point.x, y: point.y, button: "right", clickCount: 1 });
    await delay(350);
    const state = await session.send("Runtime.evaluate", { expression: `!!document.querySelector(".workspace-context-menu")`, returnByValue: true });
    return Boolean(state.result.value);
  };
  const leftClick = async (selector) => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const el = document.querySelector(${JSON.stringify(selector)}); if (!el) return null; const b = el.getBoundingClientRect(); return { x: Math.round(b.left + b.width / 2), y: Math.round(b.top + b.height / 2) }; })()`,
      returnByValue: true,
    });
    const point = result.result.value;
    if (!point) return false;
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: point.x, y: point.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: point.x, y: point.y, button: "left", clickCount: 1 });
    await delay(400);
    return true;
  };
  const digit = async (digit) => {
    const vk = 48 + digit;
    await key(String(digit), `Digit${digit}`, vk, true);
    await key(String(digit), `Digit${digit}`, vk, true, "keyUp");
    await key("Control", "ControlLeft", 17, true, "keyUp");
  };

  const rectResult = await session.send("Runtime.evaluate", {
    expression: `(() => { const el = document.querySelector(".work-card"); if (!el) return null; const r = el.getBoundingClientRect(); return { x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) }; })()`,
    returnByValue: true,
  });
  const rect = rectResult.result.value;
  if (rect) {
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: rect.x, y: rect.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: rect.x, y: rect.y, button: "left", clickCount: 1 });
    await delay(500);
  }
  const afterClick = await readState();
  await key("Escape", "Escape", 27);
  await key("Escape", "Escape", 27, false, "keyUp");
  await delay(350);
  const afterHubEscape = await readState();

  const collapseRect = await session.send("Runtime.evaluate", {
    expression: `(() => { const el = document.querySelector(".inspector-header .inspector-collapse"); if (!el) return null; const r = el.getBoundingClientRect(); return { x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) }; })()`,
    returnByValue: true,
  });
  const collapsePoint = collapseRect.result.value;
  if (collapsePoint) {
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: collapsePoint.x, y: collapsePoint.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: collapsePoint.x, y: collapsePoint.y, button: "left", clickCount: 1 });
    await delay(400);
  }
  const afterCollapse = await readState();

  const railRect = await session.send("Runtime.evaluate", {
    expression: `(() => { const el = document.querySelector(".inspector-rail"); if (!el) return null; const r = el.getBoundingClientRect(); return { x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) }; })()`,
    returnByValue: true,
  });
  const railPoint = railRect.result.value;
  if (railPoint) {
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: railPoint.x, y: railPoint.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: railPoint.x, y: railPoint.y, button: "left", clickCount: 1 });
    await delay(400);
  }
  const afterExpand = await readState();

  await digit(2);
  await delay(400);
  const afterCtrl2 = await readState();

  await digit(6);
  await delay(400);
  const afterCtrl6 = await readState();

  await digit(1);
  await delay(300);
  await key("Escape", "Escape", 27);
  await key("Escape", "Escape", 27, false, "keyUp");
  await delay(400);
  const afterEscape = await readState();

  await digit(0);
  await delay(400);
  const afterCtrl0 = await readState();

  const dockToggleRect = await session.send("Runtime.evaluate", {
    expression: `(() => { const el = document.querySelector(".bottom-panel-header button[data-dock-toggle]"); if (!el) return null; const r = el.getBoundingClientRect(); return { x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) }; })()`,
    returnByValue: true,
  });
  const dockPoint = dockToggleRect.result.value;
  if (dockPoint) {
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: dockPoint.x, y: dockPoint.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: dockPoint.x, y: dockPoint.y, button: "left", clickCount: 1 });
    await delay(500);
  }
  const afterDockToggle = await readState();

  const cardMenuShown = await rightClick(".work-card");
  const afterCardMenu = { ...(await readState()), cardMenuShown };
  const columnMenuShown = await rightClick(".column-header");
  const afterColumnMenu = { ...(await readState()), columnMenuShown };
  await key("Escape", "Escape", 27);
  await key("Escape", "Escape", 27, false, "keyUp");
  await delay(350);
  const afterMenuClose = await readState();
  const splitShown = await leftClick('.toolbar-button[aria-label="中央分割"]');
  const afterSplit = { ...(await readState()), splitShown };
  await leftClick('.toolbar-button[aria-label="中央分割"]');
  const afterSplitClose = await readState();
  const cardSelected = await leftClick(".work-card");
  const afterTaskFocus = { ...(await readState()), cardSelected };
  if (afterTaskFocus.inspectorRail) {
    await session.send("Runtime.evaluate", { expression: `(() => { document.querySelector(".inspector-rail")?.click(); return true; })()`, returnByValue: true });
    await delay(400);
  }
  await session.send("Runtime.evaluate", { expression: `(() => { const card = document.querySelector(".work-card"); if (card && !card.matches("[data-selected]")) card.click(); return true; })()`, returnByValue: true });
  await delay(400);
  const inspectorContextMenuShown = await rightClick(".execution-inspector .inspector-header, .hub-view .hub-hero");
  const afterInspectorContextMenu = { ...(await readState()), inspectorContextMenuShown };
  await key("Escape", "Escape", 27);
  await key("Escape", "Escape", 27, false, "keyUp");
  await delay(250);
  await leftClick(".work-card");
  await delay(350);
  const inspectorMenuState = await session.send("Runtime.evaluate", {
    expression: `(() => ({
      scrollContract: (() => { const el = document.querySelector(".inspector-scroll"); if (!el) return null; const style = getComputedStyle(el); return { overflowX: style.overflowX, overflowY: style.overflowY, scrollbarWidth: style.scrollbarWidth, verticalOverflow: el.scrollHeight > el.clientHeight, horizontalOverflow: el.scrollWidth > el.clientWidth }; })(),
      resizeHandle: !!document.querySelector(".inspector-resize-handle"),
    }))()`,
    returnByValue: true,
  });
  const afterInspectorSurface = { ...(await readState()), ...inspectorMenuState.result.value };
  const inspectorMaximized = await leftClick(".inspector-header .inspector-maximize");
  const afterInspectorMaximize = { ...(await readState()), inspectorMaximized };
  const inspectorFullscreenLayout = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const app = document.querySelector(".app-shell");
      const content = document.querySelector(".content-with-inspector");
      const inspector = document.querySelector(".execution-inspector");
      const rect = (el) => { if (!el) return null; const r = el.getBoundingClientRect(); return { left: Math.round(r.left), top: Math.round(r.top), right: Math.round(r.right), bottom: Math.round(r.bottom), width: Math.round(r.width), height: Math.round(r.height) }; };
      const i = rect(inspector);
      const styles = app ? getComputedStyle(app) : null;
      const clearance = styles ? Math.max(0, parseFloat(styles.getPropertyValue("--workbench-taskbar-clearance")) || 0) : 0;
      const safeBottom = innerHeight - clearance;
      return { maximized: app?.getAttribute("data-maximized") || null, contentDisplay: content ? getComputedStyle(content).display : null, inspector: i, viewport: { width: innerWidth, height: innerHeight }, taskbarClearance: clearance, safeBottom, fullWidth: Boolean(i && i.left <= 1 && i.right >= innerWidth - 1), fullHeight: Boolean(i && i.top <= 1 && i.bottom >= safeBottom - 1), responseAreaOffset: Boolean(i && i.bottom <= safeBottom + 1) };
    })()`,
    returnByValue: true,
  });
  const afterInspectorFullscreenGeometry = inspectorFullscreenLayout.result.value;
  const restored = await leftClick(".inspector-header .inspector-maximize");
  const afterRestore = { ...(await readState()), restored };
  await key("Escape", "Escape", 27);
  await key("Escape", "Escape", 27, false, "keyUp");
  await delay(350);
  const afterHubEscape2 = await readState();
  const afterTaskFocusExit = await readState();
  if (!afterInspectorContextMenu.inspectorContextMenuShown || !afterInspectorContextMenu.menuOpen || afterInspectorContextMenu.menuItems < 1) throw new Error(`Task focus context menu did not open: ${JSON.stringify(afterInspectorContextMenu)}`);
  if (!afterInspectorSurface.resizeHandle || !afterInspectorSurface.inspectorOpen || afterInspectorSurface.scrollContract?.overflowX !== "auto" || afterInspectorSurface.scrollContract?.overflowY !== "auto") throw new Error(`Inspector surface interaction contract failed: ${JSON.stringify(afterInspectorSurface)}`);
  const safeViewportHeight = afterInspectorFullscreenGeometry.viewport.height - (afterInspectorFullscreenGeometry.taskbarClearance || 0);
  const fullscreenWithinViewport = afterInspectorFullscreenGeometry.inspector && afterInspectorFullscreenGeometry.inspector.width >= afterInspectorFullscreenGeometry.viewport.width - 16 && afterInspectorFullscreenGeometry.inspector.height >= safeViewportHeight - 16 && afterInspectorFullscreenGeometry.inspector.bottom >= safeViewportHeight - 1;
  if (!fullscreenWithinViewport || afterInspectorFullscreenGeometry.maximized !== "inspector") throw new Error(`Inspector fullscreen geometry failed: ${JSON.stringify(afterInspectorFullscreenGeometry)}`);
  if (!afterRestore.restored || afterRestore.maximized !== null) throw new Error(`Inspector fullscreen restore failed: ${JSON.stringify(afterRestore)}`);
  return { afterClick, afterHubEscape, afterCollapse, afterExpand, afterCtrl2, afterCtrl6, afterEscape, afterCtrl0, afterDockToggle, afterCardMenu, afterColumnMenu, afterMenuClose, afterSplit, afterSplitClose, afterTaskFocus, afterInspectorContextMenu, afterInspectorSurface, afterInspectorMaximize, afterInspectorFullscreenGeometry, afterHubEscape2, afterRestore, afterTaskFocusExit };
}

async function runNativeInspectorInteractionCheck(session, caseDir) {
  const evaluate = async (expression) => (await session.send("Runtime.evaluate", { expression, returnByValue: true })).result.value;
  const waitFor = (ms) => delay(ms);
  const click = async (selector) => evaluate(`(() => { const element = document.querySelector(${JSON.stringify(selector)}); if (!element) return false; element.click(); return true; })()`);
  const state = () => evaluate(`(() => {
    const rect = (element) => { if (!element) return null; const value = element.getBoundingClientRect(); return { left: Math.round(value.left), top: Math.round(value.top), right: Math.round(value.right), bottom: Math.round(value.bottom), width: Math.round(value.width), height: Math.round(value.height) }; };
    const inspector = document.querySelector(".execution-inspector");
    const scroll = document.querySelector(".inspector-scroll");
    const app = document.querySelector(".app-shell");
    const discussion = document.querySelector(".task-discussion-panel");
    const discussionList = document.querySelector(".task-discussion-list");
    return { viewport: { width: window.innerWidth, height: window.innerHeight }, selected: !!document.querySelector(".work-card[data-selected]"), inspector: !!inspector, menu: !!document.querySelector(".workspace-context-menu"), menuItems: document.querySelectorAll(".workspace-context-menu [role=menuitem]").length, maximized: app?.getAttribute("data-maximized") || null, inspectorRect: rect(inspector), scroll: scroll ? { overflowX: getComputedStyle(scroll).overflowX, overflowY: getComputedStyle(scroll).overflowY, vertical: scroll.scrollHeight > scroll.clientHeight, horizontal: scroll.scrollWidth > scroll.clientWidth } : null, discussion: discussion ? { visible: (() => { const style = getComputedStyle(discussion); const value = discussion.getBoundingClientRect(); return style.display !== "none" && style.visibility !== "hidden" && value.width > 0 && value.height > 0; })(), ask: !!discussion.querySelector("[data-testid=task-discussion-ask], button"), list: !!discussionList, listOverflowY: discussionList ? getComputedStyle(discussionList).overflowY : null, listScrollable: discussionList ? discussionList.scrollHeight > discussionList.clientHeight : false } : null };
  })()`);
  await click(".work-card");
  await waitFor(350);
  const selected = await state();
  if (!selected.selected || !selected.inspector) throw new Error(`Native task inspector did not open: ${JSON.stringify(selected)}`);
  if (!selected.discussion?.visible || !selected.discussion.ask || !selected.discussion.list || selected.discussion.listOverflowY !== "auto") throw new Error(`Native task discussion visibility contract failed: ${JSON.stringify(selected.discussion)}`);
  const point = await evaluate(`(() => { const element = document.querySelector(".execution-inspector"); const rect = element?.getBoundingClientRect(); return rect ? { x: Math.round(rect.left + rect.width / 2), y: Math.round(rect.top + rect.height / 2) } : null; })()`);
  if (!point) throw new Error("Native inspector point was not available.");
  await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: point.x, y: point.y, button: "right", clickCount: 1 });
  await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: point.x, y: point.y, button: "right", clickCount: 1 });
  await waitFor(300);
  const context = await state();
  if (!context.menu || context.menuItems < 4) throw new Error(`Native inspector context menu failed: ${JSON.stringify(context)}`);
  await session.send("Input.dispatchKeyEvent", { type: "keyDown", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27 });
  await session.send("Input.dispatchKeyEvent", { type: "keyUp", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27 });
  await waitFor(250);
  const menuClosed = await state();
  if (menuClosed.menu || !menuClosed.selected || !menuClosed.inspector) throw new Error(`Escape closed the native task focus with the menu: ${JSON.stringify(menuClosed)}`);
  if (!(await click(".inspector-maximize"))) throw new Error("Native inspector maximize control was not available.");
  await waitFor(350);
  const fullscreen = await state();
  if (fullscreen.maximized !== "inspector" || !fullscreen.inspectorRect || fullscreen.inspectorRect.left > 1 || fullscreen.inspectorRect.top > 1 || fullscreen.inspectorRect.right < fullscreen.viewport.width - 1 || fullscreen.inspectorRect.bottom < fullscreen.viewport.height - 1) throw new Error(`Native inspector fullscreen state failed: ${JSON.stringify(fullscreen)}`);
  const screenshot = await session.send("Page.captureScreenshot", { format: "png" });
  if (caseDir) await writeFile(join(caseDir, "native-inspector-fullscreen.png"), Buffer.from(screenshot.data, "base64"));
  await session.send("Input.dispatchKeyEvent", { type: "keyDown", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27 });
  await session.send("Input.dispatchKeyEvent", { type: "keyUp", key: "Escape", code: "Escape", windowsVirtualKeyCode: 27 });
  await waitFor(300);
  const restored = await state();
  if (restored.maximized !== null || !restored.selected || !restored.inspector) throw new Error(`Native inspector Escape restore failed: ${JSON.stringify(restored)}`);
  if (caseDir) await writeFile(join(caseDir, "native-interaction-metrics.json"), JSON.stringify({ selected, context, menuClosed, fullscreen, restored }, null, 2));
  return { selected, context, menuClosed, fullscreen, restored };
}

function evaluateMetricsExpression() {
  return `(() => {
    const app = document.querySelector(".app-shell") || document.querySelector(".app");
    const rect = app ? app.getBoundingClientRect() : null;
    const pick = (selector) => {
      const el = document.querySelector(selector);
      if (!el) return null;
      const style = getComputedStyle(el);
      const rect = el.getBoundingClientRect();
      return { fontSize: style.fontSize, display: style.display, renderedHeight: Math.round(rect.height * 100) / 100, renderedWidth: Math.round(rect.width * 100) / 100 };
    };
    const cards = document.querySelectorAll(".work-card").length;
    const columns = document.querySelectorAll(".board-column").length;
    const summaryStages = document.querySelectorAll(".card-stage").length;
    const summaryRounds = Array.from(document.querySelectorAll(".card-stage span")).map((el) => el.textContent.trim()).filter(Boolean);
    const sourcePill = document.querySelector(".source-pill");
    return {
      title: document.title,
      readyState: document.readyState,
      innerWidth: window.innerWidth,
      innerHeight: window.innerHeight,
      bodyScrollWidth: document.body.scrollWidth,
      bodyScrollHeight: document.body.scrollHeight,
      appRect: rect ? { width: Math.round(rect.width), height: Math.round(rect.height) } : null,
      zoom: app ? getComputedStyle(app).zoom : null,
      source: sourcePill ? sourcePill.textContent.trim() : null,
      cards,
      columns,
      summaryStages,
      summaryRounds,
      topbarTitle: pick(".title-group h1, .topbar h1"),
      viewTab: pick(".view-tabs button, .tab"),
      cardTitle: pick(".card-title, .work-card h3"),
      fitControl: pick(".screen-fit-control"),
    };
  })()`;
}

async function runTaskSummaryCheck(session, caseDir) {
  const result = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const cardStages = Array.from(document.querySelectorAll(".card-stage"));
      const cardRound = cardStages[0]?.querySelector("span")?.textContent.trim() || null;
      const cardStage = cardStages[0]?.querySelector("strong")?.textContent.trim() || null;
      const cardProgress = cardStages[0]?.querySelector("b")?.textContent.trim() || null;
      return { cardStages: cardStages.length, cardRound, cardStage, cardProgress };
    })()`,
    returnByValue: true,
  });
  const cardPoint = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const card = document.querySelector(".work-card");
      if (!card) return null;
      card.scrollIntoView({ block: "center", inline: "nearest" });
      const rect = card.getBoundingClientRect();
      const x = Math.round(rect.left + rect.width / 2);
      const y = Math.round(rect.top + rect.height / 2);
      const hit = document.elementFromPoint(x, y);
      return { x, y, hit: hit?.className || hit?.tagName || null };
    })()`,
    returnByValue: true,
  });
  if (cardPoint.result.value) {
    const point = cardPoint.result.value;
    await session.send("Input.dispatchMouseEvent", { type: "mousePressed", x: point.x, y: point.y, button: "left", clickCount: 1 });
    await session.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: point.x, y: point.y, button: "left", clickCount: 1 });
  }
  await delay(500);
  const afterMouse = await session.send("Runtime.evaluate", {
    expression: `(() => ({ selected: document.querySelector(".work-card")?.getAttribute("data-selected"), inspector: !!document.querySelector(".execution-inspector") }))()`,
    returnByValue: true,
  });
  if (!afterMouse.result.value?.selected && !afterMouse.result.value?.inspector) {
    const focus = await session.send("Runtime.evaluate", {
      expression: `(() => { const card = document.querySelector(".work-card"); if (!card) return false; card.focus(); return { focused: document.activeElement === card, active: document.activeElement?.className || document.activeElement?.tagName || null, tabIndex: card.tabIndex }; })()`,
      returnByValue: true,
    });
    if (focus.result.value?.focused) {
      await session.send("Input.dispatchKeyEvent", { type: "rawKeyDown", key: "Enter", code: "Enter", windowsVirtualKeyCode: 13 });
      await session.send("Input.dispatchKeyEvent", { type: "keyUp", key: "Enter", code: "Enter", windowsVirtualKeyCode: 13 });
    }
  }
  await delay(300);
  const state = await session.send("Runtime.evaluate", {
    expression: `(() => ({
      inspector: !!document.querySelector(".execution-inspector"),
      inspectorVisible: (() => { const el = document.querySelector(".execution-inspector"); if (!el) return false; const style = getComputedStyle(el); const rect = el.getBoundingClientRect(); return style.display !== "none" && style.visibility !== "hidden" && rect.width > 0 && rect.height > 0; })(),
      taskFocus: !!document.querySelector(".app-shell[data-task-focus]"),
      hubFullscreen: !!document.querySelector(".app-shell[data-hub-fullscreen]"),
      selectedWorkItemId: document.querySelector(".work-card[data-selected]")?.getAttribute("data-work-item-id") || document.querySelector(".work-card[data-selected]")?.getAttribute("data-id") || null,
      stage: !!document.querySelector('[data-testid="task-summary-stage"]'),
      resources: !!document.querySelector('[data-testid="task-summary-resources"]'),
      discussion: (() => { const panel = document.querySelector('[data-testid="task-discussion-panel"]'); const list = panel?.querySelector('.task-discussion-list'); const style = panel ? getComputedStyle(panel) : null; const rect = panel?.getBoundingClientRect(); return { exists: !!panel, visible: !!panel && style?.display !== 'none' && style?.visibility !== 'hidden' && !!rect && rect.width > 0 && rect.height > 0, ask: !!panel?.querySelector('[data-testid="task-discussion-ask"], button'), list: !!list, overflowY: list ? getComputedStyle(list).overflowY : null, scrollable: !!list && list.scrollHeight > list.clientHeight }; })(),
      markdown: { rendered: document.querySelectorAll('.markdown-rendered').length, wikilinks: document.querySelectorAll('.md-wikilink').length, embeddedImages: document.querySelectorAll('.md-embedded-image-rendered, .md-image').length, imageFallbacks: document.querySelectorAll('.md-image-fallback').length },
      contract: document.querySelector('[data-testid="task-summary-card"]')?.getAttribute("data-summary-contract-version") || null,
      stageText: document.querySelector('[data-testid="task-summary-stage"]')?.textContent.trim().slice(0, 180) || null,
      resourceText: document.querySelector('[data-testid="task-summary-resources"]')?.textContent.trim() || null,
      focusLayout: (() => {
        const app = document.querySelector(".app-shell");
        const content = document.querySelector(".content-with-inspector");
        const primary = document.querySelector(".primary-content");
        const response = document.querySelector('[data-response-area="true"]');
        const inspector = document.querySelector(".execution-inspector");
        const readRect = (element) => { if (!element) return null; const rect = element.getBoundingClientRect(); return { left: Math.round(rect.left), top: Math.round(rect.top), right: Math.round(rect.right), bottom: Math.round(rect.bottom), width: Math.round(rect.width), height: Math.round(rect.height) }; };
        const overlap = (a, b) => Boolean(a && b && a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top);
        const inspectorStyle = inspector ? getComputedStyle(inspector) : null;
        const responseStyle = response ? getComputedStyle(response) : null;
        const appStyle = app ? getComputedStyle(app) : null;
        const taskbarClearance = appStyle ? Math.max(0, parseFloat(appStyle.getPropertyValue("--workbench-taskbar-clearance")) || 0) : 0;
        const responseClearance = responseStyle ? Math.max(0, parseFloat(responseStyle.getPropertyValue("--workbench-response-clearance")) || 0) : 0;
        const responsePadding = responseStyle ? Math.max(0, parseFloat(responseStyle.paddingBottom) || 0) : 0;
        const safeBottom = window.innerHeight - taskbarClearance;
        return {
          viewport: { width: window.innerWidth, height: window.innerHeight },
          app: readRect(app),
          content: readRect(content),
          primary: readRect(primary),
          response: readRect(response),
          responsePaddingBottom: responseStyle ? responseStyle.paddingBottom : null,
          responseClearance,
          responsePaddingMatchesClearance: responsePadding + 1 >= responseClearance,
          taskbarClearance,
          safeBottom,
          inspector: readRect(inspector),
          inspectorPosition: inspectorStyle?.position || null,
          inspectorDisplay: inspectorStyle?.display || null,
          inspectorZIndex: inspectorStyle?.zIndex || null,
          contentDisplay: content ? getComputedStyle(content).display : null,
          resizeHandle: (() => { const el = document.querySelector(".inspector-resize-handle"); return el ? readRect(el) : null; })(),
          inspectorOverlapsPrimary: overlap(readRect(inspector), readRect(primary)),
          responseWithinSafeBottom: Boolean(response && response.getBoundingClientRect().bottom <= safeBottom + 1),
          bodyScrollWidth: document.body.scrollWidth,
          bodyScrollHeight: document.body.scrollHeight,
          clientWidth: document.documentElement.clientWidth,
          clientHeight: document.documentElement.clientHeight,
        };
      })(),
      bodyScrollWidth: document.body.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }))()`,
    returnByValue: true,
  });
  const value = { ...result.result.value, ...state.result.value };
  if (!value.cardStages || !value.cardRound || !value.cardStage || !value.inspector || !value.inspectorVisible || !value.taskFocus || value.hubFullscreen || !value.stage || !value.resources || value.contract !== "2") {
    throw new Error(`Task summary check failed: ${JSON.stringify(value)}`);
  }
  if (!value.discussion?.exists || !value.discussion.visible || !value.discussion.ask || !value.discussion.list || value.discussion.overflowY !== "auto") {
    throw new Error(`Task discussion visibility contract failed: ${JSON.stringify(value.discussion)}`);
  }
  if (value.bodyScrollWidth > value.clientWidth + 1) throw new Error(`Task summary overflow: ${JSON.stringify(value)}`);
  const focusLayout = value.focusLayout;
  if (!focusLayout?.inspector || focusLayout.inspectorDisplay === "none") {
    throw new Error(`Task focus layout did not render an inspector: ${JSON.stringify(focusLayout)}`);
  }
  if (focusLayout.viewport.width <= 720) {
    const rect = focusLayout.inspector;
    const primary = focusLayout.primary;
    const sameColumn = rect && primary && rect.left === primary.left && rect.right === primary.right && rect.bottom <= primary.top + 1;
    const readableWidth = Boolean(rect && primary && rect.width >= focusLayout.content.width - 2 && primary.width >= focusLayout.content.width - 2);
    if (focusLayout.inspectorPosition !== "relative" || !sameColumn || !readableWidth || !focusLayout.responseWithinSafeBottom || !focusLayout.responsePaddingMatchesClearance || focusLayout.inspectorOverlapsPrimary || focusLayout.bodyScrollWidth > focusLayout.clientWidth + 1) {
      throw new Error(`Mobile task focus layout is not a reordered readable surface: ${JSON.stringify(focusLayout)}`);
    }
  } else {
    const desktopAligned = focusLayout.contentDisplay === "grid"
      && focusLayout.primary && focusLayout.inspector
      && Math.abs(focusLayout.inspector.top - focusLayout.primary.top) <= 2
      && focusLayout.inspector.left >= focusLayout.primary.right - 2
      && focusLayout.inspector.bottom > focusLayout.primary.top
      && (!focusLayout.resizeHandle || Math.abs(focusLayout.resizeHandle.top - focusLayout.primary.top) <= 2);
    if (!desktopAligned || !focusLayout.responseWithinSafeBottom || !focusLayout.responsePaddingMatchesClearance) {
      throw new Error(`Desktop task focus layout is not a same-row inspector: ${JSON.stringify(focusLayout)}`);
    }
  }
  if (caseDir) {
    const focusScreenshot = await session.send("Page.captureScreenshot", { format: "png" });
    await writeFile(join(caseDir, "task-focus-screenshot.png"), Buffer.from(focusScreenshot.data, "base64"));
  }
  const readOutlineState = async () => {
    const outlineState = await session.send("Runtime.evaluate", {
      expression: `(() => { const card = document.querySelector('[data-testid="task-summary-card"]'); const outline = document.querySelector('[data-testid="work-item-outline"]'); const toggle = document.querySelector('[data-testid="work-item-outline-toggle"]'); const details = document.querySelector('[data-testid="work-item-outline-details"]'); const timeline = document.querySelector('[data-testid="work-item-outline-timeline"]'); return { schema: card?.getAttribute('data-outline-schema-version') || null, workItem: outline?.getAttribute('data-outline-work-item') || null, selectedWorkItem: document.querySelector('.work-card[data-selected]')?.getAttribute('data-work-item-id') || null, headline: outline?.querySelector('strong')?.textContent?.trim() || null, expanded: toggle?.getAttribute('aria-expanded') || null, toggleText: toggle?.textContent?.trim() || null, details: !!details, sectionCount: details?.querySelectorAll('[data-outline-section]').length || 0, timeline: !!timeline, timelineRows: timeline?.querySelectorAll('div').length || 0, focused: document.activeElement === toggle, bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
      returnByValue: true,
    });
    return outlineState.result.value;
  };
  const outlineInitial = await readOutlineState();
  if (outlineInitial.schema !== "1" || !outlineInitial.workItem || !outlineInitial.headline || outlineInitial.expanded !== "false" || outlineInitial.details) {
    throw new Error(`Outline initial state failed: ${JSON.stringify(outlineInitial)}`);
  }
  if (!(await clickCdpElement(session, '[data-testid="work-item-outline-toggle"]'))) throw new Error("Outline toggle was not operable.");
  await delay(250);
  const outlineExpanded = await readOutlineState();
  if (outlineExpanded.expanded !== "true" || !outlineExpanded.details || outlineExpanded.sectionCount < 6 || !outlineExpanded.timeline || outlineExpanded.bodyScrollWidth > outlineExpanded.clientWidth + 1) {
    throw new Error(`Outline expanded state failed: ${JSON.stringify(outlineExpanded)}`);
  }
  if (!(await clickCdpElement(session, '[data-testid="work-item-outline-toggle"]'))) throw new Error("Outline collapse action was not operable.");
  await delay(200);
  const outlineCollapsed = await readOutlineState();
  if (outlineCollapsed.expanded !== "false" || outlineCollapsed.details || !outlineCollapsed.focused) {
    throw new Error(`Outline collapse and focus state failed: ${JSON.stringify(outlineCollapsed)}`);
  }
  let outlineSwitch = null;
  const otherCardCountResult = await session.send("Runtime.evaluate", { expression: `document.querySelectorAll('.work-card:not([data-selected])').length`, returnByValue: true });
  if (otherCardCountResult.result.value > 0) {
    if (!(await clickCdpElement(session, '.work-card:not([data-selected])'))) throw new Error("Second work item was not operable.");
    await delay(300);
    outlineSwitch = await readOutlineState();
    if (!outlineSwitch.selectedWorkItem || outlineSwitch.workItem !== outlineSwitch.selectedWorkItem || outlineSwitch.workItem === outlineInitial.workItem || !outlineSwitch.headline || outlineSwitch.expanded !== "false" || outlineSwitch.details) {
      throw new Error(`Outline work-item switch retained stale state: ${JSON.stringify({ outlineInitial, outlineSwitch })}`);
    }
  }
  const outline = { initial: outlineInitial, expanded: outlineExpanded, collapsed: outlineCollapsed, switched: outlineSwitch };
  if (caseDir) await writeFile(join(caseDir, "work-item-outline.json"), JSON.stringify(outline, null, 2));
  return { ...value, outline };
}

async function runActivitySummaryCheck(session, caseDir) {
  const tab = await session.send("Runtime.evaluate", {
    expression: `(() => { const button = [...document.querySelectorAll(".sidebar-menu-button, .view-tabs button")].find((entry) => /执行记录|运行记录/.test(entry.textContent || "")); if (!button) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  if (!tab.result.value) throw new Error("Activity summary view control was not found.");
  await delay(350);
  const result = await session.send("Runtime.evaluate", {
    expression: `(() => { const row = document.querySelector('[data-testid="activity-summary-row"]'); const read = (selector) => row?.querySelector(selector)?.textContent.trim() || null; return { count: document.querySelectorAll('[data-testid="activity-summary-row"]').length, contract: row?.getAttribute("data-summary-contract-version") || null, round: read("[data-summary-round]"), stage: read("[data-summary-stage]"), progress: read("[data-summary-progress]"), resources: read('[data-testid="activity-summary-resources"]'), bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
    returnByValue: true,
  });
  const value = result.result.value;
  if (!value.count || value.contract !== "2" || !value.round || !value.stage || !value.progress || !value.resources) {
    throw new Error(`Activity summary check failed: ${JSON.stringify(value)}`);
  }
  if (value.bodyScrollWidth > value.clientWidth + 1) throw new Error(`Activity summary overflow: ${JSON.stringify(value)}`);
  if (caseDir) await writeFile(join(caseDir, "activity-summary.json"), JSON.stringify(value, null, 2));
  return value;
}

async function runResourceOptimizationCheck(session, caseDir) {
  const clickInspectorTab = async (label) => {
    const clicked = await session.send("Runtime.evaluate", { expression: `(() => { const button = [...document.querySelectorAll('.inspector-tabs button')].find((entry) => entry.textContent?.trim() === ${JSON.stringify(label)}); if (!button) return false; button.click(); return true; })()`, returnByValue: true });
    return clicked.result.value;
  };
  if (!(await clickInspectorTab("资源"))) throw new Error("Resource inspector tab was not operable.");
  await delay(250);
  const readState = async () => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const panel = document.querySelector('[data-testid="resource-optimization"]'); const metrics = document.querySelector('[data-testid="resource-optimization-metrics"]'); const toggle = document.querySelector('[data-testid="resource-optimization-toggle"]'); const details = document.querySelector('[data-testid="resource-optimization-details"]'); return { exists: !!panel, schema: panel?.getAttribute('data-schema-version') || null, status: panel?.getAttribute('data-status') || null, metricsText: metrics?.textContent?.trim() || null, expanded: toggle?.getAttribute('aria-expanded') || null, toggleText: toggle?.textContent?.trim() || null, details: !!details, strategyCount: details?.querySelectorAll('[data-resource-strategy]').length || 0, focused: document.activeElement === toggle, bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
      returnByValue: true,
    });
    return result.result.value;
  };
  const initial = await readState();
  if (!initial.exists || initial.schema !== "1" || !initial.metricsText || !initial.metricsText.includes("缓存命中") || initial.expanded !== "false" || initial.details) throw new Error(`Resource optimization initial state failed: ${JSON.stringify(initial)}`);
  if (!(await clickCdpElement(session, '[data-testid="resource-optimization-toggle"]'))) throw new Error("Resource optimization toggle was not operable.");
  await delay(200);
  const expanded = await readState();
  if (expanded.expanded !== "true" || !expanded.details || expanded.strategyCount < 2 || expanded.bodyScrollWidth > expanded.clientWidth + 1) throw new Error(`Resource optimization expanded state failed: ${JSON.stringify(expanded)}`);
  if (!(await clickCdpElement(session, '[data-testid="resource-optimization-toggle"]'))) throw new Error("Resource optimization collapse action was not operable.");
  await delay(150);
  const collapsed = await readState();
  if (collapsed.expanded !== "false" || collapsed.details || !collapsed.focused) throw new Error(`Resource optimization collapse state failed: ${JSON.stringify(collapsed)}`);
  if (!(await clickInspectorTab("概览"))) throw new Error("Overview recovery tab was not operable.");
  await delay(120);
  if (!(await clickInspectorTab("资源"))) throw new Error("Resource recovery tab was not operable.");
  await delay(180);
  const recovered = await readState();
  if (recovered.expanded !== "false" || recovered.details || !recovered.metricsText) throw new Error(`Resource optimization navigation recovery failed: ${JSON.stringify(recovered)}`);
  const evidence = { initial, expanded, collapsed, recovered };
  if (caseDir) await writeFile(join(caseDir, "resource-optimization.json"), JSON.stringify(evidence, null, 2));
  return evidence;
}

async function runTaskRecoveryCheck(session, caseDir) {
  const resetToBoard = await session.send("Runtime.evaluate", {
    expression: `(() => { const board = [...document.querySelectorAll('.view-tabs button')].find((entry) => entry.textContent?.trim() === 'Board'); board?.click(); document.querySelector('[aria-label="关闭检查器"]')?.click(); return Boolean(board); })()`,
    returnByValue: true,
  });
  if (!resetToBoard.result.value) throw new Error("Board view was not operable for the task recovery shortcut check.");
  await delay(180);
  const readShortcutState = async () => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const shortcut = document.querySelector('[data-testid="task-recovery-shortcut"]'); const activeTab = [...document.querySelectorAll('.inspector-tabs button')].find((entry) => entry.hasAttribute('data-active')); const selectedCard = document.querySelector('.work-card[data-selected]'); return { exists: !!shortcut, text: shortcut?.textContent?.trim() || null, status: shortcut?.getAttribute('data-status') || null, disabled: shortcut?.hasAttribute('disabled') || false, focused: document.activeElement === shortcut, inspector: !!document.querySelector('.execution-inspector'), activeTab: activeTab?.textContent?.trim() || null, selectedWorkItem: selectedCard?.getAttribute('data-work-item-id') || null, panel: !!document.querySelector('[data-testid="task-recovery"]'), bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
      returnByValue: true,
    });
    return result.result.value;
  };
  const shortcutInitial = await readShortcutState();
  if (!shortcutInitial.exists || shortcutInitial.disabled || !shortcutInitial.text?.includes("任务恢复")) throw new Error(`Task recovery shortcut was not discoverable: ${JSON.stringify(shortcutInitial)}`);
  if (!(await clickCdpElement(session, '[data-testid="task-recovery-shortcut"]'))) throw new Error("Task recovery shortcut was not operable.");
  await delay(220);
  const shortcutOpened = await readShortcutState();
  if (!shortcutOpened.inspector || shortcutOpened.activeTab !== "概览" || !shortcutOpened.panel || !shortcutOpened.selectedWorkItem || !shortcutOpened.focused || shortcutOpened.bodyScrollWidth > shortcutOpened.clientWidth + 1) throw new Error(`Task recovery shortcut did not open the real overview panel: ${JSON.stringify(shortcutOpened)}`);
  if (!(await clickCdpElement(session, '[aria-label="关闭检查器"]'))) throw new Error("Task recovery inspector close path was not operable.");
  await delay(160);
  const shortcutClosed = await readShortcutState();
  if (shortcutClosed.inspector || shortcutClosed.panel) throw new Error(`Task recovery close path did not restore the board: ${JSON.stringify(shortcutClosed)}`);
  if (!(await clickCdpElement(session, '[data-testid="task-recovery-shortcut"]'))) throw new Error("Task recovery shortcut recovery path was not operable.");
  await delay(200);
  const shortcutRecovered = await readShortcutState();
  if (!shortcutRecovered.inspector || shortcutRecovered.activeTab !== "概览" || !shortcutRecovered.panel) throw new Error(`Task recovery shortcut recovery path failed: ${JSON.stringify(shortcutRecovered)}`);
  const clickInspectorTab = async (label) => {
    const clicked = await session.send("Runtime.evaluate", { expression: `(() => { const button = [...document.querySelectorAll('.inspector-tabs button')].find((entry) => entry.textContent?.trim() === ${JSON.stringify(label)}); if (!button) return false; button.click(); return true; })()`, returnByValue: true });
    return clicked.result.value;
  };
  if (!(await clickInspectorTab("概览"))) throw new Error("Overview inspector tab was not operable for task recovery.");
  await delay(200);
  const readState = async () => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const panel = document.querySelector('[data-testid="task-recovery"]'); const summary = document.querySelector('[data-testid="task-recovery-summary"]'); const toggle = document.querySelector('[data-testid="task-recovery-toggle"]'); const details = document.querySelector('[data-testid="task-recovery-details"]'); const queues = document.querySelector('[data-testid="task-recovery-queues"]'); return { exists: !!panel, schema: panel?.getAttribute('data-schema-version') || null, status: panel?.getAttribute('data-status') || null, summaryText: summary?.textContent?.trim() || null, expanded: toggle?.getAttribute('aria-expanded') || null, toggleText: toggle?.textContent?.trim() || null, details: !!details, detailText: details?.textContent?.trim() || null, queueText: queues?.textContent?.trim() || null, focused: document.activeElement === toggle, bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
      returnByValue: true,
    });
    return result.result.value;
  };
  const initial = await readState();
  if (!initial.exists || initial.schema !== "1" || !initial.summaryText || !initial.summaryText.includes("下一操作") || initial.expanded !== "false" || initial.details) throw new Error(`Task recovery initial state failed: ${JSON.stringify(initial)}`);
  if (!(await clickCdpElement(session, '[data-testid="task-recovery-toggle"]'))) throw new Error("Task recovery evidence toggle was not operable.");
  await delay(180);
  const expanded = await readState();
  if (expanded.expanded !== "true" || !expanded.details || !expanded.detailText || !expanded.queueText || expanded.bodyScrollWidth > expanded.clientWidth + 1) throw new Error(`Task recovery expanded state failed: ${JSON.stringify(expanded)}`);
  if (!(await clickCdpElement(session, '[data-testid="task-recovery-toggle"]'))) throw new Error("Task recovery collapse action was not operable.");
  await delay(140);
  const collapsed = await readState();
  if (collapsed.expanded !== "false" || collapsed.details || !collapsed.focused) throw new Error(`Task recovery collapse state failed: ${JSON.stringify(collapsed)}`);
  if (!(await clickInspectorTab("资源"))) throw new Error("Resource navigation from task recovery was not operable.");
  await delay(120);
  if (!(await clickInspectorTab("概览"))) throw new Error("Task recovery navigation return was not operable.");
  await delay(160);
  const recovered = await readState();
  if (recovered.expanded !== "false" || recovered.details || !recovered.summaryText) throw new Error(`Task recovery navigation recovery failed: ${JSON.stringify(recovered)}`);
  const evidence = { shortcut: { initial: shortcutInitial, opened: shortcutOpened, closed: shortcutClosed, recovered: shortcutRecovered }, initial, expanded, collapsed, recovered };
  if (caseDir) await writeFile(join(caseDir, "task-recovery.json"), JSON.stringify(evidence, null, 2));
  return evidence;
}

async function runEvidenceTraceCheck(session, caseDir) {
  const clickInspectorTab = async (label) => {
    const clicked = await session.send("Runtime.evaluate", { expression: `(() => { const button = [...document.querySelectorAll('.inspector-tabs button')].find((entry) => entry.textContent?.trim() === ${JSON.stringify(label)}); if (!button) return false; button.click(); return true; })()`, returnByValue: true });
    return clicked.result.value;
  };
  if (!(await clickInspectorTab("执行记录"))) throw new Error("Attempts inspector tab was not operable for evidence trace.");
  await delay(180);
  const readState = async () => {
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => { const panel = document.querySelector('[data-testid="evidence-trace"]'); const summary = document.querySelector('[data-testid="evidence-trace-summary"]'); const row = document.querySelector('[data-testid="evidence-trace-row"]'); const toggle = document.querySelector('[data-testid="evidence-trace-toggle"]'); const details = document.querySelector('[data-testid="evidence-trace-details"]'); const selectors = [...document.querySelectorAll('.evidence-trace-selector button')]; const active = selectors.find((entry) => entry.hasAttribute('data-active')); return { exists: !!panel, schema: panel?.getAttribute('data-schema-version') || null, status: panel?.getAttribute('data-status') || null, summaryText: summary?.textContent?.trim() || null, rowText: row?.textContent?.trim() || null, traceId: row?.getAttribute('data-trace-id') || null, expanded: toggle?.getAttribute('aria-expanded') || null, details: !!details, detailText: details?.textContent?.trim() || null, focused: document.activeElement === toggle, selectorCount: selectors.length, activeSelector: active?.textContent?.trim() || null, bodyScrollWidth: document.body.scrollWidth, clientWidth: document.documentElement.clientWidth }; })()`,
      returnByValue: true,
    });
    return result.result.value;
  };
  const initial = await readState();
  if (!initial.exists || initial.schema !== "1" || !initial.summaryText || !initial.rowText?.includes("来源") || !initial.rowText.includes("输出") || !initial.rowText.includes("证据") || initial.expanded !== "false" || initial.details) throw new Error(`Evidence trace initial state failed: ${JSON.stringify(initial)}`);
  if (!(await clickCdpElement(session, '[data-testid="evidence-trace-toggle"]'))) throw new Error("Evidence trace details toggle was not operable.");
  await delay(160);
  const expanded = await readState();
  if (expanded.expanded !== "true" || !expanded.details || !expanded.detailText || expanded.bodyScrollWidth > expanded.clientWidth + 1) throw new Error(`Evidence trace expanded state failed: ${JSON.stringify(expanded)}`);
  if (!(await clickCdpElement(session, '[data-testid="evidence-trace-toggle"]'))) throw new Error("Evidence trace collapse action was not operable.");
  await delay(140);
  const collapsed = await readState();
  if (collapsed.expanded !== "false" || collapsed.details || !collapsed.focused) throw new Error(`Evidence trace collapse state failed: ${JSON.stringify(collapsed)}`);
  let switched = null;
  if (collapsed.selectorCount > 1) {
    const switchedResult = await session.send("Runtime.evaluate", { expression: `(() => { const selectors = [...document.querySelectorAll('.evidence-trace-selector button')]; selectors[1]?.click(); return Boolean(selectors[1]); })()`, returnByValue: true });
    if (!switchedResult.result.value) throw new Error("Evidence trace selector was not operable.");
    await delay(140);
    switched = await readState();
    if (switched.traceId === collapsed.traceId || switched.expanded !== "false" || switched.details) throw new Error(`Evidence trace selection left stale state: ${JSON.stringify(switched)}`);
  }
  if (!(await clickInspectorTab("概览"))) throw new Error("Overview navigation from evidence trace was not operable.");
  await delay(120);
  if (!(await clickInspectorTab("执行记录"))) throw new Error("Evidence trace navigation return was not operable.");
  await delay(160);
  const recovered = await readState();
  if (!recovered.exists || recovered.expanded !== "false" || recovered.details || !recovered.rowText) throw new Error(`Evidence trace navigation recovery failed: ${JSON.stringify(recovered)}`);
  const evidence = { initial, expanded, collapsed, switched, recovered };
  if (caseDir) await writeFile(join(caseDir, "evidence-trace.json"), JSON.stringify(evidence, null, 2));
  return evidence;
}

async function runMarkdownFixtureCheck(session, caseDir) {
  const opened = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const focus = [...document.querySelectorAll('.viewbar-metrics button')].find((entry) => /退出聚焦/.test(entry.textContent || ''));
      focus?.click();
      const units = [...document.querySelectorAll('.view-tabs button')].find((entry) => entry.textContent?.trim() === 'Units');
      units?.click();
      requestAnimationFrame(() => document.querySelector('.vault-browser')?.scrollIntoView({ block: 'start', inline: 'nearest' }));
      return Boolean(units);
    })()`,
    returnByValue: true,
  });
  if (!opened.result.value) throw new Error("Markdown fixture Units view control was not found.");

  let value = null;
  for (let attempt = 0; attempt < 24; attempt += 1) {
    await delay(250);
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => {
        const visible = (element) => {
          if (!element) return false;
          const style = getComputedStyle(element);
          const rect = element.getBoundingClientRect();
          return style.display !== 'none' && style.visibility !== 'hidden' && rect.width > 0 && rect.height > 0 && rect.right > 0 && rect.bottom > 0 && rect.left < window.innerWidth && rect.top < window.innerHeight;
        };
        const images = [...document.querySelectorAll('.vault-browser .md-image-frame .md-image')];
        const fallbacks = [...document.querySelectorAll('.vault-browser .md-image-fallback')];
        const wikilinks = [...document.querySelectorAll('.vault-browser .md-wikilink')];
        const app = document.querySelector('.app-shell');
        return {
          viewport: { width: window.innerWidth, height: window.innerHeight },
          cacheState: app?.getAttribute('data-cache-state') || null,
          source: document.querySelector('.source-pill')?.textContent?.trim() || null,
          rendered: document.querySelectorAll('.vault-browser .markdown-rendered').length,
          renderedText: document.querySelector('.vault-browser .markdown-rendered')?.textContent?.trim().slice(0, 500) || null,
          wikilinks: wikilinks.length,
          visibleWikilinks: wikilinks.filter(visible).length,
          imageFrames: [...document.querySelectorAll('.vault-browser .md-image-frame')].map((frame) => ({ kind: frame.getAttribute('data-image-source-kind'), error: frame.getAttribute('data-image-error'), src: frame.querySelector('img')?.getAttribute('src') || null })),
          remoteImages: images.length,
          loadedRemoteImages: images.filter((image) => image.complete && image.naturalWidth > 0).length,
          visibleLoadedRemoteImages: images.filter((image) => image.complete && image.naturalWidth > 0 && visible(image)).length,
          failedRemoteImages: images.filter((image) => image.closest('.md-image-frame')?.getAttribute('data-image-error') === 'true').length,
          visibleFallbacks: fallbacks.filter(visible).length,
          bodyScrollWidth: document.body.scrollWidth,
          clientWidth: document.documentElement.clientWidth,
        };
      })()`,
      returnByValue: true,
    });
    value = result.result.value;
    if (value?.rendered && value.wikilinks && value.loadedRemoteImages && value.failedRemoteImages && value.visibleFallbacks) break;
  }

  if (!value || value.viewport.width < 1024 || !["miss", "fresh", "stale"].includes(value.cacheState) || !value.rendered || !value.wikilinks || !value.visibleWikilinks || value.remoteImages < 2 || !value.loadedRemoteImages || !value.visibleLoadedRemoteImages || !value.failedRemoteImages || !value.visibleFallbacks || value.bodyScrollWidth > value.clientWidth + 1) {
    throw new Error(`Desktop Markdown fixture check failed: ${JSON.stringify(value)}`);
  }
  await writeFile(join(caseDir, "markdown-fixture.json"), JSON.stringify(value, null, 2));
  const screenshot = await session.send("Page.captureScreenshot", { format: "png" });
  await writeFile(join(caseDir, "markdown-fixture-screenshot.png"), Buffer.from(screenshot.data, "base64"));
  return value;
}

async function runRealNoteCheck(session, caseDir) {
  const pressKey = async (key, code, windowsVirtualKeyCode) => {
    await session.send("Input.dispatchKeyEvent", { type: "keyDown", key, code, windowsVirtualKeyCode });
    await session.send("Input.dispatchKeyEvent", { type: "keyUp", key, code, windowsVirtualKeyCode });
  };
  const opened = await session.send("Runtime.evaluate", {
    expression: `(() => {
      document.querySelector('.hub-view button[aria-label="Back"]')?.click();
      const units = [...document.querySelectorAll('.view-tabs button')].find((entry) => entry.textContent?.trim() === 'Units');
      units?.click();
      return Boolean(units);
    })()`,
    returnByValue: true,
  });
  if (!opened.result.value) throw new Error("Real-note Units view control was not found.");
  await delay(400);
  const selected = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const button = [...document.querySelectorAll('.vault-note-item')].find((entry) => (entry.textContent || '').includes('Agent Collaboration Workspace'));
      button?.scrollIntoView({ block: 'center', inline: 'nearest' });
      button?.click();
      return Boolean(button);
    })()`,
    returnByValue: true,
  });
  if (!selected.result.value) throw new Error("The real Agent Collaboration Workspace note was not listed.");

  let value = null;
  for (let attempt = 0; attempt < 24; attempt += 1) {
    await delay(250);
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => {
        const source = document.querySelector('[data-testid="focused-note-source"]');
        const rendered = document.querySelector('[data-testid="focused-note-rendered"]');
        const path = document.querySelector('[data-testid="focused-note-path"]');
        return {
          focused: !!document.querySelector('[data-testid="focused-note-view"]'),
          inspectorVisible: !!document.querySelector('.execution-inspector'),
          path: path?.textContent?.trim() || null,
          sourceText: source?.textContent || null,
          renderedText: rendered?.textContent?.trim().slice(0, 1200) || null,
          renderedHeadings: [...(rendered?.querySelectorAll('h1,h2,h3') || [])].map((entry) => entry.textContent?.trim()),
          sourceVisible: !!source && source.getBoundingClientRect().width > 0 && source.getBoundingClientRect().height > 0,
          renderedVisible: !!rendered && rendered.getBoundingClientRect().width > 0 && rendered.getBoundingClientRect().height > 0,
          syntheticFixturePresent: (source?.textContent || '').includes('Desktop Markdown visibility fixture'),
          bodyScrollWidth: document.body.scrollWidth,
          clientWidth: document.documentElement.clientWidth,
        };
      })()`,
      returnByValue: true,
    });
    value = result.result.value;
    if (value?.sourceText && value?.renderedText) break;
  }

  if (!value?.focused
      || value.inspectorVisible
      || value.path !== "knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md"
      || !value.sourceText.includes("## Runtime Source Adapter")
      || !value.renderedHeadings.includes("Runtime Source Adapter")
      || !value.sourceVisible
      || !value.renderedVisible
      || value.syntheticFixturePresent
      || value.bodyScrollWidth > value.clientWidth + 1) {
    throw new Error(`Real-note focus check failed: ${JSON.stringify(value)}`);
  }

  const initialPath = value.path;
  const initialSource = value.sourceText;
  const switched = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const buttons = [...document.querySelectorAll('[data-testid="focused-note-switcher"] .focused-note-switch')];
      const currentIndex = buttons.findIndex((entry) => entry.getAttribute('aria-current') === 'page');
      const button = buttons[Math.min(currentIndex + 1, buttons.length - 1)];
      const path = button?.querySelector('small')?.textContent?.trim() || null;
      buttons[currentIndex]?.scrollIntoView({ block: 'nearest' });
      buttons[currentIndex]?.focus();
      return { ready: currentIndex >= 0 && Boolean(button) && button !== buttons[currentIndex], path };
    })()`,
    returnByValue: true,
  });
  if (!switched.result.value?.ready) throw new Error("No second real note was available inside focused-note keyboard navigation.");
  await pressKey("ArrowDown", "ArrowDown", 40);

  let switchValue = null;
  for (let attempt = 0; attempt < 24; attempt += 1) {
    await delay(250);
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => {
        const path = document.querySelector('[data-testid="focused-note-path"]')?.textContent?.trim() || null;
        const source = document.querySelector('[data-testid="focused-note-source"]')?.textContent || null;
        const selected = document.querySelector('.focused-note-switch[aria-current="page"] small')?.textContent?.trim() || null;
        const activePath = document.activeElement?.classList?.contains('focused-note-switch') ? document.activeElement.querySelector('small')?.textContent?.trim() || null : null;
        return { path, selected, activePath, sourceText: source, loading: !!document.querySelector('[role="status"]') };
      })()`,
      returnByValue: true,
    });
    switchValue = result.result.value;
    if (switchValue?.sourceText && switchValue.path === switched.result.value.path) break;
  }
  if (!switchValue?.sourceText
      || switchValue.path === initialPath
      || switchValue.path !== switched.result.value.path
      || switchValue.selected !== switchValue.path
      || switchValue.activePath !== switchValue.path
      || switchValue.sourceText === initialSource) {
    throw new Error(`Real-note switching check failed: ${JSON.stringify({ switched: switched.result.value, switchValue })}`);
  }

  const keyboardBoundary = {};
  for (const [key, code, vk, edge] of [["Home", "Home", 36, "first"], ["End", "End", 35, "last"]]) {
    const expected = (await session.send("Runtime.evaluate", {
      expression: `(() => { const buttons = [...document.querySelectorAll('[data-testid="focused-note-switcher"] .focused-note-switch')]; const button = ${JSON.stringify(edge)} === 'first' ? buttons[0] : buttons[buttons.length - 1]; return button?.querySelector('small')?.textContent?.trim() || null; })()`,
      returnByValue: true,
    })).result.value;
    await pressKey(key, code, vk);
    let boundaryValue = null;
    for (let attempt = 0; attempt < 24; attempt += 1) {
      await delay(250);
      boundaryValue = (await session.send("Runtime.evaluate", {
        expression: `(() => ({
          path: document.querySelector('[data-testid="focused-note-path"]')?.textContent?.trim() || null,
          activePath: document.activeElement?.classList?.contains('focused-note-switch') ? document.activeElement.querySelector('small')?.textContent?.trim() || null : null,
          sourceReady: !!document.querySelector('[data-testid="focused-note-source"]'),
        }))()`,
        returnByValue: true,
      })).result.value;
      if (boundaryValue?.path === expected && boundaryValue?.sourceReady) break;
    }
    if (!expected || boundaryValue?.path !== expected || boundaryValue.activePath !== expected || !boundaryValue.sourceReady) {
      throw new Error(`Focused-note ${key} navigation check failed: ${JSON.stringify({ expected, boundaryValue })}`);
    }
    keyboardBoundary[key.toLowerCase()] = boundaryValue;
  }

  let failNextVaultRequest = true;
  session.on("Fetch.requestPaused", async (params) => {
    if (failNextVaultRequest) {
      failNextVaultRequest = false;
      await session.send("Fetch.failRequest", { requestId: params.requestId, errorReason: "Failed" });
      return;
    }
    await session.send("Fetch.continueRequest", { requestId: params.requestId });
  });
  await session.send("Fetch.enable", { patterns: [{ urlPattern: "*api/vault-file*", requestStage: "Request" }] });
  const failedTarget = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const buttons = [...document.querySelectorAll('[data-testid="focused-note-switcher"] .focused-note-switch')];
      const currentIndex = buttons.findIndex((entry) => entry.getAttribute('aria-current') === 'page');
      const nextIndex = currentIndex < buttons.length - 1 ? currentIndex + 1 : currentIndex - 1;
      const button = buttons[nextIndex];
      const path = button?.querySelector('small')?.textContent?.trim() || null;
      buttons[currentIndex]?.focus();
      return { ready: currentIndex >= 0 && Boolean(button), path, key: nextIndex > currentIndex ? 'ArrowDown' : 'ArrowUp' };
    })()`,
    returnByValue: true,
  });
  if (!failedTarget.result.value?.ready) throw new Error("No alternate real note was available for the keyboard failure-state check.");
  await pressKey(failedTarget.result.value.key, failedTarget.result.value.key, failedTarget.result.value.key === "ArrowDown" ? 40 : 38);

  let failureValue = null;
  for (let attempt = 0; attempt < 24; attempt += 1) {
    await delay(250);
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => ({
        path: document.querySelector('[data-testid="focused-note-path"]')?.textContent?.trim() || null,
        alert: document.querySelector('[role="alert"]')?.textContent?.trim() || null,
        retryVisible: !!document.querySelector('[data-testid="focused-note-retry"]'),
        retryFocused: document.activeElement?.getAttribute('data-testid') === 'focused-note-retry',
        staleSourceVisible: !!document.querySelector('[data-testid="focused-note-source"]'),
      }))()`,
      returnByValue: true,
    });
    failureValue = result.result.value;
    if (failureValue?.retryVisible) break;
  }
  if (failureValue?.path !== failedTarget.result.value.path
      || !failureValue.alert
      || !failureValue.retryVisible
      || !failureValue.retryFocused
      || failureValue.staleSourceVisible) {
    throw new Error(`Real-note failure-state check failed: ${JSON.stringify({ failedTarget: failedTarget.result.value, failureValue })}`);
  }

  await session.send("Fetch.disable");
  const retried = await session.send("Runtime.evaluate", {
    expression: `(() => ({ exists: !!document.querySelector('[data-testid="focused-note-retry"]'), focused: document.activeElement?.getAttribute('data-testid') === 'focused-note-retry' }))()`,
    returnByValue: true,
  });
  if (!retried.result.value?.exists || !retried.result.value?.focused) throw new Error("The focused-note retry control was not keyboard ready.");
  await session.send("Runtime.evaluate", {
    expression: `(() => {
      window.__focusedNoteRetryEvents = [];
      for (const type of ['keydown', 'keyup', 'click']) document.addEventListener(type, (event) => {
        if (event.target?.getAttribute?.('data-testid') === 'focused-note-retry') window.__focusedNoteRetryEvents.push({ type, key: event.key || null, defaultPrevented: event.defaultPrevented });
      }, { capture: true, once: false });
      return true;
    })()`,
    returnByValue: true,
  });
  await pressKey("Enter", "Enter", 13);
  let recoveryValue = null;
  for (let attempt = 0; attempt < 24; attempt += 1) {
    await delay(250);
    const result = await session.send("Runtime.evaluate", {
      expression: `(() => ({
        path: document.querySelector('[data-testid="focused-note-path"]')?.textContent?.trim() || null,
        sourceText: document.querySelector('[data-testid="focused-note-source"]')?.textContent || null,
        renderedText: document.querySelector('[data-testid="focused-note-rendered"]')?.textContent?.trim() || null,
        focusRestoredPath: document.activeElement?.classList?.contains('focused-note-switch') ? document.activeElement.querySelector('small')?.textContent?.trim() || null : null,
        retryEvents: window.__focusedNoteRetryEvents || [],
        alertVisible: !!document.querySelector('[role="alert"]'),
        inspectorVisible: !!document.querySelector('.execution-inspector'),
        hubContextRailVisible: !!document.querySelector('[data-testid="hub-context-rail"]') && getComputedStyle(document.querySelector('[data-testid="hub-context-rail"]')).display !== 'none',
        hubWidth: document.querySelector('[data-testid="focused-note-view"]')?.getBoundingClientRect().width || 0,
        contentWidth: document.querySelector('.content-with-inspector')?.getBoundingClientRect().width || 0,
        resizeHandleVisible: !!document.querySelector('.inspector-resize-handle') && getComputedStyle(document.querySelector('.inspector-resize-handle')).display !== 'none',
        bodyScrollWidth: document.body.scrollWidth,
        clientWidth: document.documentElement.clientWidth,
      }))()`,
      returnByValue: true,
    });
    recoveryValue = result.result.value;
    if (recoveryValue?.sourceText && recoveryValue?.renderedText) break;
  }
  if (recoveryValue?.path !== failedTarget.result.value.path
      || !recoveryValue.sourceText
      || !recoveryValue.renderedText
      || recoveryValue.focusRestoredPath !== recoveryValue.path
      || recoveryValue.alertVisible
      || recoveryValue.inspectorVisible
      || !recoveryValue.hubContextRailVisible
      || recoveryValue.resizeHandleVisible
      || recoveryValue.contentWidth <= 0
      || Math.abs((recoveryValue.contentWidth - recoveryValue.hubWidth) - 30) > 2
      || recoveryValue.bodyScrollWidth > recoveryValue.clientWidth + 1) {
    throw new Error(`Real-note recovery check failed: ${JSON.stringify(recoveryValue)}`);
  }

  const sidebarOpened = await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector('[data-testid="hub-context-rail"]'); button?.click(); return Boolean(button); })()`,
    returnByValue: true,
  });
  if (!sidebarOpened.result.value) throw new Error("The focused-note context sidebar rail was not actionable.");
  await delay(250);
  const sidebarValue = (await session.send("Runtime.evaluate", {
    expression: `(() => {
      const sidebar = document.querySelector('[data-testid="hub-context-sidebar"]');
      const content = document.querySelector('.content-with-inspector');
      const hub = document.querySelector('[data-testid="focused-note-view"]');
      return {
        visible: !!sidebar && sidebar.getBoundingClientRect().width > 0,
        path: document.querySelector('[data-testid="hub-context-note-path"]')?.textContent?.trim() || null,
        sidebarWidth: sidebar?.getBoundingClientRect().width || 0,
        hubWidth: hub?.getBoundingClientRect().width || 0,
        contentWidth: content?.getBoundingClientRect().width || 0,
        collapseVisible: !!document.querySelector('[aria-label="收起笔记上下文侧边栏"]'),
      };
    })()`,
    returnByValue: true,
  })).result.value;
  if (!sidebarValue?.visible
      || sidebarValue.path !== recoveryValue.path
      || !sidebarValue.collapseVisible
      || sidebarValue.sidebarWidth < 239
      || sidebarValue.sidebarWidth > 294
      || sidebarValue.hubWidth >= recoveryValue.hubWidth) {
    throw new Error(`Focused-note context sidebar open check failed: ${JSON.stringify(sidebarValue)}`);
  }
  const sidebarScreenshot = await session.send("Page.captureScreenshot", { format: "png" });
  await writeFile(join(caseDir, "real-note-focus-sidebar-open.png"), Buffer.from(sidebarScreenshot.data, "base64"));

  const sidebarCollapsed = await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector('[aria-label="收起笔记上下文侧边栏"]'); button?.click(); return Boolean(button); })()`,
    returnByValue: true,
  });
  if (!sidebarCollapsed.result.value) throw new Error("The focused-note context sidebar collapse control was not actionable.");
  await delay(250);
  const collapsedValue = (await session.send("Runtime.evaluate", {
    expression: `(() => ({
      railVisible: !!document.querySelector('[data-testid="hub-context-rail"]'),
      sidebarVisible: !!document.querySelector('[data-testid="hub-context-sidebar"]'),
      focusRestored: document.activeElement?.getAttribute('data-testid') === 'hub-context-rail',
      hubWidth: document.querySelector('[data-testid="focused-note-view"]')?.getBoundingClientRect().width || 0,
    }))()`,
    returnByValue: true,
  })).result.value;
  if (!collapsedValue?.railVisible
      || collapsedValue.sidebarVisible
      || !collapsedValue.focusRestored
      || Math.abs(collapsedValue.hubWidth - recoveryValue.hubWidth) > 2) {
    throw new Error(`Focused-note context sidebar collapse check failed: ${JSON.stringify(collapsedValue)}`);
  }
  value.interactionMatrix = {
    initial: { path: initialPath, sourceReady: true },
    keyboardSwitch: { path: switchValue.path, selected: switchValue.selected, activePath: switchValue.activePath, sourceChanged: switchValue.sourceText !== initialSource, boundaries: keyboardBoundary },
    failure: failureValue,
    recovery: { path: recoveryValue.path, sourceReady: true, renderedReady: true, alertVisible: recoveryValue.alertVisible, hubWidth: recoveryValue.hubWidth, contentWidth: recoveryValue.contentWidth, resizeHandleVisible: recoveryValue.resizeHandleVisible },
    contextSidebar: { opened: sidebarValue, collapsed: collapsedValue },
  };
  await writeFile(join(caseDir, "real-note-focus.json"), JSON.stringify(value, null, 2));
  const screenshot = await session.send("Page.captureScreenshot", { format: "png" });
  await writeFile(join(caseDir, "real-note-focus-screenshot.png"), Buffer.from(screenshot.data, "base64"));
  return value;
}

async function runTaskActionCheck(session) {
  const board = await session.send("Runtime.evaluate", {
    expression: `(() => { const board = document.querySelector('[data-testid="work-item-board"]'); if (board) return true; const button = [...document.querySelectorAll(".sidebar-menu-button, .view-tabs button")].find((entry) => /工作项|Board/i.test(entry.textContent || "")); if (!button) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  if (!board.result.value) throw new Error("Task action check could not restore the work-item board view.");
  await delay(350);
  const countBefore = await session.send("Runtime.evaluate", {
    expression: `document.querySelectorAll(".work-card").length`,
    returnByValue: true,
  });
  const newTaskButton = await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector('[data-testid="new-work-item"], .workspace-task-actions button'); if (!button) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  if (!newTaskButton.result.value) throw new Error("New task entry was not rendered.");
  await delay(250);
  const dialog = await session.send("Runtime.evaluate", {
    expression: `!!document.querySelector('[role="dialog"] input')`,
    returnByValue: true,
  });
  if (!dialog.result.value) throw new Error("New task dialog did not open.");
  await session.send("Runtime.evaluate", {
    expression: `(() => { const input = document.querySelector('[role="dialog"] input'); const goal = document.querySelector('[role="dialog"] textarea'); if (!input || !goal) return false; input.focus(); return true; })()`,
    returnByValue: true,
  });
  await session.send("Input.insertText", { text: "CDP action task" });
  await session.send("Runtime.evaluate", {
    expression: `(() => { const goal = document.querySelector('[role="dialog"] textarea'); if (!goal) return false; goal.focus(); return true; })()`,
    returnByValue: true,
  });
  await session.send("Input.insertText", { text: "Verify task creation, planning, decomposition, and archive." });
  await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector('[role="dialog"] .dialog-footer .toolbar-button-primary'); if (!button || button.disabled) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  await delay(500);
  const created = await session.send("Runtime.evaluate", {
    expression: `(() => ({ count: document.querySelectorAll(".work-card").length, created: Array.from(document.querySelectorAll(".work-card")).some((card) => card.textContent.includes("CDP action task")), dialog: !!document.querySelector('[role="dialog"]') }))()`,
    returnByValue: true,
  });
  if (created.result.value.count < countBefore.result.value + 1 || !created.result.value.created || created.result.value.dialog) {
    throw new Error(`Create task action failed: ${JSON.stringify(created.result.value)}`);
  }
  await session.send("Runtime.evaluate", {
    expression: `(() => { const card = Array.from(document.querySelectorAll(".work-card")).find((candidate) => candidate.textContent.includes("CDP action task")); if (!card) return false; card.scrollIntoView({ block: "center" }); card.click(); return true; })()`,
    returnByValue: true,
  });
  await delay(300);
  await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector(".inspector-action-panel button:nth-child(2)"); if (!button) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  await delay(350);
  const planned = await session.send("Runtime.evaluate", {
    expression: `!!document.querySelector(".planning-status-planned")`,
    returnByValue: true,
  });
  if (!planned.result.value) throw new Error("PlanWorkItem action did not update the planning status.");
  const childCountBefore = await session.send("Runtime.evaluate", {
    expression: `document.querySelectorAll('.card-kind[data-machine-value="child-work-item"]').length`,
    returnByValue: true,
  });
  await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector(".inspector-action-panel button:nth-child(3)"); if (!button) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  await delay(450);
  const decomposed = await session.send("Runtime.evaluate", {
    expression: `(() => ({ count: document.querySelectorAll('.card-kind[data-machine-value="child-work-item"]').length, parentLinked: document.querySelectorAll('.card-kind[data-machine-value="child-work-item"]').length > ${childCountBefore.result.value} }))()`,
    returnByValue: true,
  });
  if (!decomposed.result.value.parentLinked) throw new Error(`DecomposeWorkItem action did not add child tasks: ${JSON.stringify(decomposed.result.value)}`);
  await session.send("Runtime.evaluate", { expression: `window.confirm = () => true`, returnByValue: true });
  await session.send("Runtime.evaluate", {
    expression: `(() => { const button = document.querySelector(".inspector-action-panel button:last-child"); if (!button || button.disabled) return false; button.click(); return true; })()`,
    returnByValue: true,
  });
  await delay(350);
  const archived = await session.send("Runtime.evaluate", {
    expression: `(() => ({ selectedStatus: document.querySelector('.work-card[data-selected]')?.getAttribute("data-machine-status") || null, archiveDisabled: !!document.querySelector('.inspector-action-panel button:last-child[disabled]') }))()`,
    returnByValue: true,
  });
  if (archived.result.value.selectedStatus !== "cancelled" || !archived.result.value.archiveDisabled) throw new Error(`ArchiveWorkItem action failed: ${JSON.stringify(archived.result.value)}`);
  return { created: created.result.value, planned: planned.result.value, decomposed: decomposed.result.value, archived: archived.result.value };
}

async function runOptimizationCheck(session) {
  const result = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const tab = Array.from(document.querySelectorAll(".view-tabs button")).find((button) => /优化|optimization/i.test(button.textContent || "")) || document.querySelector(".view-tabs button");
      if (!tab) return { ok: false, reason: "optimization view tab missing" };
      tab.click();
      return { ok: true };
    })()`,
    returnByValue: true,
  });
  await delay(500);
  const state = await session.send("Runtime.evaluate", {
    expression: `(() => ({
      view: !!document.querySelector('[data-testid="optimization-view"]'),
      contractVersion: document.querySelector('[data-testid="optimization-view"]')?.getAttribute('data-contract-version') || document.querySelector('[data-contract-version]')?.getAttribute('data-contract-version') || null,
      stages: document.querySelectorAll(".optimization-stage").length,
      short: !!document.querySelector('[data-stage="short"]'),
      medium: !!document.querySelector('[data-stage="medium"]'),
      long: !!document.querySelector('[data-stage="long"]'),
      stageDetails: Array.from(document.querySelectorAll('.optimization-stage')).map((stage) => ({ id: stage.getAttribute('data-stage'), text: (stage.textContent || '').trim(), hasDecision: !!stage.querySelector('.decision-badge'), hasScore: !!stage.querySelector('.stage-score'), hasOwner: !!stage.querySelector('footer code') })),
      extensionList: document.querySelectorAll(".extension-list li").length,
    }))()`,
    returnByValue: true,
  });
  const value = state.result.value;
  if (!value.view || value.stages !== 3 || !value.short || !value.medium || !value.long || value.extensionList < 1 || value.stageDetails.some((stage) => !stage.hasDecision || !stage.hasScore || !stage.hasOwner)) {
    throw new Error(`Optimization view check failed: ${JSON.stringify(value)}`);
  }
  return value;
}

async function runCapabilityProjectionCheck(session, caseDir) {
  const navigation = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const control = [...document.querySelectorAll(".sidebar-menu-button, .view-tabs button")].find((button) => /信息与功能单元|^Units$/i.test((button.textContent || "").trim()));
      if (!control) return { ok: false, reason: "units navigation control missing" };
      control.click();
      return { ok: true };
    })()`,
    returnByValue: true,
  });
  if (!navigation.result.value?.ok) throw new Error(`Capability projection navigation failed: ${JSON.stringify(navigation.result.value)}`);
  await delay(500);
  const initial = await session.send("Runtime.evaluate", {
    expression: `(() => { const panel = document.querySelector('[data-testid="capability-projection-panel"]'); const detail = document.querySelector('[data-testid="capability-projection-detail"]'); return { panel: !!panel, lens: detail?.getAttribute('data-capability-id') || null, source: detail?.getAttribute('data-capability-source') || null, text: (detail?.textContent || '').trim() }; })()`,
    returnByValue: true,
  });
  const transitions = [];
  for (const lens of ["recovery", "resources"]) {
    const changed = await session.send("Runtime.evaluate", { expression: `(() => { const button = document.querySelector('[data-testid="capability-lens-${lens}"]'); if (!button) return false; button.click(); return true; })()`, returnByValue: true });
    if (!changed.result.value) throw new Error(`Capability lens button missing: ${lens}`);
    await delay(160);
    const state = await session.send("Runtime.evaluate", { expression: `(() => { const detail = document.querySelector('[data-testid="capability-projection-detail"]'); return { lens: detail?.getAttribute('data-capability-id') || null, source: detail?.getAttribute('data-capability-source') || null, text: (detail?.textContent || '').trim() }; })()`, returnByValue: true });
    const value = state.result.value;
    if (value.lens !== lens || !value.source || !value.text) throw new Error(`Capability lens transition failed: ${JSON.stringify(value)}`);
    transitions.push({ input: `click:${lens}`, state: value, contentBound: true, recovery: "select another lens" });
  }
  const screenshot = await session.send("Page.captureScreenshot", { format: "png" });
  await writeFile(join(caseDir, "capability-projection-screenshot.png"), Buffer.from(screenshot.data, "base64"));
  const panelRect = await session.send("Runtime.evaluate", { expression: `(() => { const rect = document.querySelector('[data-testid="capability-projection-panel"]')?.getBoundingClientRect(); return rect ? { x: Math.max(0, rect.x), y: Math.max(0, rect.y), width: Math.max(1, rect.width), height: Math.max(1, rect.height) } : null; })()`, returnByValue: true });
  let zoomScreenshotPath = null;
  if (panelRect.result.value) {
    const zoom = await session.send("Page.captureScreenshot", { format: "png", clip: { ...panelRect.result.value, scale: 2 } });
    zoomScreenshotPath = join(caseDir, "capability-projection-zoom.png");
    await writeFile(zoomScreenshotPath, Buffer.from(zoom.data, "base64"));
  }
  return { initial: initial.result.value, transitions, screenshot: join(caseDir, "capability-projection-screenshot.png"), zoomScreenshot: zoomScreenshotPath, zoomFactor: zoomScreenshotPath ? 2 : null };
}

async function runNativeOptimizationCheck(session) {
  const navigation = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const control = [...document.querySelectorAll(".sidebar-menu-button, .view-tabs button")].find((button) => (button.textContent || "").includes("优化判断") || (button.textContent || "").toLowerCase().includes("optimization"));
      if (!control) return { ok: false, reason: "optimization navigation control missing" };
      control.click();
      return { ok: true };
    })()`,
    returnByValue: true,
  });
  if (!navigation.result.value?.ok) throw new Error(`Native optimization navigation failed: ${JSON.stringify(navigation.result.value)}`);
  await delay(500);
  const state = await session.send("Runtime.evaluate", {
    expression: `(() => ({
      activeView: document.querySelector('.sidebar-menu-button[data-active]')?.textContent?.trim() || document.querySelector('.view-tabs button[data-active]')?.textContent?.trim() || null,
      view: !!document.querySelector('[data-testid="optimization-view"]'),
      contractVersion: document.querySelector('[data-testid="optimization-view"]')?.getAttribute('data-contract-version') || document.querySelector('[data-contract-version]')?.getAttribute('data-contract-version') || null,
      stages: document.querySelectorAll(".optimization-stage").length,
      short: !!document.querySelector('[data-stage="short"]'),
      medium: !!document.querySelector('[data-stage="medium"]'),
      long: !!document.querySelector('[data-stage="long"]'),
      stageDetails: Array.from(document.querySelectorAll('.optimization-stage')).map((stage) => ({ id: stage.getAttribute('data-stage'), hasDecision: !!stage.querySelector('.decision-badge'), hasScore: !!stage.querySelector('.stage-score'), hasOwner: !!stage.querySelector('footer code') })),
      extensionList: document.querySelectorAll(".extension-list li").length,
    }))()`,
    returnByValue: true,
  });
  const value = state.result.value;
  if (!value.view || value.stages !== 3 || !value.short || !value.medium || !value.long || value.extensionList < 1 || value.stageDetails.some((stage) => !stage.hasDecision || !stage.hasScore || !stage.hasOwner)) {
    throw new Error(`Native optimization view check failed: ${JSON.stringify(value)}`);
  }
  const render = await session.send("Runtime.evaluate", {
    expression: `(() => {
      const selectors = [
        '[data-testid="optimization-view"]',
        '.optimization-summary',
        '.optimization-stage-grid',
        '[data-stage="short"]',
        '[data-stage="medium"]',
        '[data-stage="long"]',
        '.optimization-detail-grid',
      ];
      const describe = (selector) => {
        const element = document.querySelector(selector);
        if (!element) return { selector, exists: false };
        const rect = element.getBoundingClientRect();
        const style = getComputedStyle(element);
        return {
          selector,
          exists: true,
          rect: { left: rect.left, top: rect.top, right: rect.right, bottom: rect.bottom, width: rect.width, height: rect.height },
          visible: rect.width > 0 && rect.height > 0 && style.display !== 'none' && style.visibility !== 'hidden' && Number(style.opacity) > 0,
          display: style.display,
          visibility: style.visibility,
          opacity: style.opacity,
          overflowX: style.overflowX,
          overflowY: style.overflowY,
          text: (element.textContent || '').trim().slice(0, 240),
        };
      };
      const view = document.querySelector('[data-testid="optimization-view"]');
      const viewStyle = view ? getComputedStyle(view) : null;
      return {
        activeView: document.querySelector('.sidebar-menu-button[data-active]')?.textContent?.trim() || document.querySelector('.view-tabs button[data-active]')?.textContent?.trim() || null,
        viewport: { width: window.innerWidth, height: window.innerHeight },
        body: { scrollWidth: document.body.scrollWidth, clientWidth: document.body.clientWidth, scrollHeight: document.body.scrollHeight, clientHeight: document.body.clientHeight },
        view: view ? { scrollWidth: view.scrollWidth, clientWidth: view.clientWidth, scrollHeight: view.scrollHeight, clientHeight: view.clientHeight, display: viewStyle.display, visibility: viewStyle.visibility, opacity: viewStyle.opacity, overflowX: viewStyle.overflowX, overflowY: viewStyle.overflowY } : null,
        elements: selectors.map(describe),
      };
    })()`,
    returnByValue: true,
  });
  return { ...value, render: render.result.value };
}

async function runCase(caseName, url, outDir, viewport, scaleCheck, shortcutCheck, optimizationCheck, capabilityCheck, markdownFixtureCheck, realNoteCheck, theme = "light", cdpPort = null) {
  const userDataDir = join(tmpdir(), `cdp-workspace-${Date.now()}-${Math.floor(Math.random() * 1e6)}`);
  const runtime = cdpPort ? { chrome: null, port: cdpPort } : await (async () => { await mkdir(userDataDir, { recursive: true }); return launchChrome(userDataDir); })();
  const { chrome, port } = runtime;
  let session = null;
  try {
    const target = await waitForTarget(port, url, cdpPort ? "app://-/index.html" : null);
    session = new CdpSession(target.webSocketDebuggerUrl);
    await session.open();
    await session.send("Page.enable");
    await session.send("Runtime.enable");
    if (markdownFixtureCheck) {
      if (cdpPort) throw new Error("Markdown fixture validation is limited to the desktop demo endpoint.");
      const fixture = await loadMarkdownFixture(url);
      const fixtureProjectionBody = Buffer.from(JSON.stringify(fixture), "utf8").toString("base64");
      const workspaceFixtureUrl = new URL("/api/workspace", url).href;
      const fixtureSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="640" height="240" viewBox="0 0 640 240"><rect width="640" height="240" rx="20" fill="#eef4ff"/><path d="M70 166l88-82 82 68 74-56 108 82H70z" fill="#70a1ff"/><circle cx="472" cy="70" r="32" fill="#f7b731"/><text x="320" y="215" text-anchor="middle" font-family="system-ui,sans-serif" font-size="20" fill="#29446b">Agent Workbench Markdown Fixture</text></svg>';
      const fixtureBody = Buffer.from(fixtureSvg, "utf8").toString("base64");
      await session.send("Fetch.enable", { patterns: [
        { urlPattern: `${workspaceFixtureUrl}*`, requestStage: "Request" },
        { urlPattern: "https://fixture.agent-workbench.invalid/*", resourceType: "Image", requestStage: "Request" },
      ] });
      session.on("Fetch.requestPaused", async ({ requestId, request }) => {
        if (request.url.startsWith(workspaceFixtureUrl)) {
          await session.send("Fetch.fulfillRequest", {
            requestId,
            responseCode: 200,
            responseHeaders: [{ name: "Content-Type", value: "application/json; charset=utf-8" }, { name: "Cache-Control", value: "no-store" }],
            body: fixtureProjectionBody,
          });
          return;
        }
        const missing = request.url.endsWith("markdown-image-missing.png");
        await session.send("Fetch.fulfillRequest", {
          requestId,
          responseCode: missing ? 404 : 200,
          responseHeaders: [{ name: "Content-Type", value: missing ? "application/json; charset=utf-8" : "image/svg+xml; charset=utf-8" }],
          body: missing ? Buffer.from('{"error":"intentional fixture miss"}', "utf8").toString("base64") : fixtureBody,
        });
      });
    }
    if (viewport) {
      await session.send("Emulation.setDeviceMetricsOverride", {
        width: viewport.width,
        height: viewport.height,
        deviceScaleFactor: 1,
        mobile: false,
      });
    }
    await session.send("Page.addScriptToEvaluateOnNewDocument", {
      source: `try { localStorage.setItem("codex_workspace_theme", ${JSON.stringify(theme)}); } catch {}`,
    });
    if (cdpPort) {
      await session.send("Runtime.evaluate", { expression: "(() => { try { globalThis.__XNC_NATIVE_NAVIGATE__?.(); } catch {} return true; })()", returnByValue: true });
    } else {
      await session.send("Page.navigate", { url });
    }
    await waitForApp(session);
    await delay(1800);

    const evaluate = await session.send("Runtime.evaluate", {
      expression: evaluateMetricsExpression(),
      returnByValue: true,
    });
    const metrics = evaluate.result.value;
    const screenshot = await session.send("Page.captureScreenshot", { format: "png" });
    const caseDir = join(outDir, caseName);
    await mkdir(caseDir, { recursive: true });
    await writeFile(join(caseDir, "screenshot.png"), Buffer.from(screenshot.data, "base64"));
    await writeFile(join(caseDir, "metrics.json"), JSON.stringify({ caseName, url, viewport, metrics }, null, 2));

    let shortcuts = null;
    if (scaleCheck) {
      const scaled = parseViewport(scaleCheck);
      await session.send("Emulation.setDeviceMetricsOverride", {
        width: scaled.width,
        height: scaled.height,
        deviceScaleFactor: 1,
        mobile: false,
      });
      await delay(1200);
      const scaledEvaluate = await session.send("Runtime.evaluate", {
        expression: evaluateMetricsExpression(),
        returnByValue: true,
      });
      const scaledMetrics = scaledEvaluate.result.value;
      await writeFile(join(caseDir, "scaled-metrics.json"), JSON.stringify({ caseName, url, viewport: scaled, metrics: scaledMetrics }, null, 2));
      metrics.scaled = scaledMetrics;
    }

    if (shortcutCheck && !cdpPort) {
      shortcuts = await runShortcutCheck(session);
      await writeFile(join(caseDir, "shortcuts.json"), JSON.stringify({ caseName, url, shortcuts }, null, 2));
    }
    const nativeInteractions = cdpPort ? await runNativeInspectorInteractionCheck(session, caseDir) : null;
    const taskSummary = await runTaskSummaryCheck(session, caseDir);
    await writeFile(join(caseDir, "task-summary.json"), JSON.stringify({ caseName, url, taskSummary }, null, 2));
    const resourceOptimization = caseName === "demo-endpoint" ? await runResourceOptimizationCheck(session, caseDir) : null;
    const taskRecovery = caseName === "demo-endpoint" ? await runTaskRecoveryCheck(session, caseDir) : null;
    const evidenceTrace = caseName === "demo-endpoint" ? await runEvidenceTraceCheck(session, caseDir) : null;
    const activitySummary = await runActivitySummaryCheck(session, caseDir);
    const markdownFixture = markdownFixtureCheck ? await runMarkdownFixtureCheck(session, caseDir) : null;
    const taskActions = caseName === "demo-endpoint" ? await runTaskActionCheck(session) : null;
    if (taskActions) await writeFile(join(caseDir, "task-actions.json"), JSON.stringify({ caseName, url, taskActions }, null, 2));
    const realNote = realNoteCheck ? await runRealNoteCheck(session, caseDir) : null;
    const optimization = optimizationCheck ? (caseName === "native-overlay" ? await runNativeOptimizationCheck(session) : await runOptimizationCheck(session)) : null;
    if (optimization) {
      await writeFile(join(caseDir, "optimization.json"), JSON.stringify({ caseName, url, optimization }, null, 2));
      if (caseName === "native-overlay") {
        const optimizationScreenshot = await session.send("Page.captureScreenshot", { format: "png" });
        await writeFile(join(caseDir, "optimization-screenshot.png"), Buffer.from(optimizationScreenshot.data, "base64"));
        await writeFile(join(caseDir, "optimization-render.json"), JSON.stringify({ caseName, url, optimization: optimization.render }, null, 2));
      }
    }
    const capabilityProjection = capabilityCheck ? await runCapabilityProjectionCheck(session, caseDir) : null;
    if (capabilityProjection) await writeFile(join(caseDir, "capability-projection.json"), JSON.stringify({ caseName, url, capabilityProjection }, null, 2));
    console.log(JSON.stringify({ caseName, baseline: metrics, taskSummary, resourceOptimization, taskRecovery, evidenceTrace, activitySummary, taskActions, shortcuts, nativeInteractions, optimization, capabilityProjection, markdownFixture, realNote }, null, 2));
  } finally {
    session?.close();
    chrome?.kill();
    await rm(userDataDir, { recursive: true, force: true }).catch(() => {});
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.url) {
    console.error("Usage: node cdp-verify.mjs <url> [--out <dir>] [--viewport <w>x<h>] [--scale-check <w1>x<h1>] [--cdp-port <port>] [--shortcut-check] [--optimization-check] [--capability-check] [--markdown-fixture-check] [--real-note-check]");
    process.exit(2);
  }
  const outDir = resolve(args.out || "F:\\codex\\.codex\\project\\agent-collaboration-workspace\\cdp-evidence");
  await mkdir(outDir, { recursive: true });
  const caseName = args.cdpPort !== null
    ? "native-overlay"
    : args.url.includes("127.0.0.1:4173")
    ? "demo-endpoint"
    : args.url.includes("agent-collaboration")
      ? "native-overlay"
    : args.url.includes("latest.html")
    ? "actual-static"
    : args.url.includes("dist/index.html")
      ? "demo-react"
      : "custom";
  if (args.cdpPort !== null && (!Number.isInteger(args.cdpPort) || args.cdpPort < 1)) throw new Error(`Invalid CDP port: ${args.cdpPort}`);
  if (!["light", "dark"].includes(args.theme)) throw new Error(`Invalid theme: ${args.theme}`);
  await runCase(caseName, args.url, outDir, parseViewport(args.viewport), args.scaleCheck, args.shortcutCheck, args.optimizationCheck, args.capabilityCheck, args.markdownFixtureCheck, args.realNoteCheck, args.theme, args.cdpPort);
}

await main();

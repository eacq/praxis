import { createHash, randomBytes } from "node:crypto";
import { mkdtemp, readFile, rm, writeFile, mkdir, stat, readdir, readFile as readFileAsync } from "node:fs/promises";
import { readFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { createPackageWithOptions, extractAll, listPackage } from "@electron/asar";
import { Parser } from "acorn";
import { mainBridgeHandlers, petCleanupHandlers } from "./overlay-bridge-source.mjs";

export const overlaySchema = "codex-native-collaboration-overlay-v1";
export const anchorsSchema = "codex-native-collaboration-overlay-anchors-v1";
export const optimizationAssessmentContract = Object.freeze({
  path: "config/agent-optimization-assessment-contract.json",
  version: 3,
});
export const petLifecycleContract = Object.freeze({
  trigger: "primary-workbench-close",
  scope: "same-electron-host",
  selector: "visible-Codex-titled-window-360-460x350-450",
  action: "window-close-then-window-destroy-fallback",
  processTermination: false,
  resourceDeletion: false,
});
export const ACTION_ALLOWLIST = Object.freeze(["Refresh","InspectRecovery","Resume","Continue","RouteOwner","QueueList","MoveWorkItem","UpdateWorkItemSettings","AskWorkItem","SaveWorkItem","RepairError","RepairErrorCluster","CreateWorkItem","ArchiveWorkItem","PlanWorkItem","DecomposeWorkItem","AnswerDecision","SetWorkItemPlan","DecisionRequestNew"]);

const MARKER_PAGE = "F_CODEX_NATIVE_COLLABORATION_OVERLAY_V1";
const MARKER_ROUTE = "F_CODEX_NATIVE_COLLABORATION_ROUTE_V1";
const MARKER_SIDEBAR = "F_CODEX_NATIVE_COLLABORATION_SIDEBAR_V1";
const MARKER_PRELOAD = "F_CODEX_NATIVE_COLLABORATION_PRELOAD_BRIDGE_V1";
const MARKER_MAIN = "F_CODEX_NATIVE_COLLABORATION_MAIN_BRIDGE_V1";
const MARKER_PET = "F_CODEX_NATIVE_COLLABORATION_PET_LIFECYCLE_V1";
const MARKER_FILTER = "F_CODEX_NATIVE_COLLABORATION_SIDEBAR_FILTER_V1";
const NATIVE_ROUTE = "/agent-collaboration";
const NATIVE_SIDEBAR_ID = "builtin:agent-collaboration";
const NATIVE_PAGE_FUNCTION = "XNCNativePage";

const sha256Buffer = (value) => createHash("sha256").update(value).digest("hex");
const sha256File = async (file) => sha256Buffer(await readFile(file));
const count = (source, needle) => source.split(needle).length - 1;
const toPosix = (value) => value.split(path.sep).join("/");

export function isPetWindowCandidate(windowInfo) {
  if (!windowInfo || windowInfo.visible !== true) return false;
  if (!/^codex$/i.test(String(windowInfo.title || "").trim())) return false;
  const width = Number(windowInfo.width);
  const height = Number(windowInfo.height);
  return Number.isFinite(width) && Number.isFinite(height) &&
    width >= 360 && width <= 460 && height >= 350 && height <= 450;
}

export async function readAnchors(anchorsPath) {
  if (!existsSync(anchorsPath)) return { schema: anchorsSchema, profiles: [] };
  const value = JSON.parse(readFileSync(anchorsPath, "utf8"));
  if (value.schema !== anchorsSchema || !Array.isArray(value.profiles)) throw new Error("Overlay anchors store is invalid.");
  return value;
}

export function findProfile(store, packageVersion, asarSha256) {
  return store.profiles.find((profile) => profile.packageVersion === packageVersion && profile.asarSha256 === asarSha256) || null;
}

export function rememberProfile(store, profile) {
  const others = store.profiles.filter((value) => !(value.packageVersion === profile.packageVersion && value.asarSha256 === profile.asarSha256));
  return { schema: anchorsSchema, profiles: [...others, profile] };
}

async function listExtractedFiles(rootDir) {
  const output = [];
  const walk = async (dir) => {
    for (const entry of await readdir(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) await walk(full);
      else output.push(full);
    }
  };
  await walk(rootDir);
  return output;
}

const escapeRegExp = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

export async function discoverProfile(extraction, { packageVersion, asarSha256, appVersion }) {
  const files = await listExtractedFiles(extraction);
  const relative = new Map(files.map((full) => [path.relative(extraction, full), full]));
  const candidates = [...relative.entries()].filter(([rel, full]) => /\.js$/.test(rel) && (rel.includes("webview") || rel.includes(".vite")));

  let routeFile = null;
  let routeSource = "";
  let routeNeedle = null;
  const routeCandidates = [];
  for (const [rel, full] of candidates.filter(([rel]) => rel.includes("webview") && rel.includes("assets"))) {
    const source = await readFile(full, "utf8");
    const sourceRouteNeedle = ["path:`/plugins`", 'path:"/plugins"']
      .find((needle) => source.includes(needle) && count(source, needle) === 1);
    if (!sourceRouteNeedle) continue;
    routeCandidates.push({ rel, source, routeNeedle: sourceRouteNeedle });
  }
  const preferredRoute = routeCandidates.find((value) => value.rel.includes("app-runtime")) || routeCandidates.find((value) => value.rel.includes("app-initial")) || routeCandidates[0];
  if (preferredRoute) {
    routeFile = preferredRoute.rel;
    routeSource = preferredRoute.source;
    routeNeedle = preferredRoute.routeNeedle;
  }
  if (!routeFile) throw new Error("Route discovery failed: no unique `/plugins` route in webview assets.");

  const reactMatch = routeSource.match(/\(0,([A-Za-z_$][\w$]*)\.useState\)/);
  const layoutMatch = routeSource.match(/\(0,([A-Za-z_$][\w$]*)\.jsxs\)\(([A-Za-z_$][\w$]*),\{element:\(0,[A-Za-z_$][\w$]*\.jsx\)\(([A-Za-z_$][\w$]*),\{children:\(0,[A-Za-z_$][\w$]*\.jsx\)\(([A-Za-z_$][\w$]*),\{\}\)\}\),children:\[/);
  const directLayoutMatch = routeNeedle === 'path:"/plugins"'
    ? routeSource.match(/\(0,([A-Za-z_$][\w$]*)\.jsxs\)\(([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?),\{path:"\/plugins",children:\[/)
    : routeSource.match(/\(0,([A-Za-z_$][\w$]*)\.jsxs\)\(([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?),\{path:`\/plugins`,children:\[/);
  if (!reactMatch || (!layoutMatch && !directLayoutMatch)) throw new Error("Route alias discovery failed: missing React alias or layout group.");
  const pluginsIndex = routeSource.indexOf(routeNeedle);
  const layoutPattern = /\(0,([A-Za-z_$][\w$]*)\.jsxs\)\(([A-Za-z_$][\w$]*),\{element:\(0,[A-Za-z_$][\w$]*\.jsx\)\(([A-Za-z_$][\w$]*),\{children:\(0,[A-Za-z_$][\w$]*\.jsx\)\(([A-Za-z_$][\w$]*),\{\}\)\}\},children:\[/g;
  let layoutPick = layoutMatch;
  if (!layoutPick) {
    for (const candidate of routeSource.matchAll(layoutPattern)) {
      if (candidate.index < pluginsIndex) layoutPick = candidate;
    }
  }
  if (!layoutPick) layoutPick = directLayoutMatch;
  const jsxAlias = layoutPick[1];
  const routeAlias = layoutPick[2];

  let sidebarFile = null;
  let sidebarSource = "";
  const sidebarCandidates = [];
  for (const [rel, full] of candidates.filter(([rel]) => rel.includes("webview") && rel.includes("assets"))) {
    const source = await readFile(full, "utf8");
    if (!source.includes("`builtin:universe`") && !source.includes('"builtin:universe"')) continue;
    sidebarCandidates.push({ rel, source });
  }
  const preferredSidebar = sidebarCandidates.find((value) => value.rel.includes("app-primary")) || sidebarCandidates[0];
  if (preferredSidebar) {
    sidebarFile = preferredSidebar.rel;
    sidebarSource = preferredSidebar.source;
  }
  if (!sidebarFile) throw new Error("Sidebar discovery failed: no `builtin:universe` destination.");
  const pushMatch = sidebarSource.match(/([A-Za-z_$][\w$]*)&&([A-Za-z_$][\w$]*)&&([A-Za-z_$][\w$]*)\.push\(\{id:(?:`builtin:universe`|"builtin:universe")/);
  if (!pushMatch) throw new Error("Sidebar discovery failed: universe destination is not in the expected shape.");
  const sidebarGuard = `${pushMatch[1]}&&${pushMatch[2]}&&`;
  const sidebarArrayVar = pushMatch[3];
  const sidebarAnchor = pushMatch[0];
  if (count(sidebarSource, sidebarAnchor) !== 1) throw new Error("Sidebar discovery failed: universe anchor is not unique.");
  const universeSegment = sidebarSource.slice(sidebarSource.indexOf(sidebarAnchor), sidebarSource.indexOf(sidebarAnchor) + 1600);
  const labelMatch = universeSegment.match(/label:\(0,([A-Za-z_$][\w$]*)\.jsx\)\(([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?),\{id:(?:`sidebarElectron\.universeRouteNavLink`|"sidebarElectron\.universeRouteNavLink")/);
  const navigateMatch = universeSegment.match(/onSelect:e=>\{([A-Za-z_$][\w$]*)\(/);
  const destinationMatch = universeSegment.match(/isCurrentDestination:([A-Za-z_$][\w$]*)===/);
  const iconMatch = universeSegment.match(/icon:([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?),largeIcon:([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)?)/);
  if (!labelMatch || !navigateMatch || !destinationMatch || !iconMatch) throw new Error("Sidebar discovery failed: destination aliases are incomplete.");
  const legacyFilter = sidebarSource.match(/e===`builtin:space`/);
  const idExclusionFilter = sidebarSource.match(/([A-Za-z_$][\w$]*)\.filter\(\(\{id:([A-Za-z_$][\w$]*)\}\)=>!([A-Za-z_$][\w$]*)\.includes\(\2\)\)/);
  if (!legacyFilter && !idExclusionFilter) throw new Error("Sidebar discovery failed: sidebar visibility filter anchor missing.");
  const sidebarJsxAlias = labelMatch[1];
  const sidebarIntlAlias = labelMatch[2];

  let preloadFile = null;
  let preloadAnchor = null;
  let preloadElectronAlias = null;
  let preloadPrefix = null;
  let preloadTheme = null;
  for (const [rel, full] of candidates.filter(([rel]) => rel.includes("preload"))) {
    const source = await readFile(full, "utf8");
    const cachedMatch = source.match(/getInitialSidebarBootstrap:\(\)=>\(([A-Za-z_$][\w$]*)===void 0&&\(\1=([A-Za-z_$][\w$]*)\.ipcRenderer\.sendSync\([A-Za-z_$][\w$]*\)\),\1\),getSystemThemeVariant:([A-Za-z_$][\w$]*)/);
    const directMatch = source.match(/getInitialSidebarBootstrap:\(\)=>(([A-Za-z_$][\w$]*)\.ipcRenderer\.sendSync\([^)]*\)),getSystemThemeVariant:\(\)=>(([A-Za-z_$][\w$]*))/);
    const match = cachedMatch || directMatch;
    if (!match) continue;
    preloadFile = rel;
    preloadElectronAlias = cachedMatch ? match[2] : match[2];
    preloadTheme = cachedMatch ? match[3] : `()=>${match[3]}`;
    preloadAnchor = match[0];
    const themeStart = match[0].indexOf("getSystemThemeVariant:");
    preloadPrefix = match[0].slice(0, themeStart);
    break;
  }
  if (!preloadFile) throw new Error("Preload discovery failed: sidebar bootstrap bridge anchor missing.");

  let mainFile = null;
  let mainElectronAlias = null;
  let mainTrustedAlias = null;
  for (const [rel, full] of candidates.filter(([rel]) => (/main-[^\\/]+\.js$/.test(rel) || /early-bootstrap-[^\\/]+\.js$/.test(rel)) && rel.includes(".vite"))) {
    const source = await readFile(full, "utf8");
    const trusted = source.match(/isTrustedIpcEvent:([A-Za-z_$][\w$]*)/);
    const electron = source.match(/([A-Za-z_$][\w$]*)\.ipcMain\.handle\(/);
    if (!trusted || !electron) continue;
    mainFile = rel;
    mainElectronAlias = electron[1];
    mainTrustedAlias = trusted[1];
    break;
  }
  if (!mainFile) throw new Error("Main discovery failed: trusted IPC predicate or ipcMain handle not found.");

  return {
    packageVersion,
    appVersion: appVersion || packageVersion,
    asarSha256,
    discoveredAt: new Date().toISOString(),
    page: { file: toPosix(routeFile), jsxAlias, reactAlias: reactMatch[1], callbackShim: "xncUseCallback" },
    route: {
      file: toPosix(routeFile),
      pluginsNeedle: routeNeedle,
      layoutNeedle: layoutPick[0],
      routeAlias,
      element: `(0,${jsxAlias}.jsx)(${routeAlias},{path:\`${NATIVE_ROUTE}\`,element:(0,${jsxAlias}.jsx)(${NATIVE_PAGE_FUNCTION},{})})`,
    },
    sidebar: {
      file: toPosix(sidebarFile),
      anchor: sidebarAnchor,
      arrayVar: sidebarArrayVar,
      guard: sidebarGuard,
      jsxAlias: sidebarJsxAlias,
      intlAlias: sidebarIntlAlias,
      navigateAlias: navigateMatch[1],
      pathnameAlias: destinationMatch[1],
      iconAlias: iconMatch[1],
      largeIconAlias: iconMatch[2],
      filterNeedle: legacyFilter ? legacyFilter[0] : idExclusionFilter[0],
      filterMode: legacyFilter ? "space-exclusion" : "id-exclusion",
      filterArrayAlias: idExclusionFilter ? idExclusionFilter[1] : null,
      filterIdAlias: idExclusionFilter ? idExclusionFilter[2] : null,
      filterExclusionAlias: idExclusionFilter ? idExclusionFilter[3] : null,
    },
    preload: {
      file: toPosix(preloadFile),
      anchor: preloadAnchor,
      prefix: preloadPrefix,
      electronAlias: preloadElectronAlias,
      themeAlias: preloadTheme,
    },
    main: { file: toPosix(mainFile), electronAlias: mainElectronAlias, trustedAlias: mainTrustedAlias },
  };
}

export function rewriteNativePageTemplate(template, profile) {
  const jsxAlias = profile.page.jsxAlias;
  const reactAlias = profile.page.reactAlias;
  const shim = profile.page.callbackShim || "xncUseCallback";
  let value = template;
  value = value.replaceAll("b1c.Fragment", `${jsxAlias}.Fragment`);
  value = value.replaceAll("b1c.useCallback", shim);
  value = value.replaceAll("b1c.", `${reactAlias}.`);
  value = value.replaceAll("v7.", `${jsxAlias}.`);
  if (value.includes("b1c.") || value.includes("v7.")) throw new Error("Native page template still references unresolved aliases.");
  if (!value.includes(`${jsxAlias}.jsx`) || !value.includes(`${reactAlias}.useState`)) throw new Error("Native page template alias rewrite failed.");
  return `const ${shim}=(fn)=>fn;\n${value}`;
}

export function patchRenderer(source, nativePageSource, profile, { port, token }) {
  if (source.includes(MARKER_PAGE)) throw new Error("Renderer is already patched.");
  if (count(source, profile.route.pluginsNeedle) !== 1) throw new Error("Route anchor mismatch; refusing unknown Codex renderer.");
  if (count(source, profile.route.layoutNeedle) < 1) throw new Error("Route layout anchor mismatch; refusing unknown Codex renderer.");
  const page = rewriteNativePageTemplate(nativePageSource, profile)
    .replaceAll("__NATIVE_PORT__", String(port))
    .replaceAll("__NATIVE_TOKEN__", token);
  if (page.includes("__NATIVE_")) throw new Error("Native page template contains unresolved placeholders.");
  const routeElement = `/* ${MARKER_ROUTE} */${profile.route.element},`;
  const pluginsIndex = source.indexOf(profile.route.pluginsNeedle);
  const layoutIndex = source.lastIndexOf(profile.route.layoutNeedle, pluginsIndex);
  if (layoutIndex < 0) throw new Error("Route layout anchor not found before the plugins route.");
  let patched = source.slice(0, layoutIndex) + routeElement + source.slice(layoutIndex);
  patched = `${patched}\n/* ${MARKER_PAGE} */\n${page}\n`;
  if (count(patched, `function ${NATIVE_PAGE_FUNCTION}`) !== 1) throw new Error("Overlay marker verification failed.");
  if (count(patched, `path:\`${NATIVE_ROUTE}\``) !== 1) throw new Error("Native route verification failed.");
  if (count(patched, MARKER_ROUTE) !== 1) throw new Error("Native route marker verification failed.");
  return patched;
}

export function patchSidebar(source, profile) {
  if (source.includes(MARKER_SIDEBAR)) throw new Error("Sidebar is already patched.");
  const { sidebar } = profile;
  if (count(source, sidebar.anchor) !== 1) throw new Error("Sidebar anchor mismatch; refusing unknown Codex runtime.");
  if (count(source, sidebar.filterNeedle) !== 1) throw new Error("Sidebar filter anchor mismatch; refusing unknown Codex runtime.");
  const push = `/* ${MARKER_SIDEBAR} */${sidebar.arrayVar}.push({id:\`${NATIVE_SIDEBAR_ID}\`,label:(0,${sidebar.jsxAlias}.jsx)(${sidebar.intlAlias},{id:\`sidebarElectron.agentCollaborationNavLink\`,defaultMessage:\`智能体协作工作台\`,description:\`Open the native Agent Collaboration Workspace\`}),icon:${sidebar.iconAlias},largeIcon:${sidebar.largeIconAlias},visibleByDefault:!0,onSelect:()=>{${sidebar.navigateAlias}(\`${NATIVE_ROUTE}\`)},isCurrentDestination:${sidebar.pathnameAlias}.startsWith(\`${NATIVE_ROUTE}\`),hasUnreadActivity:!1}),`;
  let patched = source.replace(sidebar.anchor, push + sidebar.anchor);
  const filterReplacement = sidebar.filterMode === "id-exclusion"
    ? `/* ${MARKER_FILTER} */${sidebar.filterArrayAlias}.filter(({id:${sidebar.filterIdAlias}})=>${sidebar.filterIdAlias}===\`${NATIVE_SIDEBAR_ID}\`||!${sidebar.filterExclusionAlias}.includes(${sidebar.filterIdAlias}))`
    : `/* ${MARKER_FILTER} */${sidebar.filterNeedle}||e===\`${NATIVE_SIDEBAR_ID}\``;
  patched = patched.replace(sidebar.filterNeedle, filterReplacement);
  if (count(patched, NATIVE_SIDEBAR_ID) < 2) throw new Error("Native sidebar verification failed.");
  if (count(patched, MARKER_SIDEBAR) !== 1) throw new Error("Sidebar marker verification failed.");
  if (count(patched, MARKER_FILTER) !== 1) throw new Error("Sidebar filter marker verification failed.");
  return patched;
}

export function patchPreload(source, profile) {
  if (source.includes(MARKER_PRELOAD)) throw new Error("Preload is already patched.");
  const { preload } = profile;
  if (count(source, preload.anchor) !== 1) throw new Error("Preload anchor mismatch; refusing unknown Codex runtime.");
  const invoke = preload.electronAlias + ".ipcRenderer.invoke";
  const bridge = `/* ${MARKER_PRELOAD} */getAgentCollaborationWorkspace:()=>${invoke}(\`xnc:workspace\`),runAgentCollaborationAction:t=>${invoke}(\`xnc:workspace-action\`,t),fitAgentCollaborationWindow:()=>${invoke}(\`xnc:fit-window\`),getAgentCollaborationWorkArea:()=>${invoke}(\`xnc:work-area\`),getAgentCollaborationExtras:()=>${invoke}(\`xnc:extras\`),readAgentCollaborationVaultFile:t=>${invoke}(\`xnc:obsidian-file\`,t),readAgentCollaborationVaultAsset:t=>${invoke}(\`xnc:obsidian-asset\`,t),listAgentCollaborationVaultFiles:()=>${invoke}(\`xnc:vault-index\`),`;
  const replacement = `${preload.prefix}${bridge}getSystemThemeVariant:${preload.themeAlias}`;
  const patched = source.replace(preload.anchor, replacement);
  if (count(patched, "getAgentCollaborationWorkspace") !== 1) throw new Error("Preload bridge verification failed.");
  if (count(patched, "runAgentCollaborationAction") !== 1) throw new Error("Preload action bridge verification failed.");
  if (count(patched, MARKER_PRELOAD) !== 1) throw new Error("Preload marker verification failed.");
  return patched;
}

export function patchMain(source, profile) {
  if (source.includes(MARKER_MAIN)) throw new Error("Main process is already patched.");
  const electron = profile.main.electronAlias;
  const trusted = profile.main.trustedAlias;
  const handlers = mainBridgeHandlers.split("__ELECTRON__").join(electron);
  const pet = petCleanupHandlers.split("__ELECTRON__").join(electron);
  const helper = `const __XNC_TRUSTED__=(e)=>{try{const f=e&&e.senderFrame;if(!f)return!1;const u=String(f.url||'');return u.startsWith('app://')||u.startsWith('file://')||u.startsWith('codex://')}catch{return!1}};\n`;
  const patched = `${source}\n;${helper}${handlers}\n;${pet}\n`;
  if (count(patched, MARKER_MAIN) !== 1) throw new Error("Main marker verification failed.");
  if (count(patched, "xnc:workspace-action") !== 1) throw new Error("Main action channel verification failed.");
  if (count(patched, "F:\\\\codex\\\\scripts\\\\Invoke-AgentCollaborationWorkspaceAction.ps1") !== 1) throw new Error("Main adapter verification failed.");
  return patched;
}

const RELATIVE_FILES = [
  ["page", "page.file"],
  ["sidebar", "sidebar.file"],
  ["preload", "preload.file"],
  ["main", "main.file"],
];

async function findInitialChunk(extraction) {
  const assetDir = path.join(extraction, "webview", "assets");
  const entries = await readdir(assetDir);
  const match = entries.filter((name) => /^app-initial-.+\.js$/.test(name)).sort();
  if (match.length === 0) return null;
  return path.join(assetDir, match[match.length - 1]);
}

// The sidebar rail only renders destinations it can resolve through the app's
// area table (AD).  Registering our own area keeps the navigation item visible
// without depending on any pre-existing product area.
export function patchInitial(source) {
  const anchor = '"defense-factory":{path:';
  const count = source.split(anchor).length - 1;
  if (count !== 1) throw new Error(`Initial destination anchor is not unique (${count} hits).`);
  const insertion =
    '"agent-collab":{path:`/agent-collaboration`,sidebar:`agent-collab`,destinationId:`' +
    NATIVE_SIDEBAR_ID +
    '`,rail:`primary`},';
  return source.replace(anchor, insertion + anchor);
}

function readProfileFile(extraction, relativePosix) {
  return path.join(extraction, ...relativePosix.split("/"));
}

export async function buildOverlay({ sourceAsar, outputAsar, manifestPath, configPath, anchorsPath, packageVersion, appVersion, port = 9764, token = randomBytes(32).toString("hex"), workRoot, persistAnchors = true }) {
  const actualHash = await sha256File(sourceAsar);
  const store = await readAnchors(anchorsPath);
  let profile = findProfile(store, packageVersion, actualHash);
  let discovery = "pinned";
  const files = listPackage(sourceAsar);
  const base = workRoot || tmpdir();
  await mkdir(base, { recursive: true });
  const extraction = await mkdtemp(path.join(base, "codex-native-overlay-"));
  try {
    extractAll(sourceAsar, extraction);
    if (!profile) {
      profile = await discoverProfile(extraction, { packageVersion, asarSha256: actualHash, appVersion });
      discovery = "auto-discovered";
      if (persistAnchors && anchorsPath) await writeFile(anchorsPath, JSON.stringify(rememberProfile(store, profile), null, 2) + "\n", "utf8");
    }
    const template = await readFile(new URL("./native-page-source.js", import.meta.url), "utf8");
    const rendererFile = readProfileFile(extraction, profile.page.file);
    const sidebarFile = readProfileFile(extraction, profile.sidebar.file);
    const preloadFile = readProfileFile(extraction, profile.preload.file);
    const mainFile = readProfileFile(extraction, profile.main.file);
    const rendererSource = await readFile(rendererFile, "utf8");
    const sidebarSource = await readFile(sidebarFile, "utf8");
    const preloadSource = await readFile(preloadFile, "utf8");
    const mainSource = await readFile(mainFile, "utf8");
    const patchedRenderer = patchRenderer(rendererSource, template, profile, { port, token });
    const patchedSidebar = patchSidebar(sidebarSource, profile);
    const patchedPreload = patchPreload(preloadSource, profile);
    const patchedMain = patchMain(mainSource, profile);
    Parser.parse(patchedRenderer, { ecmaVersion: "latest", sourceType: "module" });
    Parser.parse(patchedSidebar, { ecmaVersion: "latest", sourceType: "module" });
    Parser.parse(patchedPreload, { ecmaVersion: "latest", sourceType: "script" });
    Parser.parse(patchedMain, { ecmaVersion: "latest", sourceType: "script" });
    await writeFile(rendererFile, patchedRenderer, "utf8");
    await writeFile(sidebarFile, patchedSidebar, "utf8");
    await writeFile(preloadFile, patchedPreload, "utf8");
    await writeFile(mainFile, patchedMain, "utf8");
    const initialFile = await findInitialChunk(extraction);
    let initialPath = null;
    if (initialFile) {
      const initialSource = await readFile(initialFile, "utf8");
      const patchedInitial = patchInitial(initialSource);
      Parser.parse(patchedInitial, { ecmaVersion: "latest", sourceType: "module" });
      await writeFile(initialFile, patchedInitial, "utf8");
      initialPath = path.relative(extraction, initialFile).split(path.sep).join("/");
    }
    await mkdir(path.dirname(outputAsar), { recursive: true });
    await createPackageWithOptions(extraction, outputAsar, {
      dot: true,
      unpack: "*.node",
      unpackDir: "{node_modules/better-sqlite3/{build,lib,node_modules},node_modules/node-pty/{build,lib}}",
    });
    const outputHash = await sha256File(outputAsar);
    const outputSize = (await stat(outputAsar)).size;
    const manifest = {
      schema: overlaySchema,
      status: "built",
      builtAt: new Date().toISOString(),
      packageVersion,
      appVersion: profile.appVersion,
      sourceAsarSha256: actualHash,
      overlayAsarSha256: outputHash,
      overlayAsarBytes: outputSize,
      rendererPath: "\\" + profile.page.file.split("/").join("\\"),
      nativeRoute: NATIVE_ROUTE,
      nativeSidebarId: NATIVE_SIDEBAR_ID,
      optimization_assessment_contract: optimizationAssessmentContract.path,
      optimization_assessment_contract_version: optimizationAssessmentContract.version,
      anchors: { discovery, packageVersion: profile.packageVersion, asarSha256: profile.asarSha256, discoveredAt: profile.discoveredAt },
      bridge: { kind: "electron-ipc", projectionChannel: "xnc:workspace", actionChannel: "xnc:workspace-action", trustedSenderOnly: true, fixedProjectionPath: true, projectionReadOnly: true, actionAllowlist: ACTION_ALLOWLIST },
      pet_lifecycle: petLifecycleContract,
      patchedFiles: { renderer: profile.page.file, sidebar: profile.sidebar.file, preload: profile.preload.file, main: profile.main.file, initial: initialPath },
      compatibility: { versionLocked: true, unknownVersionBehavior: "auto-discover-and-pin", officialPackageModified: false },
    };
    await mkdir(path.dirname(manifestPath), { recursive: true });
    await writeFile(manifestPath, JSON.stringify(manifest, null, 2) + "\n", "utf8");
    if (configPath) await writeFile(configPath, JSON.stringify({ schema: overlaySchema, optimization_assessment_contract: optimizationAssessmentContract.path, optimization_assessment_contract_version: optimizationAssessmentContract.version, bridge: "electron-ipc", projectionChannel: "xnc:workspace", actionChannel: "xnc:workspace-action", projectionReadOnly: true, actionAllowlist: ACTION_ALLOWLIST, pet_lifecycle: petLifecycleContract }, null, 2) + "\n", "utf8");
    return { manifest, token, profile, discovery };
  } finally {
    await rm(extraction, { recursive: true, force: true });
  }
}

function parseArgs(argv) {
  const result = {};
  for (let index = 0; index < argv.length; index += 2) {
    const key = argv[index]?.replace(/^--/, "");
    if (!key || argv[index + 1] === undefined) throw new Error(`Invalid argument near ${argv[index] || "end"}.`);
    result[key] = argv[index + 1];
  }
  return result;
}

const entryPath = process.argv[1] ? path.resolve(process.argv[1]) : "";
const modulePath = path.resolve(new URL(import.meta.url).pathname.replace(/^\/(.:)/, "$1"));
if (entryPath && entryPath === modulePath) {
  const args = parseArgs(process.argv.slice(2));
  const result = await buildOverlay({
    sourceAsar: args.sourceAsar,
    outputAsar: args.outputAsar,
    manifestPath: args.manifestPath,
    configPath: args.configPath,
    anchorsPath: args.anchorsPath,
    packageVersion: args.packageVersion,
    appVersion: args.appVersion,
    port: Number(args.port || 9764),
    token: args.token,
    workRoot: args.workRoot,
    persistAnchors: args.persistAnchors !== "false",
  });
  process.stdout.write(JSON.stringify(result.manifest, null, 2) + "\n");
}

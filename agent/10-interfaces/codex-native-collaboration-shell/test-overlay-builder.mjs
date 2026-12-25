import test from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { Parser } from "acorn";
import {
  ACTION_ALLOWLIST,
  discoverProfile,
  findProfile,
  isPetWindowCandidate,
  optimizationAssessmentContract,
  patchMain,
  patchPreload,
  patchRenderer,
  patchSidebar,
  petLifecycleContract,
  rememberProfile,
  rewriteNativePageTemplate,
} from "./overlay-builder.mjs";

const ROUTE_FIXTURE = `const X={jsx:()=>null,jsxs:()=>null};
const U="Route";
const vA=()=>null;
const _n=()=>null;
function App(){
  const [state]=(0,GI.useState)(null);
  return (0,X.jsxs)(U,{element:(0,X.jsx)(vA,{children:(0,X.jsx)(_n,{})}),children:[(0,X.jsxs)(U,{path:\`/skills\`,children:[]}),null,(0,X.jsxs)(U,{path:\`/plugins\`,children:[]})]});
}
`;

const SIDEBAR_FIXTURE = `function buildSidebar(){
  let he=[];
  const t=!0,de=!0;
  const MK={jsx:()=>null};
  const Z="intl";
  const a=()=>{};
  const s="/x";
  const Wt="icon",or="large-icon";
  const Nre="nre",Uie="uie";
  const Kpn="kpn";
  he.push({id:\`builtin:archive\`}),
  t&&de&&he.push({id:\`builtin:universe\`,label:(0,MK.jsx)(Z,{id:\`sidebarElectron.universeRouteNavLink\`,defaultMessage:\`Optimize\`}),icon:Nre,largeIcon:Uie,visibleByDefault:!0,onSelect:e=>{a(Kpn,{state:e})},isCurrentDestination:s===\`/codex/cloud/universe\`||s.startsWith(\`/codex/cloud/universe/\`),hasUnreadActivity:!1});
  return he;
}
function kjn(e,t){return t?e:e.filter(({id:e})=>e===\`builtin:orbit\`||e===\`builtin:space\`)}
`;

const PRELOAD_FIXTURE = `const e={};const L={};const h="sync";const F="theme";
module.exports={getInitialSidebarBootstrap:()=>(L===void 0&&(L=e.ipcRenderer.sendSync(h)),L),getSystemThemeVariant:F,subscribeToSystemThemeVariant:e=>e};
`;

const MAIN_FIXTURE = `const k={ipcMain:{handle:()=>{}}};
const v={cn:"x"};
const F=()=>!0;
k.ipcMain.handle(v.cn,async()=>{});
module.exports={isTrustedIpcEvent:F};
`;

async function withExtraction(files, callback) {
  const root = await mkdtemp(path.join(tmpdir(), "xnc-discovery-"));
  try {
    for (const [relative, content] of Object.entries(files)) {
      const full = path.join(root, ...relative.split("/"));
      await mkdir(path.dirname(full), { recursive: true });
      await writeFile(full, content, "utf8");
    }
    return await callback(root);
  } finally {
    await rm(root, { recursive: true, force: true });
  }
}

function standardFiles() {
  return {
    "webview/assets/app-runtime-test.js": ROUTE_FIXTURE,
    "webview/assets/app-primary-test.js": SIDEBAR_FIXTURE,
    ".vite/build/preload.js": PRELOAD_FIXTURE,
    ".vite/build/main-test.js": MAIN_FIXTURE,
  };
}

test("discoverProfile derives paths, aliases, anchors, and a stable store entry", async () => {
  const profile = await withExtraction(standardFiles(), (root) => discoverProfile(root, { packageVersion: "1.2.3.0", asarSha256: "a".repeat(64), appVersion: "1.2.3" }));
  assert.equal(profile.packageVersion, "1.2.3.0");
  assert.equal(profile.appVersion, "1.2.3");
  assert.match(profile.page.file, /app-runtime-test\.js$/);
  assert.equal(profile.page.jsxAlias, "X");
  assert.equal(profile.page.reactAlias, "GI");
  assert.match(profile.route.layoutNeedle, /children:\[$/);
  assert.equal(profile.route.routeAlias, "U");
  assert.match(profile.route.element, /path:`\/agent-collaboration`/);
  assert.match(profile.sidebar.file, /app-primary-test\.js$/);
  assert.equal(profile.sidebar.anchor, "t&&de&&he.push({id:`builtin:universe`");
  assert.equal(profile.sidebar.jsxAlias, "MK");
  assert.equal(profile.sidebar.intlAlias, "Z");
  assert.equal(profile.sidebar.navigateAlias, "a");
  assert.equal(profile.sidebar.pathnameAlias, "s");
  assert.equal(profile.sidebar.iconAlias, "Nre");
  assert.equal(profile.sidebar.largeIconAlias, "Uie");
  assert.equal(profile.sidebar.filterNeedle, "e===`builtin:space`");
  assert.match(profile.preload.file, /preload\.js$/);
  assert.equal(profile.preload.electronAlias, "e");
  assert.match(profile.preload.anchor, /getInitialSidebarBootstrap/);
  assert.match(profile.main.file, /main-test\.js$/);
  assert.equal(profile.main.electronAlias, "k");
  assert.equal(profile.main.trustedAlias, "F");

  const store = rememberProfile({ schema: "codex-native-collaboration-overlay-anchors-v1", profiles: [] }, profile);
  assert.equal(findProfile(store, "1.2.3.0", "a".repeat(64)).page.jsxAlias, "X");
  assert.equal(findProfile(store, "9.9.9.9", "a".repeat(64)), null);
  assert.equal(store.profiles.length, 1);
});

test("rewriteNativePageTemplate binds template hooks to the discovered aliases", async () => {
  const template = await readFile(new URL("./native-page-source.js", import.meta.url), "utf8");
  const profile = { page: { jsxAlias: "X", reactAlias: "GI", callbackShim: "xncUseCallback" } };
  const value = rewriteNativePageTemplate(template, profile);
  assert.doesNotMatch(value, /b1c\.|v7\./);
  assert.match(value, /const xncUseCallback=\(fn\)=>fn;/);
  assert.match(value, /GI\.useState/);
  assert.match(value, /X\.jsx/);
  assert.doesNotThrow(() => Parser.parse(value, { ecmaVersion: "latest", sourceType: "module" }));
});

test("patchRenderer inserts one route, appends one native page, and refuses unknown input", async () => {
  const profile = await withExtraction(standardFiles(), (root) => discoverProfile(root, { packageVersion: "1.2.3.0", asarSha256: "a".repeat(64), appVersion: "1.2.3" }));
  const template = await readFile(new URL("./native-page-source.js", import.meta.url), "utf8");
  const patched = patchRenderer(ROUTE_FIXTURE, template, profile, { port: 9764, token: "b".repeat(64) });
  assert.equal(patched.split("F_CODEX_NATIVE_COLLABORATION_ROUTE_V1").length - 1, 1);
  assert.equal(patched.split("path:`/agent-collaboration`").length - 1, 1);
  assert.ok(patched.indexOf("F_CODEX_NATIVE_COLLABORATION_ROUTE_V1") < patched.indexOf("(0,X.jsxs)(U,{element:"));
  assert.ok(patched.indexOf("globalThis.electronBridge") > 0);
  assert.doesNotThrow(() => Parser.parse(patched, { ecmaVersion: "latest", sourceType: "module" }));
  assert.throws(() => patchRenderer(patched, template, profile, { port: 9764, token: "b".repeat(64) }), /already patched/);
  assert.throws(() => patchRenderer("function App(){return null}", template, profile, { port: 9764, token: "b".repeat(64) }), /Route anchor mismatch/);
});

test("patchSidebar adds one destination and extends the visibility filter", async () => {
  const profile = await withExtraction(standardFiles(), (root) => discoverProfile(root, { packageVersion: "1.2.3.0", asarSha256: "a".repeat(64), appVersion: "1.2.3" }));
  const patched = patchSidebar(SIDEBAR_FIXTURE, profile);
  assert.equal(patched.split("F_CODEX_NATIVE_COLLABORATION_SIDEBAR_V1").length - 1, 1);
  assert.equal(patched.split("F_CODEX_NATIVE_COLLABORATION_SIDEBAR_FILTER_V1").length - 1, 1);
  assert.match(patched, /builtin:agent-collaboration/);
  assert.match(patched, /brand|智能体协作工作台/);
  assert.match(patched, /e===`builtin:space`\|\|e===`builtin:agent-collaboration`/);
  assert.throws(() => patchSidebar("const x=1", profile), /Sidebar anchor mismatch/);
});

test("patchPreload exposes the eight workspace bridge methods", async () => {
  const profile = await withExtraction(standardFiles(), (root) => discoverProfile(root, { packageVersion: "1.2.3.0", asarSha256: "a".repeat(64), appVersion: "1.2.3" }));
  const patched = patchPreload(PRELOAD_FIXTURE, profile);
  for (const name of ["getAgentCollaborationWorkspace", "runAgentCollaborationAction", "fitAgentCollaborationWindow", "getAgentCollaborationWorkArea", "getAgentCollaborationExtras", "readAgentCollaborationVaultFile", "readAgentCollaborationVaultAsset", "listAgentCollaborationVaultFiles"]) {
    assert.equal(patched.split(name).length - 1, 1, name);
  }
  assert.match(patched, /xnc:workspace-action/);
  assert.doesNotThrow(() => Parser.parse(patched, { ecmaVersion: "latest", sourceType: "script" }));
  assert.throws(() => patchPreload("const x=1", profile), /Preload anchor mismatch/);
});

test("patchMain appends the bridge, allowlist, window fit, and pet lifecycle", async () => {
  const profile = await withExtraction(standardFiles(), (root) => discoverProfile(root, { packageVersion: "1.2.3.0", asarSha256: "a".repeat(64), appVersion: "1.2.3" }));
  const patched = patchMain(MAIN_FIXTURE, profile);
  assert.equal(patched.split("F_CODEX_NATIVE_COLLABORATION_MAIN_BRIDGE_V1").length - 1, 1);
  assert.equal(patched.split("F_CODEX_NATIVE_COLLABORATION_PET_LIFECYCLE_V1").length - 1, 1);
  assert.match(patched, /k\.ipcMain\.handle\('xnc:workspace'/);
  assert.match(patched, /k\.ipcMain\.handle\('xnc:workspace-action'/);
  assert.match(patched, /__XNC_TRUSTED__\(e\)/);
  assert.match(patched, /DecisionRequestNew/);
  assert.match(patched, /F_CODEX_NATIVE_COLLABORATION_WINDOW_FIT_V2/);
  assert.doesNotThrow(() => Parser.parse(patched, { ecmaVersion: "latest", sourceType: "script" }));
  assert.throws(() => patchMain(patched, profile), /already patched/);
});

test("platform contracts referenced by the native page stay compatible", async () => {
  const read = async (p) => JSON.parse(await readFile(p, "utf8"));
  const templateSource = await readFile(new URL("./native-page-source.js", import.meta.url), "utf8");
  const taskSummaryContract = await read("../../../config/agent-task-summary-contract.json");
  const optimizationContract = await read("../../../config/agent-optimization-assessment-contract.json");
  const workItemPlanningContract = await read("../../../config/agent-work-item-planning-contract.json");
  assert.equal(taskSummaryContract.schema_version, 2);
  assert.deepEqual(taskSummaryContract.round_fields, ["current", "total", "display", "known"]);
  assert.equal(optimizationContract.schema_version, 3);
  assert.deepEqual(optimizationContract.stages.map((stage) => stage.id), ["short", "medium", "long"]);
  assert.equal(workItemPlanningContract.schema_version, 3);
  assert.deepEqual(workItemPlanningContract.workflow_fields, ["pattern", "current_stage", "stages", "recovery", "graph"]);
  assert.deepEqual(workItemPlanningContract.graph_fields, ["version", "nodes", "ports", "edges", "groups", "derivation", "current_node", "layout", "provenance"]);
  assert.deepEqual(Object.keys(workItemPlanningContract.graph_semantics), ["node_kinds", "rerun_policies", "port_rules", "edge_rules", "current_node_rule", "graph_version_rule"]);
  assert.deepEqual(optimizationAssessmentContract, { path: "config/agent-optimization-assessment-contract.json", version: optimizationContract.schema_version });
  assert.match(templateSource, /summaryOf=item=>/);
  assert.match(templateSource, /task-planning-panel/);
  assert.match(templateSource, /new-task-title/);
  assert.match(templateSource, /readAgentCollaborationVaultAsset/);
  assert.match(templateSource, /task-discussion-panel/);
  assert.match(templateSource, /data-summary-round/);
  assert.match(templateSource, /data-task-focus/);
});

test("action allowlist keeps nineteen bounded actions", () => {
  assert.equal(ACTION_ALLOWLIST.length, 19);
  assert.deepEqual(ACTION_ALLOWLIST.slice(-3), ["AnswerDecision", "SetWorkItemPlan", "DecisionRequestNew"]);
});

test("pet lifecycle selector only accepts a visible small Codex window", () => {
  assert.equal(isPetWindowCandidate({ title: "Codex", visible: true, width: 408, height: 400 }), true);
  assert.equal(isPetWindowCandidate({ title: "ChatGPT", visible: true, width: 408, height: 400 }), false);
  assert.equal(isPetWindowCandidate({ title: "Codex", visible: true, width: 1200, height: 800 }), false);
  assert.equal(isPetWindowCandidate({ title: "Codex", visible: false, width: 408, height: 400 }), false);
  assert.equal(petLifecycleContract.scope, "same-electron-host");
  assert.equal(petLifecycleContract.processTermination, false);
  assert.equal(petLifecycleContract.resourceDeletion, false);
});

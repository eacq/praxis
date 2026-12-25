// Intercept every request. No browser, endpoints, user profile or network needed.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createHash } from "node:crypto";
import { spawnSync } from "node:child_process";
import assert from "node:assert/strict";

const root = fileURLToPath(new URL("../../", import.meta.url));
const scratch = process.cwd();
if (path.dirname(scratch) !== path.join(root, ".runtime", "tmp") || !path.basename(scratch).startsWith("unit-")) throw Error("Isolated cwd required");
const digest = file => createHash("sha256").update(fs.readFileSync(file)).digest("hex");
const blocked = () => { throw new Error("Unexpected network call"); };
globalThis.fetch = blocked;
const rows = [];
async function check(target, label, summary, test) {
  const file = path.resolve(root, target);
  const sha256 = digest(file);
  const checks = [];
  const row = {target, sha256, case: label, scope: "adapter", summary, checks};
  const start = performance.now();
  const tmp = path.join(scratch, label);
  fs.mkdirSync(tmp);
  process.chdir(tmp);
  try {
    await test(pathToFileURL(file).href, (pass, description) => {
      assert.ok(pass, description);
      checks.push(description);
    });
    assert.equal(digest(file), sha256);
    assert.ok(checks.length >= 2);
    row.status = "passed";
  } catch (e) {
    row.status = "failed";
    row.trace = String(e.stack).slice(0, 900);
  } finally {
    process.chdir(scratch);
    globalThis.fetch = blocked;
    row.elapsed = (performance.now() - start) / 1000;
    row.outputs = fs.readdirSync(tmp);
    rows.push(row);
  }
}

// The two CLI-only entries run in a clean process with local responses.
// No script passed through the simulated transport is evaluated.
function invoke(file, mode, ...args) {
  const script = [
    "const mode = process.argv.shift();",
    "globalThis.fetch = async (input, options={}) => {",
    " const url = new URL(input);",
    " if (url.pathname === '/targets') return Response.json([]);",
    " if (url.pathname === '/new') return Response.json(mode === 'missing' ? {} : {targetId:'local'});",
    " if (url.pathname === '/info') return Response.json({title:'demo',ready:'complete'});",
    " if (url.pathname !== '/eval') throw Error('unexpected request');",
    " const body = String(options.body);",
    " if (body.includes('delete window')) return Response.json({value:true});",
    " const data = Buffer.from('%PDF-1.7\\nfixture\\n%%EOF');",
    " if (body==='location.href') return Response.json({value:'https://example.invalid/demo.pdf'});",
    " const meta = {ok:true,size:data.length,head:[...data.subarray(0,8)]};",
    " if (body.includes('async()=>')) return Response.json({value:JSON.stringify(meta)});",
    " if (body.includes('async ()')) return Response.json({value:{ok:true,size:data.length,head:[...data.subarray(0,8)]}});",
    " const part = body.match(/slice\\((\\d+),\\s*(\\d+)\\)/);",
    " if (!part) throw Error('Unexpected test transport');",
    " const chunk = mode==='mismatch' ? Buffer.alloc(+part[2]-+part[1]) : mode==='short' ? data.subarray(0,2) : data.subarray(+part[1],+part[2]);",
    " return Response.json({value:chunk.toString('base64')});",
    "};",
    "await import(process.argv[1]);"
  ].join("\n");
  const result = spawnSync(process.execPath, ["--input-type=module", "-e",
    "process.argv.shift();\n" + script, mode, "node", file, ...args],
    {encoding:"utf8", timeout:6000, env:{SystemRoot:process.env.SystemRoot, HOME:process.cwd(), USERPROFILE:process.cwd()}});
  if (result.error) throw result.error;
  return result;
}

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/batch_download.mjs", "batch", "批量输入去重并拒绝超额与冲突参数", async (file, ok) => {
  const m = await import(file);
  const parse = (...params) => m.parseArgs(["node", "test", ...params]);
  const args = parse("--dois", "10.1010/A,10.1010/a");
  ok(args.dois.length === 1 && args.count === 1, "Normalized DOI count");
  for (const params of [["--topic","x","--count","21"],["--topic","x","--dois","10.1111/a"],["--dois","bad"]]) {
    assert.throws(() => parse(...params));
  }
  ok(true, "Invalid requests rejected before launch");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/browser_pdf_downloader.mjs", "document", "模拟完整与截短数据块，保护先前 PDF 并拒绝非法步长", async (file, ok) => {
  const args = ["--target", "local", "--out", "copy.pdf", "--chunk-size", "7"];
  const success = invoke(file, "valid", ...args);
  ok(success.status === 0 && JSON.parse(success.stdout).pdf, "Multi-chunk transfer");
  const original = fs.readFileSync("copy.pdf");
  ok(original.toString() === "%PDF-1.7\nfixture\n%%EOF", "Exact assembled bytes");
  const short = invoke(file, "short", ...args);
  ok(short.status !== 0 && fs.readFileSync("copy.pdf").equals(original), "No overwrite after short chunk");
  for (const size of ["0", "-1", "NaN", "1.5"]) {
    ok(invoke(file, "valid", ...args.slice(0, -1), size).status !== 0, "Invalid size rejected: " + size);
  }
  ok(invoke(file, "mismatch", ...args).status !== 0, "Refuse mismatched signature");
  ok(fs.readdirSync(".").length === 1 && fs.readFileSync("copy.pdf").equals(original), "No temporary residue");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/cdp_open_url.mjs", "entry", "目标页必须有有效标识，缺参提前退出", async (file, ok) => {
  const args = ["--url", "https://example.invalid/a#fragment"];
  const good = invoke(file, "valid", ...args);
  ok(good.status === 0 && JSON.parse(good.stdout).targetId === "local", "Read simulated target ID");
  ok(invoke(file, "valid").status !== 0, "Input required");
  ok(invoke(file, "missing", ...args).status !== 0, "Missing target rejected");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/cdp-utils.mjs", "transport", "嵌套地址保留原文，错误响应不会作为成功传递", async (file, ok) => {
  const m = await import(file);
  const raw = "https://example.invalid/x?a=1&b=2#target";
  const local = "http://localhost.invalid/";
  globalThis.fetch = async (u, options) => Response.json({url:String(u), value:options.body});
  const response = await m.proxyPostUrl(local, "/new", raw, {target:"a b"});
  ok(response.value === raw && new URL(response.url).searchParams.get("target") === "a b", "Nested URL");
  globalThis.fetch = async () => new Response("bad", {status:503});
  await assert.rejects(m.httpJson(local), /503/);
  ok(true, "HTTP error propagated");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/cnki.mjs", "names", "中文题名只能生成单个文件名，避免目录分隔符", async (file, ok) => {
  const m = await import(file);
  ok(m.isCnkiUrl("https://kns.cnki.net/a") && !m.isCnkiUrl("https://example.invalid/kns.cnki.net"), "Host match");
  const name = m.safeCnkiFileName("试验\\第1组/记录");
  ok(!/[\\/]/.test(name) && name.endsWith(".pdf"), "One filename");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/open-access.mjs", "open", "按标题精确匹配并限制输出为单文件", async (file, ok) => {
  const m = await import(file);
  ok(m.exactTitleMatch("  Sample\n title", "sample title") && !m.exactTitleMatch("Title 1","Title 2"), "Titles");
  const name = m.filenameForPdfUrl("https://example.invalid/src.pdf", "Demo\\Sub/part");
  ok(!/[\\/]/.test(name) && name.endsWith(".pdf"), "Single filename");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/school-config.mjs", "school", "临时院校配置区分未配置、有效和异常三种状态", async (file, ok) => {
  const m = await import(file);
  const env = {LIT_DL_CONFIG_DIR:process.cwd()};
  ok(m.loadSchoolConfig(env) === null, "No implicit config");
  const f = m.configPathFromEnv(env);
  fs.writeFileSync(f, JSON.stringify({version:1,auth:{sso_domain:"example.invalid"},school:{name:"A"},libraries:["x"]}));
  ok(m.loadSchoolConfig(env).school.name === "A", "Load profile");
  fs.writeFileSync(f, "{}");
  assert.throws(() => m.loadSchoolConfig(env));
  ok(true, "Malformed profile rejected");
});

await check("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/status-codes.mjs", "states", "人工验证状态不能计入下载成功", async (file, ok) => {
  const m = await import(file);
  ok(m.isSuccess(m.STATUS.DOWNLOADED) && !m.isUserHandoff(m.STATUS.DOWNLOADED), "Completed transfer");
  ok(m.isUserHandoff(m.STATUS.CARSI_WAITING_USER) && !m.isSuccess(m.STATUS.CARSI_WAITING_USER), "Needs human");
  ok(!m.isSuccess("unknown"), "Unknown excluded");
});

await check("skills/codex-error-feedback/subskills/imported-codex-home/systematic-debugging/upstream/condition-based-waiting-example.ts", "events", "等待按事件、数量和条件匹配，缺失事件按时拒绝", async (file, ok) => {
  const m = await import(file);
  const events = [{type:"begin"},{type:"tick", id:1},{type:"tick", id:2}];
  const manager = {getEvents: id => id === "id" ? events : []};
  ok((await m.waitForEvent(manager,"id","tick",100)).id === 1, "First match");
  ok((await m.waitForEventCount(manager,"id","tick",2,100)).length === 2, "Matching count");
  ok((await m.waitForEventMatch(manager,"id",e => e.id === 2,"second",100)).id === 2, "Predicate");
  await assert.rejects(() => m.waitForEventCount(manager,"id","tick",3,1), /got 2/);
  ok(true, "Missing event times out");
});

console.log(JSON.stringify({suite:"browser",validator:digest(fileURLToPath(import.meta.url)),node:process.version,rows}));
if (rows.some(row => row.status !== "passed")) process.exitCode = 1;

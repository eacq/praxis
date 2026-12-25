#!/usr/bin/env node
// Batch literature downloader for the SJTU CARSI / Web of Science route.
//
// Runs the whole chain inside Node + the web-access CDP proxy, so large data
// (search DOMs, PDF bytes) never enters the agent's context. Only compact
// per-paper status is printed. This is the token-efficient fast path.
//
// Usage:
//   node batch_download.mjs --topic "<query>" --count 10 --out <dir> [--si]
//   node batch_download.mjs --dois 10.x/a,10.y/b --out <dir> [--si]
//   node batch_download.mjs --title "<exact title>" --out <dir> [--open-access]
//   node batch_download.mjs --pdf-url "https://..." --title "<title>" --out <dir>
//   node batch_download.mjs --title "<中文题名>" --out <dir> [--cnki-url <entry>] [--cnki-format pdf|any]
//   options: [--proxy http://127.0.0.1:3456] [--debug] [--legacy-status]
//
// Boundaries: uses only the user's already-authenticated browser session.
// Stops at jAccount / CARSI / CAPTCHA pages (reported as *_waiting_user), never
// handles credentials. Main PDF only by default; --si also fetches supplements.

import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";
import {
  DEFAULT_PROXY,
  healthCheck,
  evalJs,
  newTab,
  navigate,
  closeTab,
  click,
  scroll,
  waitForComplete,
  proxyGet,
} from "./lib/cdp-utils.mjs";
import { classifyWall, STATUS, isSuccess, isUserHandoff } from "./lib/status-codes.mjs";
import { fetchToFile, fetchAnyToFile } from "./lib/pdf-utils.mjs";
import {
  DEFAULT_DISCOVERY_URL,
  discoveryUrlFromConfig,
  loadSchoolConfig,
} from "./lib/school-config.mjs";
import { filenameForPdfUrl, findArxivByTitle } from "./lib/open-access.mjs";
import {
  DEFAULT_CNKI_URL,
  downloadCnkiTitle,
  looksChinese,
} from "./lib/cnki.mjs";

// Core Collection only: journal articles that carry DOIs (avoids Derwent/patent records).
const WOS = DEFAULT_DISCOVERY_URL;

export function parseArgs(argv) {
  const a = { count: 10, out: ".", si: false, proxy: DEFAULT_PROXY, debug: false, legacyStatus: false };
  for (let i = 2; i < argv.length; i++) {
    const k = argv[i];
    if (!["--si", "--open-access", "--debug", "--legacy-status"].includes(k)
        && (!argv[i + 1]?.trim() || argv[i + 1].startsWith("--"))) {
      throw new Error("Missing option value");
    }
    if (k === "--topic") a.topic = argv[++i];
    else if (k === "--title") a.title = argv[++i];
    else if (k === "--pdf-url") a.pdfUrl = argv[++i];
    else if (k === "--open-access") a.openAccess = true;
    else if (k === "--cnki-url") a.cnkiUrl = argv[++i];
    else if (k === "--cnki-format") a.cnkiFormat = argv[++i];
    else if (k === "--dois") a.dois = argv[++i].split(",").map((s) => s.trim()).filter(Boolean);
    else if (k === "--count") a.count = Number(argv[++i]);
    else if (k === "--out") a.out = argv[++i];
    else if (k === "--si") a.si = true;
    else if (k === "--proxy") a.proxy = argv[++i].replace(/\/$/, "");
    else if (k === "--debug") a.debug = true;
    else if (k === "--legacy-status") a.legacyStatus = true;
    else throw new Error("Unknown option");
  }
  const modes = [a.topic, a.title, a.pdfUrl, a.dois?.length].filter(Boolean).length;
  if (modes !== 1 && !(modes === 2 && a.title && (a.topic || a.pdfUrl))) {
    throw new Error("Select one input. A title can accompany a topic or public PDF URL.");
  }
  if (a.dois) {
    a.dois = [...new Set(a.dois.map(doi => doi.toLowerCase()))];
    if (!a.dois.length || a.dois.some(doi => !/^10\.\d{4,9}\/[^\s?#]+$/i.test(doi))) {
      throw new Error("Expected a comma-separated DOI list");
    }
    if (!argv.includes("--count")) a.count = a.dois.length;
  }
  if (!Number.isInteger(a.count) || a.count < 1 || a.count > 20) {
    throw new Error("Use a bounded batch of 1 to 20 papers");
  }
  if (a.title && !a.topic && !a.pdfUrl && !a.openAccess && !looksChinese(a.title)) {
    throw new Error("For an exact English title, specify --open-access or supply a DOI");
  }
  if (a.openAccess && (!a.title || a.topic || a.pdfUrl)) throw new Error("Use --open-access with a single title");
  if (a.si && !a.dois && !a.topic) throw new Error("For supplements use a DOI or inspect the landing page");
  if ((a.cnkiUrl || a.cnkiFormat) && (!looksChinese(a.title) || a.topic || a.pdfUrl || a.openAccess)) {
    throw new Error("CNKI options require a Chinese title");
  }
  const endpoint = new URL(a.proxy);
  if (!["http:", "https:"].includes(endpoint.protocol) || endpoint.username || endpoint.password
      || !["localhost", "127.0.0.1", "[::1]"].includes(endpoint.hostname)
      || endpoint.search || endpoint.hash || endpoint.pathname !== "/") {
    throw new Error("Use the authorized local browser connection");
  }
  for (const link of [a.pdfUrl, a.cnkiUrl].filter(Boolean)) {
    const entry = new URL(link);
    if (!["https:", "http:"].includes(entry.protocol) || entry.username || entry.password || entry.hash
        || [...entry.searchParams.keys()].some(k => /token|ticket|signature|session|password|^code$|^key$/i.test(k))) {
      throw new Error("Use a public resource link");
    }
  }
  if (a.cnkiFormat && !["pdf", "any"].includes(a.cnkiFormat)) {
    throw new Error("--cnki-format must be pdf or any");
  }
  return a;
}

function cnkiUrlFromConfig(config, argUrl) {
  return (
    argUrl ||
    config?.discovery?.cnki_url ||
    config?.discovery?.cnki ||
    DEFAULT_CNKI_URL
  );
}

export function shouldPause(status) {
  return isUserHandoff(status) || [
    STATUS.LIBRARY_NO_PERMISSION, STATUS.PUBLISHER_BLOCKED_WAITING_USER, STATUS.DO_NOT_AUTO_RETRY,
  ].includes(status);
}

async function checkDiscoveryPage(proxy, target, info) {
  const wall = classifyWall(info?.url, info?.title);
  if (wall) return wall;
  const needsUser = await evalJs(proxy, target,
    `Boolean(document.querySelector("#onetrust-accept-btn-handler, #radio-shibboleth, input[type=password]"))`);
  if (needsUser || /AUTH_PREFERENCE_ERROR|身份验证首选项|Authentication Preference/i.test(info?.title || "")) {
    return { status: STATUS.PUBLISHER_VERIFICATION_WAITING_USER, reason: "User consent or authentication required" };
  }
  return null;
}

// Only the temporary tab created by this run may be navigated or closed.
async function wosRecordUrls(proxy, target, topic, count, debug) {
  const wall = await checkDiscoveryPage(proxy, target, await waitForComplete(proxy, target));
  if (wall) return { wall };
  await evalJs(
    proxy,
    target,
    `(()=>{const i=document.querySelector('#search-option-0');if(!i)return 0;const s=Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype,'value').set;s.call(i,${JSON.stringify(topic)});i.dispatchEvent(new Event('input',{bubbles:true}));return 1;})()`
  );
  await click(proxy, target, 'button[data-ta="run-search"]');
  // WoS renders records in shadow DOM + a virtualized list, so we walk shadow roots
  // and scroll to load more rows until we have enough record links.
  const collect = `(()=>{const out=new Set();(function w(r){r.querySelectorAll('*').forEach(e=>{if(e.shadowRoot)w(e.shadowRoot);if(e.tagName==='A'&&/\\/full-record\\//.test(e.href||''))out.add(e.href);});})(document);return JSON.stringify([...out]);})()`;
  let urls = [];
  for (let i = 0; i < 25; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    const inf = await proxyGet(proxy, "/info", { target }, 8000).catch(() => ({}));
    const blocked = classifyWall(inf.url, inf.title);
    if (blocked) return { wall: blocked };
    if (!/\/summary\//.test(inf.url || "")) continue;
    const found = JSON.parse((await evalJs(proxy, target, collect)) || "[]");
    if (found.length > urls.length) urls = found;
    if (urls.length >= count * 2) break;
    await scroll(proxy, target, "bottom");
  }
  if (debug && !urls.length) process.stderr.write("[wos] no records found\n");
  return { target, urls: urls.slice(0, count * 3) };
}

// --- From a WoS full-record page, get the article DOI ---
async function doiFromRecord(proxy, target, recordUrl) {
  await navigate(proxy, target, recordUrl);
  const info = await waitForComplete(proxy, target);
  const wall = classifyWall(info?.url, info?.title);
  if (wall) return wall;
  await new Promise((r) => setTimeout(r, 1200));
  const doi = await evalJs(
    proxy,
    target,
    `(()=>{let h='';(function w(r){r.querySelectorAll('*').forEach(e=>{if(e.shadowRoot)w(e.shadowRoot);if(!h&&e.tagName==='A'&&/doi\\.org\\/10\\./.test(e.href||''))h=e.href;});})(document);if(h)return (h.match(/10\\.\\d{4,9}\\/[^\\s"?]+/)||[])[0];const m=(document.body.innerText||'').match(/10\\.\\d{4,9}\\/[^\\s"]+/);return m?m[0]:'';})()`
  );
  return (doi || "").replace(/[.,;]+$/, "");
}

// --- Download main PDF (and optionally SI) for a DOI via the authenticated browser ---
async function downloadDoi(proxy, doi, outDir, wantSi, debug) {
  const tab = (await newTab(proxy, "https://doi.org/" + doi)).targetId;
  try {
    const info = await waitForComplete(proxy, tab);
    const wall = classifyWall(info.url || "", info.title || "");
    if (wall) return { doi, status: wall.status, url: info.url, reason: wall.reason };
    // poll: publisher landings often JS-redirect (e.g. linkinghub -> sciencedirect)
    // and inject citation_pdf_url late; re-read a few times before giving up.
    let meta = {};
    for (let i = 0; i < 4; i++) {
      await new Promise((r) => setTimeout(r, 1200));
      meta = JSON.parse(
        (await evalJs(
          proxy,
          tab,
          `(()=>{
        const m=document.querySelector('meta[name=citation_pdf_url]');
        const cand=[]; if(m&&m.content)cand.push(m.content);
        document.querySelectorAll('a').forEach(a=>{const h=a.href||'';if(/\\/pdf|pdfdirect|pdfft|\\.pdf(\\?|$)|\\/doi\\/epdf/i.test(h))cand.push(h);});
        return JSON.stringify({cand:[...new Set(cand)].slice(0,6),title:document.title||'',url:location.href,body:(document.body.innerText||'').slice(0,160)});
      })()`
        )) || "{}"
      );
      const w = classifyWall(meta.url || "", meta.title || "", meta.body || "");
      if (w) return { doi, status: w.status, url: meta.url, reason: w.reason };
      if (meta.cand && meta.cand.length) break;
    }
    // Publisher quirk: Wiley's citation_pdf_url/epdf opens a viewer, not raw bytes.
    // The pdfdirect?download=true endpoint returns the actual PDF in the same session.
    if (/wiley\.com/i.test(meta.url || "") || (meta.cand || []).some((c) => /wiley\.com/i.test(c))) {
      meta.cand = [
        `https://onlinelibrary.wiley.com/doi/pdfdirect/${doi}?download=true`,
        ...(meta.cand || []),
      ];
    }
    // Distinguish WoS-stage "no record" from publisher-stage "no PDF":
    // if we got here, WoS found the record (we have a doi.org redirect to a
    // publisher page), so "no PDF candidates" means no_authorized_pdf_found.
    if (!meta.cand || !meta.cand.length) {
      if (debug) process.stderr.write("[doi] no PDF candidates\n");
      return { doi, status: STATUS.NO_AUTHORIZED_PDF_FOUND, url: meta.url };
    }

    const safe = doi.replace(/[\/:*?"<>|]/g, "_");
    for (const pdfUrl of meta.cand) {
      const got = await fetchToFile(proxy, tab, pdfUrl, path.join(outDir, "PDFs", safe + ".pdf"));
      if (got.ok) {
        const res = {
          doi,
          status: STATUS.DOWNLOADED,
          file: got.file,
          bytes: got.bytes,
          via: meta.url,
        };
        if (wantSi) {
          const si = await downloadSi(proxy, tab, meta.url, doi, outDir);
          res.si = si;
          if (si && si.count > 0) res.status = STATUS.DOWNLOADED_WITH_SI;
        }
        return res;
      }
    }
    return { doi, status: STATUS.PDF_FETCH_FAILED, url: meta.url };
  } finally {
    await closeTab(proxy, tab);
  }
}

async function downloadPdfUrl(proxy, pdfUrl, outDir, title = "") {
  const tab = (await newTab(proxy, pdfUrl)).targetId;
  try {
    const info = await waitForComplete(proxy, tab);
    const wall = classifyWall(info?.url, info?.title);
    if (wall) return { title, status: wall.status, reason: wall.reason };
    const fileName = filenameForPdfUrl(pdfUrl, title);
    const got = await fetchToFile(proxy, tab, pdfUrl, path.join(outDir, "PDFs", fileName));
    if (got.ok) {
      return {
        title,
        status: STATUS.DOWNLOADED,
        file: got.file,
        bytes: got.bytes,
        via: pdfUrl,
      };
    }
    return { title, status: STATUS.PDF_FETCH_FAILED, url: pdfUrl, err: got.err };
  } finally {
    await closeTab(proxy, tab);
  }
}

async function downloadSi(proxy, tab, landingUrl, doi, outDir) {
  // Best-effort: scan landing page for supplement links, download each.
  await navigate(proxy, tab, landingUrl);
  await waitForComplete(proxy, tab);
  await new Promise((r) => setTimeout(r, 800));
  const links = JSON.parse(
    (await evalJs(
      proxy,
      tab,
      `JSON.stringify([...new Set(Array.from(document.querySelectorAll('a')).map(a=>a.href).filter(h=>/downloadSupplement|\\/suppl|supplementary|mmc\\d|_si_/i.test(h)))].slice(0,30))`
    )) || "[]"
  );
  const safe = doi.replace(/[\/:*?"<>|]/g, "_");
  let n = 0;
  for (const [index, u] of links.entries()) {
    const name = (new URL(u).pathname.split("/").pop() || "supplement")
      .replace(/[\/:*?"<>|]/g, "_")
      .slice(0, 80);
    const got = await fetchAnyToFile(
      proxy,
      tab,
      u,
      path.join(outDir, "SupportingInformation", safe + "__" + (index + 1) + "_" + name)
    );
    if (got.ok) n++;
  }
  return { count: n, found: links.length };
}

// Keep callbacks, browser text, private URLs, profiles and exception details out of receipts.
export function receipt(rows, started, requested = rows.length) {
  const results = rows.map(({ title, doi, status, file, bytes, source, format, si, arxiv }) =>
    ({ title, doi, status, file, bytes, source, format, si, arxiv }));
  const downloaded = results.filter(r => isSuccess(r.status) && r.file && r.bytes > 0).length;
  return { summary: { total: requested, processed: results.length, downloaded,
    pending: Math.max(0, requested - results.length), seconds: Number(((Date.now() - started) / 1000).toFixed(1)) }, results };
}

export async function main(argv = process.argv) {
  const args = parseArgs(argv);
  const needsLibrary = args.topic || (args.title && !args.openAccess && !args.pdfUrl);
  const schoolConfig = needsLibrary ? loadSchoolConfig() : null;
  const discoveryUrl = discoveryUrlFromConfig(schoolConfig);
  const cnkiUrl = cnkiUrlFromConfig(schoolConfig, args.cnkiUrl);
  const emit = (rows, requested) => console.log(JSON.stringify(receipt(rows, t0, requested)));

  // Fail fast with a friendly message if the CDP proxy isn't running.
  await healthCheck(args.proxy);
  fs.mkdirSync(args.out, { recursive: true });

  const results = [];
  const t0 = Date.now();

  if (args.pdfUrl) {
    const r = await downloadPdfUrl(args.proxy, args.pdfUrl, args.out, args.title || "").catch((e) => ({
      title: args.title || "",
      status: STATUS.FAILED_AFTER_RETRY,
      url: args.pdfUrl,
      err: String(e).slice(0, 120),
    }));
    results.push(r);
    emit(results);
    return;
  }

  if (args.title && args.openAccess && !args.topic) {
    const hit = await findArxivByTitle(args.title).catch((e) => ({ err: String(e).slice(0, 120) }));
    if (hit && hit.pdfUrl) {
      const r = await downloadPdfUrl(args.proxy, hit.pdfUrl, args.out, hit.title).catch((e) => ({
        title: args.title,
        status: STATUS.FAILED_AFTER_RETRY,
        err: String(e).slice(0, 120),
      }));
      results.push({ ...r, arxiv: hit.id });
    } else {
      results.push({ title: args.title, status: STATUS.NO_AUTHORIZED_PDF_FOUND, err: hit?.err || "no exact arXiv title match" });
    }
    emit(results);
    return;
  }

  if (args.title && looksChinese(args.title) && !args.topic) {
    const r = await downloadCnkiTitle(args.proxy, args.title, args.out, {
      cnkiUrl,
      format: args.cnkiFormat || "any",
      debug: false,
    }).catch((e) => ({
      title: args.title,
      status: STATUS.FAILED_AFTER_RETRY,
      err: String(e).slice(0, 120),
      source: "cnki",
    }));
    results.push(r);
    emit(results);
    return;
  }

  let dois = args.dois || [];

  if (!dois.length && args.topic) {
    const target = (await newTab(args.proxy, discoveryUrl)).targetId;
    try {
      const records = await wosRecordUrls(args.proxy, target, args.topic, args.count, args.debug);
      if (records.wall) return emit([records.wall], args.count);
      for (const u of records.urls) {
        if (dois.length >= args.count) break;
        const doi = await doiFromRecord(args.proxy, target, u);
        if (doi?.status) return emit([doi], args.count);
        if (doi && /^10\./.test(doi) && !dois.includes(doi)) dois.push(doi);
      }
    } finally {
      await closeTab(args.proxy, target);
    }
    if (!dois.length && args.title) {
      const hit = await findArxivByTitle(args.title).catch((e) => ({ err: String(e).slice(0, 120) }));
      if (hit && hit.pdfUrl) {
        const r = await downloadPdfUrl(args.proxy, hit.pdfUrl, args.out, hit.title).catch((e) => ({
          title: args.title,
          status: STATUS.FAILED_AFTER_RETRY,
          err: String(e).slice(0, 120),
        }));
        results.push({ ...r, arxiv: hit.id });
      } else {
        results.push({ title: args.title, status: STATUS.NO_AUTHORIZED_PDF_FOUND, err: hit?.err || "no exact arXiv title match" });
      }
    }
  }
  if (!dois.length) return emit([{ status: STATUS.NO_FULL_TEXT_LINK }]);
  dois = [...new Set(dois)].slice(0, args.count);

  for (const doi of dois) {
    const r = await downloadDoi(args.proxy, doi, args.out, args.si, args.debug).catch((e) => {
      // Distinguish parameter/logic errors (do_not_auto_retry) from
      // network/CDP errors (failed_after_retry).
      const msg = String(e).slice(0, 120);
      const isLogic = /unknown arg|mutually exclusive|required|not reachable/i.test(msg);
      return {
        doi,
        status: isLogic ? STATUS.DO_NOT_AUTO_RETRY : STATUS.FAILED_AFTER_RETRY,
        err: msg,
      };
    });
    const stop = shouldPause(r.status);
    if (args.legacyStatus) r.status = reverseMapStatus(r.status);
    results.push(r);
    if (stop) break;
  }
  emit(results, dois.length);
}

// Reverse mapping: canonical -> legacy (only for --legacy-status output).
// Best-effort; some canonical codes have no legacy equivalent and pass through.
function reverseMapStatus(s) {
  const m = {
    [STATUS.CARSI_WAITING_USER]: "needs_user_login",
    [STATUS.PUBLISHER_VERIFICATION_WAITING_USER]: "needs_user_verify",
    [STATUS.SCIENCEDIRECT_ROBOT_CHECK]: "needs_user_verify",
    [STATUS.PUBLISHER_BLOCKED_WAITING_USER]: "publisher_blocked",
    [STATUS.NO_FULL_TEXT_LINK]: "no_pdf_link",
    [STATUS.NO_AUTHORIZED_PDF_FOUND]: "no_pdf_link",
    [STATUS.FAILED_AFTER_RETRY]: "error",
    [STATUS.DO_NOT_AUTO_RETRY]: "error",
  };
  return m[s] || s;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((e) => {
    const unavailable = e.message?.startsWith("CDP proxy not reachable");
    console.error(JSON.stringify({ ok: false, error: unavailable
      ? "local_browser_unavailable" : "check_input_or_local_operation" }));
    process.exitCode = 1;
  });
}

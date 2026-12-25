#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import {
  DEFAULT_PROXY,
  healthCheck,
  evalJs,
  proxyPostUrl,
  waitForComplete,
  closeTab,
} from "./lib/cdp-utils.mjs";
import { fetchToBuffer, isPdfHead, streamToDisk } from "./lib/pdf-utils.mjs";

function usage() {
  console.log(`Usage:
  node browser_pdf_downloader.mjs --url <pdf-url> --out <file.pdf> [--proxy http://127.0.0.1:3456] [--close] [--allow-non-pdf]
  node browser_pdf_downloader.mjs --target <targetId> --out <file.pdf> [--proxy http://127.0.0.1:3456]

Downloads a PDF through an already-authenticated Chrome page controlled by the web-access CDP proxy.
It does not bypass logins, CAPTCHA, Cloudflare, paywalls, or publisher restrictions.`);
}

function parseArgs(argv) {
  const args = {
    proxy: DEFAULT_PROXY,
    close: false,
    allowNonPdf: false,
    chunkSize: 262144,
  };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--help" || a === "-h") {
      args.help = true;
    } else if (a === "--url") {
      args.url = argv[++i];
    } else if (a === "--target") {
      args.target = argv[++i];
    } else if (a === "--out") {
      args.out = argv[++i];
    } else if (a === "--proxy") {
      args.proxy = argv[++i].replace(/\/$/, "");
    } else if (a === "--close") {
      args.close = true;
    } else if (a === "--allow-non-pdf") {
      args.allowNonPdf = true;
    } else if (a === "--chunk-size") {
      args.chunkSize = Number(argv[++i]);
    } else {
      throw new Error(`Unknown argument: ${a}`);
    }
  }
  return args;
}

async function main() {
  const args = parseArgs(process.argv);
  if (args.help) {
    usage();
    return;
  }
  if (!args.out) throw new Error("--out is required");
  if (!args.url && !args.target) throw new Error("Provide --url or --target");

  if (!Number.isSafeInteger(args.chunkSize) || args.chunkSize < 1) {
    throw new Error("--chunk-size must be a positive integer");
  }
  // Fail fast with a friendly message if the CDP proxy isn't running.
  await healthCheck(args.proxy);

  let target = args.target;
  let openedByScript = false;

  try {
    if (!target) {
      const created = await proxyPostUrl(args.proxy, "/new", args.url, {}, 60000);
      target = created?.targetId;
      if (typeof target !== "string" || !target.trim()) throw new Error("No target ID returned");
      openedByScript = true;
      await waitForComplete(args.proxy, target);
    } else if (args.url) {
      await proxyPostUrl(args.proxy, "/navigate", args.url, { target }, 60000);
      await waitForComplete(args.proxy, target);
    }

    // Prefer the requested address even after a page redirect.
    const url = args.url || await evalJs(args.proxy, target, "location.href");
    if (typeof url !== "string" || !url) throw new Error("No document URL");
    const result = await saveDocument(args, target, url);
    console.log(JSON.stringify(result, null, 2));
  } finally {
    if (args.close && openedByScript) await closeTab(args.proxy, target);
  }
}

async function saveDocument(args, target, url) {
  const out = path.resolve(args.out);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  const stage = fs.mkdtempSync(path.join(path.dirname(out), ".pdf-"));
  const temp = path.join(stage, "transfer");
  try {
    const meta = await fetchToBuffer(args.proxy, target, url, {requirePdf: !args.allowNonPdf});
    if (!meta.ok) throw new Error("Document transfer failed: " + meta.err);
    await streamToDisk(args.proxy, target, meta.varName, meta.size, temp, args.chunkSize);
    const fd = fs.openSync(temp, "r");
    const head = Buffer.alloc(Math.min(8, meta.size));
    try {
      if (fs.fstatSync(fd).size !== meta.size || fs.readSync(fd, head) !== head.length ||
          !head.equals(Buffer.from(meta.head)) || (!args.allowNonPdf && !isPdfHead(head))) {
        throw new Error("Transfer does not match the declared document");
      }
    } finally {
      fs.closeSync(fd);
    }
    fs.renameSync(temp, out);
    return {out, bytes: meta.size, contentType: meta.contentType, sourceUrl: meta.url,
            signature: head.toString("ascii"), pdf: isPdfHead(head)};
  } finally {
    fs.rmSync(temp, {force: true});
    fs.rmdirSync(stage);
  }
}

main().catch((error) => {
  console.error(error.stack || String(error));
  process.exit(1);
});

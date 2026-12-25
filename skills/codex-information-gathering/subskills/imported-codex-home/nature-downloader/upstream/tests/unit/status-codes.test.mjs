// Unit tests for scripts/lib/status-codes.mjs and scripts/lib/pdf-utils.mjs
// Run: node --test tests/unit/status-codes.test.mjs

import { test, describe } from "node:test";
import assert from "node:assert/strict";
import {
  STATUS,
  classifyWall,
  mapLegacyStatus,
  isUserHandoff,
  isSuccess,
} from "../../scripts/lib/status-codes.mjs";
import { isPdfHead } from "../../scripts/lib/pdf-utils.mjs";

describe("classifyWall", () => {
  test("jAccount URL -> carsi_waiting_user", () => {
    const r = classifyWall("https://jaccount.sjtu.edu.cn/login?returl=x", "Login", "");
    assert.equal(r.status, STATUS.CARSI_WAITING_USER);
    assert.match(r.reason, /institutional/);
  });

  test("idp.sjtu URL -> carsi_waiting_user", () => {
    const r = classifyWall("https://idp.sjtu.edu.cn/idp/profile/SAML2/Redirect/SSO", "", "");
    assert.equal(r.status, STATUS.CARSI_WAITING_USER);
  });

  test("carsi.edu.cn URL -> carsi_waiting_user", () => {
    const r = classifyWall("https://ds.carsi.edu.cn/wayf", "", "");
    assert.equal(r.status, STATUS.CARSI_WAITING_USER);
  });

  test("shibboleth URL -> carsi_waiting_user", () => {
    const r = classifyWall("https://publisher.com/shibboleth", "", "");
    assert.equal(r.status, STATUS.CARSI_WAITING_USER);
  });

  test("ScienceDirect + 'Are you a robot?' -> sciencedirect_robot_check", () => {
    const r = classifyWall(
      "https://www.sciencedirect.com/science/article/pii/Sxxx",
      "Are you a robot?",
      "unusual traffic"
    );
    assert.equal(r.status, STATUS.SCIENCEDIRECT_ROBOT_CHECK);
  });

  test("non-ScienceDirect + 'Are you a robot?' -> publisher_verification_waiting_user", () => {
    const r = classifyWall(
      "https://www.springer.com/article/10.1007/x",
      "Are you a robot?",
      ""
    );
    assert.equal(r.status, STATUS.PUBLISHER_VERIFICATION_WAITING_USER);
  });

  test("Cloudflare challenge -> publisher_verification_waiting_user", () => {
    const r = classifyWall("https://onlinelibrary.wiley.com/doi/x", "", "cloudflare challenge");
    assert.equal(r.status, STATUS.PUBLISHER_VERIFICATION_WAITING_USER);
  });

  test("CAPTCHA -> publisher_verification_waiting_user", () => {
    const r = classifyWall("https://publisher.com/x", "Verify", "please complete captcha");
    assert.equal(r.status, STATUS.PUBLISHER_VERIFICATION_WAITING_USER);
  });

  test("Access Denied -> publisher_blocked_waiting_user", () => {
    const r = classifyWall("https://publisher.com/x", "Access Denied", "403 forbidden");
    assert.equal(r.status, STATUS.PUBLISHER_BLOCKED_WAITING_USER);
  });

  test("Forbidden -> publisher_blocked_waiting_user", () => {
    const r = classifyWall("https://publisher.com/x", "Forbidden", "");
    assert.equal(r.status, STATUS.PUBLISHER_BLOCKED_WAITING_USER);
  });

  test("normal publisher page -> null (no wall)", () => {
    const r = classifyWall(
      "https://www.nature.com/articles/s41586-021-03819-2",
      "Article title",
      "Abstract text..."
    );
    assert.equal(r, null);
  });

  test("publisher page with 'Log in' link -> null (not a wall)", () => {
    // Publisher pages legitimately contain "Log in" links and must not be
    // misclassified as needing the user.
    const r = classifyWall(
      "https://www.sciencedirect.com/science/article/pii/Sxxx",
      "Article",
      "Log in to access full text"
    );
    assert.equal(r, null);
  });

  test("empty inputs -> null", () => {
    const r = classifyWall("", "", "");
    assert.equal(r, null);
  });
});

describe("mapLegacyStatus", () => {
  test("needs_user_login -> carsi_waiting_user", () => {
    assert.equal(mapLegacyStatus("needs_user_login"), STATUS.CARSI_WAITING_USER);
  });

  test("needs_user_verify -> publisher_verification_waiting_user", () => {
    assert.equal(mapLegacyStatus("needs_user_verify"), STATUS.PUBLISHER_VERIFICATION_WAITING_USER);
  });

  test("publisher_blocked -> publisher_blocked_waiting_user", () => {
    assert.equal(mapLegacyStatus("publisher_blocked"), STATUS.PUBLISHER_BLOCKED_WAITING_USER);
  });

  test("no_pdf_link -> no_full_text_link", () => {
    assert.equal(mapLegacyStatus("no_pdf_link"), STATUS.NO_FULL_TEXT_LINK);
  });

  test("error -> failed_after_retry", () => {
    assert.equal(mapLegacyStatus("error"), STATUS.FAILED_AFTER_RETRY);
  });

  test("canonical status passes through unchanged", () => {
    assert.equal(mapLegacyStatus("downloaded"), "downloaded");
    assert.equal(mapLegacyStatus("carsi_waiting_user"), "carsi_waiting_user");
  });

  test("unknown status passes through unchanged", () => {
    assert.equal(mapLegacyStatus("some_new_status"), "some_new_status");
  });

  test("null/undefined pass through", () => {
    assert.equal(mapLegacyStatus(null), null);
    assert.equal(mapLegacyStatus(undefined), undefined);
  });
});

describe("isUserHandoff", () => {
  test("carsi_waiting_user is handoff", () => {
    assert.equal(isUserHandoff(STATUS.CARSI_WAITING_USER), true);
  });

  test("publisher_verification_waiting_user is handoff", () => {
    assert.equal(isUserHandoff(STATUS.PUBLISHER_VERIFICATION_WAITING_USER), true);
  });

  test("sciencedirect_robot_check is handoff", () => {
    assert.equal(isUserHandoff(STATUS.SCIENCEDIRECT_ROBOT_CHECK), true);
  });

  test("downloaded is NOT handoff", () => {
    assert.equal(isUserHandoff(STATUS.DOWNLOADED), false);
  });

  test("failed_after_retry is NOT handoff", () => {
    assert.equal(isUserHandoff(STATUS.FAILED_AFTER_RETRY), false);
  });
});

describe("isSuccess", () => {
  test("downloaded is success", () => {
    assert.equal(isSuccess(STATUS.DOWNLOADED), true);
  });

  test("downloaded_with_si is success", () => {
    assert.equal(isSuccess(STATUS.DOWNLOADED_WITH_SI), true);
  });

  test("open_access_downloaded is success", () => {
    assert.equal(isSuccess(STATUS.OPEN_ACCESS_DOWNLOADED), true);
  });

  test("full_text_html_available is success", () => {
    assert.equal(isSuccess(STATUS.FULL_TEXT_HTML_AVAILABLE), true);
  });

  test("carsi_waiting_user is NOT success", () => {
    assert.equal(isSuccess(STATUS.CARSI_WAITING_USER), false);
  });

  test("pdf_fetch_failed is NOT success", () => {
    assert.equal(isSuccess(STATUS.PDF_FETCH_FAILED), false);
  });

  test("library_no_permission is NOT success", () => {
    assert.equal(isSuccess(STATUS.LIBRARY_NO_PERMISSION), false);
  });
});

describe("isPdfHead", () => {
  test("%PDF- bytes -> true", () => {
    // %PDF-1.5
    const bytes = [0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x35];
    assert.equal(isPdfHead(bytes), true);
  });

  test("HTML head -> false", () => {
    // <!DOCTYPE html>
    const bytes = [0x3c, 0x21, 0x44, 0x4f, 0x43, 0x54, 0x59, 0x50];
    assert.equal(isPdfHead(bytes), false);
  });

  test("empty -> false", () => {
    assert.equal(isPdfHead([]), false);
  });

  test("null -> false", () => {
    assert.equal(isPdfHead(null), false);
  });

  test("too short -> false", () => {
    assert.equal(isPdfHead([0x25, 0x50]), false);
  });

  test("Buffer works too", () => {
    const buf = Buffer.from("%PDF-1.5");
    assert.equal(isPdfHead(buf), true);
  });
});

// Offline batch boundaries. No live browser, institution or credential data.
import fs from "node:fs";
import path from "node:path";
import { tmpdir } from "node:os";
import { parseArgs, shouldPause, main, receipt } from "../../scripts/batch_download.mjs";
import { fetchAnyToFile, streamToDisk } from "../../scripts/lib/pdf-utils.mjs";

describe("batch boundaries", () => {
  const parse = (...argv) => parseArgs(["node", "batch_download.mjs", ...argv]);

  test("direct PDF title is metadata, DOI lists deduplicate and stay bounded", () => {
    const task = parse("--pdf-url", "https://example.invalid/article.pdf", "--title", "Paper");
    assert.equal(task.si, false);
    assert.equal(task.title, "Paper");
    const papers = parse("--dois", "10.1234/A,10.1234/a,10.1234/b");
    assert.equal(papers.dois.length, 2);
    assert.equal(papers.count, 2);
    assert.equal(parse("--topic", "precise query", "--count", "3").count, 3);
  });

  test("bad or ambiguous inputs fail before contacting the browser", () => {
    for (const args of [[], ["--title", "English"], ["--dois"], ["--topic", "x", "--count", "0"],
      ["--topic", "x", "--count", "21"], ["--topic", "x", "--count", "2.5"],
      ["--topic", "x", "--pdf-url", "https://example.invalid/"],
      ["--dois", "bad"], ["--title", "test", "--open-access", "--si"],
      ["--pdf-url", "https://example.invalid/file?ticket=private"],
      ["--topic", "test", "--proxy", "http://remote.invalid/"]]) {
      assert.throws(() => parse(...args));
    }
  });

  test("handoff and denial pause the queue; reports omit page and profile fields", () => {
    for (const value of [STATUS.CARSI_WAITING_USER, STATUS.SCIENCEDIRECT_ROBOT_CHECK,
      STATUS.PUBLISHER_VERIFICATION_WAITING_USER, STATUS.PUBLISHER_BLOCKED_WAITING_USER,
      STATUS.LIBRARY_NO_PERMISSION, STATUS.DO_NOT_AUTO_RETRY]) assert.equal(shouldPause(value), true);
    assert.equal(shouldPause(STATUS.DOWNLOADED), false);
    const result = receipt([{ status: STATUS.FULL_TEXT_HTML_AVAILABLE, via: "private", url: "private",
      err: "private", reason: "private", notes: "private" }], Date.now(), 3);
    assert.equal(result.summary.downloaded, 0);
    assert.equal(result.summary.pending, 2);
    assert.equal(JSON.stringify(result).includes("private"), false);
  });

  test("login wall stops before next DOI without touching existing tabs", async t => {
    const folder = fs.mkdtempSync(path.join(tmpdir(), "lit-offline-"));
    t.after(() => fs.rmdirSync(folder));
    const operations = [];
    t.mock.method(globalThis, "fetch", async url => {
      const op = new URL(url).pathname;
      operations.push(op);
      const result = { "/targets": [{ targetId: "existing" }], "/new": { targetId: "owned" },
        "/info": { ready: "complete", url: "https://idp.sjtu.edu.cn/sso/?ticket=private" },
        "/close": { ok: true } };
      assert.ok(op in result);
      if (op === "/close") assert.equal(new URL(url).searchParams.get("target"), "owned");
      return Response.json(result[op]);
    });
    const log = t.mock.method(console, "log", () => {});
    await main(["node", "batch_download.mjs", "--dois", "10.1234/a,10.1234/b", "--out", folder]);
    assert.deepEqual(operations, ["/targets", "/new", "/info", "/close"]);
    const text = log.mock.calls[0].arguments[0];
    assert.ok(!text.includes("private"));
    const data = JSON.parse(text);
    assert.equal(data.results[0].status, STATUS.CARSI_WAITING_USER);
    assert.equal(data.summary.pending, 1);
    assert.equal(data.summary.downloaded, 0);
  });

  test("stream validates length, retains existing data, removes only its own partial file", async t => {
    const folder = fs.mkdtempSync(path.join(tmpdir(), "lit-stream-"));
    const file = path.join(folder, "article.pdf");
    t.after(() => {
      if (fs.existsSync(file)) fs.unlinkSync(file);
      fs.rmdirSync(folder);
    });
    t.mock.method(globalThis, "fetch", async () => Response.json({ value: Buffer.from("abc").toString("base64") }));
    const run = size => streamToDisk("http://127.0.0.1", "owned", "fixture", size, file);
    await assert.rejects(run(4), /Incomplete/);
    assert.equal(fs.existsSync(file), false);
    assert.equal((await run(3)).bytes, 3);
    await assert.rejects(run(3), { code: "EEXIST" });
    assert.equal(fs.readFileSync(file, "utf8"), "abc");
  });

  test("HTML cannot pass as a binary supplement", async t => {
    const folder = fs.mkdtempSync(path.join(tmpdir(), "lit-supplement-"));
    const file = path.join(folder, "supplement.zip");
    t.after(() => {
      if (fs.existsSync(file)) fs.unlinkSync(file);
      fs.rmdirSync(folder);
    });
    const meta = { ok: true, size: 50, contentType: "text/html", head: [60, 104, 116, 109, 108, 62] };
    t.mock.method(globalThis, "fetch", async () => Response.json({ value: JSON.stringify(meta) }));
    const got = await fetchAnyToFile("http://127.0.0.1", "owned", "https://example.invalid", file);
    assert.equal(got.ok, false);
    assert.equal(fs.existsSync(file), false);
  });
});

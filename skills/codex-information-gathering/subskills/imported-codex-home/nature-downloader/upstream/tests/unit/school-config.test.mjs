import { test, describe } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  configPathFromEnv,
  loadSchoolConfig,
  discoveryUrlFromConfig,
  DEFAULT_DISCOVERY_URL,
} from "../../scripts/lib/school-config.mjs";

describe("school config loader", () => {
  test("uses LIT_DL_CONFIG_DIR when present", t => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "lit-dl-"));
    t.after(() => fs.rmdirSync(dir));
    assert.equal(configPathFromEnv({ LIT_DL_CONFIG_DIR: dir }), path.join(dir, "school.json"));
  });

  test("returns null for missing config", t => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "lit-dl-"));
    t.after(() => fs.rmdirSync(dir));
    assert.equal(loadSchoolConfig({ LIT_DL_CONFIG_DIR: dir }), null);
  });

  test("malformed profiles cannot silently fall back to a different site", t => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "lit-dl-"));
    const env = { LIT_DL_CONFIG_DIR: dir };
    const file = configPathFromEnv(env);
    t.after(() => {
      if (fs.existsSync(file)) fs.unlinkSync(file);
      fs.rmdirSync(dir);
    });
    const profile = { version: 1, school: { name: "fixture" }, auth: { sso_domain: "example.invalid" },
      libraries: ["test"], discovery: { wos_url: "https://example.invalid/catalog" } };
    for (const raw of ["{broken", "[]", "null", "{}", JSON.stringify({ ...profile,
      discovery: { wos_url: "https://example.invalid/?ticket=private" } })]) {
      fs.writeFileSync(file, raw);
      assert.throws(() => loadSchoolConfig(env), /Invalid library profile/);
      assert.equal(fs.readFileSync(file, "utf8"), raw);
    }
    fs.writeFileSync(file, "\uFEFF" + JSON.stringify(profile));
    assert.deepEqual(loadSchoolConfig(env), profile);
  });

  test("returns configured discovery URL", () => {
    const config = {
      discovery: {
        web_of_science_url: "https://example.edu/wos",
      },
    };
    assert.equal(discoveryUrlFromConfig(config), "https://example.edu/wos");
  });

  test("falls back to default Web of Science URL", () => {
    assert.equal(discoveryUrlFromConfig(null), DEFAULT_DISCOVERY_URL);
    assert.equal(discoveryUrlFromConfig({}), DEFAULT_DISCOVERY_URL);
  });
});

import fs from "node:fs";
import os from "node:os";
import path from "node:path";

export const DEFAULT_DISCOVERY_URL = "https://webofscience.clarivate.cn/wos/woscc/basic-search";

export function configPathFromEnv(env = process.env) {
  const dir = env.LIT_DL_CONFIG_DIR || path.join(os.homedir(), ".config", "lit-dl");
  return path.join(dir, "school.json");
}

export function loadSchoolConfig(env = process.env) {
  const file = configPathFromEnv(env);
  let raw;
  try {
    raw = fs.readFileSync(file, "utf8");
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw new Error("Library profile cannot be read");
  }
  try {
    const config = JSON.parse(raw.replace(/^\uFEFF/, ""));
    const object = value => value && typeof value === "object" && !Array.isArray(value);
    if (!object(config) || config.version !== 1 || !object(config.auth) || !config.auth.sso_domain
        || !object(config.school) || !config.school.name || !Array.isArray(config.libraries)
        || !config.libraries.length || ("discovery" in config && !object(config.discovery))) {
      throw new Error();
    }
    for (const key of ["web_of_science_url", "wos_url", "url", "cnki_url", "cnki"]) {
      const link = config.discovery?.[key];
      if (!link) continue;
      const u = new URL(link);
      if (!["https:", "http:"].includes(u.protocol) || u.username || u.password || u.hash
          || [...u.searchParams.keys()].some(k => /ticket|token|session|password|signature|^code$|^key$/i.test(k))) {
        throw new Error();
      }
    }
    return config;
  } catch {
    throw new Error("Invalid library profile. Check the local configuration before continuing.");
  }
}

export function discoveryUrlFromConfig(config) {
  return (
    config?.discovery?.web_of_science_url ||
    config?.discovery?.wos_url ||
    config?.discovery?.url ||
    DEFAULT_DISCOVERY_URL
  );
}

export function schoolSummary(config) {
  if (!config) return "unconfigured";
  const school = config.school?.name || "unknown school";
  const auth = config.auth?.type || "unknown auth";
  return `${school} (${auth})`;
}

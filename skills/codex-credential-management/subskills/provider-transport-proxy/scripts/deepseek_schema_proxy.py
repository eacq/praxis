#!/usr/bin/env python3
"""Model-aware local schema-fix proxy for Codex + OpenAI-compatible providers.

Canonical Functional Unit: provider-transport-proxy
Owner: codex-credential-management

Purpose
-------
Recognize the *provider* and *model* of each inbound request, select the first
matching routing rule, apply that rule's patch set to the request (e.g. add a
root ``"type": "object"`` to function tool schemas that DeepSeek requires),
and forward to the rule's upstream. Different (provider, model) pairs can thus
receive different patches automatically.

Recognition
-----------
1. Model is read from the JSON request body.
2. Provider is inferred from (a) an explicit per-model mapping in the local
   model catalogs, then (b) known provider hints in the model name, then
   (c) the first rule that declares a matching ``provider``.
3. The first rule matching provider + model pattern wins; a rule without
   provider/match fields is the fallback.

Patches
-------
Each rule carries ``patches: ["root-type-object", ...]``. Unknown patch names
are ignored with a warning. ``rewrite_schema: true`` in a legacy rule is
translated to ``patches: ["root-type-object"]``.

Safety
------
The API key is read at runtime from the local config.toml
(``experimental_bearer_token``) and is never logged or stored in this
repository. The listener binds to 127.0.0.1 only.

Usage
-----
    python deepseek_schema_proxy.py [--host 127.0.0.1] [--port 17888]
        [--routing routing.json] [--config ~/.codex/config.toml]
        [--upstream https://api.deepseek.com] [--log proxy.log]

Point Codex ``base_url`` at ``http://127.0.0.1:17888/v1`` and verify with
``GET http://127.0.0.1:17888/health``.
"""
import argparse
import fnmatch
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 17888
DEFAULT_RULES = {
    "rules": [
        {
            "provider": "deepseek",
            "match": "deepseek-*",
            "upstream": "https://api.deepseek.com",
            "patches": ["root-type-object"],
            "note": "DeepSeek family: add root type:object to tool schemas",
        },
        {
            "match": "*",
            "upstream": None,
            "patches": [],
            "note": "Fallback: passthrough without rewrite; upstream from --upstream or rule",
        },
    ]
}

# Provider hints: substrings found in a model slug/name map to a provider id.
PROVIDER_HINTS = [
    ("deepseek", ["deepseek"]),
    ("openai", ["openai", "gpt", "o1", "o3", "o4", "chatgpt"]),
    ("anthropic", ["anthropic", "claude"]),
    ("moonshot", ["moonshot", "kimi"]),
    ("zhipu", ["zhipu", "glm"]),
    ("qwen", ["qwen", "tongyi", "alibaba"]),
    ("google", ["gemini", "google"]),
    ("mistral", ["mistral"]),
    ("xai", ["xai", "grok"]),
    ("doubao", ["doubao", "ark", "volcengine"]),
    ("baidu", ["baidu", "ernie", "wenxin"]),
    ("tencent", ["tencent", "hunyuan"]),
    ("meta", ["meta", "llama"]),
]

RULES = []
KNOWN_MODELS = {}          # model slug -> provider id (when catalog provides it)
DEFAULT_UPSTREAM = None
API_KEY = None
LOG_PATH = None
LAST_REQUEST = {"model": None, "provider": None, "at": None, "recent": {}}


def log(msg):
    line = time.strftime("%Y-%m-%d %H:%M:%S") + " " + msg
    print(line, flush=True)
    if LOG_PATH:
        try:
            with open(LOG_PATH, "a", encoding="utf-8") as f:
                f.write(line + "\n")
        except Exception:
            pass


def load_key(config_path):
    try:
        with open(config_path, "r", encoding="utf-8", errors="ignore") as f:
            txt = f.read()
    except Exception as e:
        sys.exit("cannot read %s: %s" % (config_path, e))
    m = re.search(r'experimental_bearer_token\s*=\s*"([^"]+)"', txt)
    if not m:
        sys.exit("experimental_bearer_token not found in " + config_path)
    return m.group(1)


def normalize_rule(rule):
    r = dict(rule)
    r.setdefault("provider", None)
    r.setdefault("match", None)
    r.setdefault("upstream", None)
    if "patches" not in r:
        r["patches"] = ["root-type-object"] if r.get("rewrite_schema", False) else []
    r["patches"] = [str(p) for p in r.get("patches", []) if str(p)]
    return r


def load_rules(routing_path):
    global RULES
    data = None
    if os.path.exists(routing_path):
        try:
            with open(routing_path, "r", encoding="utf-8") as f:
                data = json.load(f)
        except Exception as e:
            log("routing read failed (%s); using defaults" % e)
    if not data or not data.get("rules"):
        data = DEFAULT_RULES
        try:
            with open(routing_path, "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False, indent=2)
        except Exception as e:
            log("cannot write default routing: %s" % e)
    RULES = [normalize_rule(r) for r in data.get("rules", [])]
    for r in RULES:
        if not r["upstream"] and not r.get("match") and not r.get("provider"):
            r["upstream"] = DEFAULT_UPSTREAM
    log("rules loaded from %s (%d rules)" % (routing_path, len(RULES)))


def load_known_models(catalog_paths):
    global KNOWN_MODELS
    for path in catalog_paths:
        if not path or not os.path.exists(path):
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="ignore") as f:
                data = json.load(f)
        except Exception as e:
            log("catalog %s ignored: %s" % (path, e))
            continue
        models = data.get("models", []) if isinstance(data, dict) else data
        if not isinstance(models, list):
            continue
        for m in models:
            if not isinstance(m, dict):
                continue
            slug = m.get("slug") or m.get("id") or m.get("name")
            if not slug:
                continue
            provider = m.get("provider")
            if not provider:
                provider = infer_provider_from_hints(str(slug))
            display = m.get("display_name") or m.get("description") or ""
            if not provider and display:
                provider = infer_provider_from_hints(str(display))
            KNOWN_MODELS[str(slug)] = provider or "unknown"
    log("known models auto-loaded: %d" % len(KNOWN_MODELS))


def infer_provider_from_hints(name):
    n = str(name).lower()
    for provider, keys in PROVIDER_HINTS:
        for key in keys:
            if key in n:
                return provider
    return None


def infer_provider(model):
    if not model:
        return "unknown"
    if model in KNOWN_MODELS and KNOWN_MODELS[model] != "unknown":
        return KNOWN_MODELS[model]
    return infer_provider_from_hints(model) or "unknown"


def model_family(model):
    if not model:
        return "unknown"
    return model.split("-")[0] if "-" in model else model


def pick_rule(model, provider):
    for rule in RULES:
        if rule["provider"] and rule["provider"] not in ("*", provider):
            continue
        if rule["match"] and not (model and fnmatch.fnmatch(model, rule["match"])):
            continue
        return rule
    return None


def fix_parameters(parameters):
    if isinstance(parameters, dict) and "type" not in parameters:
        parameters["type"] = "object"
        return True
    return False


def patch_root_type_object(data):
    changed = False
    tools = data.get("tools")
    if isinstance(tools, list):
        for t in tools:
            if not isinstance(t, dict):
                continue
            if t.get("type") == "function":
                changed |= fix_parameters(t.get("parameters"))
            fn = t.get("function")
            if isinstance(fn, dict):
                changed |= fix_parameters(fn.get("parameters"))
    functions = data.get("functions")
    if isinstance(functions, list):
        for fn in functions:
            if isinstance(fn, dict):
                changed |= fix_parameters(fn.get("parameters"))
    return changed


PATCH_REGISTRY = {
    "root-type-object": patch_root_type_object,
}


def apply_patches(data, patches):
    changed = False
    for name in patches:
        patch = PATCH_REGISTRY.get(name)
        if patch is None:
            log("unknown patch ignored: %s" % name)
            continue
        try:
            changed |= bool(patch(data))
        except Exception as e:
            log("patch %s failed: %s" % (name, e))
    return changed


def rewrite(body, patches):
    if not patches:
        return body, False
    try:
        data = json.loads(body.decode("utf-8"))
    except Exception:
        return body, False
    if not isinstance(data, dict):
        return body, False
    changed = apply_patches(data, patches)
    return (json.dumps(data).encode("utf-8") if changed else body), changed


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
            self.wfile.flush()
        except Exception:
            pass

    def do_GET(self):
        if self.path == "/health":
            self._send_json(200, {
                "status": "ok",
                "listening": "%s:%s" % (DEFAULT_HOST, DEFAULT_PORT),
                "rules": len(RULES),
                "known_models": len(KNOWN_MODELS),
                "last_request": LAST_REQUEST["model"],
                "last_provider": LAST_REQUEST["provider"],
                "recent": dict(list(LAST_REQUEST["recent"].items())[-20:]),
            })
            return
        self._proxy(None, None)

    def do_POST(self):
        try:
            length = int(self.headers.get("Content-Length", 0) or 0)
        except ValueError:
            length = 0
        body = self.rfile.read(length) if length else b""
        ctype = (self.headers.get("Content-Type") or "").lower()
        model = None
        if body and "application/json" in ctype:
            try:
                model = json.loads(body.decode("utf-8")).get("model")
            except Exception:
                model = None
        self._proxy(body, model)

    def _proxy(self, body, model):
        provider = infer_provider(model)
        rule = pick_rule(model, provider)
        if rule is None:
            log("no-route model=%s provider=%s path=%s" % (model or "<none>", provider, self.path))
            self._send_json(502, {"error": {"message": "no routing rule for model=%s provider=%s" % (model or "<none>", provider)}})
            return
        upstream = rule.get("upstream") or DEFAULT_UPSTREAM
        if not upstream:
            log("no-upstream model=%s provider=%s path=%s" % (model or "<none>", provider, self.path))
            self._send_json(502, {"error": {"message": "no upstream configured for model=%s provider=%s" % (model or "<none>", provider)}})
            return
        patches = rule.get("patches", [])
        changed = False
        if body:
            body, changed = rewrite(body, patches)
        LAST_REQUEST.update({"model": model, "provider": provider, "at": time.strftime("%Y-%m-%d %H:%M:%S")})
        if model:
            LAST_REQUEST["recent"][model] = provider
        log("model=%s provider=%s family=%s rule=%s upstream=%s patches=%s changed=%s path=%s" % (
            model or "<none>", provider, model_family(model),
            rule.get("match") or rule.get("provider") or "*", upstream,
            ",".join(patches) or "-", "yes" if changed else "no", self.path))
        url = upstream.rstrip("/") + self.path
        headers = {
            "Content-Type": self.headers.get("Content-Type") or "application/json",
            "Authorization": "Bearer " + API_KEY,
        }
        req = urllib.request.Request(url, data=body, headers=headers, method=self.command)
        try:
            up = urllib.request.urlopen(req, timeout=900)
            status = up.status
            ctype = up.headers.get("Content-Type") or "application/octet-stream"
        except urllib.error.HTTPError as e:
            payload = e.read()
            log("upstream error status=%s model=%s provider=%s path=%s" % (e.code, model or "<none>", provider, self.path))
            self._send(e.code, e.headers.get("Content-Type") or "application/json", payload)
            return
        except Exception as e:
            log("upstream error: %s" % e)
            self._send(502, "application/json", json.dumps({"error": {"message": str(e)}}).encode("utf-8"))
            return
        log("ok status=%s model=%s provider=%s path=%s" % (status, model or "<none>", provider, self.path))
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        try:
            while True:
                chunk = up.read(8192)
                if not chunk:
                    break
                self.wfile.write(("%X\r\n" % len(chunk)).encode("ascii") + chunk + b"\r\n")
                self.wfile.flush()
            self.wfile.write(b"0\r\n\r\n")
            self.wfile.flush()
        except Exception as e:
            log("client write error: %s" % e)
        finally:
            up.close()

    def _send(self, status, ctype, payload):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        try:
            self.wfile.write(payload)
            self.wfile.flush()
        except Exception:
            pass


def main():
    global API_KEY, DEFAULT_UPSTREAM, LOG_PATH, DEFAULT_HOST, DEFAULT_PORT
    parser = argparse.ArgumentParser(description="model-aware schema-fix proxy")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=17888)
    parser.add_argument("--routing", default=os.path.join(BASE_DIR, "routing.json"))
    parser.add_argument("--config", default=os.path.join(os.path.expanduser("~"), ".codex", "config.toml"))
    parser.add_argument("--upstream", default=None, help="fallback upstream when a rule has none")
    parser.add_argument("--log", default=os.path.join(BASE_DIR, "proxy.log"))
    args = parser.parse_args()
    DEFAULT_HOST = args.host
    DEFAULT_PORT = args.port
    DEFAULT_UPSTREAM = args.upstream
    LOG_PATH = args.log
    API_KEY = load_key(args.config)
    load_rules(args.routing)
    load_known_models([
        os.path.join(os.path.expanduser("~"), ".codex", "cc-switch-model-catalog.json"),
        os.path.join(os.path.expanduser("~"), ".codex", "models.json"),
    ])
    srv = ThreadingHTTPServer((DEFAULT_HOST, DEFAULT_PORT), Handler)
    log("listening on %s:%d" % (DEFAULT_HOST, DEFAULT_PORT))
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
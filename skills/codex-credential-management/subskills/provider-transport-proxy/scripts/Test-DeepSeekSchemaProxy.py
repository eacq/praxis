#!/usr/bin/env python3
"""Offline assertions for the provider-transport-proxy functional unit.

Usage:
    python Test-DeepSeekSchemaProxy.py <proxy_py> <fixture_json> <routing_json>
"""
import json
import sys
import importlib.util
from pathlib import Path

def main():
    proxy_py, fixture, routing = sys.argv[1], sys.argv[2], sys.argv[3]
    spec = importlib.util.spec_from_file_location("dsproxy", proxy_py)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    m.log = lambda *a, **k: None  # silence proxy startup logs during offline test
    failures = []
    assertion_count = 0

    def check(name, cond, detail=""):
        nonlocal assertion_count
        assertion_count += 1
        if not cond:
            failures.append("%s %s" % (name, detail))

    # 1. Root type:object patch on the real automation_update parameters schema
    params = json.loads(Path(fixture).read_text(encoding="utf-8"))
    changed = m.fix_parameters(params)
    check("fixture-patch-changed", changed is True, "expected change")
    check("fixture-patch-type", params.get("type") == "object", "type=%r" % params.get("type"))
    check("fixture-keys-preserved", "oneOf" in params and "$defs" in params, str(sorted(params.keys())))

    # 2. Rewrite paths: responses tools[], chat tools[].function.parameters, legacy functions[]
    def fresh():
        return json.loads(Path(fixture).read_text(encoding="utf-8"))

    bodies = {
        "responses": {"model": "deepseek-v4-flash", "tools": [{"type": "function", "name": "automation_update", "parameters": fresh()}]},
        "chat": {"model": "deepseek-v4-flash", "tools": [{"type": "function", "function": {"name": "automation_update", "parameters": fresh()}}]},
        "legacy": {"model": "deepseek-v4-flash", "functions": [{"name": "automation_update", "parameters": fresh()}]},
    }
    for label, body in bodies.items():
        out, changed = m.rewrite(json.dumps(body).encode("utf-8"), ["root-type-object"])
        data = json.loads(out.decode("utf-8"))
        if "tools" in data:
            t = data["tools"][0]
            p = t["parameters"] if "parameters" in t else t["function"]["parameters"]
        else:
            p = data["functions"][0]["parameters"]
        check(label + "-rewrite", changed is True and p.get("type") == "object",
              "changed=%s type=%r" % (changed, p.get("type")))

        check(label + "-retained-schema", p == {**fresh(), "type": "object"})
        replay, modified = m.rewrite(out, ["root-type-object"])
        check(label + "-idempotent", not modified and replay == out)

    # 3. Passthrough when patches is empty
    body = json.dumps(bodies["responses"]).encode("utf-8")
    out, changed = m.rewrite(body, [])
    check("passthrough", changed is False and out == body, "changed=%s" % changed)

    for label, unpatched in (("invalid", b"not JSON"), ("array", b"[]"),
                             ("nonfunction", b'{"tools":[{"type":"search","parameters":{}}]}')):
        out, changed = m.rewrite(unpatched, ["root-type-object"])
        check(label + "-unchanged", not changed and out == unpatched)

    # 4. Provider inference from model names (catalog mapping empty)
    m.KNOWN_MODELS = {}
    providers = {
        "deepseek-v4-flash": "deepseek",
        "gpt-5.6-sol": "openai",
        "claude-3-5-sonnet-20241022": "anthropic",
        "kimi-k2": "moonshot",
        "glm-4-plus": "zhipu",
        "qwen-max": "qwen",
        "gemini-2.5-pro": "google",
        "grok-4": "xai",
        "some-unknown-model": "unknown",
    }
    for model, want in providers.items():
        got = m.infer_provider(model)
        check("provider-%s" % model, got == want, "got=%s want=%s" % (got, want))

    # 5. Rule selection from routing.json (provider + model, first match, fallback)
    m.load_rules(routing)
    cases = [
        ("deepseek-v4-flash", "deepseek", ["root-type-object"]),
        ("gpt-5.6-sol", "openai", []),
        ("claude-3-5-sonnet", "anthropic", []),
        ("weird-model-x", "unknown", []),
    ]
    for model, provider, want_patches in cases:
        rule = m.pick_rule(model, provider)
        check("rule-%s" % model, rule is not None, "rule=%s" % (rule or None))
        check("patches-%s" % model, rule is not None and rule.get("patches") == want_patches,
              "patches=%s" % (rule or {}).get("patches"))

    # 6. Legacy rule normalization
    legacy = {"match": "deepseek-*", "upstream": "https://api.deepseek.com", "rewrite_schema": True}
    norm = m.normalize_rule(legacy)
    check("legacy-normalize", norm["patches"] == ["root-type-object"], str(norm.get("patches")))

    print(json.dumps({"passed": not failures, "assertion_count": assertion_count, "failures": failures}, ensure_ascii=False))
    return 1 if failures else 0

if __name__ == "__main__":
    sys.exit(main())

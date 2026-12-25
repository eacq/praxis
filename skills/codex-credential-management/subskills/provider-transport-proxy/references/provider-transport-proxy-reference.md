# Provider Transport Proxy Reference

## Problem

DeepSeek Responses/Chat Completions APIs require function tool `parameters`
schemas to have a root `"type": "object"`. Codex desktop injects schemas whose
top level is `oneOf` without `type` (e.g. `automation_update`), so DeepSeek
returns 400: `Invalid schema for function 'automation_update': ... 'type': null`.

Different providers may require different patches (or none). The proxy
recognizes the request provider and model, then applies the matched rule's
patch set automatically.

## routing.json (v2)

```json
{
  "rules": [
    {"provider": "deepseek", "match": "deepseek-*",
     "upstream": "https://api.deepseek.com",
     "patches": ["root-type-object"],
     "note": "DeepSeek family: add root type:object"},
    {"provider": "openai", "match": "gpt-*",
     "upstream": "https://api.openai.com/v1", "patches": [],
     "note": "Example: passthrough"},
    {"provider": "*", "match": "*", "upstream": null, "patches": [],
     "note": "Fallback: passthrough; upstream from --upstream or rule"}
  ]
}
```

Rule fields: `provider` (optional, `*` matches any), `match` (optional model
fnmatch), `upstream` (required to route; falls back to `--upstream`),
`patches` (list from the patch registry; legacy `rewrite_schema: true` maps to
`["root-type-object"]`).

## Provider inference

Order: model catalog mapping (cc-switch-model-catalog.json / models.json), then
known provider hints in the model/display name (deepseek, openai/gpt/o1/o3/o4,
anthropic/claude, moonshot/kimi, zhipu/glm, qwen, gemini, mistral, xai/grok,
doubao/ark, baidu/ernie, tencent/hunyuan, meta/llama), then the first rule with
a matching `provider`. Unknown provider = `unknown`.

## Verify

- `GET http://127.0.0.1:17888/health` returns `{"status":"ok",...}` with
  `last_model` / `last_provider` / recent observations.
- `scripts/Test-DeepSeekSchemaProxy.ps1` passes (offline, fixture-based).
- `proxy.log` shows `model=<model> provider=<provider> family=<family>
  rule=<rule> patches=<...> changed=yes/no` followed by `ok status=200`.

## Start / stop

```powershell
& scripts/Start-DeepSeekSchemaProxy.ps1            # idempotent, hidden window
python scripts/deepseek_schema_proxy.py --port 17888 --upstream https://api.deepseek.com
```

Stop: end the proxy process. Restore direct connection: revert `base_url` in
`~/.codex/config.toml` (backup kept outside Git).

## Rollback

Repository diff plus local config backup under `.codex/project/...`. The proxy
keeps no durable state; deleting the folder is safe after stopping the process.
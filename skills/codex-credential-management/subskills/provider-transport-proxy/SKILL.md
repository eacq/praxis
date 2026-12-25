---
name: codex-credential-management-provider-transport-proxy
description: "Owner-internal subskill for the model-aware schema-fix proxy: recognizes provider+model, applies the routing rule's patches (e.g. root type:object) to tool schemas, and forwards upstream without exposing credentials."
---

# Provider Transport Proxy

Use this subskill only through `codex-credential-management` when an
OpenAI-compatible provider rejects tool schemas that lack a root
`"type": "object"` (observed with DeepSeek and Codex-injected schemas such as
`automation_update`), or when different providers/models need different
transport patches.

## Canonical terms

- `model-aware-schema-fix-proxy` (Functional Unit): the local proxy that
  recognizes provider + model, selects a routing rule, applies the rule's
  patches, and forwards upstream.
- `provider-model-aware-routing`: rule selection by inferred provider plus
  model fnmatch pattern (first match wins; a rule without provider/match is
  the fallback).
- Patch registry entries: `root-type-object` (adds missing root
  `"type": "object"` to function `parameters` schemas; Responses
  `tools[].parameters`, Chat Completions `tools[].function.parameters`, and
  legacy `functions[].parameters`).

## Recognition contract

1. Model is read from the JSON request body.
2. Provider is inferred from (a) explicit model-to-provider mapping in the
   local model catalogs, then (b) known provider hints in the model/display
   name, then (c) the first rule that declares a matching `provider`.
3. Rule = first rule where `provider` matches (when declared) and `match`
   fnmatches the model; `{"provider":"*","match":"*"}` is the fallback.

## Shared contract (inherited from the owner)

- Never store, log, or commit API keys, bearer tokens, cookies, or raw
  credential rows. The proxy reads `experimental_bearer_token` from the local
  config.toml at runtime only.
- Provider/model/base URLs are local profile values; the skill itself is
  portable. Machine identifiers and secrets stay out of Git; runtime logs are
  ignored (`*.log` / `.codex/`).

## Functional unit contract

- Owner: `codex-credential-management` (provider routing family).
- Trigger: provider 400 `Invalid schema ... 'type': null`, or a provider
  requires a transport patch that differs per provider/model.
- Negative trigger: provider accepts the schema unchanged; request is not
  JSON; a matching rule declares `patches: []` (passthrough).
- Cost class: low (local process, no external runtime dependency).
- Authority boundary: local-only listener on 127.0.0.1; upstream uses the
  local provider key; the proxy never mutates config.toml.
- Verification: `scripts/Test-DeepSeekSchemaProxy.ps1` (offline logic test on
  the real automation_update parameters fixture), `GET /health`, and
  `ok status=200` proxy logs.
- Invalidation: repeated false provider/model match; provider no longer needs
  the patch; a secret appears in logs.

## Use

Start (idempotent launcher, hidden window):

```powershell
& scripts/Start-DeepSeekSchemaProxy.ps1
```

Point Codex `base_url` at `http://127.0.0.1:17888/v1`, then check
`GET http://127.0.0.1:17888/health`. Confirm an `automation_update` request no
longer returns Invalid schema. To add another provider/model, extend
`scripts/routing.json` with a `provider` + `match` + `upstream` + `patches`
rule (see `references/provider-transport-proxy-reference.md`).

## Safety and rollback

- Do not modify the live config.toml from this subskill; document any manual
  `base_url` change and keep a backup outside Git (`.codex/project/...`).
- Stop: end the `deepseek_schema_proxy.py` process. Restore direct connection
  by reverting `base_url`.
- Rollback boundary: repository diff plus the local config backup; the proxy
  keeps no durable state.

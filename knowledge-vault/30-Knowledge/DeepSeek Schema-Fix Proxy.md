---
id: concept-deepseek-schema-fix-proxy
title: DeepSeek Schema-Fix Proxy
type: functional-unit
status: active
learning_audience: codex
codex_learning: "Use the model-aware schema-fix proxy when providers reject function tool schemas lacking root type:object; recognize provider and model, select a routing rule, apply that rule's patches, forward upstream, and never log the bearer token."
owner: codex-credential-management
verified: true
source:
  - "skills/codex-credential-management/subskills/provider-transport-proxy/SKILL.md"
  - "skills/codex-credential-management/subskills/provider-transport-proxy/references/provider-transport-proxy-reference.md"
  - "skills/codex-credential-management/subskills/provider-transport-proxy/scripts/deepseek_schema_proxy.py"
  - "skills/codex-credential-management/subskills/provider-transport-proxy/scripts/routing.json"
verification:
  - skills/codex-credential-management/subskills/provider-transport-proxy/scripts/Test-DeepSeekSchemaProxy.ps1
  - skills/codex-credential-management/subskills/provider-transport-proxy/scripts/deepseek_schema_proxy.py
---

# DeepSeek Schema-Fix Proxy

`model-aware-schema-fix-proxy` is a local functional unit under
`codex-credential-management` that fixes OpenAI-compatible provider schema
rejection at the transport layer. It recognizes the request `model`, infers
the `provider` (model catalog -> name hints -> rule provider), selects the
first matching routing rule, applies the rule's patch set (e.g.
`root-type-object` adds root `"type": "object"` to function parameters), and
forwards to the rule's upstream. Different (provider, model) pairs receive
different patches automatically.

Observed with Codex + DeepSeek: Codex injects `automation_update` with a
top-level `oneOf` parameters schema; DeepSeek rejects it. After the patch,
`/v1/responses` returns 200 repeatedly.

## Contract

- Trigger: provider 400 `Invalid schema ... 'type': null`; provider requires a
  transport patch.
- Negative trigger: provider accepts the schema; request is not JSON; rule
  declares `patches: []`.
- Owner/gate: `codex-credential-management`; local listener only; secrets never
  logged or committed.
- Verification: offline fixture test + `GET /health` + `ok status=200` logs.
- Invalidation: provider no longer requires the rewrite; false
  provider/model match; secret in logs.

## Related

Owner: `codex-credential-management`

[[Provider Capability Boundary]]

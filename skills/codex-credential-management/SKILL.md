---
name: codex-credential-management
description: 'Credential workflow: configure, diagnose, and rotate auth for APIs, CLIs, browsers, and local tools without printing secrets. Use when auth fails, a provider route changes, or a token needs rotation.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-credential-management"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-credential-management/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Credential Management

## Route here when

- Authentication fails for an API, CLI, browser session, or local tool.
- A provider route or auth mode changes between API key and OAuth or ChatGPT login.
- A live or exposed secret needs rotation, or a configured credential needs minimal verification.
- A new credential must be configured through the least-privilege path.

## Inputs and outputs

Inputs: required capability, provider, auth mode, least-privilege scope, secure store, and the minimal non-destructive verification request.

Outputs: working auth proven by a minimal request and a credential metadata record with name, provider, source, scope, secure location, verification date, and rotation status — never a secret value.

## Steps

1. Identify the required credential and least privilege — the scope is the smallest that supports the task.
2. Reuse an existing secure store when available — no duplicate store is created.
3. Configure through the provider's supported mechanism — the mechanism is named and official, or the local secure prompt fallback is used.
4. Verify with a minimal non-destructive request — the result proves auth without side effects.
5. Redact outputs and document only the method — logs, examples, and summaries contain no secret value.
6. Recommend rotation when a live secret was exposed — the exposure and rotation boundary are stated.

Store only credential metadata: name, provider, source, scope, secure location, verification date, and rotation status. Never record secret values in skills, Git, logs, examples, or summaries.

Distinguish identifiers from secrets without publishing either unnecessarily. Browser login may support visible authorized actions, never cookie, storage, profile, password, or session extraction. If no official OAuth exists, require user entry through a local secure prompt into DPAPI or another supported store.

### Provider routing

Use `$codex-credential-management-provider-routing` for low-frequency OpenAI-compatible provider diagnosis, model fallback, and the API-key versus ChatGPT-login boundary. It inherits this owner's credential safety contract; provider-specific values remain in the local portable profile.

### Provider transport proxy

Use `$codex-credential-management-provider-transport-proxy` for the `model-aware-schema-fix-proxy`: a local proxy that recognizes the request provider and model, selects a routing rule, applies that rule's patches (e.g. root `"type": "object"` on function tool schemas), and forwards upstream. It inherits this owner's credential safety boundary; the bearer token is read at runtime from the local `config.toml` and is never logged or committed.

### Imported compatibility modes

Imported local compatibility modes live under `subskills/imported-codex-home/`; their former provider-routing material cannot override this owner's secure-configuration boundary.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- [subskills/provider-routing/SKILL.md](subskills/provider-routing/SKILL.md) — OpenAI-compatible provider diagnosis and model fallback.
- [subskills/provider-transport-proxy/SKILL.md](subskills/provider-transport-proxy/SKILL.md) — model-aware schema fix proxy; local transport only.
- `subskills/imported-codex-home/` — imported provider-routing wrappers, subordinate to this owner's safety boundary.
- `codex-skill-portability` — private profile location for provider-specific values; it is never a secret store.
- `codex-tool-installation` — installs and upgrades for the tools that consume credentials.

## Stop conditions and authority

- Stop before printing, logging, or storing any secret value; a redacted method is the only acceptable record.
- Stop before cookie, storage, profile, password, or session extraction from a browser; visible authorized actions only.
- Stop before a provider route change that depends on account, paid-plan, or credential-scope changes the user has not authorized.
- Credential authority never covers publication, destructive actions, or widened scopes.

## Verification

- The minimal non-destructive request succeeded and its redacted result is recorded with the metadata record.
- `skills/codex-credential-management/scripts/Test-HighRiskSafetyBoundaries.ps1` exits 0.
- `python scripts/validate_skills.py skills` exits 0 when this SKILL.md changes.

For provider selection use the local routing contract first. Imported provider examples confer no access. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).

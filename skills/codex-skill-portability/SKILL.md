---
name: codex-skill-portability
description: 'Skill portability: separate reusable workflow from machine, provider, account, and path assumptions. Use when sharing a skill, first-use setup leaks in, or a clone fails elsewhere.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-skill-portability"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-skill-portability/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Skill Portability

## Route here when

- A skill must be shared, cloned, or installed on another machine, provider, or account.
- First-use setup such as paths, providers, credentials, or install locations leaks into tracked skill content.
- A clone fails elsewhere because of machine-specific assumptions.
- An external skill or package must be imported in a compatible local form.

## Inputs and outputs

Inputs: candidate skill directory, recipient profile boundary, provider and software choices, and the portability audit output.

Outputs: a portable skill with the generic contract in tracked content, a local-only profile template, audit evidence, a clean first-use run, and a conversion or compatibility-install decision when needed.

## Steps

1. Audit the candidate before editing with `.\scripts\Test-SkillPortability.ps1 -SkillPath <skill-directory>` — the audit lists paths, provider names and endpoints, credential variable choices, account assumptions, and install locations to move.
2. Move reported private values into a profile; retain only the provider protocol, auth modes, workflow, and validation in the skill — no private value remains in tracked content.
3. On a recipient's first use, create or open their local profile with `.\scripts\Initialize-PortableSkillConfig.ps1` — it writes `~/.codex/private-skill-config/portable-skill.json` and never asks for or stores a secret.
4. Hand secrets to `codex-credential-management` and installs to `codex-tool-installation` only after notifying before an external install — this owner never stores a secret or performs an install itself.
5. Keep the generic contract in the skill and the private choices in the local profile; for OpenAI-compatible providers support both API-key and ChatGPT login modes — no private provider is labeled as a universal default.
6. Add a short clone, install, configure, and verify section to repository docs — a recipient can choose "skip" for optional provider or software setup and still understand what capability is unavailable.
7. Validate the skill, profile template, audit output, and a clean first-use run — promote only repeatable portability lessons to experience.

### Compatibility installation

When importing or learning from an external skill, do not preserve its upstream shape by default. Decide the compatible local form first:

- `learn-only`: record the pattern as knowledge or candidate experience.
- `owner-reference`: add a concise rule or reference under an existing owner.
- `owner-subskill`: package a distinct mode under the existing owner when it shares artifacts and safety boundaries.
- `project-local skill`: keep project-specific workflow in that project.
- `global skill`: use only when no current owner fits and the registry evidence threshold is met.

Every installed form must remove or isolate private paths, provider assumptions, account choices, credentials, install locations, and upstream tool-specific commands that do not apply locally. The result does not need to be the upstream "best" shape; it must be the best fit for this architecture and the user's actual workflow.

For external packages, prefer a manifest-backed compatibility install contract: preview with dry-run, back up replaced Codex-home files, verify with a check mode, enforce small global guidance and skill-size budgets, and stop when orphaned markers from another runtime are found instead of repairing a mixed hooks or config state blindly. If the upstream package installs into a different skill root, translate that root to this architecture's canonical `$ARCHITECTURE_ROOT\skills` plus `$CODEX_HOME\skills` discovery interface.

### Private-to-public conversion

Use `scripts/Convert-PrivateSkillToPublic.ps1` only when the candidate has two independent verified use cases and no unresolved private-only purpose. Its default mode creates a read-only conversion plan. With `-Apply`, it creates a sanitized public candidate, re-audits it, writes a generic public profile template, and copies the original non-secret provider and software preferences only to `~/.codex/private-skill-config/converted-skills/`. Never copy secrets, cookies, account identity, browser state, raw history, or private evidence. The global controller must route the result through documentation synchronization, knowledge and experience review, validation, and the private auto-Git gate before a later explicit public release.

Read [references/config-contract.md](references/config-contract.md) before changing the profile schema or migration boundary.

### Example

```powershell
.\scripts\Test-SkillPortability.ps1 -SkillPath .\skills\test-skill
.\scripts\Initialize-PortableSkillConfig.ps1
```

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- [references/config-contract.md](references/config-contract.md) — profile schema and migration boundary.
- [templates/portable-skill.private.example.json](templates/portable-skill.private.example.json) — local-only profile template.
- `codex-credential-management` — secret storage and verification.
- `codex-tool-installation` — external installation gate after notification.
- `docs/PORTABLE-SKILL-DISTRIBUTION.md` — repository distribution policy.

## Stop conditions and authority

- Stop before writing any secret, cookie, token, account identity, private endpoint, or personal path into tracked skill content or Git history.
- Stop when an import would preserve an upstream shape that does not fit this architecture; decide the local form first.
- Stop before `-Apply` conversion or a public release until the candidate has two independent verified use cases and no unresolved private-only purpose; public release keeps its own explicit gate.
- Never repair a mixed hooks or config state blindly when orphaned markers from another runtime are found.

## Verification

- `.\scripts\Test-SkillPortability.ps1 -SkillPath <skill-directory>` reports no private content in tracked files.
- A clean first-use run with a fresh local profile completes, and the documented "skip" path states the capability lost.
- `python scripts/validate_skills.py skills` exits 0 when this SKILL.md changes.

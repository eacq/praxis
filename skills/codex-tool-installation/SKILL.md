---
name: codex-tool-installation
description: 'Tool gates: install, update, configure, and verify skills, plugins, CLIs, dependencies, and PATH. Use when a tool is missing, a version must change, or an install needs pre/post verification.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-tool-installation"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-tool-installation/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Tool Installation

<!-- TERMINOLOGY-ADMISSION-GATE -->

## Route here when

- A tool, skill, plugin, CLI, dependency, runtime, or PATH entry is missing or must change.
- A version change or reconfiguration needs pre/post verification.
- A newly detected external release triggers an upgrade decision.
- An installation integration must pass terminology admission before it becomes canonical.

## Inputs and outputs

Inputs: item, source, target version, scope, install location, rollback boundary, and the representative operation that proves the install works.

Outputs: a verified installation or configuration; a non-secret record of prerequisites, versions, hashes, results, recovery steps, and admission status.

## Steps

1. Distinguish ordinary skill or config file handling from external software and system change — the classification decides whether an explicit authorization step is required.
2. Before an install, upgrade, or reconfiguration prompted by a newly detected external release, report the item, source, scope, paths, impact, and rollback boundary, then obtain explicit user authorization — authorization is recorded before the first write.
3. Check existing installations first and preserve working versions and locations unless change is necessary — the plan names what stays untouched.
4. Follow a user-selected target after notification; otherwise prefer official sources and repository methods — the chosen source and method are stated.
5. Keep provider boundaries explicit; for Python, verify the runtime future Codex tasks actually use, including bundled Python — the interpreter and import path are recorded.
6. Verify location, imports or help, file structure, and one representative operation — a smoke test exercises the real callable surface, not only presence.
7. Separate dependency failures from broken skill content — the failure classification is recorded before remediation.
8. Record non-secret prerequisites, versions, hashes, results, and recovery steps — the record contains no credential value.

### Terminology admission gate

Installation itself retains its independent authorization gate. Any resulting Experience Agent integration -- Skill wrapper, script, configuration, registry entry, workflow, knowledge, or verification record -- also remains provisional until `Invoke-AgentTerminologyAdmissionGate.ps1 -IngressClass installation-integration` records its canonical terminology and actual function. A successful binary or import smoke test is not terminology admission.

Installation-derived capability terms are current-stable, not permanent. If a verified integration changes the actual callable function, provider boundary, runtime role, or user-visible meaning, route a structured terminology refinement through the admission gate. Semantic refinement may be automatic; installation, executable changes, credentials, and authority remain separately gated.

### Required Windows paths

Read [references/software-path-policy.md](references/software-path-policy.md) before every external software installation or upgrade.

Archive installers under `$SOFTWARE_ARCHIVE_ROOT\<product>` and install custom-location software under `$SOFTWARE_INSTALL_ROOT\<product>`. Use `install_software.ps1` for winget plans. Report installer-controlled exceptions first; never migrate existing software or user data automatically. When those roots are not configured, the architecture-local fallback is `$ARCHITECTURE_ROOT\.runtime\installers` and `$ARCHITECTURE_ROOT\.runtime\software`; these ignored roots avoid scattering Codex-managed installers and custom installs across the user profile. Disposable download, clone, or test work uses `scripts/Resolve-CodexRunRoot.ps1` with `tmp`, `work`, or `cache`, and must be removed or recorded before completion.

### Example

```powershell
.\scripts\install_software.ps1 -PackageId Test.Tool -ProductName test-tool
```

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- [references/software-path-policy.md](references/software-path-policy.md) — before every external software installation or upgrade.
- `scripts/install_software.ps1` — winget plan helper owned by this skill.
- `scripts/Resolve-CodexRunRoot.ps1` — resolve disposable `tmp`, `work`, or `cache` run roots.
- `codex-credential-management` — credential setup and verification stays behind that owner's boundary.
- `codex-runtime-environments` — reproducible interpreter, dependency, and launcher environments.

## Stop conditions and authority

- Stop before any external installation, upgrade, or system change that lacks recorded explicit authorization.
- Stop when terminology admission is missing for an installation integration; missing admission blocks complete iteration and never replaces the independent side-effect gate.
- Stop when the rollback boundary cannot be stated; never migrate existing software or user data automatically.
- Installation authority never covers executable changes, credentials, publication, destructive actions, or authority expansion.

## Verification

- The representative operation succeeded and its redacted result was recorded with version and recovery steps.
- `skills/codex-tool-installation/scripts/Test-HighRiskSafetyBoundaries.ps1` exits 0.
- `scripts/Test-AgentTerminologyAdmission.ps1` and `scripts/Test-AgentSkillInvocationPolicy.ps1` pass, proving the gate marker and frontmatter contract still hold.
- `python scripts/validate_skills.py skills` exits 0 when this SKILL.md changes.

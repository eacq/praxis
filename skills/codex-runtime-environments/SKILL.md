---
name: codex-runtime-environments
description: "Runtime environment: create, select, reproduce, and audit Python, PowerShell, CMD, dependency, and launcher setups. Use when an environment drifts, a script needs a reproducible interpreter, or dependencies need auditing."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-runtime-environments"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-runtime-environments/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Runtime Environments

Use for interpreter or launcher selection, environment drift, dependency management, encoding and task-scoped resource cleanup. Work from the project root, required imports, interpreter constraints and current authority. Paths starting `scripts/` below are relative to this skill unless marked repository.

## Readiness and command results

Run `scripts/Manage-CodexEnvironment.ps1 status -ProjectRoot <root>` before a runtime change. Stop on unreadable status. A status check does not initialize, install or clean up.
Read the outcome for the requested environment or step first. Select the verified operation in the log, not a newer proposal or the entire output. Preserve the log location. Reuse unchanged evidence. Stop when the requested value is verified. Return a field value without its label when requested.
On failure stop dependent work, fix the cause, safely replay the operation and check the affected path. Serialize changes to a shared lock, ledger or working state.
- Resolve the project Python explicitly and probe declared imports with `python -s`. Normal user-site imports cannot prove readiness. Report missing dependencies through `codex-error-feedback`. Only safe read-only validation may fall back to another verified runtime. Do not label the original ready.
- Set `PYTHONUTF8=1`, `PYTHONIOENCODING=utf-8` and `PYTHONNOUSERSITE=1` for the bounded child and restore the caller. Use strict UTF-8 without BOM for durable data, including JSON/JSONL. In Windows PowerShell 5.1 use .NET `UTF8Encoding(false)` and check bytes. Keep PowerShell source ASCII or UTF-8 with BOM for non-ASCII.
- Before parsing or running changed PowerShell, run repository `scripts/Initialize-CodexUtf8Boundary.ps1` then `scripts/Test-RepositoryTextEncoding.ps1 -ChangedPath <paths> -RecordErrorFeedback` in one call. Fast and Balanced `scripts/Invoke-CodexVerification.ps1` perform encoding checks before syntax checks.
- Check native exit codes immediately. For PowerShell scripts use exceptions and immediate `$?`. A stale or empty `$LASTEXITCODE` is inconclusive. For `rg` check literal paths first. Exit 1 means no matches and higher codes mean errors.

## Only for environment changes

Use the manager above. Prefer existing Miniconda. `init-base` is canonical only. Definitions and ledger belong in `$ARCHITECTURE_ROOT\runtime-environments`, base in `.runtime\envs\codex-foundation` (`base` is reserved). Keep project packages out of the base. `init-project -ProjectRoot <root>` owns the project prefix, manifest, requirements, lock, launchers and evidence in `.codex/runtime`.

- `profiles` lists groups. `add-profile -Profile <name>` and `add -Package <name>` with `-ProjectRoot <root>` record intent without installation. Installation needs explicit authority, notice and `-Apply` for add operations. Route external tools and environment manager upgrades through `codex-tool-installation`. Never silently install.
- Install profiles together with user-site disabled. Refresh the lock from that prefix only after success, then verify imports. A failed lock refresh preserves the previous snapshot and blocks success. Use `record-use` with actual outcome and evidence. Failed or unverified uses cannot promote. `recommend` requires three verified successes across two projects. Review compatibility and duplication in [policy](references/policy.md) before promotion, schema or rule changes.
- For file launchers and DPAPI helpers use `scaffold-file-tools` and `file-tools.ps1 probe`. Start with `office-media-basic` for Office, basic PDF and images, `pdf-layout-advanced` for PyMuPDF or `document-markdown-ai` for MarkItDown/Docling. See [profile fields](references/file-tool-profiles.md) and canonical `runtime-environments/tool-profiles.json` as needed. Hand credential scope to `codex-credential-management` and environment proof to `codex-task-execution`. Never commit environments, credentials, ciphertext, caches or activation state.

## Only for scratch or cleanup

Use repository `scripts/Resolve-CodexRunRoot.ps1` for disposable `.runtime\tmp`, reviewable `.runtime\work` and reusable `.runtime\cache`. Record tool-forced exceptions and cleanup boundaries. Preview before authorized `-Apply`.

- `scripts/Release-UsedTaskProcesses.ps1` checks name, task scope, age and protections including Codex, MCP, Codebase Memory, proxies and Adobe. Never stop protected processes. Supplying `-ProcessTable` always simulates process handling, even for an empty list or with `-Apply`. Do not treat a simulated plan as a termination.
- `scripts/Invoke-ScriptResourceRelease.ps1` handles scoped release and expired temporary files. Limit deletion to the runtime tmp tree. Preserve recent descendants and links. Stale workspaces are advisory only. Use repository `scripts/Invoke-HistoricalTimingAnalysis.ps1 -Ledger` for measured decisions.
- At task end `scripts/Invoke-DataLifecycleCleanup.ps1` follows `config/data-lifecycle-policy.json` for backup and iteration log retention. Preserve sessions, user state, memory, timing, archives, reports, proofs, gates, envelopes and release backups. Global completion and verified private commit already invoke cleanup.

## Verify

Return observed status and relevant probe or cleanup report. For manager changes run `scripts/Test-CodexCommandOutcome.ps1` in Windows PowerShell 5.1 and PowerShell 7. For cleanup changes run the relevant `scripts/Test-ReleaseUsedTaskProcesses.ps1`, `scripts/Test-ScriptResourceRelease.ps1` or `scripts/Test-DataLifecycleCleanup.ps1`. Repository `scripts/validate.ps1` is the full gate.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

<!-- BEGIN MANAGED BLOCK: codex-project-lifecycle -->
## F:\codex Maintenance

- Keep F-codex artifacts under `F:\codex`. Edit canonical skills here. Preserve user content outside managed blocks. Sync discovery interfaces with the approved installer or a scoped managed-copy sync.
- Use `.codex/project/REQUIREMENTS.md`, `WORKFLOWS.md` and relevant `EXPERIENCE.md` entries. At closeout, reconcile lifecycle records and pending Git events through the project workflow.
- Before parsing or running changed PowerShell source, run `scripts/Initialize-CodexUtf8Boundary.ps1` and `scripts/Test-RepositoryTextEncoding.ps1 -ChangedPath <paths> -RecordErrorFeedback` in one call. For routine verification, use the result directly. Inspect source when a diagnosis requires it. The project workflow governs source encoding, UTF-8 data, and multilingual input.
- Use `$codex-architecture-iteration` for runtime contracts, terminology admission, structural decisions and deep reviews. For Git milestones, follow the project workflow and `$codex-git-operations`.
- For Codebase Memory, use `config/agent-codebase-memory-policy.json` and the MCP preflight’s memory reconstruction lab scope.
<!-- END MANAGED BLOCK: codex-project-lifecycle -->

# Registered Visual Handoff

Read [Invocation interface and exit](../subskills/visual-design-agent/SKILL.md#invocation-interface-and-exit) for the visual brief, source boundary, requested format, isolated output location, acceptance criteria, and authority. The child keeps its existing route and validation rules.

## Parent call and receipt projection

Resolve `root_agent.entrypoint` from `config/global-experience-agent-registry.json` in the same shell call that invokes the [Executable Agent Harness](../../codex-self-evolution/references/executable-agent-harness.md#delegation-authority). Keep the current parent `SessionId` and `StateRoot`. Give each operation a unique task-local `-OutputPath` under the task directory. The controller writes the complete `DelegateSubagent`, `CompleteSubagent`, or `JoinSubagent` JSON there. Parse its stdout inside that shell call and emit one compact projection to the parent.

A successful projection contains `status`, `operation`, `output_path`, `registered_agent`, `child_status`, `save_point_accepted`, `evidence_sha256`, and `merge_verdict`. `evidence_sha256` is a row per required evidence path with `path`, `recorded_sha256`, `actual_sha256`, and `match`. For generated or edited raster, the seven rows cover the brief, route plan, delivered asset, template, `completion.json`, `visual-qa.json`, and `provenance.md`. `merge_verdict` is present after `JoinSubagent`.

A failed projection contains `status`, `operation`, `output_path`, `failed_path_or_field`, `reason`, and `exit_status`. Keep the complete receipt in the task directory even when the projection is successful or failed. Do not print manifests, provider details, prompts, or the full controller response in the normal parent path.

Before `JoinSubagent`, independently hash every required evidence path against the `CompleteSubagent` recording. Reject a missing file or hash mismatch before calling `JoinSubagent`. The final answer never substitutes for this parent-side SHA-256 check. Read the full task-local receipt only for a failure, recovery or restart marker, missing or tampered evidence, an explicit audit, or a requested history lookup. ChatGPT Plus and prompt-template references are on-demand history for a delegated child that selects login-backed generation or reusable prompt iteration. They are not part of the normal parent projection.

`DelegateSubagent` still takes `-AgentId visual-design-agent` with a bounded child ID, isolated write surface, authority, and acceptance criteria. `CompleteSubagent` still records repository-relative evidence paths and hashes. `JoinSubagent` still receives the parent verification and an explicit `accepted` or `rejected` disposition. Preserve rejected and authority-blocked evidence for later inspection.

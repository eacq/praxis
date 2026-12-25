# Executable Agent Harness

Loaded by `skills/codex-self-evolution/SKILL.md` when lifecycle, delegation, or recovery semantics matter.

## Resource model

- Harness: `codex-self-evolution`.
- Specialist Agents: the routed owners.
- Concept Agents: composed profiles from the registry; they compose owners and never create parallel top-level skills.
- Agent resources: lifecycle artifacts, save points, verification records, and branch/session evidence.
- Tool gates: high-risk operations.
- Save points: validation or publication envelopes.

## Lifecycle semantics

- `Run` with `StartWork` starts durable work for the current work item.
- `Resume` continues an interrupted registered run.
- `Continue` executes the next registered operations for a live run.
- `Abort` settles the queue and preserves recovery evidence.

Run the controller through the absolute path `$ARCHITECTURE_ROOT\agent\40-runtime\Invoke-GlobalExperienceAgent.ps1`, independent of the shell working directory. Start or resume exactly one local Global Experience Agent per work item; never create a second controller.

## Durable state

- Session and branch evidence is the durable record; chat context is not authoritative.
- Every completion claim names the save point and the narrowest reproducing command.
- A failed or interrupted run leaves a recoverable queue; resume it instead of restarting from scratch.

## Delegation authority

Child delegation is executable only when all of these hold:

1. A registered profile exists.
2. Authority is bounded and explicit.
3. The child has an isolated write surface.
4. Acceptance criteria are stated before the child runs.
5. Evidence is returned with the result.
6. Merge verification runs before the result is accepted.

Delegation never expands authority. A candidate lesson, a tool name, or a search result is not authority; only the user, the registry, and the local gates grant it.

## Terminology

The shared source is `$ARCHITECTURE_ROOT\docs\SKILL-TERMINOLOGY.md`; canonical terminology is `SKILL-TERMINOLOGY.md` plus the required `TERMINOLOGY-ADMISSION-GATE` record. Keep the user's surface wording while mapping it to the canonical term.

## Stop conditions

- Skipping a clarification never skips lifecycle, safety, or owner routing.
- Missing authorization for destructive, public, paid, privileged, credential, or irreversible actions stops the run.
- A second controller, an unregistered profile, or an unbounded write surface stops the run.

## Entry procedure

For routine functional work the [access adapter](../../codex-experience-capture/subskills/experience-agent-access/SKILL.md) can handle the manifest reads and registered calls. Choose `StartBrief` for a short startup receipt. Choose `StartAndRoute` when the owner is known, or `StartAndRetrieve` for a distinct context query. Read the referenced full result for any missing detail. Retain the original root and ID for continuation. Use separate operations when the second step depends on judgment, different permissions or a pending queue.

Read `config/agent-system.json`, `agent/agent-filesystem.json`, and `config/global-experience-agent-registry.json` under the canonical architecture root. Resolve `root_agent.entrypoint` from that registry and invoke the resolved absolute path. The absolute path in Lifecycle semantics is the current registry target. The harness defaults to `F:\codex` regardless of the caller's working directory. Invoke in the current PowerShell process when passing arrays.

Use `-Mode Resume -SessionId <id> -Apply` to reconstruct an existing save point, history, queued work and child state. The live `Run` and `Continue` operations also require `-Apply` to record durable state. Ordinary light entry is decided from the loaded instructions without calling the harness. Use `ClassifyIntent` for requested or necessary intent evidence and `RetrieveContext` for relevant prior records. When starting new durable work, use the registered `Run StartWork` entry. Use `Continue` from an accepted idle save point under the caller's current authorization. A durable-session skip leaves applicable project, preflight, routing, safety and validation rules in force.

Read `config/agent-owner-connections.json` and `config/agent-interface-policy.json` when routing a specialist handoff. `RouteOwner -Owner <registered-owner>` resolves one owner and records its scope without performing gated side effects. The harness neither transfers the Experience Service writer nor promotes candidates. For expensive recurring work, use the budget and evidence procedures in the resource-economy subskill before spending or searching raw history.

### Resume for a model caller

Resolve the entrypoint, run Resume once, and build the tool response in the same PowerShell call. Read the manifests from the entry procedure inside PowerShell. Return fields from the parsed result rather than printing the manifests, search excerpts, or the raw controller response. Set `-OutputPath` to a unique JSON file in the task's isolated artifact directory and keep the original `StateRoot` and `SessionId`.

```powershell
# Set $architectureRoot, $sessionId, $stateRoot and $outputPath for this task.
$ErrorActionPreference = 'Stop'
foreach ($file in 'config/agent-system.json', 'agent/agent-filesystem.json') {
    $null = Get-Content -Raw -Encoding utf8 -LiteralPath (Join-Path $architectureRoot $file) | ConvertFrom-Json
}
$registry = Get-Content -Raw -Encoding utf8 -LiteralPath (Join-Path $architectureRoot 'config/global-experience-agent-registry.json') | ConvertFrom-Json
$entry = Join-Path $architectureRoot $registry.root_agent.entrypoint
$restored = & $entry -RepositoryRoot $architectureRoot -Mode Resume -SessionId $sessionId -StateRoot $stateRoot -OutputPath $outputPath -Apply | ConvertFrom-Json
$statePath = Join-Path $stateRoot "$sessionId/state.json"
$state = Get-Content -Raw -Encoding utf8 -LiteralPath $statePath | ConvertFrom-Json
[ordered]@{
    status = $restored.status
    session_id = $restored.session_id
    phase = $state.phase
    state_status = $state.status
    save_point_id = $restored.last_save_point.id
    next_turn = $restored.queues.nextTurn
    follow_up = $restored.queues.followUp
    steer = $restored.queues.steer
    interrupted = $restored.recovered_interrupted_operation
    pending_write_count = $restored.pending_write_count
    pending_writes = @($state.pending_writes | Select-Object id, status)
    blocked_children = @($restored.children | Where-Object { $_.status -like 'blocked*' -or $_.merge_status -eq 'blocked' } | Select-Object id, status, merge_status)
    recovery_status = $state.recovery.status
    resumed_from = $state.recovery.resumed_from
    previous_classification = $state.recovery.previous_classification
    result_path = $outputPath
} | ConvertTo-Json -Compress -Depth 6
```

For a restart marker, surface its restart prompt and pending writes before resuming. After restart, include the prior prompt from the saved failure result when requested and report the re-armed recovery state. For a thrown error, return the specific error and failing path. For a blocked or interrupted result or an explicit history request, read the relevant fields from `OutputPath`, the state or the event log, without rerunning Resume. The saved result contains the complete controller response.

## Transport and host recovery

Use [the runtime recovery policy](../../../config/agent-transport-recovery-policy.json) for stream, TLS, connection and request-timeout failures before completion, including `Transport closed`. Classify with `agent/40-runtime/Get-AgentTransportRecoverySignal.ps1`. On `restart-required`, stop automatic retry, persist the durable session and pending writes as `blocked-restart-required`, and surface the restart prompt at once. Use the host error boundary if native transport prevents an assistant response. After the user restarts the affected host, run `-Mode Resume -SessionId <id> -Apply` against the same state root and save point before `Continue`.

For a silent active Codex turn, pass the `list_threads` and `wait_threads` snapshot to `agent/40-runtime/Get-AgentHostRecoverySignal.ps1`. The policy's staleness threshold covers a turn without an assistant or tool marker and a stale `inProgress` tool marker. On `host-stall-suspected`, persist the host marker, prompt for restart and leave host termination to the user. Resume the durable run after restart.

Ordinary parser, validation, authorization and business failures follow their owning workflow. The recovery policy supplies the current match patterns, threshold and prompt fields.

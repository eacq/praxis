---
name: resource-economy
description: Make a quality-preserving resource decision for model context, tool calls, time, user attention, and paid or external actions. Use through codex-self-evolution for costly, recurrent, or resource-constrained work.
---

# Resource Economy

## Contract

Set the acceptance and safety floor before selecting a cheaper path. Record the
decision only when the resource choice can materially affect outcome, time,
cost, privacy, or authority.

Use this ladder in order:

1. Project authority, verified local indexes, and compact summaries.
2. Existing skills, deterministic scripts, and non-sensitive cached results
   with provenance and expiry.
3. Targeted model context, tool calls, or external evidence only where the
   prior rungs cannot decide the task.
4. Paid, public, provider-changing, installation, or other higher-authority
   actions only after their normal explicit authorization boundary.

Batch independent read-only checks. Treat user attention as scarce: ask only
at an actual decision or authority gate. Prefer one accountable execution
owner; parallelize only independent work with isolated write surfaces and a
named merge verifier. Stop research when acceptance criteria are decidable.

Never save resources by skipping required verification, security controls,
evidence, rollback readiness, or redaction. This subskill selects work; it does
not authorize external services, provider changes, monitoring, or agents.

For matched context trials only, use `compare_context.py --help` or the [comparison examples](../../../../docs/CONTEXT-EFFICIENCY.md). Count failed attempts and retries. Check lost cases before cost per verified outcome.

For attempts with linked acceptance, use [version 2 task costs](references/task-costs.md). Keep wall time, external wait, retries and corrections separate. Require comparable results in both run orders.

## Speed as a constrained optimization metric

For repeated calls, check [maintained workflow scripts](../../../../docs/WORKFLOW-REUSE.md). A compact receipt keeps the complete evidence available locally. Group independent local queries in one read. Run `measure_batch.py` with the same inputs in both orders and unpack every answer before crediting a speedup. Use provider records for token counts and leave them unknown when unavailable.

Treat speed as a first-class metric only under a fixed quality floor. The
primary measure is `time_to_decidable_next_action`; elapsed turn time, model
and tool round trips, user wait time, and quota consumption are secondary
signals. Also retain the complete task wall-clock interval from task acceptance
to the accepted save point or final verified result. The fields
`task_wall_clock_seconds` and `task_started_at` are valid only when the host or
caller supplies the real task start; without that evidence, report
`not-measured; caller-task-start-required` and never use an operation timer as
a substitute. Keep `operation_wall_clock_seconds` for the local controller or
script interval. When the host exposes a worked-time value such as Codex's
`Worked for ...` display, retain it as `host_reported_worked_time` alongside
the lifecycle interval, controller, and step timings; it is a parallel host
view, not a replacement for lifecycle wall clock. Select the
metric layer from the goal: user outcome uses complete task time, Agent
coordination uses handoff and wait time, controller work uses end-to-end time,
scripts use step time, and validation uses evidence/writeback time. Higher
layers must still retain lower-layer timings for diagnosis. Compare runs only
when their required function set and acceptance criteria are equivalent.

`economy`, `balanced`, and `full` are function-preserving execution versions,
not quality tiers. Select the fastest version that can still retain goal and
intent routing, owner handoff, evidence capture, authority/privacy gates,
rollback or recovery, typed exit, and required validation. Move upward when
the current version cannot close the next evidence gap; move downward when
the frontier is unchanged or the next decision is already decidable. Never
buy speed by removing functionality, validation, privacy, rollback, or
authority checks.

When a global-system optimization identifies a repeated deterministic operation,
prefer an owner-bound script over recurring manual tool choreography. Record the
candidate with `codex-workflow-design/scripts/New-ScriptAutomationCandidate.ps1`:
require stable inputs, a validation check, measured or observed repeat evidence,
and the least complex supported language. Script trials may automate read-only
or local-reversible steps; higher-authority actions remain explicit controllers
with their existing authorization gates.

Treat scripts as first-class assets rather than disposable implementation
details. Complete global iterations automatically analyze persisted timing
evidence through `codex-workflow-design/scripts/Invoke-ScriptAssetOptimization.ps1`.
The analysis may recommend splitting, merging, refactoring, or selecting a more
suitable supported language. It may automatically apply only function-preserving
read-only or local-reversible changes with a measured baseline, equivalent
verification, and rollback; all other changes remain candidates or require
their existing explicit authority.

Use `Invoke-ComprehensiveResourceLedger.ps1` to join the existing timing ledger
with provider-primary token usage, optional model metadata, process-memory
snapshots, and file-storage snapshots. The ledger must distinguish measured,
partial, and not-measured values, and must record cache-hit and cache-miss
input tokens separately. It must never infer tokens from text or time, and it must not apply
cleanup, model switching, installation, deletion, publication, or production
optimization automatically. Use `Test-ComprehensiveResourceLedger.ps1` for the
deterministic contract check before using the ledger as an optimization input.
When Codex Desktop rollout telemetry is available, use
`Get-CodexRolloutTokenUsage.ps1`: it reads only `session_meta`, `turn_context`,
and `token_count` fields, attributes cumulative counter deltas to the active
Provider/Model, removes duplicate counter events, and derives cache-miss input
as total input minus cached input. It never retains prompts, responses, raw
session content, or credentials. Explicit `-TokenUsagePath` remains the
precedence path for another Provider's redacted usage export.

## Adaptive concise communication

Use the installed `caveman` skill as a presentation-layer compression option,
not as a reasoning, evidence, or verification shortcut. Preserve the user's
language, claims, commands, paths, code, exact errors, authority boundaries,
and verification evidence.

Autonomously choose `caveman-lite` for routine progress updates, low-risk
status summaries, and repetitive global-experience-system work when token
efficiency, context pressure, or long-running iteration overhead is material.
This autonomous choice is local to the response stream; it does not rewrite
durable files, change the user's requested document style, or persist as a
session preference unless the user explicitly asks for caveman mode, brevity,
or lower token use. Use `full`, `ultra`, or wenyan variants only on explicit
user request.

Return to ordinary clear prose for safety warnings, irreversible-action
confirmation, ambiguous multi-step procedures, formal reader-facing documents,
candidate reports, release notes, error reports, user-facing instructions that
depend on order, or any situation where compression would obscure scope or
accountability. Do not rewrite durable memory, source documents, or skills
merely to reduce tokens unless the user separately authorizes that edit and a
before/after review proves no semantic loss.
## Task closeout resource hint

The canonical controller exposes `resource_usage` with the measurement status,
rendered hint and paths to task-scoped JSON and Markdown. Use the hint directly.
Read the detailed ledger when a decision requires its records or recommendations.
Closeout writes the task records and latest snapshots under its output root.

Run `Start-TaskTiming.ps1` at actual task acceptance with a unique TaskId. Pass
that ID to reuse the recorded instant, or pass the host's real `-TaskStartedAt`.
Direct hints can use an explicit timing record or a current pointer matched by
`-TaskId`. Missing provenance leaves task wall clock `not-measured`. A
controller invocation or an unrelated session cannot supply the task start.

For task-scoped closeout, provide `-RolloutPath` only when the rollout is
attributable to that task. Missing counters remain unmeasured. If total input
is known but cached input is absent, preserve the total and mark the cache
split unmeasured.

An isolated `StateRoot` keeps the default controller receipt local. Explicit
`ResourceOutputRoot` opts into closeout and stores its timing records there
unless the caller supplies `TaskTimingRoot`. The isolated controller uses its
own session evidence and skips shared timing-ledger, memory and storage scans.

Honesty contract:
- `measured` is reported only for provider-primary token counters and
  caller-supplied timing; everything else stays `not-measured`.
- Never infer tokens from text or time; never substitute an operation timer
  for a missing task start.
- The hint never retains prompts, responses, raw session content, or
  credentials.
- The user-facing report is Chinese and shows only `总时间` and
  `最大耗时功能元`: total time follows the precedence task wall clock ->
  agent session wall clock -> functional-unit ledger composite; the max unit
  is the observed ledger unit with the largest composite duration among the
  task's mapped units. The JSON keeps the timing layers (agent session,
  controller, operation, task, host worked, client turn sum) for diagnosis;
  layers are never summed together.
- `Test-TaskResourceUsageHint.ps1` verifies the deterministic contract
  (measured fixture totals, honest not-measured cases, Markdown rendering,
  and the privacy boundary).

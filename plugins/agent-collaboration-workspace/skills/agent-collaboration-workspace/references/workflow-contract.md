# Workflow contract

Use this reference for lifecycle-changing requests. The plugin is an entry adapter; `global-experience-agent` remains the only root controller.

| Multica pattern | Codex architecture operation | Rule |
| --- | --- | --- |
| Issue | Work Item / `StartWork` session | Persistent goal and acceptance context. |
| Task | Attempt / Agent turn | One execution record; completion does not finish the Work Item. |
| Agent assignee | `RouteOwner` result | Resolve the smallest registered owner before delegation. |
| Squad leader | Global Experience Agent | Route and dispatch, then stop; do not duplicate child work. |
| Squad member run | `DelegateSubagent` child | Bound write surface, acceptance criteria, and merge verification are mandatory. |
| Member return | `CompleteSubagent` | Record evidence; do not merge automatically. |
| Leader review | `JoinSubagent` | Parent verifies evidence and chooses the merge disposition. |
| Stop | `CancelSubagent` | Preserve history and use the typed lifecycle. |
| Review complete | `CompleteIteration` | Requires acceptance evidence and the final accountable verifier. |

Common access adapter:

```powershell
& 'F:\codex\skills\codex-experience-capture\scripts\Invoke-ExperienceAgentAccess.ps1' `
  -RepositoryRoot 'F:\codex' -Access Resume -SessionId '<session-id>' -Apply
```

Bounded delegation:

```powershell
& 'F:\codex\skills\codex-experience-capture\scripts\New-MinimalAgentPlan.ps1' `
  -RepositoryRoot 'F:\codex' -SessionId '<session-id>' -Goal '<bounded goal>' `
  -AcceptanceCriteria '<checkable result>' -Verification '<parent verifier rule>' `
  -Delegate -Apply
```

When Codex native subagent tools are available, bind the two lifecycles deterministically:

1. Choose a safe `child-id` and persist `DelegateSubagent` with that exact ID.
2. Spawn the native Codex child with `task_name = child-id` and the bounded contract as its prompt.
3. Stop parent implementation and wait for that child; do not create a second child for the same goal.
4. On final output, call `CompleteSubagent` with redacted result evidence.
5. Let the parent verify the evidence, then call `JoinSubagent` with an explicit merge disposition.
6. On cancellation, interrupt the native child first, then call `CancelSubagent`.

If step 2 fails, cancel the durable child and surface an Attention Item. If native collaboration tools are absent, report `dispatch-unavailable`; never present the durable child as a running native Agent.

Use `Invoke-GlobalExperienceAgent.ps1` directly for `CompleteSubagent`, `JoinSubagent`, and `CancelSubagent`, preserving the current interface, authority scope, child ID, result evidence, and verification parameters. Never edit durable state files directly.

Retry only after classifying and repairing the cause. Transport interruption uses the durable restart-required path; after restart, `Resume` precedes `Continue`. Authentication, quota, model, and configuration failures are not blind-retry candidates.

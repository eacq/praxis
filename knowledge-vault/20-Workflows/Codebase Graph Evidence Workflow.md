---
id: workflow-codebase-graph-evidence
type: workflow
status: active
source: codebase-memory-mcp-validation-2026-07-18
verified: true
learning_audience: codex
codex_learning: For repository-scale learning, let the Global Experience Agent warm the canonical F-codex graph, use currently callable codebase-memory-mcp tools for routing evidence, then verify every claim against cited source files before editing or reporting.
---

# Codebase Graph Evidence Workflow

This workflow connects [[Codebase Memory MCP]], [[Experience and Knowledge Architecture]],
[[Verified Experience Promotion]], and [[Project Knowledge Boundary]].

## Flow

1. At project entry, confirm the repository root and current Git head.
2. When the task needs structural evidence or explicitly requests a refresh,
   run the callable `index_repository` tool in fast mode before broad file
   reading. Ordinary local diagnostics use targeted local evidence.
   For the canonical
   Global Experience Agent repository, use `F-codex` for `F:\codex` as the
   required default. Other graphs may coexist only when registered by
   `agent-codebase-memory-policy.json`, selected for the task, and root-bound.
   Reject C-drive auto-discovery, aliases, unregistered projects, and wildcard
   cross-project queries. If the MCP tool is unavailable in the current task,
   record the gap and fall back to local file evidence.
3. Read `get_graph_schema` and `get_architecture` to understand coverage,
   indexed labels, edge types, hotspots, and exclusions.
4. Use `search_code` for policy text, documentation wording, symbols, and
   graph-enriched file/function search.
5. Use `trace_path` for caller/callee, data-flow, or cross-service evidence
   after an exact function name is known.
7. Read the cited files directly before making a behavior claim, changing code,
   or saying something is absent.
8. Record coverage limits when the graph excludes directories, returns
   truncated results, or a search mode misses known evidence.

## Agent self-use contract

The Agent-facing contract is stored in
`config/agent-codebase-memory-policy.json` and appears in the harness state as
`agent_codebase_memory`. Agent callers use it as a resource-selection policy:

- `codex-self-evolution` owns entry refresh and save-point alignment.
- `codex-information-gathering` owns graph evidence interpretation.
- `codex-architecture-iteration` owns any structure-affecting change routed
  from that evidence.
- `scripts/Test-AgentCodebaseMemoryPolicy.ps1` proves that the policy, harness
  state, canonical project name, allowed operations, and source-verification
  boundary stay aligned.

This keeps Codebase Memory usable by any authorized model host that can call the
Agent, while preserving the same authority boundary: graph evidence can select
work, but only source files, tests, and owner gates can prove or mutate work.

## Verification Rule

Graph evidence reduces search cost; it does not replace source verification.
Final answers and durable experience must cite observed graph outputs plus the
source files that confirm them.

## Local Validation

The architecture repository is indexed as `F-codex`. Current MCP tools verify
indexing, schema, architecture overview, graph-enriched text/code search, and
caller tracing. Older references to `search_graph`, `query_graph`, or
`get_code_snippet` are historical unless the current callable registry exposes
them again.

Startup preflight is current when invoking `index_repository` in fast mode for
`F:\codex` as `F-codex` returns status `indexed`, the graph UI reports
`F-codex` healthy, and `scripts/Test-CodebaseMemoryProjectScope.ps1` proves that
the required default is present and every active cached project is registered
and bound to its declared root. Optional registered projects may be inactive.
The same root cannot appear under a second name, including a dated audit name.
The refusal identifies the conflicting registered project. Confirm consumers
and the recovery path before any authorized archival action. Recheck the full
inventory afterward. A filtered sample is only a regression fixture.

Use `F-codex` for repository evidence and `F-codex-gea-current-arch` for
the current Agent. Resolve `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1`
from `config/global-experience-agent-registry.json`, `root_agent.entrypoint`.
`F-codex-gea-memory-lab` is a temporary experiment. `F-codex-gea-runtime-archive`
is read-only history, and `F-codex-gea-runtime` is retired. Consumer and
worktree roots follow the same strict registry checks. The scope validator
can check `-SelectedProject` with `-Purpose Inspect`, `Refresh` or `Runtime`
without starting anything. Lab results require explicit promotion and
independent acceptance.

Codebase Memory is also an optimization plane inside the experience/memory
management lifecycle. It contributes relationship and provenance evidence at
capture and review, indexes hash-bound projections after authoritative commit,
supports hybrid retrieval, proposes consolidation from overlap or contradiction,
traces memory influence during evaluation, and routes verified evolution
proposals. It never accepts, writes, merges, supersedes, deletes, or promotes an
authoritative memory directly; those actions remain with the Experience Service
and their owner, privacy, authority, validation, and rollback gates.

For project delivery, an Agent authority decision precedes MCP retrieval. Once
project, consumer, subject/SID, purpose, memory/tool capability, and expiry are
bound, expose only the minimal authorized and relevant relationship-aware subset
to the project with authoritative IDs/hashes, provenance, freshness, coverage,
exclusions, and lease evidence; never dump all graph matches. If MCP is
unavailable, use the slower authoritative local path and mark it
relationship-degraded. On scoped forget/revoke/expire, suppress the target from
that scope's delivery, cache, materialized context, and fallback while retaining
underlying graph paths by default. Delete relationships and information or
functional units only after a global terminal disposition proves no consumers,
retention duty, rollback/audit need, or future iteration/optimization value.

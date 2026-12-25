---
id: concept-codebase-memory-mcp
type: concept
status: active
source: codebase-memory-mcp-v0.9.0-install-2026-07-18
verified: true
learning_audience: codex
codex_learning: Use codebase-memory-mcp as a local structural codebase index before broad repository reading; verify graph results against source files before making behavior claims.
owner: codex-information-gathering
---

# Codebase Memory MCP

`codebase-memory-mcp` is a local MCP and CLI code-intelligence backend for
repository orientation. It builds a persistent graph of files, sections,
functions, classes, routes, imports, calls, and related structural entities, then
serves graph search and architecture queries to MCP clients.

It connects [[Codebase Graph Evidence Workflow]],
[[Experience and Knowledge Architecture]], [[Integrated Experience Feedback Loop]],
and [[Verified Experience Promotion]] through evidence-first repository learning.

## Installed role

- Owner skill: [[Knowledge System Module]] records the concept;
  `codex-information-gathering` owns task-time use.
- Local installation: external binary retained outside Git, with the Codex MCP
  config pointing to the installed executable.
- Cache boundary: graph databases and tool config stay in local `.codex`
  storage and are not portable knowledge.

## Operating rule

1. At project entry, index or refresh the current repository before broad file
   reading when the MCP tools are exposed in the current Codex task. For the
   Global Experience Agent repository, `F-codex` rooted at `F:\codex` is the
   required default project. Additional projects are supported only through
   the managed project registry and exact root binding.
2. Use the currently exposed callable surface: `index_repository`,
   `get_architecture`, `get_graph_schema`, `search_code`, and `trace_path`.
   Use CLI `list_projects` only for local scope validation and cache cleanup.
3. Treat graph output as routing evidence, not final proof.
4. Open and verify the cited files before claiming behavior, ownership, or
   absence.
5. Use fast mode first for large or heterogeneous repositories; retry fuller
   modes only when semantic or similarity edges are needed.

## Agent self-use policy

The Global Experience Agent now treats Codebase Memory as a registered
structural-evidence resource, not as a parallel memory system or independent
owner. The executable policy lives in
`config/agent-codebase-memory-policy.json` and is exposed by
`agent/40-runtime/Get-AgentHarnessState.ps1` as `agent_codebase_memory`.

The Agent self-use lifecycle is:

1. discover the callable MCP surface before deciding graph evidence is
   unavailable;
2. when the task needs structural evidence or explicitly requests a refresh,
   refresh the default `F-codex` project for `F:\codex`. Select another
   registered project only when the task route requires it;
3. inspect schema and architecture to choose owners and target files;
4. use graph search or trace operations only as routing evidence;
5. open source files and run tests before behavior, ownership, absence, or
   mutation claims;
6. record freshness, coverage limits, verified source evidence, and residual
   risk in the save point or final evidence.

Human, LLM, and internal functional-unit interfaces may consume this graph
evidence under current task authority, but they cannot mutate Agent structure
through it. Only `global-control` may route structure-affecting changes through
`codex-architecture-iteration` and the `agent_structure` gate. Codebase Memory
itself never bypasses owner gates, never creates aliases for `F:\codex`, and
never turns a graph miss into absence proof without source verification.

## Verification

Earlier validation used historical project aliases such as
`codex-operating-architecture` and older callable tools such as `search_graph`,
`query_graph`, and `get_code_snippet`. Those records are retained only as
history. Current Agent-era operation uses `F-codex` as the required default for
`F:\codex` and permits only the additional projects registered by policy. The
currently exposed tool surface is:
`index_repository`, `get_graph_schema`, `get_architecture`, `search_code`, and
`trace_path`.

Current startup preflight is verified by calling `index_repository` for
`F:\codex` with project name `F-codex`, confirming status `indexed`, confirming
the graph UI reports `F-codex` healthy, and running
`scripts/Test-CodebaseMemoryProjectScope.ps1`. The required invariant is that
`F-codex` is present and every active cached project is registered and bound to
its declared root. Optional registered projects may be absent. Node and edge
counts are run evidence, not stable documentation constants.

## Managed project set and transformation channel

The registered project roles are deliberately separate:

- `F-codex` covers the canonical architecture at `F:\codex`. Refresh it when
  the task needs structural evidence or explicitly requests an update.
- `F-codex-gea-current-arch` covers the current Agent under `F:\codex\agent`.
  Resolve `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1` through
  `config/global-experience-agent-registry.json` and its `root_agent.entrypoint`.
- `F-codex-gea-memory-lab` covers temporary on-demand reconstruction inside
  its own root. Candidate schemas, stores, retrieval, ranking and owner
  experiments remain isolated there.
- `F-codex-gea-runtime-archive` provides read-only history. The old
  `F-codex-gea-runtime` identifier is retired. A historical charter or
  cached graph does not select the current runtime.
- Resolve consumer and worktree names and exact paths in `project_registry`.
  Check selection with `scripts/Test-CodebaseMemoryProjectScope.ps1` and
  entrypoint convergence with `scripts/Test-AgentRuntimePathConvergence.ps1`.

The lab has no direct write path to current Agent memory, runtime, or registry.
It may consume only sanitized, hash-bound, read-only snapshots. Promotion into
the runtime project requires migration and rollback evidence, terminology
admission, privacy and non-regression checks, and explicit user authorization.

Codebase Memory participates throughout experience and memory management:
capture linkage, duplicate and applicability hints, provenance/contradiction
review, post-commit projection, relationship-aware retrieval, consolidation
proposals, influence evaluation, and evolution feedback. The retained
discussion-derived experience loop is `discuss -> sanitize/summarize -> review ->
accept -> authoritative write -> indexable projection -> retrieve/evaluate ->
improve`. Raw transcripts, credentials, real SID exports, and mutable writer
databases are excluded. A graph result is optimization evidence, not permission
to write, accept, merge, supersede, delete, or promote memory.

Once the Experience Agent authorizes named memory or tool capabilities for a
project, MCP is the preferred fast delivery path: it returns only the minimal
authorized and relevant subset, plus relationship paths, provenance, hashes,
freshness, coverage, and lease expiry. It never dumps every graph match into the
project context. Local authoritative lookup remains the slower,
relationship-degraded fallback. A scoped forget/revoke/expire decision suppresses
the target from that scope's result, cache, materialized context, and fallback;
underlying graph paths remain by default for other independently authorized
scopes.

Scoped non-delivery is distinct from global deletion. Relationships and an
information or functional unit may be deleted only after an explicit global
terminal disposition proves zero consumers and dependencies across registered
projects, no compatibility or retention duty, no rollback/audit/migration need,
and no plausible future learning or optimization value. The sequence is freeze
new consumers, remove relationships, remove the authoritative unit, refresh
graphs and projections, prove zero references and non-regression, then retain a
tombstone. Any uncertainty resolves to retain, deprecate, or quarantine.

On 2026-07-18, `DeusData/codebase-memory-mcp` was re-reviewed from upstream
source at commit `e678b2b6acb02bc1ab84a854f2df0e1d092f2cc0`. A fast MCP index of
the upstream repository as `deusdata-codebase-memory-mcp` produced 14485 nodes
and 67778 edges, with graph schema labels dominated by functions, files,
modules, variables, fields, sections, routes, classes, folders, interfaces, and
methods. Source and test searches confirmed implementation paths for
`CBM_ALLOWED_ROOT`, `.codebase-memory/graph.db.zst`, `auto_index`, and
`CBM_DIAGNOSTICS`.

This changes the local operating emphasis from "use a graph if present" to
"the Global Experience Agent warms `F-codex`, inspects callable graph evidence
when relevant, records coverage limits, then verifies against source." Security
and portability guidance should mention allowed-root configuration in
less-trusted contexts, keep graph databases local by default, and treat
diagnostics as user-controlled support artifacts rather than durable knowledge.

## Boundary

The tool reads local source and writes local index/config files. Do not commit
its cache databases, local MCP paths, or machine installation records. For the
Global Experience Agent repository, clear C-drive, WindowsApps, external
reference, network-learning, duplicate alias, and unregistered indexes from the
active Codebase Memory cache before full validation; preserve the registered
managed set selected for current work. Restart Codex
tasks after MCP config changes so the server is loaded by the client. If a
project explicitly wants to share `.codebase-memory/graph.db.zst`, require a
separate privacy review and reproducibility reason; otherwise treat it as a
local derived artifact.

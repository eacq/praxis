---
name: codex-self-evolution-mcp-startup-preflight
description: Owner-internal startup preflight for automatically warming available MCP evidence backends, especially codebase-memory-mcp, at project entry.
---

# MCP Startup Preflight

Use this subskill only through the parent `codex-self-evolution` controller at
project entry.

## Purpose

Ensure available MCP evidence backends are actively called early enough to be
useful. Codex MCP server configuration exposes tools to a task, but durable
startup behavior still needs a lifecycle instruction that tells the agent to
invoke the relevant MCP tool before broad repository reading.

## Procedure

Start by deciding whether the task needs dependency, caller, impact, or owner evidence, or explicitly requests a graph refresh. Ordinary questions and single-repository read-only diagnostics without such a need use current context and targeted local evidence. At that entry, skip the graph launcher and the MCP refresh. Apply steps 1–8 when a graph is needed. A healthy UI or matching Git HEAD does not prove freshness. When graph evidence is missing, stale, unavailable or incomplete, refresh through the registered path if callable and verify current source files. Explicit UI, verification, and render entry points retain their launcher behavior.

For a refresh, capture the existing repository artifacts **before** any
launcher or index call. Keep a verified copy in the task's artifact area
when the store exists. A persistence flag alone cannot guarantee that the
repository stays unchanged. Use the registered repository as the working
directory for this read-only check and repeat for each in-scope root.

~~~powershell
$scope = 'F:\codex\scripts\Test-CodebaseMemoryProjectScope.ps1'
$prior = & $scope -RepositoryRoot $PWD.Path -ArtifactState
# After the launcher and index call, compare in the same shell.
& $scope -RepositoryRoot $PWD.Path -ArtifactState -ExpectedState $prior
~~~

If an unchanged workspace is required and preservation is unavailable, use
source evidence. On a mismatch retain both versions, isolate the difference
and restore only the verified effects of this run. Preserve concurrent edits.

1. Before checking the task root, run
   `F:\codex\scripts\Start-CodebaseMemoryGraphUi.ps1 -RepositoryRoot F:\codex -ProjectName F-codex -Port 9749`.
   It is idempotent: reuse an existing local listener rather than starting a
   second UI process, and use the UI service's own `POST /api/index` endpoint
   until `GET /api/project-health?name=F-codex` is healthy. For tasks on the graph path, the graph console
   remains available at `http://127.0.0.1:9749/` with `F-codex` visible.
   `F-codex` is the required default project, not the only project allowed in
   the cache.
2. Always determine whether `codebase-memory-mcp` is callable in the current
   task before deciding to skip graph evidence. When the tool surface is
   deferred or namespaced, inspect the task's callable capability registry; do
   not rely only on the initially displayed static tool list. If callable,
   first call:

   ```text
   index_repository(repo_path="F:\\codex", mode=fast, name="F-codex")
   ```

   This is the automatic structural index of the Global Experience Agent and
   applies when registered F-codex structural evidence is needed. Record the result
   as global-experience startup evidence.
   Keep the MCP auto-index setting disabled. Entry refresh is limited to the registered F-codex route above; do not let the MCP discover or index
   the C-drive Codex installation, Codex home, Agent home, or system roots.
   Inspect or index a C-drive path only when the current task explicitly
   requires host-implementation evidence, then use a temporary task-scoped
   project and delete it at task closeout.
3. Confirm the project root. If it is not a source repository, keep the fresh
   `F-codex` index available and continue normal lifecycle routing.
4. Resolve the requested graph against
   `config/agent-codebase-memory-policy.json.project_registry`. When the
   current project is a registered source repository other than `F:\codex`,
   call `index_repository` only when source-structure evidence is relevant to
   the current task, using the exact callable-contract key `repo_path` (not
   `repository_path`) and:

   ```text
   repo_path=<project-root>
   mode=fast
   name=<stable-project-name>
   ```

   For the canonical Agent repository, use the stable project name `F-codex`;
   do not create aliases such as `codex` or `codex-operating-architecture` for
   the same root. The registered `F-codex-gea-memory-lab` project is task-routed
   and temporary. The current Agent graph is `F-codex-gea-current-arch`.
   `F-codex-gea-runtime-archive` allows historical inspection only.
   `F-codex-gea-runtime` is a retired identifier. Never launch or refresh
   an archive as the current Agent. Use the graph to connect sanitized
   experience capture, review, projection, retrieval, consolidation, evaluation,
   and evolution; it supplies graph evidence but never replaces the Experience
   Service writer. Reject any unregistered project, and do not use wildcard
   cross-project queries.

5. Treat the result as startup evidence: record project name, status, node and
   edge counts, and visible exclusions when they affect confidence.
6. Do not skip opening or indexing an exposed MCP merely because it is absent
   from the initial static list. Ordinary work may proceed without a graph only
   after the callable-capability check confirms the tool is unavailable, or
   when the task has no relevant source-structure question. Record that narrow
   reason, then fall back to `rg`, Git state, and local files.
7. Do not commit MCP cache databases, `.codebase-memory` artifacts, local
   binary paths, or machine-specific MCP config.
8. For architecture, ownership, impact, or absence claims, hand off to
   `codex-information-gathering` and its codebase graph evidence subskill:
   startup indexing routes evidence but does not replace source-file
   verification.

## Evidence Authority

Treat a fresh `codebase-memory-mcp` graph as the high-priority **structural
evidence source** for repository orientation, dependency/caller discovery,
ownership mapping, and impact scoping. Use it before broad unstructured file
reading when its indexed coverage contains the relevant surface.

It is derived evidence, not a replacement authority: current user direction
sets intent and permission; project requirements/workflows and current source
files set the applicable contract and implementation truth; current commands,
tests, and rendered/runtime checks establish behavior. Record node/edge counts
and visible exclusions with any material graph-based conclusion. An omitted,
stale, truncated, or excluded graph surface cannot establish absence; narrow or
refresh the graph and verify the cited source file instead.

## Verification

For the architecture repository, a valid startup preflight is:

```text
index_repository(repo_path="F:\\codex", mode=fast, name="F-codex")
```

The current verification target is not a fixed node or edge count. It is:
`index_repository(repo_path="F:\\codex", mode=fast, name="F-codex")` returns
`status=indexed`, the graph UI reports `F-codex` healthy, and
`scripts/Test-CodebaseMemoryProjectScope.ps1` proves that `F-codex` is present,
every active cached project is registered, and each active project is bound to
its registered root. Optional registered projects may be absent until
activated. Node and edge counts are evidence for the current run, not stable
documentation constants.

## Reconstruction and runtime scope

The registered lab at `F:\codex\projects\gea-memory-reconstruction-lab` may experiment with project-local schemas, storage and retrieval, candidate IDs, internal APIs and owner composition inside the lab root and its registered graph. Its outputs are candidates. Direct writes to live memory, runtime or registry, credential work, raw prompt/session export, publication, Git publication, production registration, unscoped deletion, cross-project writes and automatic promotion require their own authority and are outside the lab exception.

Use `config/global-experience-agent-registry.json` `root_agent.entrypoint` to resolve `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1`. Check `project_registry.current_agent_project` against that directory with `scripts/Test-CodebaseMemoryProjectScope.ps1` and `scripts/Test-AgentRuntimePathConvergence.ps1`. A graph selection grants no execution authority. Use the Experience Service for review and acceptance of sanitized, traceable discussion-derived candidates before exposing eligible projections to the graph. Raw transcripts are outside the memory record contract. Scoped forgetting filters delivered context by default. Deleting graph relationships together with an information or functional unit requires an explicit global terminal disposition demonstrating absence of consumers, retention duties, rollback or audit needs and future iteration value. Retain, deprecate or quarantine when evidence is uncertain.

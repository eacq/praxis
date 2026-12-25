---
name: codex-information-gathering
description: 'Evidence-first: collect and rank files, repos, memory, sessions, docs, APIs, and web sources before a decision. Use when evidence is thin, when diagnosis stalls, or when a claim needs a sourced basis.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-information-gathering"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-information-gathering/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Information Gathering

Use this owner when a decision lacks evidence, diagnosis stalls, a claim needs a source, or repository orientation needs graph evidence. Start with the decision, unresolved question, candidate sources and access boundary. Stop as soon as the evidence settles the acceptance criteria.

## Steps

1. Start with the cheapest relevant workspace file, index, Git state or existing skill. Follow applicable memory checks. Reuse a current result for the same scope and revision. Recheck volatile facts live when inexpensive.
2. For skill audits or a known caller, use discovery, registration and targeted search. For broader repository relationships with `codebase-memory-mcp`, follow [graph evidence](subskills/codebase-graph-evidence/SKILL.md) before broad reads. Use the registered root and graph, check freshness, start fast on large repositories and open the cited locations. Refresh only in the authorized scope. Escalate for needed semantic edges. If unavailable, record the gap and verify from source.
3. With many possible tools, consult the cached catalog in `config/agent-capability-routing-policy.json`, narrow to one owner and expand only when needed. A cache miss is inconclusive. Refresh explicitly or safely in the background. Keep approval-gated capabilities visible and enforce their gates. Choose economy, balanced or full from current cost and quality. Keep higher-cost options available.
4. Collect just enough evidence to check the claim. Rank findings by relevance and reliability. Separate observations, inferences, assumptions and unknowns. Attach paths, commands, dates and confidence so the check can be repeated. Report material gaps and stop at missing authority.

## Local evidence

Before selecting a tool, discard actions outside the authorized scope. Read-only diagnosis uses redacted status or a local dry run. It cannot reset credentials, change providers, install tools, send data or incur charges. Report the observed status precisely. A missing configuration is evidence of a gap. Reserve “unknown” for an inconclusive check.

- Check paths, then search with `rg`. Exit 1 means no match within the searched scope. Exit 2 means error. Fix the cause and rerun before drawing conclusions.
- For a long authorized UTF-8 file, use a targeted search or this skill's `scripts/read_evidence.py` with `--find TEXT --context 2` or `--lines FIRST:LAST`. For a JSON array's Nth element use `--pointer /entries --item N --field code` with the requested position unchanged (first is 1). The result includes the resolved zero-based pointer. Use plain `--pointer` for an explicit JSON Pointer. The helper parses the entire JSON document. Inspect source for exact formatting or numeric precision.
- Follow `next` with `--cursor` and the same selector when the answer depends on unseen text. Partial output cannot prove absence. Recheck changed sources. Exclude private material outside scope. Keep credentials, tokens and cookies out of queries and output.

## Handoffs and verification

The user supplies goals, constraints and authority. The model resolves the owner and presents the evidence. Local GEA keeps save points, verification and rollback. A single result grants no new authority. Select `subskills/imported-codex-home/` through this owner under the same access and source-trust rules. Route repeated failures to `codex-error-feedback` and verified practice changes to `codex-learning`.

For changes to this skill, run `scripts/Test-AgentCodebaseMemoryPolicy.ps1`, `scripts/Test-AgentChunkingRetrieval.ps1`, `scripts/Test-AgentCapabilityRoutingPolicy.ps1` and `python -B scripts/validate_skills.py skills`. Check the helper with `python -B skills/codex-information-gathering/scripts/test_read_evidence.py`.

Use [chunking and retrieval](subskills/chunking-retrieval/SKILL.md) for long sources and [bounded research](subskills/loopx-auto-research/SKILL.md) for an explicitly requested research loop. For search, full text, reading, citations, data and verification, select one imported literature mode. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).

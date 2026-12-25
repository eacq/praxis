---
id: concept-agent-skill-invocation-governance
title: Agent Skill Invocation Governance
type: information-unit
status: active
learning_audience: codex
codex_learning: "Treat mattpocock/skills as a method source for predictable skill invocation: separate human-only orchestration from model-reachable discipline, keep model-visible descriptions trigger-focused, use checkable completion criteria, and bind implementation work to red-capable loops, tracer-bullet slices, and two-axis review."
source: mattpocock/skills
source_commit: ed37663cc5fbef691ddfecd080dff42f7e7e350d
owner: codex-self-evolution
verified: true
verification:
  - scripts/Test-AgentSkillInvocationPolicy.ps1
  - scripts/Test-AgentHarnessContract.ps1
  - scripts/Build-SkillCatalog.ps1
  - scripts/Test-SkillCatalogDrift.ps1
  - scripts/Test-SkillTriggerQuality.ps1
  - scripts/validate.ps1
---

# Agent Skill Invocation Governance

`mattpocock/skills` is useful to the Global Experience Agent as a method
source, not as an installed upstream bundle. The local system already has
owner-routed skills, caller interfaces, tool gates, rollback, and release
validation, so the adopted unit is a policy:
`config/agent-skill-invocation-policy.json`.

## Adopted principle

Skills should make the Agent's process predictable. The local translation is:

- Human-only orchestration stays human-triggered or global-control routed.
- Model-reachable discipline stays small, trigger-focused, and owner-scoped.
- Top-level model-visible owner descriptions stay within the current
  recommended ceiling in `config/agent-skill-invocation-policy.json` unless a
  separately recorded safety boundary justifies the extra text.
- Parent skills behave like specialist Agent entry surfaces: they keep trigger,
  authority, handoff, and exit criteria visible, while branch-only procedure
  moves into owner-internal subskills or linked references.
- Owner-internal subskills are functional units. Split them only for distinct
  triggers, write surfaces, proof loops, reusable procedures, tool gates, or
  artifact lifecycles; merge them back when they restate the parent or cannot
  be independently verified.
- Codex Home imported compatibility wrappers use a shorter generated
  description: they route through the parent owner and never advertise
  themselves as top-level entries. Their `upstream/SKILL.md` files remain
  preserved reference material, not model-visible authority.
- Concept Agents compose existing parent skills and subskills; they never
  create parallel top-level skill authority or bypass owner gates.
- Every state-changing step needs a checkable completion criterion.
- Branch-only reference moves behind a clear context pointer.
- Implementation work prefers red-capable checks, pre-agreed seams, one
  vertical slice at a time, and review against both standards and spec.

## Local mapping

- User-invoked upstream flows map to `human` or `global-control` interfaces.
  They can route work but do not become autonomous model triggers.
- Model-invoked upstream discipline maps to owner-internal functional units
  that an LLM or internal unit may select when the task contract fits.
- Learned capabilities should be admitted as autonomous-selectable units by
  default when their triggers, negative triggers, cost, verifier, and authority
  boundary are recorded. The resulting capability plan is a routing decision,
  never an authority grant.
- Router behavior maps to `codex-self-evolution` and requirement/workflow
  owners. The router orients and selects; gated side effects still return to
  their owner gates.
- Tracer-bullet ticketing maps to `codex-workflow-design`: each slice must be
  independently verifiable and declare blocking edges. Wide refactors use
  expand-contract batches instead of pretending every change can be vertical.
- TDD and diagnosing-bugs map to `codex-task-execution` and
  `codex-error-feedback`: a red-capable seam or loop is the proof surface.
- Two-axis review maps to `codex-architecture-iteration`: standards and spec
  are reported separately so one cannot mask the other.

## Rejected or deferred

The upstream skill files, plugin flow, external issue-tracker setup, and
unconditional parallel review agents are not installed by default. They would
create overlapping discovery surfaces and external state changes. Future
installation requires the normal tool, credential, publication, and owner gates.

## Three-party contract and derived surfaces

The [collaboration contract](../../skills/codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority)
defines the shared roles once. Each owner adds its own triggers and safety
boundary. An enabled skill may still be absent from the initial directory.
Follow [[Subskill Packaging Boundary]] to check explicit calls and parent
routing. Test both a normal request and a named call after a fresh load.

Three derived checks guard the owner surface:

- `docs/SKILL-CATALOG.md` is generated from owner frontmatter by
  `scripts/Build-SkillCatalog.ps1`; `scripts/Test-SkillCatalogDrift.ps1` fails
  when the checked-in view is stale.
- `docs/skill-trigger-cases.md` is the trigger regression corpus: each owner has
  positive queries and near-miss negatives. `scripts/Test-SkillTriggerQuality.ps1`
  checks corpus shape, description uniqueness, and the description contract.
- `scripts/validate_skills.py` enforces owner frontmatter: the six metadata keys,
  a single-line description of at most 240 characters with `Use when` branches,
  and a 180-line body budget that pushes detail into `references/`.

## Links

- [[Global Experience System]]
- [[Information and Functional Unit Principle]]
- [[Agent Loop System]]
- [[Learning Governance]]

## Functional units

- `config/agent-skill-invocation-policy.json`
- `scripts/Test-AgentSkillInvocationPolicy.ps1`
- `skills/codex-self-evolution/SKILL.md`
- `skills/codex-learning/SKILL.md`
- `skills/codex-architecture-iteration/SKILL.md`

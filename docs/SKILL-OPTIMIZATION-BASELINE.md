# Skill Optimization Baseline

The following measurements, draft descriptions and assignment rules belong to an earlier review. The historical sample included 23 repository owners and three DSH-local entries. It does not describe the current installation.

Use the generated [skill catalog](SKILL-CATALOG.md) for current owner descriptions and counts, [package dependencies](SKILL-DEPENDENCIES.md) for branch availability, and [the matched comparison guide](CONTEXT-EFFICIENCY.md) for acceptance. A reduction in bytes alone does not establish a gain. Owner validation checks up to 180 nonblank body lines and a single-line description of up to 240 characters. Those limits are ceilings. Nested entries share the frontmatter checks without inheriting owner-only layout requirements.

## Original measurements

| Owner | Bytes | Lines | Description chars |
|---|---|---|---|
| codex-self-evolution | 14136 | 218 | 176 |
| codex-git-operations | 12467 | 129 | 129 |
| codex-experience-capture | 12302 | 182 | 128 |
| codex-error-feedback | 10699 | 177 | 136 |
| codex-architecture-iteration | 10176 | 147 | 131 |
| codex-learning | 8912 | 119 | 125 |
| codex-image-workflow | 7831 | 94 | 124 |
| codex-file-organization | 7085 | 26 | 122 |
| codex-exact-word-layout | 7080 | 124 | 118 |
| codex-text-style | 6926 | 91 | 130 |
| codex-runtime-environments | 6652 | 70 | 114 |
| codex-office-cli | 6237 | 133 | 125 |
| codex-conversation-continuity | 5497 | 115 | 132 |
| codex-skill-packaging | 5222 | 87 | 118 |
| codex-skill-portability | 4392 | 82 | 121 |
| codex-workflow-design | 4265 | 53 | 121 |
| codex-task-execution | 3739 | 60 | 125 |
| codex-requirement-authoring | 3371 | 58 | 139 |
| codex-knowledge-system | 3280 | 51 | 119 |
| codex-tool-installation | 2972 | 42 | 120 |
| codex-information-gathering | 2333 | 38 | 136 |
| codex-project-optimization | 2089 | 41 | 128 |
| codex-credential-management | 2027 | 35 | 118 |

Canonical totals: 149,690 bytes, 2,172 lines, 2,935 description characters.
DSH-local: `codex-review` 1,596 bytes / 39 lines; `eac-desktop-tips` 2,829 bytes /
22 lines; `hatch-pet` 86,445 bytes / 924 lines.

## Historical constraints for the original batch

Do not change machine identifiers, folder names, script paths, or owner counts.
Annotation: the canonical surface stays at exactly 23 owners because
`module-registry.json`, `Test-AgentSkillInvocationPolicy.ps1`, and
`validate.ps1` compare the two enumerations.

Description: one line, at most 240 characters, no angle brackets, no `TODO`
marker, no marketing words. Keep the leading word first and one trigger branch
per distinct condition.

Body: at most 180 lines per canonical `SKILL.md`. Reference material moves to
`references/<topic>.md` inside the same owner and is linked one level deep only.

Encoding: UTF-8 without BOM, no placeholder words such as unfinished TODO.

The original batch tracked the following literal strings. Check current validators and callers before relying on this historical list.

- `skills/codex-self-evolution/SKILL.md`: `executable Agent model`,
  `does not create public access`, `require Pi`, `load arbitrary extensions`,
  `delegation expand authority`, `TERMINOLOGY-ADMISSION-GATE`,
  `SKILL-TERMINOLOGY.md`, `canonical`, `codex-experience-capture`,
  `codex-architecture-iteration`, `codex-workflow-design`
- `skills/codex-experience-capture/SKILL.md`: `TERMINOLOGY-ADMISSION-GATE`,
  `SKILL-TERMINOLOGY.md`, `canonical`, `codex-knowledge-system`,
  `codex-image-workflow`
- `skills/codex-workflow-design/SKILL.md`: `New-WorkflowLearningRecord`,
  `workflow-error-review`
- `skills/codex-file-organization/SKILL.md`:
  `Invoke-FileOrganizationLifecycle`, `New-FileOrganizationBackup`, `merge`, `split`
- `skills/codex-requirement-authoring/SKILL.md`: `docs\SKILL-TERMINOLOGY.md`
- `skills/codex-architecture-iteration/SKILL.md`: `TERMINOLOGY-ADMISSION-GATE`
- `skills/codex-learning/SKILL.md`: `TERMINOLOGY-ADMISSION-GATE`
- `skills/codex-tool-installation/SKILL.md`: `TERMINOLOGY-ADMISSION-GATE`
- `skills/codex-skill-packaging/SKILL.md`: `TERMINOLOGY-ADMISSION-GATE`

Owner-internal subskills, imported wrappers, and `upstream/` material are out of
scope and must not be edited.

## Earlier target descriptions

Use these strings exactly in the `description` field.

- `codex-self-evolution`: Tracer-bullet start: route work through lifecycle, owner, and resource gates, then close with verification. Use when starting or resuming a task, when work needs an owner route, or when an Agent iteration must be validated.
- `codex-information-gathering`: Evidence-first: collect and rank files, repos, memory, sessions, docs, APIs, and web sources before a decision. Use when evidence is thin, when diagnosis stalls, or when a claim needs a sourced basis.
- `codex-requirement-authoring`: Requirement brief: turn an unclear request into goals, assumptions, acceptance criteria, constraints, and a task. Use when the request is vague, scope is contested, or acceptance criteria are missing.
- `codex-task-execution`: Tracer-bullet execution: smallest coherent change, proven by the narrowest check. Use when a change is ready to build, a fix needs a red-capable check, or a completion claim needs evidence.
- `codex-workflow-design`: Decision tickets: split foggy work into named slices with blocking edges, checkpoints, and recovery. Use when work spans sessions, sequencing is unclear, or a repeatable workflow must be designed.
- `codex-credential-management`: Credential workflow: configure, diagnose, and rotate auth for APIs, CLIs, browsers, and local tools without printing secrets. Use when auth fails, a provider route changes, or a token needs rotation.
- `codex-git-operations`: Git control: diagnose roots, branches, commits, merges, tags, releases, remotes, pushes, and PRs safely. Use when Git state is unclear, a release must be published, or history needs repair.
- `codex-image-workflow`: Visual plan: generate, convert, host, embed, validate, and retire diagrams, screenshots, and figure assets. Use when a document needs visuals, image assets must be optimized, or a figure needs render verification.
- `codex-file-organization`: Storage layout: plan, preview, and apply privacy-aware folder organization, inventories, and renames. Use when files are scattered, storage grows unbounded, or a layout change must be previewed first.
- `codex-tool-installation`: Tool gates: install, update, configure, and verify skills, plugins, CLIs, dependencies, and PATH. Use when a tool is missing, a version must change, or an install needs pre/post verification.
- `codex-office-cli`: Office artifacts: create, inspect, render, and edit Word, Excel, and PowerPoint through OfficeCLI and optional MCP. Use when the deliverable is a document, sheet, or deck, or layout needs rendered inspection.
- `codex-experience-capture`: Experience unit: capture, deduplicate, validate, and promote lessons from sessions, milestones, failures, and handoffs. Use when work yields a reusable lesson, a failure repeats, or a candidate lesson needs promotion.
- `codex-project-optimization`: Project lifecycle: initialize and reconcile requirements, workflows, experience, retrospectives, and pending events. Use when a project starts, drifts from its recorded state, or needs a lifecycle checkpoint.
- `codex-architecture-iteration`: Architecture decisions: evidence-backed add, merge, split, deprecate, revise, or release of modules and contracts. Use when boundaries are contested, a merge or split is proposed, or two review axes must stay separate.
- `codex-learning`: Study loop: learn tools, repositories, workflows, docs, and failures, then convert verified findings into practice. Use when adopting an unfamiliar system, docs disagree with behavior, or a lesson must become a change.
- `codex-skill-packaging`: Skill packaging: create, update, consolidate, validate, install, and document reusable skills and owner-routed collections. Use when a skill is added or revised, skills overlap, or packaging must pass validation.
- `codex-knowledge-system`: Linked knowledge: maintain knowledge records, indexes, graphs, review cards, and derived views. Use when a fact must be stored once and linked, when derived views drift, or when knowledge needs a review pass.
- `codex-conversation-continuity`: Conversation catalog: build and query provider-independent local conversation history. Use when a prior task is missing after a switch, a topic must be recovered, or history needs indexing.
- `codex-runtime-environments`: Runtime environment: create, select, reproduce, and audit Python, PowerShell, CMD, dependency, and launcher setups. Use when an environment drifts, a script needs a reproducible interpreter, or dependencies need auditing.
- `codex-error-feedback`: Error feedback: turn failures, wrong results, and repeats into redacted repair reports and verified lessons. Use when a failure recurs, a result is wrong, or a fix needs a recurrence fingerprint.
- `codex-skill-portability`: Skill portability: separate reusable workflow from machine, provider, account, and path assumptions. Use when sharing a skill, first-use setup leaks in, or a clone fails elsewhere.
- `codex-exact-word-layout`: Layout fidelity: repair exact-format Word content, pagination, sections, headers, captions, references, and pages. Use when a DOCX must match a layout, pagination breaks, or rendered output needs verification.
- `codex-text-style`: Prose revision: revise Chinese, English, or bilingual academic prose, translations, captions, and reviewer responses. Use when prose needs polishing without meaning change, a translation must be checked, or a response must stay sourced.
- `codex-review`: Review pass: run a non-interactive Codex-style code review over a working tree, staged changes, commit, or base branch. Use when a diff needs prioritized findings, a change nears merge, or a review must name blockers.
- `eac-desktop-tips`: EAC desktop help: explain client features such as background running, rollback, plugin market, pets, skills, and MCP. Use when a user asks where a setting lives or why behavior differs.
- `hatch-pet`: Animated pet build: create, repair, and package Codex-compatible v2 pets from art, prompts, or brand cues. Use when a pet is requested, repair is needed, or a spritesheet must be assembled and QA'd.

## Frontmatter template

```yaml
---
name: codex-task-execution
description: Tracer-bullet execution: smallest coherent change, proven by the narrowest check. Use when a change is ready to build, a fix needs a red-capable check, or a completion claim needs evidence.
license: Internal repository terms; see README.md.
metadata:
  owner: codex-task-execution
  capability_kind: owner-skill
  invocation_class: model-invoked
  version: "2"
  entry: skills/codex-task-execution/SKILL.md
  verification: scripts/validate.ps1
---
```

`codex-self-evolution` uses `capability_kind: skill-invocation-governance`.
Keep every metadata value a quoted string.

## Body skeleton

```markdown
# <Owner Title>

## Route here when
<two to four trigger branches, no restating of the description>

## Inputs and outputs
<minimum inputs; produced artifact or evidence>

## Steps
1. <action> — <checkable completion condition>
2. ...

## Three-party contract
| Party | Provides | Does not carry |
|---|---|---|
| User | Goal, constraints, authority, acceptance, preferences, in Chinese or English | Owning skill names, script paths, or internal routing details |
| Model | Normalizes the request into a task contract, routes to one owner, gathers evidence, states the handoff | Treating a candidate lesson or tool name as authority |
| Local GEA | Save points, candidate experience, verification records, rollback boundary | Rewriting global behavior after a single success |

## Context pointers
- `<references/topic.md>` — <when to read it>
- `<subskills/...>` — <when to enter it>

## Stop conditions and authority
<what must stop the run; what needs explicit authority>

## Verification
<the narrowest command or evidence that proves completion>
```

Preserve useful owner-specific sections only when they are referenced by an
existing test, script, or downstream skill.

## Historical teammate verification

The original reviewer used the following checks. Today the repository validator counts nonblank body lines directly.

```powershell
python F:\codex\scripts\validate_skills.py F:\codex\skills
$p = 'F:\codex\skills\codex-<owner>\SKILL.md'
(Get-Content $p).Count              # historical size comparison only
(Get-Content $p -Raw).Length        # sanity check only
Select-String -Path $p -Pattern '<each mandatory string>' -SimpleMatch
```

That assignment restricted reviewers to their assigned folder. Current work follows the active project instructions and the authorized scope.

## 中文说明

本页保存初次优化时的测量条件、草案和历史约束。当前能力与入口请核对最新技能目录，旧基线只能用于同条件对照。

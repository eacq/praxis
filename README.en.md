# Codex Global Experience Agent

[中文说明](README.md) · [Skill map](#how-the-skills-connect) · [Browse by task](docs/catalog.md) · [Troubleshoot](docs/troubleshooting/README.md)

**Praxis 1.0 · 知行**　[Current version 1.0.0.0](docs/release-notes/praxis-v1.0.0.0.md) · [Changelog](CHANGELOG.md)

Reuse tested approaches across local Codex projects. For example, when you search prior work in a batch, a script reads the history once, combines duplicate queries and restores the original order. If local tools leave a gap, the agent can compare maintained public approaches before building a new solution.

## Try a read-only lookup

Open PowerShell at the repository root. This example uses Python 3.12 with PyYAML. It works before you install any global skills.

```powershell
$find = 'skills/codex-skill-packaging/scripts/skill_discovery.py'
python -I -B -X utf8 $find --lookup codex-autoresearch
```

Look for `entry`. The old name resolves to [outcome-directed-iteration](skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md), owned by `codex-self-evolution`. The lookup returns a path and leaves the skill unexecuted. Use `--owner codex-self-evolution` in place of the last two arguments to list related entries.

## Choose a starting point

| Goal | Guide |
|---|---|
| Call the tools from another project | [Batch example](docs/release-notes/praxis-v1.0.0.0.md#use-from-another-project) |
| Find skills, templates and requirements | [Skill catalog](docs/SKILL-CATALOG.md) · [Dependencies and alternatives](docs/SKILL-DEPENDENCIES.md) |
| Turn repeated work into a script | [Workflow reuse and timing](docs/WORKFLOW-REUSE.md) |
| Review prior decisions, override them or track results | [History and reuse](docs/HISTORY-AND-REUSE.md) |
| Check a document, an illustration or a source location | [Document evidence](docs/DOCUMENT-EVIDENCE.md) |

## How the skills connect

[Open the full-size map](docs/assets/praxis/network-en.png) · [Browse all handoffs and branches by number](docs/SKILL-NETWORK.md)

![The 23 owners have 50 directed handoffs across control, evidence, delivery and platform. Each node lists its ID and on-demand count.](docs/assets/praxis/network-en.png)

For example, [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) can send a brief to [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow). The checked image can go straight back or travel with its provenance to [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli). Arrows show available handoffs. Each task uses only the routes it needs.

<!-- BEGIN MANAGED BLOCK: skill-explorer -->
**Explore handoffs here**　Expand a group, then a skill. Follow a recipient to its branch list.

<details>
<summary><b>Control</b>　Self-evolution · Requirements · Workflow design · Task execution · Architecture</summary>

<details>
<summary>01 Self-evolution　1 in · 1 out · 9 on demand</summary>

[`codex-self-evolution`](skills/codex-self-evolution/SKILL.md) · [01 Self-evolution](docs/SKILL-NETWORK.md#01-codex-self-evolution)

| Direction | Skill | Handoff |
|---|---|---|
| From | [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | verified architecture decision |
| To | [21 Project setup](docs/SKILL-NETWORK.md#21-codex-project-optimization) | project-entry state |

</details>

<details>
<summary>02 Requirements　3 in · 2 out · 3 on demand</summary>

[`codex-requirement-authoring`](skills/codex-requirement-authoring/SKILL.md) · [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring)

| Direction | Skill | Handoff |
|---|---|---|
| From | [08 Continuity](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | bounded context |
| From | [06 Research](docs/SKILL-NETWORK.md#06-codex-information-gathering) | ranked evidence bundle |
| From | [21 Project setup](docs/SKILL-NETWORK.md#21-codex-project-optimization) | project requirements surface |
| To | [06 Research](docs/SKILL-NETWORK.md#06-codex-information-gathering) | evidence questions |
| To | [03 Workflow design](docs/SKILL-NETWORK.md#03-codex-workflow-design) | normalized requirement brief |

</details>

<details>
<summary>03 Workflow design　2 in · 2 out · 2 on demand</summary>

[`codex-workflow-design`](skills/codex-workflow-design/SKILL.md) · [03 Workflow design](docs/SKILL-NETWORK.md#03-codex-workflow-design)

| Direction | Skill | Handoff |
|---|---|---|
| From | [07 Learning](docs/SKILL-NETWORK.md#07-codex-learning) | adapted method record |
| From | [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | normalized requirement brief |
| To | [19 Environments](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | runtime requirements |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | owner handoff chain |

</details>

<details>
<summary>04 Task execution　9 in · 6 out · 16 on demand</summary>

[`codex-task-execution`](skills/codex-task-execution/SKILL.md) · [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution)

| Direction | Skill | Handoff |
|---|---|---|
| From | [18 Install tools](docs/SKILL-NETWORK.md#18-codex-tool-installation) | installation proof |
| From | [03 Workflow design](docs/SKILL-NETWORK.md#03-codex-workflow-design) | owner handoff chain |
| From | [11 Error feedback](docs/SKILL-NETWORK.md#11-codex-error-feedback) | verified repair path |
| From | [15 Text style](docs/SKILL-NETWORK.md#15-codex-text-style) | constraint-preserving revision |
| From | [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow) | verified visual asset |
| From | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | validated Office artifact or Document/Chunk parse record |
| From | [12 Word layout](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | render-verified DOCX |
| From | [19 Environments](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | environment proof |
| From | [17 Credentials](docs/SKILL-NETWORK.md#17-codex-credential-management) | redacted provider route |
| To | [15 Text style](docs/SKILL-NETWORK.md#15-codex-text-style) | text delivery brief |
| To | [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow) | visual delivery brief |
| To | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | office operation brief or document parse request |
| To | [12 Word layout](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | exact-layout brief |
| To | [11 Error feedback](docs/SKILL-NETWORK.md#11-codex-error-feedback) | failed proving check |
| To | [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture) | verified deliverable evidence |

</details>

<details>
<summary>05 Architecture　4 in · 1 out · 0 on demand</summary>

[`codex-architecture-iteration`](skills/codex-architecture-iteration/SKILL.md) · [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration)

| Direction | Skill | Handoff |
|---|---|---|
| From | [23 Portability](docs/SKILL-NETWORK.md#23-codex-skill-portability) | portability boundary evidence |
| From | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | linked topology evidence |
| From | [07 Learning](docs/SKILL-NETWORK.md#07-codex-learning) | owner-fit comparison |
| From | [16 File handling](docs/SKILL-NETWORK.md#16-codex-file-organization) | replacement and rollback proof |
| To | [01 Self-evolution](docs/SKILL-NETWORK.md#01-codex-self-evolution) | verified architecture decision |

</details>

</details>

<details>
<summary><b>Evidence</b>　Research · Learning · Continuity · Capture · Knowledge · Error feedback</summary>

<details>
<summary>06 Research　1 in · 2 out · 27 on demand</summary>

[`codex-information-gathering`](skills/codex-information-gathering/SKILL.md) · [06 Research](docs/SKILL-NETWORK.md#06-codex-information-gathering)

| Direction | Skill | Handoff |
|---|---|---|
| From | [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | evidence questions |
| To | [07 Learning](docs/SKILL-NETWORK.md#07-codex-learning) | capability-gap evidence |
| To | [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | ranked evidence bundle |

</details>

<details>
<summary>07 Learning　2 in · 2 out · 3 on demand</summary>

[`codex-learning`](skills/codex-learning/SKILL.md) · [07 Learning](docs/SKILL-NETWORK.md#07-codex-learning)

| Direction | Skill | Handoff |
|---|---|---|
| From | [06 Research](docs/SKILL-NETWORK.md#06-codex-information-gathering) | capability-gap evidence |
| From | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | known-method context |
| To | [03 Workflow design](docs/SKILL-NETWORK.md#03-codex-workflow-design) | adapted method record |
| To | [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | owner-fit comparison |

</details>

<details>
<summary>08 Continuity　2 in · 1 out · 0 on demand</summary>

[`codex-conversation-continuity`](skills/codex-conversation-continuity/SKILL.md) · [08 Continuity](docs/SKILL-NETWORK.md#08-codex-conversation-continuity)

| Direction | Skill | Handoff |
|---|---|---|
| From | [21 Project setup](docs/SKILL-NETWORK.md#21-codex-project-optimization) | lifecycle scaffold |
| From | [20 Git operations](docs/SKILL-NETWORK.md#20-codex-git-operations) | repository checkpoint |
| To | [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | bounded context |

</details>

<details>
<summary>09 Capture　3 in · 2 out · 7 on demand</summary>

[`codex-experience-capture`](skills/codex-experience-capture/SKILL.md) · [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture)

| Direction | Skill | Handoff |
|---|---|---|
| From | [20 Git operations](docs/SKILL-NETWORK.md#20-codex-git-operations) | Git milestone evidence |
| From | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | document parse validation result |
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | verified deliverable evidence |
| To | [11 Error feedback](docs/SKILL-NETWORK.md#11-codex-error-feedback) | unexpected-result candidate |
| To | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | verified experience |

</details>

<details>
<summary>10 Knowledge　3 in · 3 out · 10 on demand</summary>

[`codex-knowledge-system`](skills/codex-knowledge-system/SKILL.md) · [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system)

| Direction | Skill | Handoff |
|---|---|---|
| From | [11 Error feedback](docs/SKILL-NETWORK.md#11-codex-error-feedback) | verified repair lesson |
| From | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | validated Document/Chunk parse record |
| From | [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture) | verified experience |
| To | [22 Packaging](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | governing knowledge |
| To | [07 Learning](docs/SKILL-NETWORK.md#07-codex-learning) | known-method context |
| To | [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | linked topology evidence |

</details>

<details>
<summary>11 Error feedback　2 in · 2 out · 4 on demand</summary>

[`codex-error-feedback`](skills/codex-error-feedback/SKILL.md) · [11 Error feedback](docs/SKILL-NETWORK.md#11-codex-error-feedback)

| Direction | Skill | Handoff |
|---|---|---|
| From | [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture) | unexpected-result candidate |
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | failed proving check |
| To | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | verified repair lesson |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | verified repair path |

</details>

</details>

<details>
<summary><b>Delivery</b>　Word layout · Images · Office CLI · Text style · File handling</summary>

<details>
<summary>12 Word layout　2 in · 2 out · 2 on demand</summary>

[`codex-exact-word-layout`](skills/codex-exact-word-layout/SKILL.md) · [12 Word layout](docs/SKILL-NETWORK.md#12-codex-exact-word-layout)

| Direction | Skill | Handoff |
|---|---|---|
| From | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | structured office artifact |
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | exact-layout brief |
| To | [16 File handling](docs/SKILL-NETWORK.md#16-codex-file-organization) | render-verified deliverable |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | render-verified DOCX |

</details>

<details>
<summary>13 Images　2 in · 2 out · 14 on demand</summary>

[`codex-image-workflow`](skills/codex-image-workflow/SKILL.md) · [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow)

| Direction | Skill | Handoff |
|---|---|---|
| From | [15 Text style](docs/SKILL-NETWORK.md#15-codex-text-style) | visual handoff brief |
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | visual delivery brief |
| To | [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli) | visual asset and provenance |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | verified visual asset |

</details>

<details>
<summary>14 Office CLI　2 in · 4 out · 12 on demand</summary>

[`codex-office-cli`](skills/codex-office-cli/SKILL.md) · [14 Office CLI](docs/SKILL-NETWORK.md#14-codex-office-cli)

| Direction | Skill | Handoff |
|---|---|---|
| From | [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow) | visual asset and provenance |
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | office operation brief or document parse request |
| To | [12 Word layout](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | structured office artifact |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | validated Office artifact or Document/Chunk parse record |
| To | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | validated Document/Chunk parse record |
| To | [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture) | document parse validation result |

</details>

<details>
<summary>15 Text style　1 in · 2 out · 20 on demand</summary>

[`codex-text-style`](skills/codex-text-style/SKILL.md) · [15 Text style](docs/SKILL-NETWORK.md#15-codex-text-style)

| Direction | Skill | Handoff |
|---|---|---|
| From | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | text delivery brief |
| To | [13 Images](docs/SKILL-NETWORK.md#13-codex-image-workflow) | visual handoff brief |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | constraint-preserving revision |

</details>

<details>
<summary>16 File handling　1 in · 2 out · 0 on demand</summary>

[`codex-file-organization`](skills/codex-file-organization/SKILL.md) · [16 File handling](docs/SKILL-NETWORK.md#16-codex-file-organization)

| Direction | Skill | Handoff |
|---|---|---|
| From | [12 Word layout](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | render-verified deliverable |
| To | [20 Git operations](docs/SKILL-NETWORK.md#20-codex-git-operations) | rollback-ready file state |
| To | [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | replacement and rollback proof |

</details>

</details>

<details>
<summary><b>Platform</b>　Credentials · Install tools · Environments · Git operations · Project setup · Packaging · Portability</summary>

<details>
<summary>17 Credentials　1 in · 2 out · 4 on demand</summary>

[`codex-credential-management`](skills/codex-credential-management/SKILL.md) · [17 Credentials](docs/SKILL-NETWORK.md#17-codex-credential-management)

| Direction | Skill | Handoff |
|---|---|---|
| From | [19 Environments](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | runtime provider boundary |
| To | [18 Install tools](docs/SKILL-NETWORK.md#18-codex-tool-installation) | redacted capability state |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | redacted provider route |

</details>

<details>
<summary>18 Install tools　1 in · 2 out · 0 on demand</summary>

[`codex-tool-installation`](skills/codex-tool-installation/SKILL.md) · [18 Install tools](docs/SKILL-NETWORK.md#18-codex-tool-installation)

| Direction | Skill | Handoff |
|---|---|---|
| From | [17 Credentials](docs/SKILL-NETWORK.md#17-codex-credential-management) | redacted capability state |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | installation proof |
| To | [19 Environments](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | installed executable boundary |

</details>

<details>
<summary>19 Environments　2 in · 2 out · 0 on demand</summary>

[`codex-runtime-environments`](skills/codex-runtime-environments/SKILL.md) · [19 Environments](docs/SKILL-NETWORK.md#19-codex-runtime-environments)

| Direction | Skill | Handoff |
|---|---|---|
| From | [03 Workflow design](docs/SKILL-NETWORK.md#03-codex-workflow-design) | runtime requirements |
| From | [18 Install tools](docs/SKILL-NETWORK.md#18-codex-tool-installation) | installed executable boundary |
| To | [17 Credentials](docs/SKILL-NETWORK.md#17-codex-credential-management) | runtime provider boundary |
| To | [04 Task execution](docs/SKILL-NETWORK.md#04-codex-task-execution) | environment proof |

</details>

<details>
<summary>20 Git operations　2 in · 2 out · 2 on demand</summary>

[`codex-git-operations`](skills/codex-git-operations/SKILL.md) · [20 Git operations](docs/SKILL-NETWORK.md#20-codex-git-operations)

| Direction | Skill | Handoff |
|---|---|---|
| From | [16 File handling](docs/SKILL-NETWORK.md#16-codex-file-organization) | rollback-ready file state |
| From | [22 Packaging](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | validated discovery interface |
| To | [09 Capture](docs/SKILL-NETWORK.md#09-codex-experience-capture) | Git milestone evidence |
| To | [08 Continuity](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | repository checkpoint |

</details>

<details>
<summary>21 Project setup　2 in · 2 out · 0 on demand</summary>

[`codex-project-optimization`](skills/codex-project-optimization/SKILL.md) · [21 Project setup](docs/SKILL-NETWORK.md#21-codex-project-optimization)

| Direction | Skill | Handoff |
|---|---|---|
| From | [01 Self-evolution](docs/SKILL-NETWORK.md#01-codex-self-evolution) | project-entry state |
| From | [23 Portability](docs/SKILL-NETWORK.md#23-codex-skill-portability) | first-use profile |
| To | [08 Continuity](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | lifecycle scaffold |
| To | [02 Requirements](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | project requirements surface |

</details>

<details>
<summary>22 Packaging　1 in · 2 out · 1 on demand</summary>

[`codex-skill-packaging`](skills/codex-skill-packaging/SKILL.md) · [22 Packaging](docs/SKILL-NETWORK.md#22-codex-skill-packaging)

| Direction | Skill | Handoff |
|---|---|---|
| From | [10 Knowledge](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | governing knowledge |
| To | [23 Portability](docs/SKILL-NETWORK.md#23-codex-skill-portability) | validated skill package |
| To | [20 Git operations](docs/SKILL-NETWORK.md#20-codex-git-operations) | validated discovery interface |

</details>

<details>
<summary>23 Portability　1 in · 2 out · 0 on demand</summary>

[`codex-skill-portability`](skills/codex-skill-portability/SKILL.md) · [23 Portability](docs/SKILL-NETWORK.md#23-codex-skill-portability)

| Direction | Skill | Handoff |
|---|---|---|
| From | [22 Packaging](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | validated skill package |
| To | [05 Architecture](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | portability boundary evidence |
| To | [21 Project setup](docs/SKILL-NETWORK.md#21-codex-project-optimization) | first-use profile |

</details>

</details>

[Download the interactive map](https://github.com/eacq/codex-operating-architecture/raw/refs/heads/main/docs/skill-map.html) · [View the file](docs/skill-map.html). Open the saved HTML in a browser to search, zoom and highlight connections. The standalone controls are in Chinese.
<!-- END MANAGED BLOCK: skill-explorer -->

## How it works

![Start locally. Compare external options if needed. Build missing steps and verify the result before reuse.](docs/assets/praxis/workflow-en.png)

1. **Check local evidence.** Read project rules, verified lessons and available tools. Ordinary questions can be answered directly. Tasks that need continuity can save progress.
2. **Load skills on demand.** The standard catalog exposes 23 owners, with 136 entries available on demand and two compatibility redirects. Explicitly disabled skills stay disabled.
3. **Identify the gap.** If local options fall short, compare maintained projects and methods within the authorized scope. Scripts handle repeatable steps and return enough evidence for review.
4. **Evaluate the result.** Compare the outcome with the task's acceptance criteria. Record what passed, partially passed, failed or remains unverified. You can override automatic classifications. Project-specific experience stays local until independent evidence supports reuse.

## Measure an improvement

Check answer quality, evidence and permissions before comparing speed and cost. Include retries and failed attempts. Leave missing usage unknown. Bytes and elapsed time cannot establish token savings. See [context efficiency](docs/CONTEXT-EFFICIENCY.md), [task evidence](skills/codex-task-execution/references/task-evidence.md) and [module checks](docs/LOCAL-UNIT-CHECKS.md).

Browse the [runtime and directories](agent/README.md), check the [current iteration](docs/ITERATION-STATUS.md) or follow the [change review process](skills/codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission).

<details>
<summary>Skill discovery and batch lookup</summary>

Each tick represents one [catalog entry](docs/SKILL-CATALOG.md). Follow redirects and open only the branch you need.

![The catalog has 23 default entries, 136 on-demand branches and two redirects. Each tick represents one entry.](docs/assets/praxis/skills-en.png)

In the [cross-project example](docs/release-notes/praxis-v1.0.0.0.md), the first and third questions are identical. The batch query looks up each distinct question once, then returns all three answers in order.

![For A, B, A, run A and B once each and restore all three answers with indices 0, 1, 0.](docs/assets/praxis/reuse-en.png)

</details>

<details>
<summary>Which callers need checking after a change?</summary>

Follow arrows back from [solution_search.py](skills/codex-learning/scripts/solution_search.py) to the [batch benchmark](skills/codex-learning/scripts/measure_batch.py) and [search tests](skills/codex-learning/scripts/test_solution_search.py). This example illustrates a small dependency graph for Codebase Memory MCP. Ordinary lookups need no graph refresh.

![The benchmark and search tests both use the search script. Recheck both when it changes.](docs/assets/praxis/dependencies-en.png)

</details>

<details>
<summary>File recovery and cross-project reuse</summary>

A global iteration validates an isolated copy before replacement and checks the result again afterward.

![Back up, validate a copy, replace and run two full checks. Keep the original if validation fails. Restore the backup if rechecks fail.](docs/assets/praxis/recovery-en.png)

Archived lessons retain their source and scope. Finding a match grants no permission to publish, overwrite files or use credentials.

![Keep project data local. Remove sensitive details, verify independently and review before sharing lessons. Users can override classifications.](docs/assets/praxis/history-en.png)

</details>

## Preview the installation

On Windows, use PowerShell 7 to preview the global interfaces. For an existing installation, run `.\scripts\validate-global-install.ps1` first. Review the target and scope before removing `-WhatIf`.

```powershell
.\scripts\install-global.ps1 -Mode Junction -WhatIf
```

After installation, validate again and open a new session. Existing sessions may retain the old catalog.

[Discovery layout](docs/CODEX-HOME-SKILL-CONSOLIDATION.md) · [Portability](docs/PORTABLE-SKILL-DISTRIBUTION.md) · [Versioning](docs/EXPERIENCE-VERSIONING.md) · [Publication](docs/GITHUB-PUBLISHING.md)

<details>
<summary>Formal release record, including the previous series</summary>

<!-- BEGIN MANAGED BLOCK: latest-release -->
## Latest Release / 最新发布

- Version: `2.0.0.0`
- Channel: `Public` / 公开
- Release note: [docs/release-notes/v2.0.0.0.md](docs/release-notes/v2.0.0.0.md)
- Highlights: Release documentation, Skill architecture
- Visual: [docs/assets/release-visual-highlights-labeled.png](docs/assets/release-visual-highlights-labeled.png)
- README optimization: audited with github-readme-presentation; provenance: [docs/release-readme-audits/v2.0.0.0.json](docs/release-readme-audits/v2.0.0.0.json)
- README 优化已通过已安装的 GitHub README 与 Profile 展示工作流复核；不引入无证据的指标或跟踪组件。
- 中文：本次发布会同步刷新 README、发布说明和必要的图示/排版材料。
<!-- END MANAGED BLOCK: latest-release -->

</details>

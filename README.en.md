# Codex Global Experience Agent

[中文说明](README.md) · [Browse by task](docs/catalog.md) · [Troubleshoot](docs/troubleshooting/README.md)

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

## How it works

1. **Check local evidence.** Read project rules, verified lessons and available tools. Ordinary questions can be answered directly. Tasks that need continuity can save progress.
2. **Load skills on demand.** The standard catalog exposes 23 owners, with 136 entries available on demand and two compatibility redirects. Explicitly disabled skills stay disabled.
3. **Identify the gap.** If local options fall short, compare maintained projects and methods within the authorized scope. Scripts handle repeatable steps and return enough evidence for review.
4. **Evaluate the result.** Compare the outcome with the task's acceptance criteria. Record what passed, partially passed, failed or remains unverified. You can override automatic classifications. Project-specific experience stays local until independent evidence supports reuse.

![How users, skills, tools and verification work together](docs/assets/readme-collaboration-loop-labeled.png)

## Measure an improvement

Check answer quality, evidence and permissions before comparing speed and cost. Include retries and failed attempts. Leave missing usage unknown. Bytes and elapsed time cannot establish token savings. See [context efficiency](docs/CONTEXT-EFFICIENCY.md), [task evidence](skills/codex-task-execution/references/task-evidence.md) and [module checks](docs/LOCAL-UNIT-CHECKS.md).

Browse the [runtime and directories](agent/README.md), check the [current iteration](docs/ITERATION-STATUS.md) or follow the [change review process](skills/codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission).

<details>
<summary>Explore the architecture, dependencies and recovery process</summary>

These snapshots illustrate the design. Consult the registry and current checks for live counts. Ordinary lookups do not require a graph refresh.

![Global Experience Agent modules](docs/assets/global-experience-agent-current-architecture-imagegen.png)

![Routing, knowledge, verification and learning](docs/assets/readme-architecture-overview-labeled.png)

![Codebase Memory MCP architecture graph](docs/assets/codebase-memory-mcp-graph.png)

Each global iteration prepares an isolated copy and backup before replacement and follow-up checks. Discovery cannot authorize publishing, overwriting data or using credentials.

![Isolation, validation and rollback](docs/assets/file-organization-architecture-labeled.png)

![Collection, classification, protection and archiving](docs/assets/file-organization-concept-labeled.png)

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

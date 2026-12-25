# 技能协作图与分支索引 / Skill network

中文说明　编号与首页一致。沿箭头看交接方向，点技能名查看入口和分支。双向线表示两个方向都有记录。图中只展示可用的交接关系，每次任务按需选择。

Numbers match the README. Follow arrows to recipients and open an owner for its branches. Two arrowheads represent two registered handoffs. A task uses only the applicable routes.

![主技能之间的交接方向和各自的分支数量](assets/praxis/network-zh.png)

[English map](assets/praxis/network-en.png) · [交接登记表 / Registry](../config/agent-owner-connections.json) · [检索方法 / Lookup](WORKFLOW-REUSE.md)

例如，任务执行把配图需求交给图像工作流，图像工作流可以返回已核对的图片，也可以把图片与来源交给办公文档技能。单独列出的导入入口和上游文件是同一能力的两份目录记录。旧名只提供跳转。

For example, image work can return an asset to task execution or hand it to Office with its provenance. Imported wrappers and upstream files count as separate catalog entries for a single capability. Legacy names only redirect.

| 编号 | 主技能 / Owner | 领域 / Group | 按需 / On demand | 交入 / In | 交出 / Out |
|---|---|---|---:|---:|---:|
| 01 | [01 自我迭代 · Self-evolution](#01-codex-self-evolution) | 任务控制 / Control | 9 | 1 | 1 |
| 02 | [02 需求定义 · Requirements](#02-codex-requirement-authoring) | 任务控制 / Control | 3 | 3 | 2 |
| 03 | [03 工作流设计 · Workflow design](#03-codex-workflow-design) | 任务控制 / Control | 2 | 2 | 2 |
| 04 | [04 任务执行 · Task execution](#04-codex-task-execution) | 任务控制 / Control | 16 | 9 | 6 |
| 05 | [05 架构迭代 · Architecture](#05-codex-architecture-iteration) | 任务控制 / Control | 0 | 4 | 1 |
| 06 | [06 信息搜集 · Research](#06-codex-information-gathering) | 证据与经验 / Evidence | 27 | 1 | 2 |
| 07 | [07 方法学习 · Learning](#07-codex-learning) | 证据与经验 / Evidence | 3 | 2 | 2 |
| 08 | [08 对话衔接 · Continuity](#08-codex-conversation-continuity) | 证据与经验 / Evidence | 0 | 2 | 1 |
| 09 | [09 经验提炼 · Capture](#09-codex-experience-capture) | 证据与经验 / Evidence | 7 | 3 | 2 |
| 10 | [10 知识管理 · Knowledge](#10-codex-knowledge-system) | 证据与经验 / Evidence | 10 | 3 | 3 |
| 11 | [11 错误反馈 · Error feedback](#11-codex-error-feedback) | 证据与经验 / Evidence | 4 | 2 | 2 |
| 12 | [12 Word 精排 · Word layout](#12-codex-exact-word-layout) | 内容交付 / Delivery | 2 | 2 | 2 |
| 13 | [13 图像工作流 · Images](#13-codex-image-workflow) | 内容交付 / Delivery | 14 | 2 | 2 |
| 14 | [14 办公文档 · Office CLI](#14-codex-office-cli) | 内容交付 / Delivery | 12 | 2 | 4 |
| 15 | [15 文本风格 · Text style](#15-codex-text-style) | 内容交付 / Delivery | 20 | 1 | 2 |
| 16 | [16 文件整理 · File handling](#16-codex-file-organization) | 内容交付 / Delivery | 0 | 1 | 2 |
| 17 | [17 凭据管理 · Credentials](#17-codex-credential-management) | 工程支撑 / Platform | 4 | 1 | 2 |
| 18 | [18 工具安装 · Install tools](#18-codex-tool-installation) | 工程支撑 / Platform | 0 | 1 | 2 |
| 19 | [19 运行环境 · Environments](#19-codex-runtime-environments) | 工程支撑 / Platform | 0 | 2 | 2 |
| 20 | [20 Git 操作 · Git operations](#20-codex-git-operations) | 工程支撑 / Platform | 2 | 2 | 2 |
| 21 | [21 项目优化 · Project setup](#21-codex-project-optimization) | 工程支撑 / Platform | 0 | 2 | 2 |
| 22 | [22 技能封装 · Packaging](#22-codex-skill-packaging) | 工程支撑 / Platform | 1 | 1 | 2 |
| 23 | [23 技能迁移 · Portability](#23-codex-skill-portability) | 工程支撑 / Platform | 0 | 1 | 2 |

## 01 codex-self-evolution

[自我迭代 / Self-evolution](../skills/codex-self-evolution/SKILL.md)

**接收自 / From**　[05 架构迭代 · Architecture](#05-codex-architecture-iteration)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [21 项目优化 · Project setup](#21-codex-project-optimization) | 项目启动状态 · project-entry state | `project_authority_required` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`collaborative-operating-model`](../skills/codex-self-evolution/subskills/collaborative-operating-model/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/collaborative-operating-model/SKILL.md) |
| [`codex-self-evolution-global-iteration-gate`](../skills/codex-self-evolution/subskills/global-iteration-gate/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/global-iteration-gate/SKILL.md) |
| [`imported-codex-autoresearch`](../skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/SKILL.md) | 旧名 / Redirect | [outcome-directed-iteration](../skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md) |
| [`codex-autoresearch`](../skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/SKILL.md) | 旧名 / Redirect | [outcome-directed-iteration](../skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md) |
| [`codex-self-evolution-iteration-publication-gate`](../skills/codex-self-evolution/subskills/iteration-publication-gate/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/iteration-publication-gate/SKILL.md) |
| [`long-running-trajectory`](../skills/codex-self-evolution/subskills/long-running-trajectory/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/long-running-trajectory/SKILL.md) |
| [`codex-self-evolution-loopx-control-plane`](../skills/codex-self-evolution/subskills/loopx-control-plane/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/loopx-control-plane/SKILL.md) |
| [`codex-self-evolution-mcp-startup-preflight`](../skills/codex-self-evolution/subskills/mcp-startup-preflight/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/mcp-startup-preflight/SKILL.md) |
| [`outcome-directed-iteration`](../skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md) |
| [`resource-economy`](../skills/codex-self-evolution/subskills/resource-economy/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/resource-economy/SKILL.md) |
| [`self-deep-check`](../skills/codex-self-evolution/subskills/self-deep-check/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-self-evolution/subskills/self-deep-check/SKILL.md) |

## 02 codex-requirement-authoring

[需求定义 / Requirements](../skills/codex-requirement-authoring/SKILL.md)

**接收自 / From**　[08 对话衔接 · Continuity](#08-codex-conversation-continuity) · [06 信息搜集 · Research](#06-codex-information-gathering) · [21 项目优化 · Project setup](#21-codex-project-optimization)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [06 信息搜集 · Research](#06-codex-information-gathering) | 待核实的问题 · evidence questions | `evidence_requested` |
| [03 工作流设计 · Workflow design](#03-codex-workflow-design) | 整理后的需求说明 · normalized requirement brief | `workflow_ready` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-requirement-authoring-brainstorming-lite`](../skills/codex-requirement-authoring/subskills/brainstorming-lite/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-requirement-authoring/subskills/brainstorming-lite/SKILL.md) |
| [`codex-requirement-authoring-career-planning-agent`](../skills/codex-requirement-authoring/subskills/career-planning-agent/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-requirement-authoring/subskills/career-planning-agent/SKILL.md) |
| [`codex-requirement-authoring-deep-interview-lite`](../skills/codex-requirement-authoring/subskills/deep-interview-lite/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-requirement-authoring/subskills/deep-interview-lite/SKILL.md) |

## 03 codex-workflow-design

[工作流设计 / Workflow design](../skills/codex-workflow-design/SKILL.md)

**接收自 / From**　[07 方法学习 · Learning](#07-codex-learning) · [02 需求定义 · Requirements](#02-codex-requirement-authoring)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [19 运行环境 · Environments](#19-codex-runtime-environments) | 运行环境要求 · runtime requirements | `runtime_preflight_requested` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 各技能的交接顺序 · owner handoff chain | `execution_ready` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-workflow-design-consensus-plan-lite`](../skills/codex-workflow-design/subskills/consensus-plan-lite/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-workflow-design/subskills/consensus-plan-lite/SKILL.md) |
| [`codex-workflow-design-writing-plan-lite`](../skills/codex-workflow-design/subskills/writing-plan-lite/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-workflow-design/subskills/writing-plan-lite/SKILL.md) |

## 04 codex-task-execution

[任务执行 / Task execution](../skills/codex-task-execution/SKILL.md)

**接收自 / From**　[18 工具安装 · Install tools](#18-codex-tool-installation) · [03 工作流设计 · Workflow design](#03-codex-workflow-design) · [11 错误反馈 · Error feedback](#11-codex-error-feedback) · [15 文本风格 · Text style](#15-codex-text-style) · [13 图像工作流 · Images](#13-codex-image-workflow) · [14 办公文档 · Office CLI](#14-codex-office-cli) · [12 Word 精排 · Word layout](#12-codex-exact-word-layout) · [19 运行环境 · Environments](#19-codex-runtime-environments) · [17 凭据管理 · Credentials](#17-codex-credential-management)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [15 文本风格 · Text style](#15-codex-text-style) | 文本交付要求 · text delivery brief | `text_specialist_selected` |
| [13 图像工作流 · Images](#13-codex-image-workflow) | 图像交付要求 · visual delivery brief | `image_specialist_selected` |
| [14 办公文档 · Office CLI](#14-codex-office-cli) | 办公操作或解析请求 · office operation brief or document parse request | `office_specialist_selected` |
| [12 Word 精排 · Word layout](#12-codex-exact-word-layout) | 精确排版要求 · exact-layout brief | `word_layout_specialist_selected` |
| [11 错误反馈 · Error feedback](#11-codex-error-feedback) | 失败的验证项 · failed proving check | `error_feedback_required` |
| [09 经验提炼 · Capture](#09-codex-experience-capture) | 已验证的交付证据 · verified deliverable evidence | `outcome_observed` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-task-execution-content-production`](../skills/codex-task-execution/subskills/content-production/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-task-execution/subskills/content-production/SKILL.md) |
| [`github-readme-presentation`](../skills/codex-task-execution/subskills/github-readme-presentation/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-task-execution/subskills/github-readme-presentation/SKILL.md) |
| [`imported-caveman`](../skills/codex-task-execution/subskills/imported-codex-home/caveman/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/caveman/SKILL.md) |
| [`caveman`](../skills/codex-task-execution/subskills/imported-codex-home/caveman/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/caveman/SKILL.md) |
| [`imported-jupyter-notebook`](../skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/SKILL.md) |
| [`jupyter-notebook`](../skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/SKILL.md) |
| [`imported-screenshot`](../skills/codex-task-execution/subskills/imported-codex-home/screenshot/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/screenshot/SKILL.md) |
| [`screenshot`](../skills/codex-task-execution/subskills/imported-codex-home/screenshot/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/screenshot/SKILL.md) |
| [`imported-security-best-practices`](../skills/codex-task-execution/subskills/imported-codex-home/security-best-practices/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/security-best-practices/SKILL.md) |
| [`security-best-practices`](../skills/codex-task-execution/subskills/imported-codex-home/security-best-practices/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/security-best-practices/SKILL.md) |
| [`imported-transcribe`](../skills/codex-task-execution/subskills/imported-codex-home/transcribe/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/transcribe/SKILL.md) |
| [`transcribe`](../skills/codex-task-execution/subskills/imported-codex-home/transcribe/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/transcribe/SKILL.md) |
| [`imported-verification-before-completion`](../skills/codex-task-execution/subskills/imported-codex-home/verification-before-completion/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/verification-before-completion/SKILL.md) |
| [`verification-before-completion`](../skills/codex-task-execution/subskills/imported-codex-home/verification-before-completion/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-task-execution/subskills/imported-codex-home/verification-before-completion/SKILL.md) |
| [`loopx-auto-ml-experiment`](../skills/codex-task-execution/subskills/loopx-auto-ml-experiment/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-task-execution/subskills/loopx-auto-ml-experiment/SKILL.md) |
| [`codex-task-execution-persistent-completion-lite`](../skills/codex-task-execution/subskills/persistent-completion-lite/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-task-execution/subskills/persistent-completion-lite/SKILL.md) |

## 05 codex-architecture-iteration

[架构迭代 / Architecture](../skills/codex-architecture-iteration/SKILL.md)

**接收自 / From**　[23 技能迁移 · Portability](#23-codex-skill-portability) · [10 知识管理 · Knowledge](#10-codex-knowledge-system) · [07 方法学习 · Learning](#07-codex-learning) · [16 文件整理 · File handling](#16-codex-file-organization)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [01 自我迭代 · Self-evolution](#01-codex-self-evolution) | 已验证的架构决策 · verified architecture decision | `save_point_returned` |

## 06 codex-information-gathering

[信息搜集 / Research](../skills/codex-information-gathering/SKILL.md)

**接收自 / From**　[02 需求定义 · Requirements](#02-codex-requirement-authoring)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [07 方法学习 · Learning](#07-codex-learning) | 能力缺口的证据 · capability-gap evidence | `learning_candidate_found` |
| [02 需求定义 · Requirements](#02-codex-requirement-authoring) | 按相关性排序的证据 · ranked evidence bundle | `requirements_grounded` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-information-gathering-chunking-retrieval`](../skills/codex-information-gathering/subskills/chunking-retrieval/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-information-gathering/subskills/chunking-retrieval/SKILL.md) |
| [`codex-information-gathering-codebase-graph-evidence`](../skills/codex-information-gathering/subskills/codebase-graph-evidence/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-information-gathering/subskills/codebase-graph-evidence/SKILL.md) |
| [`imported-literature-search`](../skills/codex-information-gathering/subskills/imported-codex-home/literature-search/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/literature-search/SKILL.md) |
| [`literature-search`](../skills/codex-information-gathering/subskills/imported-codex-home/literature-search/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/literature-search/SKILL.md) |
| [`imported-nature-academic-search`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/SKILL.md) |
| [`nature-academic-search`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/SKILL.md) |
| [`imported-nature-citation`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/SKILL.md) |
| [`nature-citation`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/SKILL.md) |
| [`imported-nature-data`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-data/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-data/SKILL.md) |
| [`nature-data`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-data/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-data/SKILL.md) |
| [`imported-nature-downloader`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/SKILL.md) |
| [`nature-downloader`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/SKILL.md) |
| [`imported-nature-literature-pipeline`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-literature-pipeline/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-literature-pipeline/SKILL.md) |
| [`nature-literature-pipeline`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-literature-pipeline/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-literature-pipeline/SKILL.md) |
| [`imported-nature-reader`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-reader/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-reader/SKILL.md) |
| [`nature-reader`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-reader/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-reader/SKILL.md) |
| [`imported-nature-ref-verifier`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-ref-verifier/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-ref-verifier/SKILL.md) |
| [`nature-ref-verifier`](../skills/codex-information-gathering/subskills/imported-codex-home/nature-ref-verifier/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/nature-ref-verifier/SKILL.md) |
| [`imported-paper-fulltext-harvest`](../skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/SKILL.md) |
| [`paper-fulltext-harvest`](../skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/SKILL.md) |
| [`imported-paper-reading`](../skills/codex-information-gathering/subskills/imported-codex-home/paper-reading/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/paper-reading/SKILL.md) |
| [`paper-reading`](../skills/codex-information-gathering/subskills/imported-codex-home/paper-reading/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/paper-reading/SKILL.md) |
| [`imported-related-work-survey`](../skills/codex-information-gathering/subskills/imported-codex-home/related-work-survey/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/related-work-survey/SKILL.md) |
| [`related-work-survey`](../skills/codex-information-gathering/subskills/imported-codex-home/related-work-survey/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/related-work-survey/SKILL.md) |
| [`imported-social-media-paper-triage`](../skills/codex-information-gathering/subskills/imported-codex-home/social-media-paper-triage/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/social-media-paper-triage/SKILL.md) |
| [`social-media-paper-triage`](../skills/codex-information-gathering/subskills/imported-codex-home/social-media-paper-triage/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-information-gathering/subskills/imported-codex-home/social-media-paper-triage/SKILL.md) |
| [`loopx-auto-research`](../skills/codex-information-gathering/subskills/loopx-auto-research/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-information-gathering/subskills/loopx-auto-research/SKILL.md) |

## 07 codex-learning

[方法学习 / Learning](../skills/codex-learning/SKILL.md)

**接收自 / From**　[06 信息搜集 · Research](#06-codex-information-gathering) · [10 知识管理 · Knowledge](#10-codex-knowledge-system)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [03 工作流设计 · Workflow design](#03-codex-workflow-design) | 适配后的方法记录 · adapted method record | `method_ready_for_workflow` |
| [05 架构迭代 · Architecture](#05-codex-architecture-iteration) | 技能归属对照 · owner-fit comparison | `adaptation_review` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`historical-learning-reconciliation`](../skills/codex-learning/subskills/historical-learning-reconciliation/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-learning/subskills/historical-learning-reconciliation/SKILL.md) |
| [`imported-research-engineering-suite`](../skills/codex-learning/subskills/imported-codex-home/research-engineering-suite/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-learning/subskills/imported-codex-home/research-engineering-suite/SKILL.md) |
| [`research-engineering-suite`](../skills/codex-learning/subskills/imported-codex-home/research-engineering-suite/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-learning/subskills/imported-codex-home/research-engineering-suite/SKILL.md) |

## 08 codex-conversation-continuity

[对话衔接 / Continuity](../skills/codex-conversation-continuity/SKILL.md)

**接收自 / From**　[21 项目优化 · Project setup](#21-codex-project-optimization) · [20 Git 操作 · Git operations](#20-codex-git-operations)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [02 需求定义 · Requirements](#02-codex-requirement-authoring) | 任务上下文 · bounded context | `goal_context_restored` |

## 09 codex-experience-capture

[经验提炼 / Capture](../skills/codex-experience-capture/SKILL.md)

**接收自 / From**　[20 Git 操作 · Git operations](#20-codex-git-operations) · [14 办公文档 · Office CLI](#14-codex-office-cli) · [04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [11 错误反馈 · Error feedback](#11-codex-error-feedback) | 异常结果候选 · unexpected-result candidate | `failure_classification_required` |
| [10 知识管理 · Knowledge](#10-codex-knowledge-system) | 已验证的经验 · verified experience | `durable_knowledge_requested` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-experience-capture-experience-agent-access`](../skills/codex-experience-capture/subskills/experience-agent-access/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/experience-agent-access/SKILL.md) |
| [`codex-experience-capture-global-experience-system`](../skills/codex-experience-capture/subskills/global-experience-system/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/global-experience-system/SKILL.md) |
| [`codex-experience-capture-local-experience-iteration`](../skills/codex-experience-capture/subskills/local-experience-iteration/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/local-experience-iteration/SKILL.md) |
| [`codex-experience-capture-methodology-skill-distillation`](../skills/codex-experience-capture/subskills/methodology-skill-distillation/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/methodology-skill-distillation/SKILL.md) |
| [`codex-experience-capture-reverse-skill-collaboration`](../skills/codex-experience-capture/subskills/reverse-skill-collaboration/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/reverse-skill-collaboration/SKILL.md) |
| [`codex-experience-capture-skill-evolution-optimization`](../skills/codex-experience-capture/subskills/skill-evolution-optimization/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/skill-evolution-optimization/SKILL.md) |
| [`codex-experience-capture-workflow-learning`](../skills/codex-experience-capture/subskills/workflow-learning/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-experience-capture/subskills/workflow-learning/SKILL.md) |

## 10 codex-knowledge-system

[知识管理 / Knowledge](../skills/codex-knowledge-system/SKILL.md)

**接收自 / From**　[11 错误反馈 · Error feedback](#11-codex-error-feedback) · [14 办公文档 · Office CLI](#14-codex-office-cli) · [09 经验提炼 · Capture](#09-codex-experience-capture)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [22 技能封装 · Packaging](#22-codex-skill-packaging) | 适用的知识规则 · governing knowledge | `functional_packaging_requested` |
| [07 方法学习 · Learning](#07-codex-learning) | 现有方法背景 · known-method context | `next_learning_snapshot` |
| [05 架构迭代 · Architecture](#05-codex-architecture-iteration) | 知识关联的结构证据 · linked topology evidence | `owner_economy_review` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`imported-nature-experiment-log`](../skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/SKILL.md) |
| [`nature-experiment-log`](../skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/SKILL.md) |
| [`imported-notion-knowledge-capture`](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/SKILL.md) |
| [`notion-knowledge-capture`](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/SKILL.md) |
| [`imported-notion-research-documentation`](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/SKILL.md) |
| [`notion-research-documentation`](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/SKILL.md) |
| [`imported-zotero-management`](../skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/SKILL.md) |
| [`zotero-management`](../skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/SKILL.md) |
| [`codex-knowledge-system-private-public-conversion`](../skills/codex-knowledge-system/subskills/private-public-conversion/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-knowledge-system/subskills/private-public-conversion/SKILL.md) |
| [`codex-knowledge-system-workflow-learning-record`](../skills/codex-knowledge-system/subskills/workflow-learning-record/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-knowledge-system/subskills/workflow-learning-record/SKILL.md) |

## 11 codex-error-feedback

[错误反馈 / Error feedback](../skills/codex-error-feedback/SKILL.md)

**接收自 / From**　[09 经验提炼 · Capture](#09-codex-experience-capture) · [04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [10 知识管理 · Knowledge](#10-codex-knowledge-system) | 已验证的修复经验 · verified repair lesson | `knowledge_link_requested` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 已验证的修复路径 · verified repair path | `retest_requested` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-error-feedback-continuous-diagnosis-feedback`](../skills/codex-error-feedback/subskills/continuous-diagnosis-feedback/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-error-feedback/subskills/continuous-diagnosis-feedback/SKILL.md) |
| [`codex-error-feedback-global-inbox`](../skills/codex-error-feedback/subskills/global-inbox/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-error-feedback/subskills/global-inbox/SKILL.md) |
| [`imported-systematic-debugging`](../skills/codex-error-feedback/subskills/imported-codex-home/systematic-debugging/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-error-feedback/subskills/imported-codex-home/systematic-debugging/SKILL.md) |
| [`systematic-debugging`](../skills/codex-error-feedback/subskills/imported-codex-home/systematic-debugging/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-error-feedback/subskills/imported-codex-home/systematic-debugging/SKILL.md) |

## 12 codex-exact-word-layout

[Word 精排 / Word layout](../skills/codex-exact-word-layout/SKILL.md)

**接收自 / From**　[14 办公文档 · Office CLI](#14-codex-office-cli) · [04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [16 文件整理 · File handling](#16-codex-file-organization) | 经渲染核对的交付文件 · render-verified deliverable | `delivery_state_ready` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 经渲染核对的 DOCX · render-verified DOCX | `specialist_result_returned` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`imported-jme-word-formatting`](../skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/SKILL.md) |
| [`jme-word-formatting`](../skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/SKILL.md) |

## 13 codex-image-workflow

[图像工作流 / Images](../skills/codex-image-workflow/SKILL.md)

**接收自 / From**　[15 文本风格 · Text style](#15-codex-text-style) · [04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [14 办公文档 · Office CLI](#14-codex-office-cli) | 图片与来源记录 · visual asset and provenance | `office_assembly_selected` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 已核对的图片 · verified visual asset | `specialist_result_returned` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`drawio-skill`](../skills/codex-image-workflow/subskills/drawio-skill/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/drawio-skill/SKILL.md) |
| [`codex-image-workflow-figure-optimization`](../skills/codex-image-workflow/subskills/figure-optimization/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/figure-optimization/SKILL.md) |
| [`imported-academic-figure-generation`](../skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/SKILL.md) |
| [`academic-figure-generation`](../skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/SKILL.md) |
| [`imported-hatch-pet`](../skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/SKILL.md) |
| [`hatch-pet`](../skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/SKILL.md) |
| [`imported-nature-figure`](../skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/SKILL.md) |
| [`nature-figure`](../skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/SKILL.md) |
| [`imported-sci-me-figure-refinement`](../skills/codex-image-workflow/subskills/imported-codex-home/sci-me-figure-refinement/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/sci-me-figure-refinement/SKILL.md) |
| [`sci-me-figure-refinement`](../skills/codex-image-workflow/subskills/imported-codex-home/sci-me-figure-refinement/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-image-workflow/subskills/imported-codex-home/sci-me-figure-refinement/SKILL.md) |
| [`scientific-illustrator`](../skills/codex-image-workflow/subskills/scientific-illustrator/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/scientific-illustrator/SKILL.md) |
| [`codex-image-workflow-solution-visualization`](../skills/codex-image-workflow/subskills/solution-visualization/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/solution-visualization/SKILL.md) |
| [`visual-design-agent`](../skills/codex-image-workflow/subskills/visual-design-agent/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/visual-design-agent/SKILL.md) |
| [`visual-format-selection`](../skills/codex-image-workflow/subskills/visual-format-selection/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-image-workflow/subskills/visual-format-selection/SKILL.md) |

## 14 codex-office-cli

[办公文档 / Office CLI](../skills/codex-office-cli/SKILL.md)

**接收自 / From**　[13 图像工作流 · Images](#13-codex-image-workflow) · [04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [12 Word 精排 · Word layout](#12-codex-exact-word-layout) | 结构化办公文档 · structured office artifact | `exact_layout_required` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 已验证的办公文件或解析记录 · validated Office artifact or Document/Chunk parse record | `specialist_result_returned` |
| [10 知识管理 · Knowledge](#10-codex-knowledge-system) | 已核对的文档和分块记录 · validated Document/Chunk parse record | `knowledge_intake_ready` |
| [09 经验提炼 · Capture](#09-codex-experience-capture) | 文档解析验证结果 · document parse validation result | `parse_experience_observed` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`codex-office-cli-doc-parse-pipeline`](../skills/codex-office-cli/subskills/doc-parse-pipeline/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-office-cli/subskills/doc-parse-pipeline/SKILL.md) |
| [`imported-guizang-ppt-skill`](../skills/codex-office-cli/subskills/imported-codex-home/guizang-ppt-skill/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/guizang-ppt-skill/SKILL.md) |
| [`guizang-ppt-skill`](../skills/codex-office-cli/subskills/imported-codex-home/guizang-ppt-skill/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/guizang-ppt-skill/SKILL.md) |
| [`imported-nature-paper2ppt`](../skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/SKILL.md) |
| [`nature-paper2ppt`](../skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/SKILL.md) |
| [`imported-ningzimu-codex-ppt`](../skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md) |
| [`codex-ppt`](../skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md) |
| [`imported-pdf`](../skills/codex-office-cli/subskills/imported-codex-home/pdf/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/pdf/SKILL.md) |
| [`pdf`](../skills/codex-office-cli/subskills/imported-codex-home/pdf/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/pdf/SKILL.md) |
| [`imported-ppt-generator`](../skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/SKILL.md) |
| [`ppt-generator-pro`](../skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/SKILL.md) |
| [`codex-office-cli-ppt-deck-factory`](../skills/codex-office-cli/subskills/ppt-deck-factory/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-office-cli/subskills/ppt-deck-factory/SKILL.md) |

## 15 codex-text-style

[文本风格 / Text style](../skills/codex-text-style/SKILL.md)

**接收自 / From**　[04 任务执行 · Task execution](#04-codex-task-execution)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [13 图像工作流 · Images](#13-codex-image-workflow) | 配图需求 · visual handoff brief | `visual_support_selected` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 保留约束的修订稿 · constraint-preserving revision | `specialist_result_returned` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`imported-chinese-academic-prose-polish`](../skills/codex-text-style/subskills/imported-codex-home/chinese-academic-prose-polish/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/chinese-academic-prose-polish/SKILL.md) |
| [`chinese-academic-prose-polish`](../skills/codex-text-style/subskills/imported-codex-home/chinese-academic-prose-polish/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/chinese-academic-prose-polish/SKILL.md) |
| [`imported-chinese-me-paper-workflow`](../skills/codex-text-style/subskills/imported-codex-home/chinese-me-paper-workflow/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/chinese-me-paper-workflow/SKILL.md) |
| [`chinese-me-paper-workflow`](../skills/codex-text-style/subskills/imported-codex-home/chinese-me-paper-workflow/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/chinese-me-paper-workflow/SKILL.md) |
| [`imported-empirical-paper-workflow`](../skills/codex-text-style/subskills/imported-codex-home/empirical-paper-workflow/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/empirical-paper-workflow/SKILL.md) |
| [`empirical-paper-workflow`](../skills/codex-text-style/subskills/imported-codex-home/empirical-paper-workflow/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/empirical-paper-workflow/SKILL.md) |
| [`imported-nature-paper-to-patent`](../skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/SKILL.md) |
| [`nature-paper-to-patent`](../skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/SKILL.md) |
| [`imported-nature-polishing`](../skills/codex-text-style/subskills/imported-codex-home/nature-polishing/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-polishing/SKILL.md) |
| [`nature-polishing`](../skills/codex-text-style/subskills/imported-codex-home/nature-polishing/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-polishing/SKILL.md) |
| [`imported-nature-proposal-writer`](../skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/SKILL.md) |
| [`researchwrite`](../skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/SKILL.md) |
| [`imported-nature-response`](../skills/codex-text-style/subskills/imported-codex-home/nature-response/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-response/SKILL.md) |
| [`nature-response`](../skills/codex-text-style/subskills/imported-codex-home/nature-response/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-response/SKILL.md) |
| [`imported-nature-reviewer`](../skills/codex-text-style/subskills/imported-codex-home/nature-reviewer/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-reviewer/SKILL.md) |
| [`nature-reviewer`](../skills/codex-text-style/subskills/imported-codex-home/nature-reviewer/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-reviewer/SKILL.md) |
| [`imported-nature-writing`](../skills/codex-text-style/subskills/imported-codex-home/nature-writing/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-writing/SKILL.md) |
| [`nature-writing`](../skills/codex-text-style/subskills/imported-codex-home/nature-writing/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/nature-writing/SKILL.md) |
| [`imported-thesis-polish`](../skills/codex-text-style/subskills/imported-codex-home/thesis-polish/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/thesis-polish/SKILL.md) |
| [`thesis-polish`](../skills/codex-text-style/subskills/imported-codex-home/thesis-polish/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-text-style/subskills/imported-codex-home/thesis-polish/SKILL.md) |

## 16 codex-file-organization

[文件整理 / File handling](../skills/codex-file-organization/SKILL.md)

**接收自 / From**　[12 Word 精排 · Word layout](#12-codex-exact-word-layout)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [20 Git 操作 · Git operations](#20-codex-git-operations) | 可回退的文件状态 · rollback-ready file state | `git_gate_requested` |
| [05 架构迭代 · Architecture](#05-codex-architecture-iteration) | 替换与恢复结果 · replacement and rollback proof | `structure_verified` |

## 17 codex-credential-management

[凭据管理 / Credentials](../skills/codex-credential-management/SKILL.md)

**接收自 / From**　[19 运行环境 · Environments](#19-codex-runtime-environments)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [18 工具安装 · Install tools](#18-codex-tool-installation) | 脱敏后的可用能力 · redacted capability state | `missing_tool_confirmed` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 脱敏后的服务调用路径 · redacted provider route | `provider_ready` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`imported-api-provider-routing`](../skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/SKILL.md) | 导入 / Wrapper | [打开 / Open](../skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/SKILL.md) |
| [`api-provider-routing`](../skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/upstream/SKILL.md) | 上游 / Upstream | [打开 / Open](../skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/SKILL.md) |
| [`codex-credential-management-provider-routing`](../skills/codex-credential-management/subskills/provider-routing/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-credential-management/subskills/provider-routing/SKILL.md) |
| [`codex-credential-management-provider-transport-proxy`](../skills/codex-credential-management/subskills/provider-transport-proxy/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-credential-management/subskills/provider-transport-proxy/SKILL.md) |

## 18 codex-tool-installation

[工具安装 / Install tools](../skills/codex-tool-installation/SKILL.md)

**接收自 / From**　[17 凭据管理 · Credentials](#17-codex-credential-management)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [04 任务执行 · Task execution](#04-codex-task-execution) | 安装验证结果 · installation proof | `execution_resource_ready` |
| [19 运行环境 · Environments](#19-codex-runtime-environments) | 已安装的可执行文件及其使用范围 · installed executable boundary | `runtime_integration_required` |

## 19 codex-runtime-environments

[运行环境 / Environments](../skills/codex-runtime-environments/SKILL.md)

**接收自 / From**　[03 工作流设计 · Workflow design](#03-codex-workflow-design) · [18 工具安装 · Install tools](#18-codex-tool-installation)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [17 凭据管理 · Credentials](#17-codex-credential-management) | 服务提供方的配置边界 · runtime provider boundary | `credential_route_required` |
| [04 任务执行 · Task execution](#04-codex-task-execution) | 运行环境验证结果 · environment proof | `runtime_ready` |

## 20 codex-git-operations

[Git 操作 / Git operations](../skills/codex-git-operations/SKILL.md)

**接收自 / From**　[16 文件整理 · File handling](#16-codex-file-organization) · [22 技能封装 · Packaging](#22-codex-skill-packaging)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [09 经验提炼 · Capture](#09-codex-experience-capture) | Git 里程碑证据 · Git milestone evidence | `experience_capture_required` |
| [08 对话衔接 · Continuity](#08-codex-conversation-continuity) | 仓库检查点 · repository checkpoint | `task_route_checkpointed` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`loopx-issue-fix`](../skills/codex-git-operations/subskills/loopx-issue-fix/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-git-operations/subskills/loopx-issue-fix/SKILL.md) |
| [`codex-git-operations-scoped-network-proxy`](../skills/codex-git-operations/subskills/scoped-network-proxy/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-git-operations/subskills/scoped-network-proxy/SKILL.md) |

## 21 codex-project-optimization

[项目优化 / Project setup](../skills/codex-project-optimization/SKILL.md)

**接收自 / From**　[01 自我迭代 · Self-evolution](#01-codex-self-evolution) · [23 技能迁移 · Portability](#23-codex-skill-portability)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [08 对话衔接 · Continuity](#08-codex-conversation-continuity) | 项目生命周期配置 · lifecycle scaffold | `session_context_initialized` |
| [02 需求定义 · Requirements](#02-codex-requirement-authoring) | 项目需求说明 · project requirements surface | `requirements_refresh_requested` |

## 22 codex-skill-packaging

[技能封装 / Packaging](../skills/codex-skill-packaging/SKILL.md)

**接收自 / From**　[10 知识管理 · Knowledge](#10-codex-knowledge-system)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [23 技能迁移 · Portability](#23-codex-skill-portability) | 已验证的技能包 · validated skill package | `portability_review_requested` |
| [20 Git 操作 · Git operations](#20-codex-git-operations) | 经验证的技能发现入口 · validated discovery interface | `publication_scope_ready` |

| 分支 / Entry | 类型 / Kind | 实际入口 / Route |
|---|---|---|
| [`local-codex-home-consolidation`](../skills/codex-skill-packaging/subskills/local-codex-home-consolidation/SKILL.md) | 本地 / Local | [打开 / Open](../skills/codex-skill-packaging/subskills/local-codex-home-consolidation/SKILL.md) |

## 23 codex-skill-portability

[技能迁移 / Portability](../skills/codex-skill-portability/SKILL.md)

**接收自 / From**　[22 技能封装 · Packaging](#22-codex-skill-packaging)

| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |
|---|---|---|
| [05 架构迭代 · Architecture](#05-codex-architecture-iteration) | 可移植范围的验证结果 · portability boundary evidence | `architecture_review_requested` |
| [21 项目优化 · Project setup](#21-codex-project-optimization) | 首次使用配置 · first-use profile | `target_project_initialization` |

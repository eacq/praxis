# Codex 全局经验 Agent

[English](README.en.md) · [技能协作图](#技能如何协作) · [按任务找文档](docs/catalog.md) · [排查故障](docs/troubleshooting/README.md)

**知行 1.0 · Praxis**　[当前版本 1.0.0.0](docs/release-notes/praxis-v1.0.0.0.md) · [更新日志](CHANGELOG.md)

这套工具让 Codex 在新项目里复用已经验证过的做法。比如你要批量查历史经验，它先找本地脚本，把重复的问题合并，再按原顺序返回结果。只有当现有做法解决不了问题时，才需要比较外部方法或自己写实现。

## 先试一次只读查询

在仓库根目录打开 PowerShell。下面的示例使用 Python 3.12 和 PyYAML，无需安装全局技能。

```powershell
$find = 'skills/codex-skill-packaging/scripts/skill_discovery.py'
python -I -B -X utf8 $find --lookup codex-autoresearch
```

在输出中找 `entry`。旧名称会指向 [outcome-directed-iteration](skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md)，由 `codex-self-evolution` 负责。这个查询只列出入口，不执行技能。把最后两个参数换成 `--owner codex-self-evolution` 就能列出它负责的分支。

## 选一条开始路径

| 你想做什么 | 从这里开始 |
|---|---|
| 从另一个项目查找工具、批量检索历史 | [跨项目示例](docs/release-notes/praxis-v1.0.0.0.md#从另一个项目调用) |
| 找到技能、查看模板和依赖 | [技能目录](docs/SKILL-CATALOG.md) · [依赖与替代路径](docs/SKILL-DEPENDENCIES.md) |
| 把反复执行的步骤改成脚本 | [工作流复用与耗时对照](docs/WORKFLOW-REUSE.md) |
| 复查旧经验、改判或跟踪效果 | [历史记录与方案复用](docs/HISTORY-AND-REUSE.md) |
| 核对文档、插图和引用位置 | [文档核验示例](docs/DOCUMENT-EVIDENCE.md) |

## 技能如何协作

[放大查看](docs/assets/praxis/network-zh.png) · [按编号查交接内容和全部分支](docs/SKILL-NETWORK.md)

![23 个主技能间的 50 条交接，分为任务控制、证据与经验、内容交付和工程支撑四组。各技能标有编号和按需分支数。](docs/assets/praxis/network-zh.png)

从 [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) 出发，配图可以交给 [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow)。核对后的图片可以直接交回，也可以连同来源交给 [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli)。箭头表示可用的交接方向，具体任务只走需要的路径。

<!-- BEGIN MANAGED BLOCK: skill-explorer -->
**在首页查交接**　展开一组，再选技能。点击交接对象可查看它的全部分支。

<details>
<summary><b>任务控制</b>　自我迭代 · 需求定义 · 工作流设计 · 任务执行 · 架构迭代</summary>

<details>
<summary>01 自我迭代　接收 1 · 交出 1 · 按需 9</summary>

[`codex-self-evolution`](skills/codex-self-evolution/SKILL.md) · [01 自我迭代](docs/SKILL-NETWORK.md#01-codex-self-evolution)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | 已验证的架构决策 |
| 交给 | [21 项目优化](docs/SKILL-NETWORK.md#21-codex-project-optimization) | 项目启动状态 |

</details>

<details>
<summary>02 需求定义　接收 3 · 交出 2 · 按需 3</summary>

[`codex-requirement-authoring`](skills/codex-requirement-authoring/SKILL.md) · [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [08 对话衔接](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | 任务上下文 |
| 接收自 | [06 信息搜集](docs/SKILL-NETWORK.md#06-codex-information-gathering) | 按相关性排序的证据 |
| 接收自 | [21 项目优化](docs/SKILL-NETWORK.md#21-codex-project-optimization) | 项目需求说明 |
| 交给 | [06 信息搜集](docs/SKILL-NETWORK.md#06-codex-information-gathering) | 待核实的问题 |
| 交给 | [03 工作流设计](docs/SKILL-NETWORK.md#03-codex-workflow-design) | 整理后的需求说明 |

</details>

<details>
<summary>03 工作流设计　接收 2 · 交出 2 · 按需 2</summary>

[`codex-workflow-design`](skills/codex-workflow-design/SKILL.md) · [03 工作流设计](docs/SKILL-NETWORK.md#03-codex-workflow-design)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [07 方法学习](docs/SKILL-NETWORK.md#07-codex-learning) | 适配后的方法记录 |
| 接收自 | [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | 整理后的需求说明 |
| 交给 | [19 运行环境](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | 运行环境要求 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 各技能的交接顺序 |

</details>

<details>
<summary>04 任务执行　接收 9 · 交出 6 · 按需 16</summary>

[`codex-task-execution`](skills/codex-task-execution/SKILL.md) · [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [18 工具安装](docs/SKILL-NETWORK.md#18-codex-tool-installation) | 安装验证结果 |
| 接收自 | [03 工作流设计](docs/SKILL-NETWORK.md#03-codex-workflow-design) | 各技能的交接顺序 |
| 接收自 | [11 错误反馈](docs/SKILL-NETWORK.md#11-codex-error-feedback) | 已验证的修复路径 |
| 接收自 | [15 文本风格](docs/SKILL-NETWORK.md#15-codex-text-style) | 保留约束的修订稿 |
| 接收自 | [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow) | 已核对的图片 |
| 接收自 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 已验证的办公文件或解析记录 |
| 接收自 | [12 Word 精排](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | 经渲染核对的 DOCX |
| 接收自 | [19 运行环境](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | 运行环境验证结果 |
| 接收自 | [17 凭据管理](docs/SKILL-NETWORK.md#17-codex-credential-management) | 脱敏后的服务调用路径 |
| 交给 | [15 文本风格](docs/SKILL-NETWORK.md#15-codex-text-style) | 文本交付要求 |
| 交给 | [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow) | 图像交付要求 |
| 交给 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 办公操作或解析请求 |
| 交给 | [12 Word 精排](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | 精确排版要求 |
| 交给 | [11 错误反馈](docs/SKILL-NETWORK.md#11-codex-error-feedback) | 失败的验证项 |
| 交给 | [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture) | 已验证的交付证据 |

</details>

<details>
<summary>05 架构迭代　接收 4 · 交出 1 · 按需 0</summary>

[`codex-architecture-iteration`](skills/codex-architecture-iteration/SKILL.md) · [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [23 技能迁移](docs/SKILL-NETWORK.md#23-codex-skill-portability) | 可移植范围的验证结果 |
| 接收自 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 知识关联的结构证据 |
| 接收自 | [07 方法学习](docs/SKILL-NETWORK.md#07-codex-learning) | 技能归属对照 |
| 接收自 | [16 文件整理](docs/SKILL-NETWORK.md#16-codex-file-organization) | 替换与恢复结果 |
| 交给 | [01 自我迭代](docs/SKILL-NETWORK.md#01-codex-self-evolution) | 已验证的架构决策 |

</details>

</details>

<details>
<summary><b>证据与经验</b>　信息搜集 · 方法学习 · 对话衔接 · 经验提炼 · 知识管理 · 错误反馈</summary>

<details>
<summary>06 信息搜集　接收 1 · 交出 2 · 按需 27</summary>

[`codex-information-gathering`](skills/codex-information-gathering/SKILL.md) · [06 信息搜集](docs/SKILL-NETWORK.md#06-codex-information-gathering)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | 待核实的问题 |
| 交给 | [07 方法学习](docs/SKILL-NETWORK.md#07-codex-learning) | 能力缺口的证据 |
| 交给 | [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | 按相关性排序的证据 |

</details>

<details>
<summary>07 方法学习　接收 2 · 交出 2 · 按需 3</summary>

[`codex-learning`](skills/codex-learning/SKILL.md) · [07 方法学习](docs/SKILL-NETWORK.md#07-codex-learning)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [06 信息搜集](docs/SKILL-NETWORK.md#06-codex-information-gathering) | 能力缺口的证据 |
| 接收自 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 现有方法背景 |
| 交给 | [03 工作流设计](docs/SKILL-NETWORK.md#03-codex-workflow-design) | 适配后的方法记录 |
| 交给 | [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | 技能归属对照 |

</details>

<details>
<summary>08 对话衔接　接收 2 · 交出 1 · 按需 0</summary>

[`codex-conversation-continuity`](skills/codex-conversation-continuity/SKILL.md) · [08 对话衔接](docs/SKILL-NETWORK.md#08-codex-conversation-continuity)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [21 项目优化](docs/SKILL-NETWORK.md#21-codex-project-optimization) | 项目生命周期配置 |
| 接收自 | [20 Git 操作](docs/SKILL-NETWORK.md#20-codex-git-operations) | 仓库检查点 |
| 交给 | [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | 任务上下文 |

</details>

<details>
<summary>09 经验提炼　接收 3 · 交出 2 · 按需 7</summary>

[`codex-experience-capture`](skills/codex-experience-capture/SKILL.md) · [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [20 Git 操作](docs/SKILL-NETWORK.md#20-codex-git-operations) | Git 里程碑证据 |
| 接收自 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 文档解析验证结果 |
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 已验证的交付证据 |
| 交给 | [11 错误反馈](docs/SKILL-NETWORK.md#11-codex-error-feedback) | 异常结果候选 |
| 交给 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 已验证的经验 |

</details>

<details>
<summary>10 知识管理　接收 3 · 交出 3 · 按需 10</summary>

[`codex-knowledge-system`](skills/codex-knowledge-system/SKILL.md) · [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [11 错误反馈](docs/SKILL-NETWORK.md#11-codex-error-feedback) | 已验证的修复经验 |
| 接收自 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 已核对的文档和分块记录 |
| 接收自 | [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture) | 已验证的经验 |
| 交给 | [22 技能封装](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | 适用的知识规则 |
| 交给 | [07 方法学习](docs/SKILL-NETWORK.md#07-codex-learning) | 现有方法背景 |
| 交给 | [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | 知识关联的结构证据 |

</details>

<details>
<summary>11 错误反馈　接收 2 · 交出 2 · 按需 4</summary>

[`codex-error-feedback`](skills/codex-error-feedback/SKILL.md) · [11 错误反馈](docs/SKILL-NETWORK.md#11-codex-error-feedback)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture) | 异常结果候选 |
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 失败的验证项 |
| 交给 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 已验证的修复经验 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 已验证的修复路径 |

</details>

</details>

<details>
<summary><b>内容交付</b>　Word 精排 · 图像工作流 · 办公文档 · 文本风格 · 文件整理</summary>

<details>
<summary>12 Word 精排　接收 2 · 交出 2 · 按需 2</summary>

[`codex-exact-word-layout`](skills/codex-exact-word-layout/SKILL.md) · [12 Word 精排](docs/SKILL-NETWORK.md#12-codex-exact-word-layout)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 结构化办公文档 |
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 精确排版要求 |
| 交给 | [16 文件整理](docs/SKILL-NETWORK.md#16-codex-file-organization) | 经渲染核对的交付文件 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 经渲染核对的 DOCX |

</details>

<details>
<summary>13 图像工作流　接收 2 · 交出 2 · 按需 14</summary>

[`codex-image-workflow`](skills/codex-image-workflow/SKILL.md) · [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [15 文本风格](docs/SKILL-NETWORK.md#15-codex-text-style) | 配图需求 |
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 图像交付要求 |
| 交给 | [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli) | 图片与来源记录 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 已核对的图片 |

</details>

<details>
<summary>14 办公文档　接收 2 · 交出 4 · 按需 12</summary>

[`codex-office-cli`](skills/codex-office-cli/SKILL.md) · [14 办公文档](docs/SKILL-NETWORK.md#14-codex-office-cli)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow) | 图片与来源记录 |
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 办公操作或解析请求 |
| 交给 | [12 Word 精排](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | 结构化办公文档 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 已验证的办公文件或解析记录 |
| 交给 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 已核对的文档和分块记录 |
| 交给 | [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture) | 文档解析验证结果 |

</details>

<details>
<summary>15 文本风格　接收 1 · 交出 2 · 按需 20</summary>

[`codex-text-style`](skills/codex-text-style/SKILL.md) · [15 文本风格](docs/SKILL-NETWORK.md#15-codex-text-style)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 文本交付要求 |
| 交给 | [13 图像工作流](docs/SKILL-NETWORK.md#13-codex-image-workflow) | 配图需求 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 保留约束的修订稿 |

</details>

<details>
<summary>16 文件整理　接收 1 · 交出 2 · 按需 0</summary>

[`codex-file-organization`](skills/codex-file-organization/SKILL.md) · [16 文件整理](docs/SKILL-NETWORK.md#16-codex-file-organization)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [12 Word 精排](docs/SKILL-NETWORK.md#12-codex-exact-word-layout) | 经渲染核对的交付文件 |
| 交给 | [20 Git 操作](docs/SKILL-NETWORK.md#20-codex-git-operations) | 可回退的文件状态 |
| 交给 | [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | 替换与恢复结果 |

</details>

</details>

<details>
<summary><b>工程支撑</b>　凭据管理 · 工具安装 · 运行环境 · Git 操作 · 项目优化 · 技能封装 · 技能迁移</summary>

<details>
<summary>17 凭据管理　接收 1 · 交出 2 · 按需 4</summary>

[`codex-credential-management`](skills/codex-credential-management/SKILL.md) · [17 凭据管理](docs/SKILL-NETWORK.md#17-codex-credential-management)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [19 运行环境](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | 服务提供方的配置边界 |
| 交给 | [18 工具安装](docs/SKILL-NETWORK.md#18-codex-tool-installation) | 脱敏后的可用能力 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 脱敏后的服务调用路径 |

</details>

<details>
<summary>18 工具安装　接收 1 · 交出 2 · 按需 0</summary>

[`codex-tool-installation`](skills/codex-tool-installation/SKILL.md) · [18 工具安装](docs/SKILL-NETWORK.md#18-codex-tool-installation)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [17 凭据管理](docs/SKILL-NETWORK.md#17-codex-credential-management) | 脱敏后的可用能力 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 安装验证结果 |
| 交给 | [19 运行环境](docs/SKILL-NETWORK.md#19-codex-runtime-environments) | 已安装的可执行文件及其使用范围 |

</details>

<details>
<summary>19 运行环境　接收 2 · 交出 2 · 按需 0</summary>

[`codex-runtime-environments`](skills/codex-runtime-environments/SKILL.md) · [19 运行环境](docs/SKILL-NETWORK.md#19-codex-runtime-environments)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [03 工作流设计](docs/SKILL-NETWORK.md#03-codex-workflow-design) | 运行环境要求 |
| 接收自 | [18 工具安装](docs/SKILL-NETWORK.md#18-codex-tool-installation) | 已安装的可执行文件及其使用范围 |
| 交给 | [17 凭据管理](docs/SKILL-NETWORK.md#17-codex-credential-management) | 服务提供方的配置边界 |
| 交给 | [04 任务执行](docs/SKILL-NETWORK.md#04-codex-task-execution) | 运行环境验证结果 |

</details>

<details>
<summary>20 Git 操作　接收 2 · 交出 2 · 按需 2</summary>

[`codex-git-operations`](skills/codex-git-operations/SKILL.md) · [20 Git 操作](docs/SKILL-NETWORK.md#20-codex-git-operations)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [16 文件整理](docs/SKILL-NETWORK.md#16-codex-file-organization) | 可回退的文件状态 |
| 接收自 | [22 技能封装](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | 经验证的技能发现入口 |
| 交给 | [09 经验提炼](docs/SKILL-NETWORK.md#09-codex-experience-capture) | Git 里程碑证据 |
| 交给 | [08 对话衔接](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | 仓库检查点 |

</details>

<details>
<summary>21 项目优化　接收 2 · 交出 2 · 按需 0</summary>

[`codex-project-optimization`](skills/codex-project-optimization/SKILL.md) · [21 项目优化](docs/SKILL-NETWORK.md#21-codex-project-optimization)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [01 自我迭代](docs/SKILL-NETWORK.md#01-codex-self-evolution) | 项目启动状态 |
| 接收自 | [23 技能迁移](docs/SKILL-NETWORK.md#23-codex-skill-portability) | 首次使用配置 |
| 交给 | [08 对话衔接](docs/SKILL-NETWORK.md#08-codex-conversation-continuity) | 项目生命周期配置 |
| 交给 | [02 需求定义](docs/SKILL-NETWORK.md#02-codex-requirement-authoring) | 项目需求说明 |

</details>

<details>
<summary>22 技能封装　接收 1 · 交出 2 · 按需 1</summary>

[`codex-skill-packaging`](skills/codex-skill-packaging/SKILL.md) · [22 技能封装](docs/SKILL-NETWORK.md#22-codex-skill-packaging)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [10 知识管理](docs/SKILL-NETWORK.md#10-codex-knowledge-system) | 适用的知识规则 |
| 交给 | [23 技能迁移](docs/SKILL-NETWORK.md#23-codex-skill-portability) | 已验证的技能包 |
| 交给 | [20 Git 操作](docs/SKILL-NETWORK.md#20-codex-git-operations) | 经验证的技能发现入口 |

</details>

<details>
<summary>23 技能迁移　接收 1 · 交出 2 · 按需 0</summary>

[`codex-skill-portability`](skills/codex-skill-portability/SKILL.md) · [23 技能迁移](docs/SKILL-NETWORK.md#23-codex-skill-portability)

| 方向 | 协作技能 | 传递内容 |
|---|---|---|
| 接收自 | [22 技能封装](docs/SKILL-NETWORK.md#22-codex-skill-packaging) | 已验证的技能包 |
| 交给 | [05 架构迭代](docs/SKILL-NETWORK.md#05-codex-architecture-iteration) | 可移植范围的验证结果 |
| 交给 | [21 项目优化](docs/SKILL-NETWORK.md#21-codex-project-optimization) | 首次使用配置 |

</details>

</details>

[下载完整交互版](https://github.com/eacq/codex-operating-architecture/raw/refs/heads/main/docs/skill-map.html) · [查看仓库内的文件](docs/skill-map.html)。在浏览器中打开下载的 HTML，可以搜索分支、缩放和高亮上下游。
<!-- END MANAGED BLOCK: skill-explorer -->

## 一次任务怎样完成

![先查本地；如果仍有缺口，再比较外部方法，按需开发。验收通过的做法可供后续任务复用。](docs/assets/praxis/workflow-zh.png)

1. **先查本地。** 读取项目约束、已验证的经验和现成工具。普通问答直接回答，需要保存进度的任务才写入记录。
2. **按需读技能。** 默认入口对应 23 个负责技能。另有 136 个分支按需读取，2 个旧名称负责指路。显式禁用的能力仍保持禁用。
3. **确认缺口。** 本地方案不足时，在授权范围内比较维护中的公开项目和方法。重复、稳定的操作交给脚本，保留判断异常和验证结果所需的信息。
4. **用结果修正经验。** 对照任务的验收条件，记录通过、部分通过、失败和未验证的部分。旧记录可以自动归类，你可以随时改判。项目特有的经验留在本项目，跨项目复用前还要独立验证。

## 怎样判断改动有效

先核对答案、证据和权限边界，再比较速度与资源。把重试与失败一起计入成本。缺少模型用量时标为未知，不从字节数或耗时推算 token。详见[上下文效率对照](docs/CONTEXT-EFFICIENCY.md)、[任务验收示例](skills/codex-task-execution/references/task-evidence.md)和[模块复核指南](docs/LOCAL-UNIT-CHECKS.md)。

[运行时与目录说明](agent/README.md)列出了各模块的职责。[迭代状态](docs/ITERATION-STATUS.md)记录当前代码版本。维护者可以按[变更复核流程](skills/codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission)检查改动影响。

<details>
<summary>技能目录与批量检索</summary>

每格代表一条[技能目录](docs/SKILL-CATALOG.md)记录。旧名称负责跳转，只有匹配的分支才需要展开。

![23 个默认入口、136 个按需分支、2 个旧名称跳转。每格代表一条目录记录。](docs/assets/praxis/skills-zh.png)

在[跨项目示例](docs/release-notes/praxis-v1.0.0.0.md#从另一个项目调用)中，第一个问题和第三个问题相同。批量检索只查一次相同的问题，调用方仍按输入顺序收到三个结果。

![按顺序输入 A、B、A，只查询 A 和 B，按索引 0、1、0 还原三条结果。](docs/assets/praxis/reuse-zh.png)

</details>

<details>
<summary>改动脚本后，如何查找受影响的调用者？</summary>

以 [solution_search.py](skills/codex-learning/scripts/solution_search.py) 为例。箭头指向被调用的脚本。沿反方向可找到[批量耗时对照](skills/codex-learning/scripts/measure_batch.py)和[检索测试](skills/codex-learning/scripts/test_solution_search.py)。这是 Codebase Memory MCP 依赖图的局部示意，普通查询无需刷新全图。

![检索脚本变动后，要复查调用它的批量对照脚本和检索测试。](docs/assets/praxis/dependencies-zh.png)

</details>

<details>
<summary>怎样恢复文件，哪些经验能跨项目复用？</summary>

全局迭代先验证副本。通过检查后才替换原件，替换后再次验证。

![隔离并备份，验证通过后替换，再完整检查两轮。验证失败保留原件，替换后复查失败则恢复备份。](docs/assets/praxis/recovery-zh.png)

归档记录保留来源和适用范围。检索结果不会授予发布、覆盖文件或使用凭据的权限。

![项目私有资料留在本地。跨项目复用经验前，先脱敏、独立验证并审核。用户可更改归类。](docs/assets/praxis/history-zh.png)

</details>

## 安装前先预览

Windows 下可用 PowerShell 7 预览全局入口。已有安装先运行 `.\scripts\validate-global-install.ps1`。确认目标路径和改动范围后再决定是否去掉 `-WhatIf`。

```powershell
.\scripts\install-global.ps1 -Mode Junction -WhatIf
```

正式安装后重新验证并开启新会话。现有会话可能保留旧的技能清单。

[检查发现接口](docs/CODEX-HOME-SKILL-CONSOLIDATION.md) · [可移植配置](docs/PORTABLE-SKILL-DISTRIBUTION.md) · [版本规则](docs/EXPERIENCE-VERSIONING.md) · [发布流程](docs/GITHUB-PUBLISHING.md)

<details>
<summary>查看正式发布记录（含上一系列）</summary>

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

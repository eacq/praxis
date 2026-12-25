# 技能缺件与可用替代路径

中文说明列出每项功能的依赖、缺件影响和替代路径。文末附英文摘要。

本页记录 2026-12-17 在本地工作区核对的状态。它只供命中相应功能时查阅。其他检出版本请以现有文件为准。技能能被发现，只说明入口存在。

1. 在调用具体分支前，核对所需清单、模板、脚本和适用版本。完整副本按原规则运行。
2. 缺件时保留用户的原目标和约束。可以用下表中的可验证子集完成任务时，写清范围。若用户要求的结果必须依赖缺失资料，停止相关分支并指出缺口。
3. 下表只列缺件类别。受影响包中的文件数包含历史说明、许可证和图标。数量不能代表能力损失。禁止据此恢复工作区删除、安装、获取凭据或写入外部服务。

## 本地脚本

| 缺少的文件 | 可用路径与边界 |
|---|---|
| `Manage-CodexEnvironment.cmd` | 从根目录用 [PowerShell 管理入口](../skills/codex-runtime-environments/scripts/Manage-CodexEnvironment.ps1)的 `status -ProjectRoot .` 查看状态。根目录的管理快捷方式与具体项目生成的运行入口分开核验。 |
| `Open-LatestGlobalIterationCandidateReport.cmd` | 直接查看已生成的 `.codex/project/candidate-reports/latest.md` 或 `latest.json`。可选[查看脚本](../skills/codex-experience-capture/scripts/Open-LatestGlobalIterationCandidateReport.ps1)加 `-ProjectRoot . -NoRefresh` 且需 VS Code。缺启动器时不注册 URI 协议。 |
| `tests/fixtures/codex-rollout-token-count.jsonl` | 三个旧资源测试依赖该合成夹具。可在隔离项目核实夹具来源后运行，缺件时不能报告原地通过。配对比较可独立使用[合成样例](examples/context-comparison.json)，仅验证比较器。 |

## 导入工作流

仅列 33 个在本工作区有删除记录的包。其他包仍要核对当前分支的依赖。以下入口指向各包实际正文，调用时保留母技能的权限和验收条件。

| 包 | 删除项 | 缺少的主要内容 | 可验证的替代做法 |
|---|---:|---|---|
| [api-provider-routing](../skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/upstream/SKILL.md) | 2 | 本地路由示例、环境清单 | 用父技能核对获准的配置来源，只报告设置状态。不得从历史内容推测密钥。 |
| [caveman](../skills/codex-task-execution/subskills/imported-codex-home/caveman/upstream/SKILL.md) | 1 | 上游 README | 按资源规则仅在点名时使用简短表达，保留验收和风险说明。 |
| [chinese-academic-prose-polish](../skills/codex-text-style/subskills/imported-codex-home/chinese-academic-prose-polish/upstream/SKILL.md) | 2 | 语言模式表、界面配置 | 按父技能保留术语、论证和引文，只校订已提供文字。 |
| [chinese-me-paper-workflow](../skills/codex-text-style/subskills/imported-codex-home/chinese-me-paper-workflow/upstream/SKILL.md) | 2 | 论文层次规则、界面配置 | 沿机械工程论文现有章节检查，不声称执行了缺失的分层规则。 |
| [empirical-paper-workflow](../skills/codex-text-style/subskills/imported-codex-home/empirical-paper-workflow/upstream/SKILL.md) | 3 | 上游说明、许可证和仓库文件 | 仅按现有正文复核分析步骤。再分发前另核实许可证。 |
| [guizang-ppt-skill](../skills/codex-office-cli/subskills/imported-codex-home/guizang-ppt-skill/upstream/SKILL.md) | 32 | HTML 模板、布局清单、预览素材 | 改走 Office 的 PPTX 制作与渲染验收。未提供模板时不声称还原原样式。 |
| [jme-word-formatting](../skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/upstream/SKILL.md) | 2 | 期刊检查表、界面配置 | 依据用户提供的期刊样本走精确 Word 排版，并复核渲染和引文。 |
| [jupyter-notebook](../skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/upstream/SKILL.md) | 10 | 两种笔记本模板、参考样例、界面资产 | 选用已核实的完整模板。缺模板时先给代码和单元结构，不能假报创建成功。 |
| [nature-academic-search](../skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/SKILL.md) | 24 | 清单、检索策略、去重及来源分层规则 | 用信息收集入口记录检索式、来源和覆盖局限。严格他引分析缺必要规则时停止。 |
| [nature-citation](../skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/upstream/SKILL.md) | 10 | 清单、期刊范围与引文规则 | 逐条核对可访问原文和书目信息，标记未核实项。 |
| [nature-data](../skills/codex-information-gathering/subskills/imported-codex-home/nature-data/upstream/SKILL.md) | 12 | 清单、数据与元数据检查表 | 按交付要求列文件、字段、来源与缺值，暂不宣称通过 FAIR 检查。 |
| [nature-downloader](../skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/SKILL.md) | 14 | 学校预设、校验模式、示例、清单 | 按现有入口从获准的公共主页开始。区分离线推断、已保存配置、在线验证和文件验收。 |
| [nature-experiment-log](../skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/upstream/SKILL.md) | 7 | 日志示例与模板 | 在获准位置记条件、观测、异常和证据路径，保留未知项。 |
| [nature-literature-pipeline](../skills/codex-information-gathering/subskills/imported-codex-home/nature-literature-pipeline/upstream/SKILL.md) | 8 | 定时、推送、文献卡片、研究空白模板 | 只处理当前获准批次，输出本地证据表。不得因此创建计划或发送消息。 |
| [nature-paper-to-patent](../skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/SKILL.md) | 24 | 清单、起草规范、模板、验收规则 | 只梳理技术事实和证据缺口，不声称生成合格申请文件。 |
| [nature-paper2ppt](../skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/upstream/SKILL.md) | 15 | 清单、材料布局和复核指南 | 按原文与素材走 Office PPTX 流程，检查来源、渲染和溢出。 |
| [nature-polishing](../skills/codex-text-style/subskills/imported-codex-home/nature-polishing/upstream/SKILL.md) | 29 | 清单、语言与排版规则 | 按文本父技能保留论点、限定词、数值和引文，不能声称满足专刊规则。 |
| [nature-proposal-writer](../skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/upstream/SKILL.md) | 13 | 评分依据、项目模板、模式说明 | 只按用户题面整理证据、提纲和疑点。缺三个模式说明和填写范例，不能声称已按其评分。 |
| [nature-reader](../skills/codex-information-gathering/subskills/imported-codex-home/nature-reader/upstream/SKILL.md) | 15 | 清单、文章拆解与图表规则 | 对用户提供的原文按页取证。摘要和图表无法替代未读全文。 |
| [nature-ref-verifier](../skills/codex-information-gathering/subskills/imported-codex-home/nature-ref-verifier/upstream/SKILL.md) | 2 | 常见错误清单 | 按逐条来源核验，结果区分匹配、冲突、未查到。 |
| [nature-response](../skills/codex-text-style/subskills/imported-codex-home/nature-response/upstream/SKILL.md) | 27 | 清单、回复策略、示例 | 按评审意见逐条映射修改与证据，区分拟改和已改。 |
| [nature-reviewer](../skills/codex-text-style/subskills/imported-codex-home/nature-reviewer/upstream/SKILL.md) | 9 | 来源、审阅轴、领域门槛、报告规则 | 只按现有稿件给有据可查的评阅意见。专业门槛缺失时标明未验。 |
| [nature-writing](../skills/codex-text-style/subskills/imported-codex-home/nature-writing/upstream/SKILL.md) | 60 | 清单、章节和期刊参考 | 按已有材料组织草稿。不得补造数据、来源或专刊符合性。 |
| [ningzimu-codex-ppt](../skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/SKILL.md) | 24 | 后端、配置、样式和交付说明 | 用现有 Office 流程及本地素材，显式核对输出。 |
| [notion-knowledge-capture](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/upstream/SKILL.md) | 17 | 页面模板、示例、界面素材 | 整理本地候选条目与来源。写入远端页面另需授权。 |
| [notion-research-documentation](../skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/upstream/SKILL.md) | 22 | 研究模板、指南和示例 | 先交付本地来源表与结论，外部系统保持只读。 |
| [paper-fulltext-harvest](../skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/SKILL.md) | 4 | 浏览器与 TDM 说明、环境和依赖模板 | 只用获得授权的原文或已验证的公开渠道。不要代填凭据或跳过访问控制。 |
| [pdf](../skills/codex-office-cli/subskills/imported-codex-home/pdf/upstream/SKILL.md) | 3 | 许可证、界面配置与图标 | 核实当前可用的 PDF 工具与输出。缺分发许可材料时先核实再分发。 |
| [ppt-generator](../skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/SKILL.md) | 19 | 安装、API、视频与过渡模板 | 用 Office 与本地素材生成演示。外部图像、视频和付费调用需独立授权。 |
| [screenshot](../skills/codex-task-execution/subskills/imported-codex-home/screenshot/upstream/SKILL.md) | 8 | macOS 权限和 Swift 辅助脚本、图标 | 优先使用授权的应用或窗口捕获接口。不要运行缺失的命令。 |
| [security-best-practices](../skills/codex-task-execution/subskills/imported-codex-home/security-best-practices/upstream/SKILL.md) | 12 | 语言框架专用检查表 | 仅给出有源码证据的防御性检查，列出未覆盖的框架要求。 |
| [thesis-polish](../skills/codex-text-style/subskills/imported-codex-home/thesis-polish/upstream/SKILL.md) | 8 | 范例配置、总规则、五份专项模式表 | 只按用户明确提供的样本或父技能校订，不建立个人指纹，不声称完成专项比对。 |
| [transcribe](../skills/codex-task-execution/subskills/imported-codex-home/transcribe/upstream/SKILL.md) | 5 | API 说明、界面文件 | 离线准备输入或验证参数。真实转录另需可用服务和授权。 |

## 分支核对

- `literature-search` 中的三个 `scripts/search/` 示例依赖其他完整检出版本。本地应选当前获准的检索工具，记录实际使用的来源。该包未计入上表的工作区删除数。
- 检索、引文、数据、阅读、论文转 PPT、论文转专利、润色、回复和写作等流程所列 `manifest.yaml` 缺失时，不要继续逐份读取其下游文件。下载流程保留本地入口，按其实际回执判断预设和校验模式是否可用。
- 阅读与论文转 PPT 还需要 `terminology-ledger.md`。写作和润色另需 `reader-workflow.md`、`paper-type-taxonomy.md`、`ethics.md`。导入后解析基准为 `upstream/manifest.yaml` 所在目录。不能假设同名共享资料一定存在。
- 论文润色的 `patterns-vocabulary.md`、`patterns-syntax.md`、`patterns-layout.md`、`patterns-structure.md`、`patterns-math.md`、`meta-rules.md` 和 `reference-thesis.md` 在当前工作区缺失。无需为通用修订建立个人配置。
- 需要完整流程时，先在隔离副本确认原件版本和哈希，再验证全部条件引用、回退路径与适用脚本。能从历史对象解析内容不能证明正式目录已恢复、外部服务可用或具备执行授权。

## English summary

This is a dated local inventory. Resolve paths against the active checkout before use. Missing references limit the affected branch only. Use an evidenced subset when it meets the request and disclose the missing checks. When a specialized result requires an absent file, stop that branch. Never infer installation, recovery, external access or publication authority from this list.

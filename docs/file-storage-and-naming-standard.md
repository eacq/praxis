# 文件存储与命名规范（File Storage and Naming Standard）

[English summary](#english-summary) · 中文说明见下文。

> 版本：1.0.0（已登记，ADR-0001；可演化，见第 12 节）
> 所有者：codex-file-organization；架构评审：codex-architecture-iteration
> 日期：2026-08-10
> 依据：90+ 权威项目学习记录（9 组证据表：8 组 Agent/系统方向 + 1 组人类团队/企业协作方向），目标解决“不同任务在不同位置生成不同文件结构、临时文件未清理”的全局问题。

## 1. 目的与适用范围

- 全局（F:\codex 经验 Agent 与子架构）：规范仓库根区、配置、技能、知识库、运行时证据的固定位置与命名。
- 局部（每次任务）：任务产物必须落在受管工作区，任务结束统一归档/清理；禁止在任意位置随手建目录。
- 临时文件：只允许存在于受管临时根；任务结束时校验清理。

## 2. 证据表（权威项目学习，2026-08-10 检索）

### 2.1 文件管理（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| Filesystem Hierarchy Standard 3.0 (Linux Foundation, 2015) | 固定目录层级、可预测位置 | 全局区固定语义（00-90 编号区） |
| 12-Factor App (Heroku/开源, 12factor.net) | 配置/产物分离、无本地共享状态 | 配置入 config/，运行态入忽略根 |
| GitHub Repository Best Practices (docs.github.com) | README/LICENSE/.gitignore 固定根文件 | 根文件白名单 |
| golang-standards/project-layout (GitHub) | /cmd /internal /pkg /config /docs 分层 | 按用途分区的目录语义 |
| Google Monorepo (Potvin & Levenberg, CACM 2016) | 单一仓库 + 子树 owner | 全局单仓 + 每区所有者 |
| Android Modularization Guide (developer.android.com) | 模块化、资源/清单分离 | 技能=模块、子技能=owner 内模块 |
| Django Project Structure (docs.djangoproject.com) | 项目包 + 应用包分层 | 根区与 owner 树分离 |
| Rust Cargo Workspaces (doc.rust-lang.org) | workspace 根 + 多 crate | 根区 + 子技能多包 |
| Cookiecutter Data Science (drivendata.org) | data/raw/processed/output 生命周期分层 | 00-inbox…40-archive 生命周期区 |
| Python src layout / PEP 517 | 源码与打包元数据分离 | scripts/ 与配置分离 |

### 2.2 架构设计（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| Clean Architecture (R.C. Martin, 2018) | 依赖规则、边界分层 | owner 与运行时边界 |
| Hexagonal Architecture (A. Cockburn) | ports & adapters、外部隔离 | 兼容适配器 forward-only |
| Domain-Driven Design (E. Evans, 2003) | 限界上下文、通用语言 | 术语准入=统一语言 |
| C4 Model (S. Brown) | 上下文/容器/组件/代码四层 | 架构视图四层化 |
| microservices.io (C. Richardson) | 服务边界、部署隔离 | owner 独立可测 |
| The Architecture of Open Source Applications (Brown & Wilson) | 真实架构叙事 + 演进 | 学习记录必含哲学与边界 |
| SRE Book (Google) | 可观测、错误预算、回滚 | 临时文件清理与回滚证明 |
| AWS Well-Architected Framework | 可靠性/安全/成本支柱 | 资源经济与安全闸门 |
| Android App Architecture Guide | 单向数据流、模块边界 | Agent 数据流单向 |
| 12-Factor（见上） | 无状态、可移植 | 本地任务工作区可重建 |

### 2.3 系统设计（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| Designing Data-Intensive Applications (Kleppmann) | 可靠性/可扩展/可维护三支柱 | 存储命名可靠性优先 |
| System Design Primer (donnemartin, GitHub 271k★) | 权衡显式化（CAP/延迟/吞吐） | 命名与清理的成本权衡 |
| MIT 6.824 | 分布式一致性、日志 | 事件日志唯一编号 |
| Google File System (GFS 论文) | 大块、master+chunk | 大文件分区与索引 |
| Google SRE（见上） | SLO/错误预算 | 清理 SLA |
| CAP Theorem | 一致性/可用性权衡 | 字典唯一主源 |
| AWS Architecture Center | 参考架构 | 任务工作区参考模板 |
| AOSA（见上） | 演进型结构 | 规范可版本化演进 |
| 12-Factor（见上） | 日志流、备份可重建 | 临时=可再生 |
| Clean Architecture（见上） | 边界不泄漏 | 任务间隔离 |

### 2.4 Agent 协作（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| OpenAI Swarm | 轻量编排、函数即工具 | 任务路由轻量化 |
| OpenAI Agents SDK | agent=模型+指令+工具+handoff | 根 Agent 单身份 |
| Google A2A (Linux Foundation) | 跨 Agent 标准协议 | 子 Agent 通信契约 |
| Anthropic Claude Agent SDK | 会话状态机、hook | 保存点/生命周期 |
| LangGraph (LangChain) | 状态图、subgraph、中断恢复 | 子任务有界生命周期 |
| CrewAI | 角色协作、crew/flow | 专业 owner 协作 |
| Microsoft AutoGen | 多 Agent 会话编排 | 会话即证据 |
| MetaGPT | SOP 流水线（PRD→设计→任务） | 任务产物链路 |
| CAMEL | 角色扮演会话、任务分解 | 协作模式显式化 |
| AgentOS | 路由 + 内置技能 + provider 抽象 | 能力路由与 provider 隔离 |

### 2.5 Agent 文件管理（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| AGENTS.md 开放标准（agents.md / OpenAI Codex / Anthropic） | 仓库根单一指令文件 | 根 AGENTS.md 唯一 |
| Agent Skills 规范（agentskills.io, Anthropic） | SKILL.md + 资产目录、可移植 | 技能=SKILL.md+scripts/references |
| Model Context Protocol（modelcontextprotocol.io） | 资源/工具/提示三类原语 | 资源目录登记 |
| Claude Code 记忆（CLAUDE.md <150 行） | 根记忆文件精简 | AGENTS.md 精简 + 受管块 |
| Cursor Rules（.cursor/rules/*.mdc） | 规则分文件、作用域 glob | 受管块/分区指令 |
| Cline Memory Bank | 结构化记忆文件（分阶段） | 会话/项目生命周期文件 |
| Codex base_instructions（openai/codex） | 渐进式验证、避免无关修复 | 最小验证原则 |
| Dify | 应用编排 + RAG 管道 | 知识管道分层 |
| LiteLLM | provider 统一抽象 | provider 代理（见 deepseek 代理） |
| agent-os | 内置技能 + 运行时隔离 | 技能仓库模式 |

### 2.6 Agent 项目结构（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| OpenAI Agents SDK 示例结构 | examples/ + src/ 分离 | scripts/ 与示例分离 |
| LangGraph | graph 定义 + 节点模块化 | 子技能=节点 |
| CrewAI 模板 | agents/tasks/tools 分目录 | agent/ 树按角色分区 |
| AutoGen Studio | 可视化编排 + 配置化 | 配置化工作流 |
| Dify（见上） | workflow/dataset 分离 | 工作流与知识分离 |
| Flowise | 低代码节点结构 | 技能节点化 |
| Haystack (deepset) | pipeline + nodes + docstore | 流水线 + 文档存储分离 |
| MetaGPT（见上） | docs/code 产物链 | 产物目录规范 |
| CAMEL（见上） | 数据/代码分离 | 任务数据隔离 |
| Ollama | models/ 目录规范 | 模型目录固定 |

### 2.7 字典管理（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| TBX / ISO 30042:2019 | 术语库交换、数据类别 | 规范术语字段（machine_identifier/canonical_term/…） |
| SKOS (W3C) | 概念方案、prefLabel/altLabel、exactMatch | 规范词=prefLabel，别名=altLabel |
| WordNet | 同义词集、上位/下位 | 术语层级与关系 |
| EuroVoc | 多语受控词表、UF 非优选标签 | 非优选标签=别名 |
| IATE (EU) | 跨机构单一术语库 | 单一规范术语源 |
| TERMIUM Plus (加拿大政府) | 术语+语言学数据银行 | 术语+校验元数据 |
| ISO 704 | 术语工作原则 | 术语准入流程 |
| W3C Glossary | 定义+引用 | 术语定义带证据 |
| Schema.org | 共享词汇表 | 共享错误词表（EFC） |
| 既有 docs/SKILL-TERMINOLOGY.md | 本地规范词源 | 保留为唯一权威 |

### 2.8 图书馆编号管理（≥10）
| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| Dewey Decimal Classification (OCLC) | 十进制定长分类号 | knowledge-vault 00-90 编号区 |
| Library of Congress Classification | 字母+数字混合类号 | 区号+主题词 |
| RFC Editor 编号 | 顺序唯一文档号 | 文档/错误/会话稳定 ID |
| ISBN (ISO 2108) | 分段编号+校验位 | 产物 ID 带校验 |
| ISSN | 序列出版物编号 | 学习记录系列号 |
| Semantic Versioning (semver.org) | 主.次.补丁 | 规范版本演进 |
| CalVer | 日期版本号 | 日志/目录 YYYY-MM-DD |
| Zotero | 条目库+引文键 | 知识条目 frontmatter |
| GB/T 7714 | 参考文献著录 | 引用键规范 |
| UUID (RFC 4122) / ULID | 全局唯一 ID | 会话/事件 ID |
| ISO 8601 | 日期时间格式 | 时间戳与目录命名 |

### 2.9 人类团队/企业协作（≥10）

| 来源 | 关键模式 | 采纳点 |
| --- | --- | --- |
| Google Engineering Practices（google.github.io/eng-practices） | 小 CL、评审速度、变更作者/评审者分工 | 一份变更=一个任务工作区；评审前置 |
| GitLab Handbook（handbook.gitlab.com） | handbook-first、文档即真相、异步协作 | 规则/决策唯一化进 docs/，禁止散落口头约定 |
| GitHub CODEOWNERS（docs.github.com） | 按路径声明负责人、自动评审指派 | 每根区/每 owner 树一个负责人映射 |
| Architecture Decision Records（Nygard / adr.github.io） | 上下文→决定→后果、顺序编号 | 结构变更记 ADR-#### 决策 |
| IETF RFC 流程（RFC 8728 / RFC 7322） | 顺序唯一编号、公开评审、修订版本 | 文档/学习记录顺序号 + 版本化修订 |
| Team Topologies（Skelton & Pais, 2019） | 团队边界、认知负载、交互模式 | owner 边界单一，不共享未声明目录 |
| DORA / Accelerate（Forsgren, Humble & Kim, 2018） | 主干开发、小批量、可回滚 | trunk 式短分支、PR 小批量、回滚证明 |
| Conway's Law（Mel Conway, 1968） | 系统结构跟随沟通结构 | 目录结构=owner 网络，先定协作再定目录 |
| Trunk-Based Development（对照 Git Flow） | 短命分支、合并后清理 | 分支 kebab-case、合并即删除 |
| Basecamp Shape Up（2019） | 周期 bet、工作区生命周期、放弃即清理 | 任务工作区 40-archive 与放弃清理 |
| ISO 15489 记录管理 | 保留期/处置（disposition） | 临时文件保留期与处置规则 |
| Johnny Decimal（johnnydecimal.com） | 人类可读十类编号 | 00-90 编号区兼容人类查找 |
| PARA（Tiago Forte） | 按行动性分类：项目/领域/资源/归档 | 10-active/20-reference/40-archive 语义对齐 |

## 3. 全局布局（Global Layout）

固定根区（低层编号 = 生命周期/依赖顺序，仿 DDC）：

| 区 | 路径 | 内容 | 所有者 |
| --- | --- | --- | --- |
| 00 | `agent/00-root` | 根 Agent 身份 | codex-self-evolution |
| 10 | `agent/10-interfaces` | 权限/接口 | codex-self-evolution |
| 20 | `agent/20-agents` | 概念/专业/子 Agent | codex-architecture-iteration |
| 30 | `agent/30-resources` | 功能/信息单元目录 | codex-architecture-iteration |
| 40 | `agent/40-runtime` | 可执行运行时 | codex-self-evolution |
| 50 | `agent/50-evidence` | 证据/生命周期 | codex-self-evolution |
| 60 | `agent/60-exits` | 类型化出口 | codex-self-evolution |
| 70 | `agent/70-presentation` | 视图 | codex-image-workflow |
| 80 | `agent/80-maintenance` | 投影/维护 | codex-file-organization |
| 90 | `agent/90-local` | 本地状态指针 | codex-file-organization |
| - | `config/` | 配置（受管） | 各 owner |
| - | `skills/` | 技能（唯一实现） | 各 owner |
| - | `scripts/` | 仓库级脚本 | codex-self-evolution |
| - | `docs/` | 文档 | codex-architecture-iteration |
| - | `knowledge-vault/` | 知识库（编号区） | codex-knowledge-system |
| - | `.codex/project/` | 生命周期/会话/证据（忽略） | codex-self-evolution |
| - | `.runtime/` | 临时/工作/缓存（忽略） | codex-file-organization |

根级只允许：README*、LICENSE、AGENTS.md、.gitignore、config/、agent/、skills/、scripts/、docs/、knowledge-vault/、artifacts/（任务产物/书库，忽略）、projects/（外部项目学习）与显式登记例外。
- 显式例外（已跟踪规范文件）：.editorconfig、ARCHITECTURE.md、CHANGELOG.md、config.toml、module-registry.json、README.en.md、VERSION。
- 历史目录别名（deprecated，不删除）：knowledge/ → knowledge-vault/；codex-provider-switch/ → codex-credential-management 子技能（provider-transport-proxy）。
- 受管配置根区：runtime-environments/（运行时环境 profile/台账，所有者 codex-runtime-environments，已跟踪）。
- 工具托管目录例外（不登记为知识区）：knowledge-vault 内 .obsidian、.image-hosting、assets、Templates、01-Inbox（Obsidian 收件箱）；根 .agents、.history-cache、.i-codex-backups、.vscode。
- 人类协作映射（CODEOWNERS 语义）：每个根区/owner 树只登记一个负责角色；根文件白名单可含 CONTRIBUTING.md、CODEOWNERS、CHANGELOG.md（可选，需显式登记）。

## 4. 局部任务工作区（Local Task Workspace）

- 每个任务唯一 ID：`YYYYMMDDTHHMMSSZ-<slug>`（ISO 8601 + 短名）。
- 受管位置：`artifacts/tasks/<task-id>/`（可追溯）或 `.runtime/tmp/<task-id>/`（一次性可丢弃）。
- 工作区固定子目录：`00-inbox/`（原始输入）、`10-active/`（进行中）、`20-reference/`（引用）、`30-output/`（交付产物）、`40-archive/`（归档）——沿用 file-organization 生命周期分类。
- 任务开始：`New-TaskWorkspace.ps1` 创建目录 + 写入 `manifest.json`（task_id、started_at、owner、清理边界）并记录任务计时。
- 任务结束：产物移入 `30-output/` 或 `40-archive/`；`Test-TaskWorkspaceCleanup.ps1` 校验：除允许目录外无残留文件；一次性工作区由任务结束清理。
- 团队协作流程（对照 Google CL / DORA trunk）：任务=一份变更；开始时登记负责人与评审人；结束时合并/归档/清理；分支短命（kebab-case，合并即删除）。

## 5. 命名规范（Naming Conventions）

- 目录：小写 kebab-case（`lower-kebab-case`）；编号区用 `NN-name`。
- 文件：小写 kebab-case + 描述性名称，保留扩展名；日期记录用 `YYYY-MM-DD-topic`。
- 冲突：不覆盖，追加 `-2`、`-3` 碰撞后缀，并出预览清单。
- ID：会话/事件/错误用稳定唯一 ID（`ERR-YYYYMMDD-XXXXXXXX`、`savepoint-<hex>`、`session-<id>`）。
- 版本：语义版本 `MAJOR.MINOR.PATCH` + 日期（CalVer）用于目录快照（`20260810-144044`）。
- 引用/引文键：GB/T 7714 风格（作者-年-题名缩写），存于知识条目 frontmatter。
- 分支/决策编号：分支 codex/YYYYMMDD-slug；结构决策用顺序号 ADR-####（Nygard 模板：上下文→决定→后果）。

## 6. 临时文件生命周期（Temp Lifecycle）

1. 只允许在 `.runtime/tmp/` 或任务工作区 `00-inbox/10-active/20-reference` 内创建。
2. 任务结束时必须执行 `Test-TaskWorkspaceCleanup.ps1`；发现 `30-output` 之外的未归档文件即失败。
3. 删除前必须隔离（quarantine：相对路径 + SHA-256），仅允许删除未跟踪的一次性临时/缓存文件与空目录；`.git`、`.codex`、凭据、备份、依赖、受管区禁止递归删除。
4. 回滚证明 = 文件快照 + 哈希清单 + Git diff；不依赖单一 Git bundle。
5. 保留期（ISO 15489）：一次性工作区任务结束后默认立即处置；需保留的移入 30-output/40-archive 并登记 retention 期限，超期进入处置清单（人工确认后删除）。

## 7. 字典管理（Dictionary / Terminology）

- 唯一权威源：`docs/SKILL-TERMINOLOGY.md` + `config/agent-terminology-refinement-registry.json`。
- 每条术语字段（仿 TBX/SKOS）：machine_identifier、canonical_term（prefLabel）、canonical_expression、aliases（altLabel）、scope、evidence、invalidation。
- 准入：新术语必须过 `Invoke-AgentTerminologyAdmissionGate.ps1`；版本化演进保留旧词为别名；禁止私自改 ID/所有者/Agent 结构。
- 共享词表（错误、能力、协作模式）同规则，供跨 Agent 消费。
- 团队共同词表：人类与 Agent 共用同一唯一源（handbook-first；企业多语术语库模式见 IATE/TERMIUM）；术语变更需评审并记录版本。

## 8. 图书馆编号管理（Library Numbering）

- 知识库编号区（仿 DDC）：`00-Home`、`10-Modules`、`20-Workflows`、`30-Knowledge`、`40-Maps`、`50-Learning`、`90-Sources`；新增概念须落在现有区，不随手建新顶层。
- 文档/记录编号：RFC 式顺序唯一号（学习记录、候选、错误报告）。
- 目录快照：CalVer `YYYYMMDD-HHMMSS`。
- 版本：SemVer；引用键：GB/T 7714。
- 编号区同时满足人类查找（Johnny Decimal 十类 × 十项）与机器稳定（RFC 顺序号）；新顶层区必须登记，禁止随手编号。

## 9. Agent 与子架构映射

- 根 AGENTS.md = 唯一项目指令（精简 + 受管块），禁止多处重复规则。
- 每个子技能 = `SKILL.md` + `scripts/` + `references/`（+`tests/`），与 Agent Skills 规范一致。
- 会话/保存点/错误/候选 = 固定目录（.codex/project/*），编号稳定；禁止散落根目录。
- provider 代理等可执行能力 = owner 子技能 scripts/ 内唯一实现（不重复留根）。
- 人机协作映射：owner=人类负责人/评审人（CODEOWNERS）；AGENTS.md=人类与 Agent 共同入口（GitLab handbook-first 精简版）；决策记录=ADR。

## 10. 验收与失效条件

- 验收：新建任务必须能证明“目录在受管区、命名合规、结束时无残留”；`Test-TaskWorkspaceCleanup.ps1` 与命名检查通过。
- 人类协作验收：变更经评审（reviewer 确认）、文档与代码/结构同步、无未登记顶层目录、临时文件按保留期处置。
- 失效条件：出现未登记的新顶层目录、命名违规、任务结束后 `.runtime/tmp` 有残留、术语绕过准入、知识库出现 00-90 之外的顶层区。

## 11. 采纳路线（下一步，需按序执行）

1. 本规范入术语准入（learning-result + script-generation）——已完成（20260810T101901Z）。
2. 落地 `New-TaskWorkspace.ps1` 与 `Test-TaskWorkspaceCleanup.ps1`（含测试）——已完成（Test-TaskWorkspace.ps1 通过）。
3. 现有任务产物/临时目录审计，逐一迁移或清理（quarantine + 快照）——已完成；二次收敛（2026-08-10）：.runtime/tmp 全部测试夹具隔离清零、runtime-environments/ 与 01-Inbox 登记（见 ADR-0001 与收敛记录）。
4. file-organization 技能契约同步，登记功能单元——已完成（SKILL.md 第 13-14 条、organization-contract.md、agent-system.json 登记）。
5. 本规范登记为信息单元（人类与 Agent 共用文件架构契约）；评审本规范（ADR-0001）后进入实施——已完成（ADR-0001 采纳）。

## 12. 规范演化（Standard Evolution）

文件结构与命名规范本身可演化，禁止冻结：

1. 版本化：规范自身用 SemVer（当前 1.0.0 草稿）；目录/编号区变更记录 CalVer 快照。
2. 变更流程（ADR 式）：先写 ADR-####（上下文→决定→后果）→ 术语准入（learning-result / script-generation）→ 试点/双轨运行 → 迁移窗口 → 全量验证 → 发布；旧规则保留为别名/重定向，禁止静默改名或删除已登记区。
3. 证据门槛：每条规则变更必须有证据表来源或实际失败记录；无证据不采纳（同 file-organization 第 6 条）。
4. 回滚：变更前快照 + SHA-256 清单（沿用第 6 节回滚证明）；失效条件即回滚触发。
5. 兼容性：根区/编号区只增不删（deprecate 后保留别名）；命名规则新增带规则版本号，机器可迁移。
6. 演进节奏：与全局迭代同频；每次 complete global iteration 评审一次本规范，更新证据表与采纳路线。

## English summary

This standard describes file placement, naming and maintenance responsibilities. Consult the adoption record and the revision procedure before changing storage conventions.

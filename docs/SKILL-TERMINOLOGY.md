# 协作术语表 / Collaboration Terminology

本术语表供用户、模型与本地 Global Experience Agent 共同使用。它采用一个核心原则：**用少量当前稳定、但可随证据演化的术语描述可验证的协作关系**，而不是为每个工具、脚本或上游项目另造入口。稳定表示同一版本内可可靠路由，不表示永久冻结。

## 三方使用协议

| 角色 | 使用方式 | 不承担的负担 |
| --- | --- | --- |
| 用户 | 用“目标、约束、授权、验收、偏好、问题”描述需求；可直接引用中文术语。 | 不需要记住内部 owner、子技能、脚本路径或验证细节。 |
| 模型 | 将用户语言归一化为任务契约、权限边界、交接、验证与经验状态；必要时给出中英文稳定术语。 | 不得把候选经验、上游材料或工具名当作自动授权。 |
| 本地 Global Experience Agent | 用稳定英文 term 连接 Agent 记忆、技能、知识、脚本、错误反馈、候选经验、验证记录与发布记录。 | 不因一次成功、偏好或候选记录直接改变全局行为；“本地经验系统”仅作兼容称呼。 |

## 共同术语

| 中文术语 | English term | 共同含义 |
| --- | --- | --- |
| 用户 | User | 给出目标、业务判断、授权与验收的人；不需要承担内部路由细节。 |
| 模型 | Model | 负责推理、执行、解释与交接的语言模型；必须依据证据和授权行动。 |
| 本地 Global Experience Agent | Local Global Experience Agent | 将 Agent 记忆、技能、知识、工作流、候选经验、错误反馈、验证记录、owner gates 和保存点组织成可复用协作能力的本地根 Agent；“本地经验系统 / Local Experience System”是历史兼容称呼。 |
| 三方协作 | Three-party Collaboration | 用户、模型与本地 Global Experience Agent 之间围绕目标、权限、证据、交接和学习形成的可验证协作关系。 |
| 终极协作目标 | Terminal Collaboration Goal | 让用户、本地 Global Experience Agent 与模型在质量、安全、资源效率和可持续学习之间形成可验证的团队协作。 |
| 协作术语表 | Collaboration Terminology | 三方共享的稳定词汇入口；用于减少重复解释、错误路由和候选经验误用。 |
| 任务契约 | Task Contract | 目标、范围、权限、风险、产物、验收标准和未决问题的最小明确约定。 |
| 需求简报 | Requirement Brief | 将用户目标、约束、假设、排除项、词汇、决策、权限、验收与验证写成可执行交接的文档。 |
| 协作交接 | Collaboration Handoff | 一个角色向另一个角色交付的可追溯输入、状态、证据和下一步责任。 |
| 权限闸门 | Authority Gate | 需要用户当前授权才可进行的动作边界，例如外部安装、推送、发布、顶层所有者调整。 |
| 验证证据 | Verification Evidence | 支撑“完成、修复、可推广”结论的命令输出、测试、渲染检查、哈希或可复现实验。 |
| 完成边界 | Completion Boundary | 可以诚实报告完成的最小证据条件；未达到时只能报告进展、限制或阻塞。 |
| 停止条件 | Stop Condition | 任务应停止、交回用户或转入错误反馈的明确条件，例如权限不足、三次独立修复失败或验证无法证明目标。 |
| 回滚边界 | Rollback Boundary | 出错时可恢复的文件、配置、状态或 Git 节点范围；必须在高风险变更前明确。 |
| 候选经验 | Candidate Experience | 尚未达到推广证据阈值的观察、来源学习或局部成功；它不能自动改变全局行为。 |
| 受控指导 | Guarded Guidance | 经用户允许保留、可指导试用但仍未完全验证的经验或知识；不能绕过验证、安全或授权门槛。 |
| 错误反馈 | Error Feedback | 对异常、错误结果或重复失败的结构化记录，包含用户观察、诊断、修复、回归验证及未解决状态。 |
| 错误反馈复发指纹 | Error Feedback Recurrence Fingerprint | 由事件家族与运行时边界组成的稳定归并标识，用于在 module、component 或用户表述变化时识别同一系统性故障 | 高置信匹配自动复开旧报告；低置信只作为候选，不自动合并 |
| 变更路径编码预检 | Changed-path Encoding Preflight | 在解析或执行已修改脚本前进行的字节级编码检查 | 数据文件要求 UTF-8 无 BOM；含非 ASCII 的 PowerShell 5.1 源文件要求 UTF-8 BOM；失败时自动进入错误反馈 |
| UTF-8 进程边界 | UTF-8 Process Boundary | 当前 PowerShell 进程与其控制台、管道及子进程之间交换文本时使用的 UTF-8 I/O 合同 | 它不等同于文件字节编码；进程初始化不能修复在命令进入进程前已被错误解码的内联参数，此时优先使用 UTF-8 文件输入 |
| 信息元 | Information Unit | 保存意义、证据、知识、经验、流程图、术语、地图或学习记录的最小稳定单元；主要用于解释、索引、约束或证明功能。 |
| 功能元 | Functional Unit | 执行、转换、验证、路由或维护行为的最小稳定单元；包括技能、子技能、工作流、脚本、测试、验证器和实现过程。 |
| 双向链接 | Bidirectional Link | 信息元与功能元之间的互相索引：信息说明功能为何存在、何时可用，功能说明它消费、更新或验证哪些信息。 |
| 最小系统原则 | Minimum-System Principle | 每个单元尽量小且 owner 边界清晰，但整体图必须覆盖目标、权限、证据、执行、验证、反馈、学习和演化。 |

## 用户习惯与规范化映射

术语规范化保留用户原话，但把它映射到一个当前稳定、带版本的 canonical term。映射是
解释和路由证据，不是授权，也不能把缺少上下文的词强行解释成唯一含义。

| 用户常用表达 | 规范术语 | 准确含义 | 处理规则 |
| --- | --- | --- | --- |
| provider、provide、供应商、服务商、模型提供方、厂商 | 模型提供方 / Model Provider | 提供模型接口、路由、计量或认证边界的一方；例如某个兼容 API 的服务来源 | 记录为 provider；不要把 provider 名称当成 model |
| model、模型、型号、某某模型 | 模型 / Model | 实际负责推理或生成的模型标识，例如 `gpt-5` | 记录为 model；不要把 model 当成 provider |
| LLM、大模型、AI、模型 | 语境相关 / Context-dependent Model Term | 可能指模型，也可能泛指 provider + model 组合 | 若没有上下文不得自动拆成 provider 或 model；在需要计量、路由或比较时提问 |
| provider X model Y、X provider Y model | provider=`X`；model=`Y` | 用户把提供方和模型放在一句话中的组合写法 | 分别写入 provider 与 model 两个字段，保留原始顺序作为别名证据 |
| token、用量、花费 | 模型用量 / Model Usage | provider 返回的输入、输出、总量及缓存命中/未命中等计量数据 | 没有 provider 原生数据时标记 not-measured，不估算 |
| cache hit、命中缓存 | 缓存命中 / Cache Hit | 请求复用了 provider 报告的缓存输入或等价缓存计量 | 不与普通输入 token 合并，不代表模型调用成功 |
| cache miss、未命中缓存 | 缓存未命中 / Cache Miss | provider 报告未复用缓存的输入或等价缓存计量 | 与 cache hit 分开记录，不把缺少字段当成 miss |
| 时间、耗时、花费时间 | 综合时间指标 / Integrated Timing Metric | 用户可见、host worked、Agent session、controller operation、验证写回等可区分时间层 | 先说明时间层，再讨论优化；不能用单一 elapsed time 代替所有层 |
| 复盘、检查、深度检查、自我检查 | 复盘检查 / Retrospective Review | 对当前功能、信息、结构、证据和变化进行双向检查 | “深度”表示检查范围，不自动表示已修复 |
| 作用域覆盖、复盘范围完整性 | 复盘作用域覆盖 / Review Scope Coverage | 对机制的触发源、执行阶段、状态边界、隔离边界、上下行方向和授权边界进行显式覆盖证明 | 不等同于清单行覆盖；每个必需作用域都需要 producer、consumer、validator 证据，缺一项即不能宣称复盘完成 |
| grill-me、追问、澄清问题、小采访 | 意图澄清提问 / Intent Clarification Grill-me | 在执行前用少量、可回答的问题补齐会改变路由、产物或验收的缺口 | 最多提出必要问题；能由本地证据确定的内容不得反问 |
| 推荐表达、推荐提问、正确的术语输入 | 推荐表达 / Recommended Expression | 用户明确请求的可复用提示词、规范表述或交接措辞，适用时采用当前规范术语 | 直接交付所需文本并遵循指定格式。影响任务结果的未决歧义由 Grill-me 澄清 |

## 含义相同与近义但不同的术语

### 可归一化的同义表达

“需求简报 / requirement brief”、“项目本地词汇 / project-local
vocabulary”、“错误反馈 / error feedback”、“保存点 / save point”等中英文
或用户口语变体，在含义和边界一致时可以互相映射。映射必须保留
`surface_form`、`canonical_term`、`scope` 和 `evidence`，避免把同义映射误当成
新能力。

### 必须严格区分

| 易混表达 | 必须区分的术语 | 区分依据 |
| --- | --- | --- |
| provider vs model | Model Provider vs Model | provider 是来源/路由/计量边界；model 是推理实体；二者可共同组成一次调用但不是同一字段 |
| LLM vs provider/model | Context-dependent Model Term vs Model Provider + Model | LLM 是不稳定的泛称；只有上下文明确时才能拆分 |
| skill vs functional unit | Skill Package / Owner Skill vs Functional Unit | skill 是可发现或可路由的能力包；functional unit 还包括脚本、测试、验证器和实现行为 |
| information unit vs functional unit | Information Unit vs Functional Unit | information unit 保存意义/证据/约束；functional unit 执行、转换、验证或维护行为 |
| route vs execute | Routing vs Execution | routing 只选择 owner/模式；execution 才运行功能，且仍受工具闸门约束 |
| capability selection vs authorization | Capability Plan vs Authority Gate | capability plan 只推荐最小能力集；authority gate 才决定是否允许副作用 |
| verification evidence vs graph evidence | Verification Evidence vs Graph Evidence | graph evidence 帮助定位关系；不能替代脚本、运行结果或当前源文件验证 |
| derived evidence vs source truth | Derived Evidence vs Source Truth | 派生报告、索引和摘要必须受源事实约束，不能反向覆盖源事实 |
| elapsed time vs integrated timing | Customer-visible time / Host Worked / Agent Session / Operation time | 每层回答不同问题；缺失层必须明确 `not-measured` |
| cache hit vs cache miss | Cache Hit vs Cache Miss | 命中是复用证据；未命中是明确的 provider 计量，字段缺失不等于未命中 |
| review vs repair | Retrospective Review vs Repair | review 发现并分类；repair 修改；修复必须另有验证证据 |
| recommended expression vs grill-me | Recommended Expression vs Intent Clarification Grill-me | 推荐表达是按明确请求交付的可复用措辞。Grill-me 只询问会改变路由、产物、计量、权限或验收的未决歧义 |
| candidate vs guarded guidance | Candidate Experience vs Guarded Guidance | candidate 尚未达到保留指导阈值；guarded guidance 已获准保留但仍不能绕过验证 |
| local experience system vs Global Experience Agent | Local Experience System vs Local Global Experience Agent | 前者是历史兼容称呼或能力集合；后者是当前根 Agent 身份与持久会话边界 |

## 意图识别阶段的术语使用

意图识别必须先保留用户原话，再输出 `canonical_term` 映射、未决歧义和
路由置信度。不能因为出现“优化、自动、agent、模型”等泛词就直接选择
实现 owner。若实现目标、目标对象、验收或权限边界仍会改变路由，使用
**Intent Clarification Grill-me**：给出问题目的、回答格式、示例答案和
不需要提问的条件。默认不超过三个问题，优先询问目标结果、作用对象和
验收/约束；不能由证据确定的权限问题才进入授权提问。

**Recommended Expression** 仅在用户明确请求可复用提示词、规范表述或交接措辞时交付。
保持用户意图，适用时采用规范术语。用户指定纯 JSON、固定模板或逐字输出时，
按其指定格式提供内容。

推荐提问格式：

> 为了把你的请求路由到正确的功能元，请按“目标结果 / 作用对象 /
> 约束与验收”回答。若只需确认一个字段，请直接填写“provider=…，
> model=…”；如果你说的“LLM”是泛指组合，请说明是 provider、model，
> 还是两者。

## 外部术语证据 / External Terminology Evidence

本表允许使用经核验的外部术语证据来明确一般含义，不局限于本地记录或
大模型会话。可用来源按适用性选择：

| 来源类型 | 适合确认的内容 | 最低记录要求 |
| --- | --- | --- |
| 官方标准、规范或协议 | 接口字段、计量定义、身份和兼容性术语 | 发布组织、文档标题、版本/日期、定位链接、适用范围 |
| 官方 provider/model 文档 / official provider/model documentation | provider、model、token、缓存、API 行为和计量字段 | 官方域名、版本/更新时间、字段原文定位、是否适用于当前接口 |
| 同行评审论文、论文附录或权威学术数据库 / peer-reviewed paper or academic database | 方法学、算法、评价指标和领域概念 | DOI/稳定链接、作者/年份、定义所在章节、领域边界 |
| 专业词典、百科或术语库 / professional dictionary or terminology database | 通用词义、同义词、跨语言对应 | 词典名称、版本/日期、词条、语言和释义范围 |
| 项目本地规范与已验证运行证据 | 本地架构、权限、owner、功能元/信息元行为 | 文件路径、测试/运行结果、当前版本和失效条件 |

外部来源只能校准一般术语含义，不能覆盖本地权限、owner 边界、工具闸门或
用户当前明确的任务定义。冲突时按“当前用户明确语义 > 当前本地架构契约
与可执行证据 > 适用的官方规范/文档 > 同行评审论文或专业词典 > 未核验
会话/搜索摘要”的顺序处理；若来源适用范围不同，应并列保留而不是强行
合并。每条外部术语证据必须记录 `source_type`、`locator`、`published_or_updated`
、`scope`、`canonical_term`、`evidence_status` 和 `invalidation_condition`。

外部术语证据不是自动联网许可。意图识别的确定性 runtime 默认只输出
`not-queried` 状态；当术语含义确实影响路由、计量或验收时，由对应 owner
按信息获取和来源验证闸门查询，并将经过核验的结果写回信息元。

## 技能架构术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| 技能包 | Skill Package | 有明确触发、输入、输出、边界与验证方式的可复用能力包。 |
| 顶层所有者技能 | Owner Skill | 对一类任务的触发、产物、知识和安全边界负责的唯一全局发现入口。 |
| 发现接口 | Discovery Interface | 模型可在全局目录直接发现的顶层 `SKILL.md`；应保持少而稳定。 |
| 所有者内部子技能 | Owner-internal Subskill | 由所有者路由的内部模式；可拥有脚本、示例与测试，但不单独扩大顶层接口。 |
| 兼容性导入 | Compatibility Import | 将外部或旧本地技能的可复用部分放入现有所有者内部，并重写其配置、权限和验证契约。 |
| 上游材料 | Upstream Material | 导入技能中保留的原始参考内容；它不是本地系统的自动执行授权。 |
| 规范源 | Canonical Source | `F:\codex\skills`、`F:\codex\docs`、`F:\codex\scripts` 等受版本控制、验证和回滚保护的权威内容。 |
| 全局接口 | Global Interface | `$CODEX_HOME\skills` 中指向规范源的受控发现入口，通常是 junction。 |
| 规范化 | Normalization | 统一目录、元数据、术语、配置边界、验证与交接，而不盲目复制上游运行时。 |
| 路由 | Routing | 根据任务契约选择所有者与内部模式的过程。用户可请求能力，模型负责在已授权范围内路由。 |
| 所有者经济性 | Owner Economy | 优先扩展既有所有者或内部子技能，只有触发、产物、知识或安全边界独立时才考虑新增顶层 owner。 |
| 兼容入口 | Compatibility Surface | 为迁移、重命名或旧调用保留的临时入口；新工作应路由到当前规范入口。 |
| 机器标识 | Machine Identifier | 程序使用的稳定 ID、可调用技能名或仓库相对路径；它不是自动面向用户的术语，也不能单独证明实际功能。 |
| 规范术语 | Canonical Term | 当前版本中供用户、模型和 Agent 稳定复用的概念名称；当用户含义、实际功能、关系、验证或权威定义变化时可以有证据地精炼，并保留旧词兼容关系。 |
| 规范表达 | Canonical Expression | 以规范术语描述一个对象真实功能、角色或信息含义的人类可读表达。 |
| 显示名称 | Display Name | 面向用户和报告的规范标签；可与稳定机器标识分离。 |
| 兼容别名 | Compatibility Alias | 为历史调用保留的旧 ID 或技能名；只提供迁移兼容，不代表当前规范命名。 |
| 术语规范化处置 | Terminology Normalization Disposition | 对每个 Agent、信息元或功能元记录保留、语义改写、迁移、上游原名保留或外部证据待核验的行级结论。 |
| 术语准入门禁 | Terminology Admission Gate | 所有经验 Agent 新增或实质能力变化进入当前架构前的强制门禁；缺少规范术语/表达、实际功能证据、处置理由或权限边界时拒绝准入。 |
| 术语计划 | Terminology Plan | 写入前声明拟采用的规范术语、待消歧含义、上游原名及兼容策略；它不代替写入后的实际功能核验。 |
| 术语准入基线 | Terminology Admission Baseline | 已通过术语准入的当前受治理文件及内容哈希快照；新增、修改或移除造成漂移时必须重新准入。 |
| 暂定新增项 | Provisional Addition | 已生成或写入但尚未通过术语准入的学习、安装集成、经验、Skill、脚本、Agent、信息元、功能元、工作流、知识、配置或呈现资产；不得称为当前能力。 |
| 实际功能规范化 | Actual-function Normalization | 根据可执行行为、契约、验证器、信息链接和 Owner 边界形成术语，不以路径或文件名直接判定。 |
| 术语精炼 | Terminology Refinement | 根据当前用户含义、实际功能、Agent 关系、消费者、验证结果和权威定义，对术语进行保留、新增、释义精炼、拆分、同义合并、改名或弃用的版本化过程。 |
| 术语版本 | Term Version | 一个语义映射的当前版本号；术语名称、释义、使用范围或证据发生有效变化时递增，未变化时保持不变。 |
| 术语精炼记录 | Terminology Refinement Record | 保存术语变化前后值、证据哈希、原因、兼容别名、回滚信息和下一权限边界的可审计记录。 |
| 术语演化触发器 | Terminology Evolution Trigger | 触发术语复核的实际变化，例如功能/契约变化、用户纠正、新单元类型、近义词混淆、验证或路由不一致以及权威定义更新。 |
| 待处理术语精炼 | Pending Terminology Refinement | 由意图识别、经验捕捉、学习或架构复盘形成的结构化候选；只有证据完整且不改变机器标识、权限或结构时才可自动应用。 |

功能元的规范功能词必须区分：**Controller** 负责协调有序步骤，
**Query Function** 只获取或检索状态，**Generator** 创建派生产物，
**Validator** 判定契约是否满足，**Synchronizer** 对齐两个已声明状态，
**Converter** 改变表示形式，**Installer** 改变运行环境。文件名前缀只是
候选线索，最终分类必须同时参考可执行/可观察行为、契约、验证器、信息链接
和 owner 边界。

## 技能触发与目录术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| 线索词 | Leading Word | 描述开头用于激活已存在预训练概念的单一紧凑词；它决定模型首轮联想到的能力领域，不能用自造词替代。 |
| 触发分支 | Trigger Branch | 描述中每一种独立任务条件对应的 `Use when` 子句；一个条件只写一次，且不重复正文已说明的步骤。 |
| 三方协作契约 | Three-party Contract | 所有所有者技能共有的固定三行契约：用户提供目标、约束、授权与验收；模型归一化为任务契约并路由；本地 GEA 提供保存点、候选经验、验证记录与回滚边界。 |
| 技能目录 | Skill Catalog | 从所有所有者 `SKILL.md` frontmatter 生成的确定性派生视图 `docs/SKILL-CATALOG.md`；只读，修改所有者后必须重新生成。 |
| 触发评测语料 | Trigger Corpus | 每个所有者至少四条正例与四条近似负例的触发回归语料 `docs/skill-trigger-cases.md`；负例必须接近但应路由到相邻所有者。 |

## 任务与需求术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| 用户原话 | Literal User Goal | 用户明确说出的目标、限制、偏好或问题；优先级高于模型推断。 |
| 可逆假设 | Reversible Assumption | 不改变目标即可调整的本地实现判断；应在简报或回复中标明。 |
| 排除项 | Exclusion | 为防止范围蔓延而明确不做的事项。 |
| 验收标准 | Acceptance Criteria | 用户或系统可观察到的完成条件。每项都应对应验证方式。 |
| 验收结果 | Acceptance Outcome | 当前需求版本和交付版本在约定环境下的验证结果。分为通过、部分通过、失败和未验证，独立于流程状态。见[任务凭据](../skills/codex-task-execution/references/task-evidence.md)。 |
| 未决问题 | Open Question | 当前无法由文件、历史或安全默认值判断，且会影响交付、验证或授权的问题。 |
| 后果性决策 | Consequential Decision | 不同选择会显著改变范围、安全、成本、验证或后续维护的决策。 |
| 项目本地词汇 | Project-local Vocabulary | 仅在具体项目或任务中使用的术语约定；当一个词反复歧义时才写入需求简报。 |
| 术语锁定 | Term Lock | 对同一概念选定一个规范中英文表达，并在本任务或文档族中一致使用。 |
| 术语漂移 | Terminology Drift | 同一词被用于不同概念，或同一概念被多个词反复替换，导致路由、验证或交接变差。 |

## 证据与经验术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| 源事实 | Source Truth | 当前文件、用户授权、运行结果或权威外部来源中可直接核对的事实。 |
| 派生证据 | Derived Evidence | 由索引、报告、摘要、渲染或缓存生成的证据；必须受当前源事实约束。 |
| 图证据 | Graph Evidence | Codebase Memory 等结构化索引提供的仓库关系证据；用于定向阅读和影响分析，但不能替代源文件或运行验证。 |
| 证据梯子 | Evidence Ladder | 先用项目权威文件和已验证经验，再用确定性脚本，最后才用新的模型或外部证据的资源节约顺序。 |
| 经验提升 | Experience Promotion | 将候选经验在足够验证、范围、失效条件和安全边界下提升为可复用规则。 |
| 失效条件 | Invalidation Condition | 一条经验或规则不再适用的触发条件，例如版本变化、路径变化、权限变化或反例出现。 |
| 回归验证 | Regression Validation | 证明修复没有重新引入旧问题或破坏关联行为的检查。 |
| 完成声明 | Completion Claim | “已完成、已修复、已发布、可复用”等结论性说法；必须绑定当前任务证据。 |

## 配置与资源术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| 便携配置 | Portable Profile | 可共享的配置键、选择和占位说明；不含账户、路径、令牌、Cookie 或密钥。 |
| 私有配置 | Private Profile | 本机可用的非秘密偏好记录；位于 Codex Home 私有配置区域，不进入 Git。 |
| 凭据 | Credential | 密钥、令牌、Cookie、证书、认证状态及等价敏感信息；只能通过安全凭据机制处理。 |
| 运行时 | Runtime | Python 环境、Node 依赖、浏览器状态、系统软件及其缓存；不是技能内容，按需单独安装。 |
| 资源经济 | Resource Economy | 在质量和安全不下降的前提下，减少不必要的模型上下文、人力步骤、下载、重复执行与接口数量。 |
| 脚本资产 | Script Asset | 拥有稳定输入、输出、验证和所有者边界的可执行自动化；应像技能和知识一样维护。 |
| 快速验证 | Fast Verification | 面向开发过程的低成本语法、接口或局部行为检查；不能替代发布或完整迭代证明。 |
| 完整验证 | Full Validation | 面向完成、发布或全局变更的完整检查；包括接口、回滚、状态、隐私和无回归证据。 |

## Agent 架构术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| Agent 线束 | Agent Harness | 协调模型、资源、工具、状态、事件、权限和验证的运行/治理层。本地 Global Experience Agent 中主要对应 `codex-self-evolution` 和 `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1`，不是新的外部运行时授权。 |
| Agent 资源 | Agent Resource | 可被 harness 选择、加载、组合或验证的信息元与功能元，包括 owner skill、subskill、脚本、测试、知识、术语、生命周期状态、模型/工具配置和发布证据。 |
| 专家 Agent | Specialist Agent | 由一个 active owner 适配而成的可调用 Agent。其 ID、Skill、触发、输入、输出、验证、工具闸门和往返 handoff 由 owner network 约束，不产生第二套 owner。 |
| 概念 Agent | Concept Agent | 将多个现有 owner 组合为一个可委派的逻辑角色，例如经验记忆、交付、平台或自我进化 Agent；它通过 Agent registry 解析资源和责任，不成为重复的顶层 Skill。 |
| Agent 工具闸门 | Agent Tool Gate | 对高风险或可变更动作的预检与授权边界，例如 Git、发布、安装、凭据、外部服务、破坏性操作和顶层 owner 调整。 |
| 会话分支 | Session Branch | 围绕一个任务或对话状态形成的可恢复路径；本地可由 conversation continuity、项目状态、候选记录、错误反馈、回滚快照和发布证据表达。 |
| 保存点 | Save Point | 经验证后允许影响下一轮执行或发布的状态边界，例如 rollback snapshot、publication envelope、complete iteration proof 和 release evidence。 |
| 扩展表面 | Extension Surface | 能改变 harness 行为或暴露新工具的包、hook、MCP、脚本、项目本地资源或子 agent 模式；必须经过来源、信任、范围、回滚和验证检查。 |
| 项目信任 | Project Trust | 是否加载项目本地可执行/行为资源的输入边界。它不是沙箱；不替代凭据、文件系统、网络、发布或破坏性操作的授权闸门。 |
| 子 Agent | Subagent | 根 Agent 在当前授权下创建的持久子分支；必须记录父会话、注册 Agent profile、目标、授权哈希、隔离写入面、验收、证据化完成、合并验证或取消状态。委派不扩大权限，也不绕过 owner 工具闸门。 |
| Agent 关系图 | Agent Relationship Graph | 根、专业、概念与子 Agent 之间的类型化关系模型；只描述从属、组合、委派、交接、证据订阅、验证与回归，不等同于 owner、权限或写入权。 |
| Agent 关系快照 | Agent Relation Snapshot | 在委派或关系复核时依据当前 profile、owner network、错误索引与目标生成的只读关系投影；可自动刷新派生关系，但不能改变 canonical owner、父级从属、权限、写入面或工具闸门。 |
| 共享信息元 | Shared Information Unit | 可被多个 Agent 层消费的受治理信息元，例如脱敏错误分类、当前术语、owner/profile registry 与结构基线；共享的是引用和规则，不是原始私有内容。 |
| 共享功能元 | Shared Functional Unit | 可由多个 Agent 层按同一 owner route 调用的功能元，例如错误反馈路由、owner 路由、关系投影与传输恢复；“共享可调用”不表示共享写 owner 或自动获得副作用权限。 |
| 证据订阅 | Evidence Subscription | Agent 对相关共享信息元或功能元的只读或 owner-routed 订阅关系；订阅可按证据自动增减，但不授予资源所有权。 |
| 协作模式 | Collaboration Mode | 为完成当前目标选择的协调拓扑，例如单 owner、顺序交接、隔离并行、提议者-执行者-验证者、负责人-专家-审阅者-记录者或长期轨迹；模式不是权限。 |
| 调用者上下文 | Caller Context | 当前调用者、模型提供方、模型和兼容 host 的非秘密标签。会话身份由持久 Session ID 决定，因此不同授权用户或模型可在保存点继续；标签本身不授予权限。 |
| Agent 事件循环 | Agent Loop | 从用户目标、经验上下文、资源选择、工具闸门、结果观察到保存点提交的有序执行循环；它描述阶段和证据，不授权隐藏后台工作。 |
| Agent 阶段 | Agent Phase | Harness 当前可接受的操作状态，例如 idle、turn、compaction、branch_summary 和 retry；结构性突变只能发生在 idle 或验证过的保存点边界。 |
| 持久会话条目 | Durable Session Entry | 可用于恢复、分支、压缩、审计或发布证明的最小状态记录；本地对应生命周期状态、错误报告、候选记录、迭代证明和发布证据。 |
| 工具调用生命周期 | Tool Call Lifecycle | requested、preflighted、authorized、executed、observed、verified、captured_or_reported 的工具行为状态链；非幂等副作用不得凭模型意愿重试。 |

## Git 与发布术语

| 中文术语 | English term | 规范定义 |
| --- | --- | --- |
| Git 里程碑 | Git Milestone | 初始化、提交、合并、变基、标签、推送或 Release 等会改变版本历史或外部可见状态的事件。 |
| 暂存范围 | Staged Scope | 当前准备提交的精确路径集合；不能混入无关工作区变更。 |
| 私有发布 | Private Release | 面向私有远程或私有 GitHub Release 的发布流程；仍需验证、版本、说明、可见性与权限证据。 |
| 公开发布 | Public Release | 会让内容对外公开的发布流程；需要更强的隐私、版权、说明和显式授权门槛。 |
| 发布元数据 | Publication Metadata | 版本号、CHANGELOG、release note、README、标签、远程、可见性和发布证明。 |
| 本地检查点 | Local Checkpoint | 记录当前仓库、分支、提交或路由状态的本机恢复锚点。 |

## 平台契约术语

- **决策请求 / Decision Request**：人机交接的最小可执行记录，包含问题、范围、选项、状态与保留期；人类回答只解除该项请求的阻塞，不构成执行授权。
- **资源证据 / Resource Evidence**：资源观测的五种取值（observed、estimated、budget、quota、unavailable）及来源、时间、新鲜度与聚合规则；unavailable 不得被推算填充。
- **能力描述符 / Capability Descriptor**：owner 的非触发集合、成本等级、资源需求、验证器、回滚方式与下一授权边界；它是投影，不授予权限。
- **计划存储 / Plan Store**：工作区任务计划的持久层，schema v2；读取兼容 v1，写入只产生 v2，幂等键记录在同一文件。
- **幂等键 / Idempotency Key**：客户端提供的 8–128 字符键；重复提交返回既有记录而不是产生重复写入。
- **消费者契约 / Consumer Contract**：声明某个投影或界面读取哪些契约版本、哪些字段与哪些扩展点的受控清单；消费者不得自行推断未在清单中的字段，也不得把投影值当作执行授权。

## 术语维护规则

1. 优先复用本表术语；只有当现有术语无法表达新的协作边界、验证边界或用户可见概念时才新增。
2. 新术语应同时给出中文、稳定英文、三方共同含义、使用范围和失效条件。
3. 项目、论文、产品或领域专有术语不直接进入本表；先放入项目本地词汇、领域术语表或需求简报。
4. 候选经验中的术语可用于受控试用，但在验证和提升前不得成为强制路由规则。
5. 改名或废弃术语时保留兼容说明，更新引用文档，并用搜索或脚本验证旧术语不会误导路由。
6. 用户问“这是什么意思”时，优先用本表解释；用户使用近义词时，模型可映射到稳定 term 并说明映射。
7. 每次全局意图识别、需求简报或经验写回改动，都要检查本表是否需要新增映射、严格区分或失效条件；不能因文档路径存在就视为已使用。
8. 新增用户习惯时只记录非敏感、可复用的表达模式；个人身份、凭据、原始私密对话和未验证推断不得进入全局术语表。
9. 术语文档的扩张必须同步更新意图策略、消费它的功能元和定向验证器；无法证明消费关系时保留为候选，不宣称全局生效。
10. 规范术语不是永久常量。当前用户纠正、实际功能/契约、Agent 关系、消费者行为、验证结果或可靠外部定义发生变化时，必须重新评估并酌情精炼。
11. 安全的自动精炼只允许更新术语、定义、映射、版本、证据和兼容别名；机器标识、可调用路径、owner、Agent 结构和权限变化仍走各自独立闸门。
12. 改变规范术语时，旧规范词自动进入兼容别名；每次变化记录证据签名、版本、失效条件和回滚来源。没有净改进证据时保留当前版本，避免为了变化而变化。

## 使用约定

1. 用户用“目标、产物、约束、授权”描述需求；不必指定内部子技能。
2. 模型先选择顶层所有者，再选择子技能或参考材料；不得把导入包名称当成新的默认入口。
3. Global Experience Agent 以任务契约、交接、Agent Memory 和验证证据连接模块；候选经验和错误反馈在验证前不改变默认行为。
4. “同步”指经过验证的私有 Git 同步；“发布”还要求版本、说明和发布闸门。两者都不等于未经授权的外部行动。
5. 当需求中出现反复歧义的领域词，模型应把它写入项目本地词汇，而不是污染全局协作术语表。
6. 意图识别低置信时，先给出少量 Intent Clarification Grill-me，再创建 bounded work；不得用猜测替代澄清，也不得把澄清问题当作授权请求。

## English Appendix (Stable Model Terms)

Use **Collaboration Terminology** for the shared vocabulary used by the user,
the model, and the local Global Experience Agent. Use **Owner Skill** for the single
public discovery surface; use **Owner-internal Subskill** for a routed
capability that shares the owner's artifact and safety boundary. A
**Compatibility Import** preserves reusable upstream material while translating
it to the local authority, privacy, configuration, and validation contract.
**Canonical Source** is versioned architecture content; a **Global Interface**
is its managed Codex Home discovery link. A **Candidate Experience** is
advisory until supported by verification evidence and an appropriate promotion
decision. A **Project-local Vocabulary** belongs in the task or project brief
when repeated ambiguity affects delivery; it does not create a global term by
itself.

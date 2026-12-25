# 视觉设计子 Agent 学习来源（learned sources）

用途：视觉优化/评审时优先参考以下本地镜像仓库（只读引用；不复制授权受限资产进入模板）。本地根目录：
`$ARCHITECTURE_ROOT\.runtime\software\visual-design-learning\`

| 来源 | 本地路径 | 适用场景 |
|---|---|---|
| hallmark (Nutlope) | `hallmark/` | 网页/界面视觉打磨原则：层次、间距、对比、微交互，适合工作台面板/卡片优化 |
| awesome-design-md (VoltAgent) | `awesome-design-md/` | Markdown 设计规范合集：排版、配色、图表、写作与展示，适合知识/Markdown 渲染与文档 |
| impeccable (pbakaus) | `impeccable/` | 设计细节与“不可挑剔”标准：可读性、对齐、一致性检查，适合主题一致性审计与最终打磨 |
| taste-skill (Leonxlnx) | `taste-skill/` | 品味驱动的审美判断与反模式，适合风格选择、避免廉价感、明暗主题品味统一 |

用法：
1. 视觉评审前先阅读对应 README 与 examples，提取 3–6 条可直接执行的规则；
2. 把规则映射到工作台现有语义 token（--brand/--surface/--muted-foreground 等），不得引入硬编码色值；
3. 产出偏差清单与最小修复，保留证据路径；
4. 引用来源仅用于学习与判断，不把受版权保护资产复制进模板/产物。

验证：`scripts/Test-VisualDesignAgent.ps1 -RepositoryRoot $ARCHITECTURE_ROOT`。

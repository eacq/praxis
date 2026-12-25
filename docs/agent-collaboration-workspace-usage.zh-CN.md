# 智能体协作工作台：启用与使用

[English summary](#english-summary) · 中文说明见下文。

## 现在的正确打开方式

正式入口已经升级为版本锁定的 Codex Runtime Overlay。它不是右侧浏览器，也不是 MCP HTML 沙箱；协作页面作为 Codex 宿主的直接 React 路由运行，左侧栏项为内建目的地，中央区域启动后自动打开。

1. 完全退出所有 Codex 窗口。
2. 双击 `F:\codex\启动-Codex原生协作工作台.cmd`。
3. 启动器会核对 Codex 包版本、官方 `app.asar` 哈希、Overlay 哈希和 IPC 清单；任何一项不匹配都会拒绝启动。
4. 成功后，左侧显示“智能体协作工作台”，中央显示工作看板、Agent 团队、共享单元和运行治理。

正在运行官方 Codex 时，启动器不会强行结束它，也不会启动一个共享配置的重复实例。本页面完成交付后，需要先退出当前 Codex，再执行上面的双击入口。

当前锁定版本为 `OpenAI.Codex 26.803.10989.0`，Overlay 为 `v1.10`。中央界面沿用此前网页版的三栏结构、七列工作看板、团队关系、运行来源、资源证据、执行记录和右侧检查器，但它们现在直接渲染在 Codex 原生 React 路由中，不使用 iframe 或网页容器。官方安装目录 `C:\Program Files\WindowsApps` 未被修改。Codex 更新后，未知版本默认拒绝；继续使用官方 Codex 和 MCP 中央页面作为降级回退，等待重新探测、构建和验证。

正式入口必须位于 Codex 左侧栏，并替换中间的主内容区域。右侧内置浏览器中的 `file:///.../latest.html` 是旧的显式故障回退，不是工作台入口；正常打开或刷新工作区不会再自动打开该页面。

## 它是不是浏览器页面

主入口不是系统浏览器页面。Multica 桌面端使用 Electron 宿主、React 页面路由和本地 daemon；Codex Desktop 本身也有桌面宿主和内嵌渲染层。因此本工作台采用相同的职责分层：

```text
Codex 桌面宿主
  -> 左侧全局应用入口
  -> 中央内嵌协作页面
  -> 本地宿主适配器
  -> Global Experience Agent 持久状态
```

`F:\codex\.codex\project\agent-collaboration-workspace\latest.html` 只是回滚和诊断产物，不是日常主入口。

## MCP 回退入口

安装仍保留本地服务 `agent_collaboration_workspace`，但它只在 Runtime Overlay 因版本不兼容而拒绝启动时使用。MCP 页面位于 Codex 中央沙箱，不是完全原生入口；右侧 `file://` 页面仍只允许显式故障回退。

1. 完全退出所有 Codex 窗口。
2. 等待 5 秒。
3. 重新启动 Codex。
4. 在左侧找到“智能体协作工作台”，点击进入。

一次性后台助手只等待本次 Codex 退出，写入后自行结束；它不是常驻监控。

## 日常使用

- “统一操作控制台（Ctrl/Cmd+K 或 `/`）”：输入任务标题、负责人或动作关键词过滤命令，`↑`/`↓` 选择、`Enter` 执行、`Esc` 关闭；支持打开视图、刷新/继续/恢复、修改设置、路由负责人和直接打开任务。
- “首次引导”：首次打开时顶部显示欢迎横幅，说明继续/恢复入口与命令面板快捷键；点击“知道了”后记忆关闭状态。
- “刷新智能体协作工作台”：重新生成工作项和运行投影。
- “继续当前工作项”：从最近的可接受保存点继续。
- “把某个子任务委派给子 Agent”：创建有边界、有验收标准的子任务。
- “复核并接纳子 Agent 结果”：验证后合并 child 结果。
- “取消某个子 Agent”：只取消对应 child lifecycle；不会批量结束所有 Codex 进程。

演示快照保持只读；连接真实桥接后，状态修改仍由固定 action allowlist 转发到 Global Experience Agent。界面可以提交刷新、Resume、Continue、负责人路由、工作项跨列移动和任务设置，但 UI 不直接写 durable state，也不创建第二个控制器。所有结果仍以 Global Experience Agent 的 StartWork、Continue、Resume、DelegateSubagent、JoinSubagent、CancelSubagent 等持久化操作和稳定投影为准。

工作台默认采用与 Codex 一致的浅色主题；右上角主题按钮可以切换并记住 Obsidian 风格深色主题。左下角产品标识为 Global Experience Agent，Multica 仅作为交互设计参考来源。

## 更新兼容与回滚

- 能力探针：`F:\codex\scripts\Probe-CodexMulticaShell.ps1`
- 回退入口：`F:\codex\scripts\Open-AgentCollaborationWorkspace.ps1`
- 取消服务注册：`codex mcp remove agent_collaboration_workspace`
- 状态与配置备份：`F:\codex\.codex\project\agent-collaboration-workspace\backups`

实现不会修改 `C:\Program Files\WindowsApps`、`app.asar` 或 MSIX 签名内容。Codex 更新后如果所需宿主锚点消失，适配器降级并保留回退入口，不会继续应用未知版本补丁。

## 当前边界

工作台已经是 Codex 左侧全局入口和中央内嵌页面，但后端仍是只读投影。真正的 Multica 式无人值守队列需要 durable queue、worker lease、Codex CLI JSONL 事件、幂等终态回写、评论续跑和精确进程取消；这些会作为独立后端阶段验证，不能因为 UI 已接入就宣称完成。

## 来源与许可

视觉、前端组织和任务运行机制以 [Multica](https://github.com/multica-ai/multica) 当前固定提交 `90eadd940a47b55d654a1496b04520ef69a1188c` 为参考。Multica Copyright 2025-2026 Multica, Inc.，受仓库内完整 Multica License 与 NOTICE 约束。任何实质派生的 Multica UI 必须保留 Multica 名称、标识、版权和 attribution；本地内部使用不等于获得对外托管、嵌入销售或去品牌授权。

## 新增界面与命令（2026-10-28）

界面：

- 检查器新增：计划图（当前节点高亮、可局部重跑标记）、面包屑、资源证据三态
  （observed/estimated/unavailable）、owner 理由（依据、匹配触发词、已检查的
  非触发边界）、决策箱（同意/驳回，驳回需填写原因）。
- 看板卡片新增「待决策 N」徽标；投影为空时显示空状态，投影超过 30 分钟未更新
  时显示 stale 提示。

命令：

```powershell
# 计划清单校验（88 任务、无环、进度对账）
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Test-AgentPlatformPlanManifest.ps1

# 计划清单 → 派生看板（-Apply 写盘，-Verify 检查漂移）
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Sync-AgentCollaborationPlatformPlan.ps1 -Apply
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Sync-AgentCollaborationPlatformPlan.ps1 -Verify

# UI 测试与构建
cd F:\codex\agent\10-interfaces\codex-multica-shell
npm run test:ui
npm run build:ui
```

## English summary

The workspace launcher depends on a matching Windows host build and a verified overlay. Review the local installation and recovery instructions before starting. The skill lookup in the main README works independently.

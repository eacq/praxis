# 自动优化额度与长路径恢复手册

[English summary](#english-summary) · 中文说明见下文。

## 目的

本手册用于维护 `codex-agent-workbench-continuous-iteration` 的无人值守
heartbeat。它解决两类容易被误判为“自动化卡死”的问题：

1. LLM/Codex 模型额度耗尽；
2. LoopX quota 命令参数或仓库路径过长导致的守门失败。

模型额度和 LoopX quota slot 是两个独立的边界。LoopX slot 可用不表示模型
仍有足够额度；模型额度恢复也不会自动授权绕过 LoopX 的 `should-run`、验证和
写回门禁。

## 每次唤醒的最小顺序

1. 复用唯一 GEA session
   `global-experience-20260812T125028Z-48102e35`，仅在状态过期或缺失时
   `Resume`，确认 `phase=idle` 且 `pending_writes=0`。
2. 对唯一 `F-codex` 做一次真实 MCP read；不要用 UI 健康状态代替读取证明。
3. 使用当前 LoopX Windows 适配器读取 quota。参数名称必须使用：

   ```powershell
   & F:\codex\scripts\Invoke-LoopX.ps1 --format json quota should-run `
     --goal-id codex-agent-workbench-continuous-iteration `
     --agent-id codex-workbench-auto-iteration `
     --available-capability workspace_maintenance `
     --available-capability cdp_validation `
     --available-capability global_experience_agent_resume `
     --host-surface codex_app `
     --scheduler-owner host_automation `
     --execution-mode hosted_automation `
     --turn-envelope `
     --turn-instance-id automation
   ```

   `--runtime-profile codex_app_heartbeat` 是上述三个 host 参数的快捷方式，
   不得与它们同时使用。旧参数 `--goal`、`--agent` 和 `--capability` 不属于
   当前适配器契约，出现 `unrecognized arguments` 时必须记录失败并停止该段。

4. 只有 `should_run=true` 且 `delivery_allowed=true` 时，才选择一个有边界的
   P0/P1/P2 todo。若返回 `autonomous_replan_required`，先完成一个可验证的
   successor/no-follow-up 重规划，不要直接进行 surface-only 轮询。
5. 只有在 artifact、窄验证、GEA save point、LoopX refresh-state/todo 写回
   均成功后，才允许 `quota spend-slot --slots 1 --execute`。poll、blocker、
   参数修复、失败验证和 transport recovery 均不得 spend。

## 额度耗尽与恢复规则

- 模型额度不足时：保存当前 GEA 状态和 LoopX 证据，返回可恢复停点；不要重试
  同一昂贵调用，不要创建第二个 GEA、窗口、MCP listener 或 heartbeat。
- `should_run=false` 时：不编辑、不 spend，保持静默状态。
- quota 参数错误、scheduler identity mismatch 或 `blocked_health` 时：记录
  Error Feedback，修复命令契约后重新读取；修复动作本身不 spend。
- 自动化连续两次在同一可执行路径无进展时，保留 `refresh-state` 和 blocker，
  不通过高频重试制造额外 LLM 消耗。

## Filename too long 处理

`.runtime/software/.../pnpm-store/...` 等深层依赖路径只能作为诊断输入，不能
被宽泛 `rg`、全量递归 Git 扫描或复制流程反复展开。处理顺序如下：

1. 先使用固定的仓库根、目标模块和公开元数据清单；
2. 通过 `Win32_Process` 的完整 executable path、command line、profile、父链
   与 listener port 做精确筛选，不按进程名泛匹配；
3. 对验证只读取 `status --short`、清单、hash 和错误摘要；不读取快照用户内容；
4. 发现长路径时记录原始失败报告和安全替代路径，保持共享演示端 `4173`、
   Native `v1.83` 和 `9335` 不变。

## 验收清单

- [ ] GEA 是同一 session，`phase=idle`，pending writes 为 0；
- [ ] `F-codex` 有真实 MCP read 证据；
- [ ] quota 使用当前参数契约并返回结构化 decision；
- [ ] 一次 bounded segment 有 artifact 和窄验证；
- [ ] 失败尝试进入 Error Feedback，且未 spend；
- [ ] 演示端、projection、CDP verifier、Native 融合端仍共用
  Optimization Assessment v2、Task Summary v2、Work Item Planning v2；
- [ ] 不创建残留窗口/进程，不触碰官方 WindowsApps Codex、Native v1.83、
  `9335`、credentials、production、publishing 或破坏性 Git。

## English summary

This maintenance note covers quota exhaustion and long Windows paths. Check the interrupted run and its saved state before attempting recovery. It does not schedule a job.

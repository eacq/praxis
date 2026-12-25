# Native CDP 恢复运行手册

[English summary](#english-summary) · 中文说明见下文。

本手册定义工作台自动迭代对 Native 融合端 CDP 通道的动态发现与单实例恢复边界。当前文件、进程、端口和 target 是事实来源；历史 todo、session、端口和截图仅可作为参考。

## Native 身份

- 官方 WindowsApps Codex 与配置中的 Native Collaboration Overlay 是不同运行表面。只有 executable path 与 `config/codex-native-collaboration-overlay.json` 的 active release 一致，且 CDP target 为 `app://-/index.html`，才可声明 `native_cdp_channel`。
- 普通 Chrome、演示端、静态页面、未知 Electron 进程或只有开放端口但无匹配 target 的进程都不是 Native CDP。
- 不修改官方 WindowsApps 包，不控制用户日常 Chrome，不用历史截图或 projection parity 冒充当前 Native 证据。

## 每轮动态探测

1. Resume 同一 GEA session，并确认 accepted savepoint、`phase=idle`、`pending_write_count=0`。
2. 从当前 Overlay 配置解析 active executable，不沿用历史 release、端口、todo 或 session ID。
3. 对计划使用的端口运行：

   ```powershell
   & F:\codex\scripts\Test-CodexNativeCollaborationOverlay.ps1 -RepositoryRoot F:\codex -CdpPort 9334
   ```

4. 只有输出同时满足 `native_cdp.available=true`、`native_cdp.reason=verified` 且 `available_capabilities` 包含 `native_cdp_channel`，才可把该 canonical capability 传给 LoopX。
5. 随后使用 `cdp-verify.mjs app://-/index.html --cdp-port 9334 --viewport 1440x900 --theme light` 获取当前真实 Native 证据。

## 单实例恢复

正在运行的进程无法事后增加 Electron remote-debugging 参数。若当前只有无 CDP 的 WindowsApps Codex，当前轮不得伪造通道，也不得启动并行 Native 窗口。

在官方 Codex 已退出的主机恢复边界，使用配置锁定的 Overlay 作为唯一 Codex 窗口启动；正常单实例模式允许显式 CDP 端口，`-IsolatedTest` 仅用于独立测试 profile：

```powershell
& F:\codex\scripts\Start-CodexNativeCollaborationOverlay.ps1 -RepositoryRoot F:\codex -RemoteDebuggingPort 9334
```

启动后必须重新运行动态探测；未验证前不得声明能力。端口被占用、executable 不匹配、target 缺失或 `/json/list` 请求失败都保持 `native_cdp_channel` 缺失。

## 缺失通道时

- 缺少 Native CDP 只阻塞必须依赖真实 Native 窗口证据的 segment，不阻塞 projection、GEA durable state、LoopX repair、组件测试、构建或 headless 验证。
- 当前 selected todo 若只因 Native CDP 不可执行，应保留 typed Native blocker，并选择当前 phase 中不要求该能力的 material advancement；不得重复 poll、重复 spend 或把整个自动优化循环退出。
- 恢复与探测不消耗 LoopX slot。只有 artifact、validation、同一 GEA durable writeback 和 LoopX refresh 全部通过后，material advancement 才可 spend 一个 slot。

## English summary

This runbook covers discovery and recovery of a single local debugging endpoint. Verify the intended running instance before reconnecting and preserve unrelated sessions.

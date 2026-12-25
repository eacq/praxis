# 响应区域安全偏移回归

[English summary](#english-summary) · 中文说明见下文。

本回归项验证工作台在 Windows 任务栏不稳定自动隐藏时仍保留安全偏移，且响应区域、任务聚焦检查器和全屏面板使用同一组 CSS 契约。

## 契约

- `--workbench-taskbar-clearance` 表示任务栏安全底线。
- `--workbench-bottom-inset` 是外壳和浮层共同使用的底部内缩。
- `--workbench-shell-clearance` 表示外壳已经消费的内缩。
- `--workbench-response-clearance` 表示响应区域还必须保留的底部内缩。
- `.primary-content[data-response-area="true"]` 的 `padding-bottom` 必须覆盖 `--workbench-response-clearance`。

只移动外壳而不移动响应区域是不合格的：任务摘要、任务讨论、运行记录和 Markdown 预览可能仍被任务栏遮住。

## 窄范围验收

在已有演示端 `http://127.0.0.1:4173/` 上运行：

```powershell
Set-Location F:\codex\agent\10-interfaces\codex-multica-shell
npm run test:ui
npm run build:ui
node cdp-verify.mjs http://127.0.0.1:4173/ --out evidence\response-offset-regression --viewport 1440x900 --scale-check 390x844 --shortcut-check --optimization-check
```

CDP 必须同时证明：

- 任务聚焦在桌面端保持同一行，在移动端重排为检查器在上、响应区域在下；
- 检查器的横向和纵向滚动契约为 `auto`；
- 全屏后底部不超过 `safeBottom`，恢复后 `data-maximized` 清除；
- 响应区域 `padding-bottom >= --workbench-response-clearance`；
- 1440x900 和 390x844 均无横向溢出。

Native 真实窗口证据仍必须连接已存在的官方 CDP target；没有 target 时只记录可恢复 blocker，不启动第二个 Native 实例。

## English summary

Verify the response controls and task inspector at the edge of the Windows work area. Include a visible taskbar and the auto-hide case in the review.

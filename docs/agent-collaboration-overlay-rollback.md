# Agent Collaboration Overlay 回滚 Runbook（CP-705）

[English summary](#english-summary) · 中文说明见下文。

状态：active（2026-10-28，v1.87-native-26.1023-reanchor）
适用：`F:\codex` 的 Codex Native Collaboration Overlay 壳层
关联：`config/codex-native-collaboration-overlay.json`、`scripts/Build-CodexNativeCollaborationOverlay.ps1`、`scripts/Start-CodexNativeCollaborationOverlay.ps1`

## 1. 前置事实

- Overlay **不修改**官方 Codex 包：构建时从已安装包读取 `app\resources\app.asar`，把补丁产物写到 `.runtime\software\codex-native-collaboration-shell\releases\<release_directory_name>`，启动时同步到同目录下 `active\` 并运行 `active\app\ChatGPT.exe`。
- 2026-10-28 起覆盖层改为「检测最新版本并重锚」：`Build-CodexNativeCollaborationOverlay.ps1` 用 `Get-AppxPackage -Name OpenAI.Codex` 按版本降序取最新安装包，自动发现并持久化 renderer/main/preload/sidebar 锚点（`config/codex-native-collaboration-overlay-anchors.json`），release 名带版本与源 ASAR 哈希前缀；`Start-CodexNativeCollaborationOverlay.ps1` 仍校验 release manifest 的源 ASAR 哈希与包版本是否等于当前安装，不一致时提示重新构建，而不是静默失败。
- 当前绑定：`OpenAI.Codex 26.1023.6123.0`（app_version 26.1023.50603，app.asar sha256 `773eaad4…`），release `26.1023.6123.0-773eaad4-overlay-v1.87-native-26.1023-reanchor`，overlay asar sha256 `f26da9a7…`。
- 本机运行限制：release 与 `active` 副本里的 `app\chrome.dll` 关闭了 Electron fuse `EnableEmbeddedAsarIntegrityValidation`（wire index 4 由 `1` 改 `0`），否则 Electron 拒绝加载被修改的 `app.asar`。只改覆盖层副本，官方安装目录未动。

## 2. 回滚目标

回到“官方未加 overlay”的可用状态，且不触碰官方安装目录：

1. 停止 overlay 进程（如有）；
2. 移除 `active\`（overlay 专有副本，删除安全）；
3. 直接从开始菜单/AppsFolder 启动官方 Codex。

## 3. 可执行回滚命令（PowerShell 5.1）

```powershell
$releaseRoot = 'F:\codex\.runtime\software\codex-native-collaboration-shell\releases'
$active = Join-Path $releaseRoot 'active'

# 1) 停止 overlay 进程
Get-Process ChatGPT -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

# 2) 删除 overlay 的活动副本（可随时由 Start 脚本重新生成）
if (Test-Path -LiteralPath $active) { Remove-Item -LiteralPath $active -Recurse -Force }

# 3) 启动官方 Codex（未被修改）
$package = Get-AppxPackage -Name 'OpenAI.Codex' | Select-Object -First 1
if ($null -eq $package) { throw 'Official Codex package not found.' }
Start-Process ('shell:AppsFolder\{0}!App' -f $package.PackageFamilyName)
```

## 4. 验证（回滚是否干净）

```powershell
# 4.1 只有官方包内进程，没有 active 副本在跑
Get-Process ChatGPT -ErrorAction SilentlyContinue | Select-Object Id, Path

# 4.2 active 目录已不存在
Test-Path 'F:\codex\.runtime\software\codex-native-collaboration-shell\releases\active'   # 期望 False

# 4.3 官方 ASAR 未被修改（应与安装包声明一致）
$pkg = Get-AppxPackage -Name 'OpenAI.Codex' | Select-Object -First 1
(Get-FileHash -LiteralPath (Join-Path $pkg.InstallLocation 'app\resources\app.asar') -Algorithm SHA256).Hash.ToLowerInvariant()
$pkg.Version
```

期望：`4.2` 为 `False`；`4.3` 输出 `26.1023.6123.0` 与 `773eaad4…`（官方包自身哈希，未被覆盖层修改）。

## 5. 恢复 overlay

```powershell
# 5.1 构建（自动检测最新安装包，锚点缺失时自动发现并写入 anchors 文件）
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Build-CodexNativeCollaborationOverlay.ps1 -RepositoryRoot F:\codex
# 5.2 校验并启动
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Start-CodexNativeCollaborationOverlay.ps1 -RepositoryRoot F:\codex -ValidateOnly
powershell -NoProfile -ExecutionPolicy Bypass -File F:\codex\scripts\Start-CodexNativeCollaborationOverlay.ps1 -RepositoryRoot F:\codex
```

`-ValidateOnly` 期望返回 `status = validated`、`official_package_modified = false`、bridge 渠道为 `xnc:workspace` / `xnc:workspace-action`。

若官方 Codex 升级后启动失败，先检查：1) `--user-data-dir` 配置目录是否被官方新版本迁移；2) anchors 文件是否仍匹配（version/asarSha256 索引）；3) `chrome.dll` fuse 位是否在重建释放目录时丢失（重建会从官方包拷贝 chrome.dll，需重新关闭 fuse 4）。fuse 关闭命令：

```powershell
$dll = 'F:\codex\.runtime\software\codex-native-collaboration-shell\releases\active\app\chrome.dll'
$bytes = [IO.File]::ReadAllBytes($dll)
$sentinel = 'dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX'
$text = [Text.Encoding]::ASCII.GetString($bytes)
$i = $text.IndexOf($sentinel)
if ($i -lt 0) { throw 'fuse sentinel not found' }
$wire = $i + $sentinel.Length + 1   # sentinel 后 1 字节为 0x01 计数
if ($bytes[$wire + 4] -eq 0x31) { $bytes[$wire + 4] = 0x30; [IO.File]::WriteAllBytes($dll, $bytes) }
```

## 6. 证据

- 版本/哈希绑定：`config/codex-native-collaboration-overlay.json`；release `overlay-manifest.json`（source_asar_sha256 `773eaad4…`、overlay_asar_sha256 `f26da9a7…`、patched files 4 个）。
- 真机验证：`.codex/project/collaboration-platform/cp704-native-ipc/release-v187/ipc-verification.json`（8/8 checks passed）、`sidebar-route/main-window-before.png`、`sidebar-route/main-window-after.png`。
- 构建/启动前置校验：`scripts/Build-CodexNativeCollaborationOverlay.ps1`、`scripts/Start-CodexNativeCollaborationOverlay.ps1`。
- 测试：`cd F:\codex\agent\10-interfaces\codex-native-collaboration-shell && node --test test-overlay-builder.mjs test-native-service.mjs`（10/10 pass）。

## 7. 限制与边界

- 本 runbook 不授权修改官方 Codex 安装目录。
- fuse 关闭只作用于 `.runtime\software\...\releases\*` 的覆盖层副本；升级/重建后必须重新确认 fuse 状态（见 §5）。
- 若 anchors 探测失败（revision 前缀 / 锚点不唯一），构建脚本以非零退出并给出具体文件与锚点；此时需要更新 anchors 文件或补 `discover-anchors-*.mjs` 探测，不得绕过校验直接启动。

## 8. 自动化说明（2026-10-28 重锚后）

- 构建脚本 `scripts/Build-CodexNativeCollaborationOverlay.ps1` 现在会在拷贝完运行目录后自动调用
  `Set-AsarIntegrityFuseDisabled`：定位 overlay 副本 `chrome.dll` 里的 Electron fuse sentinel
  （`dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX`），把 fuse 4（`EnableEmbeddedAsarIntegrityValidation`）
  从 `1` 改为 `0`，因此重建 release 后不再需要手工关闭 fuse。输出 JSON 的 `fuse_patched` 字段记录结果。
- 每次官方 Codex 升级后，`-ApplyUpdate`（或直接从新版本重建）会自动重新锚定版本、ASAR 哈希与 release 目录名；
  若新版本锚点探测失败，构建脚本以非零退出并输出缺失的锚点，不会静默生成不可用 release。
- 真机验证证据（v1.87 重建后）：`.codex/project/collaboration-platform/cp704-native-ipc/final-verify/`
  （`native-ipc-evidence.json` 8/8 检查通过、`board-final.png` 侧栏点击后的原生工作台截图）。
- 全量双绿证据：`.codex/validate-cp805-f1.log`、`.codex/validate-cp805-f2.log` 与
  `.codex/project/collaboration-platform/verify/cp805-final-double-green-*.json`。

## English summary

Use this runbook to assess a version-specific workspace overlay and restore the prior launcher and files when needed. Check the target installation and backup before any replacement.

# ADR-0001: 文件存储与命名规范 v1.0.0 正式登记

[English summary](#english-summary) · 中文说明见下文。

- 状态：已采纳（initial adoption，2026-08-10）
- 所有者：codex-file-organization；架构评审：codex-architecture-iteration

## 上下文（Context）

不同任务在不同位置生成不同文件结构，临时文件未清理，破坏规范且影响复现。需要覆盖全局与局部两层、Agent 与人类团队/企业协作两种模式的存储与命名契约，且规范本身可演化。

## 决定（Decision）

采纳 docs/file-storage-and-naming-standard.md v1.0.0：
- 全局 00-90 编号区 + 根文件白名单与显式例外；
- 局部任务工作区（00-inbox/10-active/20-reference/30-output/40-archive + manifest.json + 任务计时）；
- 临时文件生命周期（quarantine + SHA-256 + ISO 15489 保留期）；
- 字典管理唯一源与术语准入；
- 图书馆编号（DDC 式 00-90、RFC 顺序号、CalVer、SemVer、GB/T 7714）；
- 人类团队/企业协作映射（CODEOWNERS、评审门、ADR 决策、handbook-first）；
- 规范演化机制（第 12 节：SemVer + ADR + 术语准入 + 别名保留 + 迁移窗口 + 回滚）。

## 后果（Consequences）

- 正面：任务可追溯、结束无残留、人机共用同一架构、规范可版本化演进。
- 负面：存量多根目录需迁移窗口；已跟踪历史目录（knowledge/、codex-provider-switch/）保留为 deprecated 别名而非删除；迁移成本与评审义务随每次全局迭代延续。
- 验证：Test-TaskWorkspace.ps1、编码门、Sync/Test-AgentFilesystem（drift 0）、术语准入（learning-result + script-generation）、拓扑/注册表/运行根测试均通过。

- 回滚：本记录与规范文档均受 Git 跟踪/快照保护；迁移仅涉及未跟踪忽略文件（可隔离恢复），已跟踪文件未移动。

## English summary

This decision records adoption of the file storage and naming standard. Check its owner and the current policy before proposing a revision.

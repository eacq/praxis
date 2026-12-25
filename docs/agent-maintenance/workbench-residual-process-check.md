# 工作台关闭残留检查

[English summary](#english-summary) · 中文说明见下文。

工作台关闭验证必须针对本次启动的精确主机树，而不是按 `node.exe`、`ChatGPT.exe` 或其他进程名泛匹配。记录启动时的 executable path、完整 command line、user-data profile、父进程和监听端口；关闭后用同一组字段重新枚举。

验收要求：

- 本次工作台 host tree 的匹配进程数为零；
- 既有官方 WindowsApps Codex tree 不被匹配、不被终止；
- `4173` 演示端、Native v1.83 和 `9335` 旧实例按各自所有权隔离记录；
- 发现残留时只记录精确 Error Feedback 和恢复点，禁止按进程名泛杀；
- 清理完成后重新验证监听端口与 parent-child 关系，并把证据写回 LoopX。

这是短期关闭验收规则；中期应脚本化启动快照与关闭后对比，长期再根据两次独立等价观察评估是否进入默认工作流，不能因为一次成功就改变全局清理策略。

## English summary

Identify residual processes using the exact host tree started by the test. Preserve other applications and processes that share an executable name.

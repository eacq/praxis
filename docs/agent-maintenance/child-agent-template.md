# Child Agent Template Maintenance Guide

The child-Agent template describes bounded, executable children under the single Global Experience Agent. It is a contract and documentation surface, not a second controller.

## Required child boundary

Every child needs a parent session, registered profile, bounded goal, authority hash, isolated write surface, acceptance criteria, and a named merge verifier. A durable `DelegateSubagent` record is not proof that a native child process started.

## Lifecycle

Use `DelegateSubagent` to persist the bounded contract, then bind the same child id to the native child when that host capability is available. On return, record evidence with `CompleteSubagent`; the parent verifies and accepts or rejects it with `JoinSubagent`. Cancellation preserves history through `CancelSubagent`.

## Profile adaptation

Inherited experience must be compared with the child purpose, allowed operations, inputs, outputs, quality gate, recovery behavior, and merge verifier. Copying a baseline without a functional effect is stale. Useful effects should be stated as routing, memory, source processing, retrieval, tool use, output quality, review, recovery, or economy.

## Safe maintenance

Children do not expand authority, bypass owner tool gates, write to a shared surface concurrently, or mutate the root Agent structure. On transport failure, persist the recovery boundary and require `Resume` after host restart. Keep raw private sessions, credentials, and provider payloads out of child evidence.

## 中文说明

子 Agent 模板限定任务范围、输入、写入权限和返回证据。维护者应同时复核根入口与使用模板的执行方，防止职责重复。

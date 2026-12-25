# 怎样复核模块的本地行为

[English summary](#english-summary) · 中文说明见下文。

本页的字节校验需要检出文件与仓库记录使用相同换行。首次克隆可用 `git clone --config core.autocrlf=false <repository-url>` 保留原始字节。已有工作区先核对差异，保留本地编辑。

从项目根目录运行下面的命令。第一条只读核对已审记录与当前文件，第二条用内存中的副本检查缺项、重复项、责任归属和输入变动。两条命令都不执行被测模块。

```powershell
python -I -B -X utf8 scripts/unit_checks/verify_records.py
python -I -B -X utf8 scripts/unit_checks/check_bindings.py
```

遇到 `stale`，先看失效的用例或测试组。用 `verify_records.py --current` 可以读取当前仍有效的路径及原因清单。此模式以 JSON 的 `status` 和 `invalid` 表示问题，供评审流程使用。脚本不带参数时，任何失效都会返回非零退出码。

## 隔离验证与本机数据

上面的模块检查只需要检出的文件。完整维护验证还要核对已登记的图谱、协作面板和历史评审记录。在隔离副本中，`CODEX_VALIDATION_RUNTIME_ROOT` 指向可信的原始运行目录。验证脚本按副本测试项目选择，按运行目录核对实际缓存。副本已有评审记录时优先检查它，缺少记录才从原目录读取，证据文件始终在副本中逐项核对。缺失或不一致会使验证失败。退役运行时的归档也按此顺序查找，逐份核对清单中的 SHA-256。副本中已有的归档目录即使残缺也不会回退到原目录。默认的历史索引测试只写入临时文件。

## 怎样理解结果

在 [reviewed.json](../scripts/unit_checks/reviewed.json) 中按项目相对路径或用例名查找。每项列出检查目的、观察结果、适用范围、责任模块和文件摘要。单元报告的 `local_verification` 指向对应的验证脚本、用例和摘要。一次测试组可能共用多个被测文件，因此一个输入变动会使相应组的结果失效。单条记录写错责任方，只影响该条记录。文件按原始字节比对，换行变化也需要复核。

| 范围 | 结果能说明什么 | 仍需单独确认 |
|---|---|---|
| `local` | 临时目录中的输入、输出或错误符合断言 | 实际工程中的用户数据和外部依赖 |
| `adapter` | 模拟接口检查了调用参数、返回值或拦截条件 | 真实提供方、浏览器、安装及发布 |
| `isolated` | 提取的函数通过边界样例 | 完整程序和调用环境 |
| `sink` | 绘制对象和导出请求满足约束 | 输出文件的视觉质量 |
| `package`、`configuration` | 导入、发现或策略约束成立 | 实际服务运行 |
| `fixture` | 故障样例仍能暴露预期问题 | 故障样例本身不用于交付 |
| `historical` | 当时的说明、附件和版本边界相符 | 当前实现、仿真及现场验收 |

## 重新运行

以下是 Windows 维护环境的分组示例。使用 Python 3.11 或更高版本、PowerShell 7、Git、Node.js 和 ripgrep。第一组使用项目环境中的 Pillow、python-pptx、python-docx、pypdf 和 filelock。第二组使用具备 requests、pypdf、NumPy、Matplotlib 等依赖的维护环境。先确认环境可用。测试工具不会安装软件或启动实际图像生成。

```powershell
$checks = 'scripts/unit_checks'
$out = Join-Path $PWD ('artifacts/module-checks-' + [guid]::NewGuid().ToString('N'))
& .\.codex\runtime\env\python.exe -B -X utf8 "$checks/run_checks.py" --output $out diagrams pixels word slides video_inputs
if ($LASTEXITCODE) { throw 'Check project dependencies and failing cases.' }
python -B -X utf8 "$checks/run_checks.py" --output $out references literature plots local history
if ($LASTEXITCODE) { throw 'Inspect the failing case in the run directory.' }
python -B -X utf8 "$checks/native_checks.py" --output $out browser Records Media Adapters Runtime Tasks Layout GitPaths
if ($LASTEXITCODE) { throw 'Inspect the native test results.' }
python -I -B -X utf8 "$checks/verify_records.py" --prepare $out
```

单独复测可只指定一个组名。Python 检查也允许用 `--only` 选择路径片段，结果使用 `.partial.json` 后缀。完整候选必须来自同一目录下各组的完整结果。临时文件由项目目录解析器限定在 `.runtime/tmp` 的独立子目录，复核结果保存在 `artifacts`。运行器在临时工作区使用合成输入、受限调用和替代接口。它们适用于已审查过的本地代码，不能隔离任意不可信程序。

## 如何更新记录

1. 在新目录运行用例。核对执行前后输入一致，保留失败记录。检查改动实际涉及的调用者、共享依赖和权限。如果增加跨模块依赖，同步更新验证器的 `supporting_files`。
2. 比较新目录的 `review-candidate.json` 与已审记录。逐项检查路径、断言、版本、责任归属、失败行为和作用范围。核对历史资料时保留当时证据，不能把历史结论当成当前结论。
3. 确认后才在隔离副本更新已审记录，复跑上面的只读检查，再按[共享准入流程](../skills/codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission)核对每条身份和上次基线。生成候选不会写入正式记录。摘要用于发现变动，记录的可信度还取决于源码检查、实际执行和独立复核。
4. 项目评审只消费已有记录。未通过、版本不符或无法验证的结果不计入本地证据。新的本地结果不会赋予推广、凭据、付费、删除或发布权限。

## English summary

The two module checks above run against a checkout. Full maintenance validation also needs registered graphs, a collaboration workspace and a prior assessment. In an isolated copy, set `CODEX_VALIDATION_RUNTIME_ROOT` to the trusted original runtime. Selection tests use the candidate policy. The live cache is checked against its own registry. An existing local assessment takes precedence over the original record. The cited evidence must exist in the candidate. The same precedence applies to the retired runtime archive. Every entry must match its SHA-256 digest. An incomplete local directory is an error. History checks write to a temporary file.

Verify the recorded cases against source digests, then run the binding tests. When a source changes, rerun the affected suite and inspect the candidate before updating any reviewed record. Local fixtures cannot establish live provider behavior.

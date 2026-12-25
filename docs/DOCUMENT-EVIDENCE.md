# 从检索结果回到原件

[文档导航](catalog.md) · [文档解析](../skills/codex-office-cli/subskills/doc-parse-pipeline/SKILL.md) · [分块与检索](../skills/codex-information-gathering/subskills/chunking-retrieval/SKILL.md)

当验收要求“把原图放在第 2 页，能查回结论所在页”时，可以先查文件结构和来源，再看最终排版。下例在仓库根目录执行，示例页数与文件名按本次任务替换。解析结果可能含有原文，请保存在授权的本地目录。

```powershell
$source = 'report.pptx'
$image = (Get-FileHash -LiteralPath 'figure.png' -Algorithm SHA256).Hash
$parse = './skills/codex-office-cli/scripts/Invoke-AgentDocParsePipeline.ps1'
$search = './skills/codex-information-gathering/scripts/Invoke-AgentChunkingRetrieval.ps1'
$folder = Join-Path $PWD.Path ('.runtime/tmp/evidence-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($folder)
$receipt = Join-Path $folder 'parsed.json'
$data = & $parse -RepositoryRoot $PWD.Path -Path $source -ExpectedSlides 3 -ExpectedSlideImage "2=$image"
$doc = $data | ConvertFrom-Json
if ($LASTEXITCODE -or -not $doc.metadata.validation.passed) { throw '检查缺件、图片位置和正文' }
$data | Set-Content -LiteralPath $receipt -Encoding utf8
$result = & $search -RepositoryRoot $PWD.Path -InputPath $receipt -VerifySource $source -Query '砂轮补偿'
if ($LASTEXITCODE) { throw '来源核对失败' }
$answer = $result | ConvertFrom-Json
if ($answer.decision -ne 'accept') { throw '未找到足够匹配的证据' }
$answer.retrieval[0] | Select-Object text,metadata
```

## 怎样读结果

| 条件 | 可以确认 | 仍需检查 |
|---|---|---|
| `source_status=verified` | 已重新解析明确指定的原件，文件摘要、块内容和位置匹配 | 结论是否符合上下文 |
| `declared` 或 `input-only` | 来自输入声明或当前结果集 | 回到原件复查，不能据此声称已验真 |
| `direct` | 直接读取指定文本，保留摘要和行号 | 字符偏移按移除 UTF-8 BOM、统一换行后的文本计算 |
| `-ExpectedImageSha256` | 在文档引用的图片中找到了对应字节，允许重复指定 | 位置、清晰度、裁切和版式 |
| `-ExpectedSlideImage` | 按放映顺序找到该页直接引用的原图 | 母版图和外链不计为该页直接嵌入，仍需检查遮挡 |
| `preflight-only` | PDF 初步判断了适用解析路径 | 正文、页数与文件完整性仍需合适的解析工具复核 |

Word 按正文元素、段落、表格和行定位。`requires_renderer` 表示实际页数未知。Excel 按工作簿关系顺序读取表名、单元格、公式和已有缓存值，不执行公式。PowerPoint 按演示顺序定位，不按文件名排序。没有预期页数或原图摘要时，检查只能发现断开的关系，无法推断被完整移除的内容。

检索接受表示候选段落达到当前词项匹配条件。它不能单独证明事实。图像摘要按实际字节计算，重编码或压缩后需要使用已确认的派生文件重新核对。交付前另行执行 [Office 验收](../skills/codex-office-cli/SKILL.md#delivery-gate)。

## 失败时先查什么

- 先看 `error`、`metadata.validation.expectation_failures` 和 `metadata.package`。外部链接不会自动下载。
- 来源摘要或位置不符时，从当前原件重新生成解析结果，再执行相同查询。不要在旧结果里手工改页码。
- 复现本地样例可执行 `python -B -X utf8 scripts/test_document_evidence.py`。再运行 `scripts/Test-AgentDocParsePipeline.ps1` 和 `scripts/Test-AgentChunkingRetrieval.ps1` 检查跨入口调用。

## 中文和批量问题

连续汉字按相邻字对参与检索。例如，“砂轮”不会因为一段话里分别出现“砂”和“轮”就被命中。英文标识符按完整词匹配。对同一份材料评测多个问题时，一次请求共用一个本地索引，下一次调用重新读取材料。

评测文件每行放一个 JSON 对象，包含 `id`、`question` 和数组 `relevant_chunk_ids`。无对应材料时填空数组。使用解析结果中实际存在的块编号。整数 `8` 与文本 `"8"` 代表同一编号。重复键、重复编号、未知编号和相互矛盾的位置会导致拒绝评测，避免将标注错误算作检索表现。

# 经验系统版本规则 / Experience versioning

## 中文说明

从 **知行 1.0** 起，`config/experience-version-series.json` 指定当前系列 `praxis`。首次基线为 `1.0.0.0`。旧系列可以在原提交、原标签及原路径复查。旧系列的 1.x 和 2.x 发布不会推动本系列的版本号。

| 对象 | 知行系列示例 | 上一系列示例 |
|---|---|---|
| 工程版本 | `1.0.0.0` | `1.0.0.0` |
| 公开标签 | `praxis-v1.0` | `v1.0` |
| 私有标签 | `private-praxis-v1.0` | `private-v1.0` |
| 版本说明文件 | `praxis-v1.0.0.0.md` | `v1.0.0.0.md` |
| 更新日志标题 | `1.0.0.0 [praxis]` | `1.0.0.0` |

表格说明命名约定。判断是否已发布要查看对应仓库的标签和 GitHub Releases。更新 `main` 本身不创建标签或发布。

四段版本号 `P.R.A.B` 由 `Get-ExperienceVersion.ps1` 计算。`P` 取同系列最近的公开主版本，`R` 取同系列同主版本的私有次版本。新系列从 `1.0` 开始。经过验证的能力迭代增加 `A` 并将 `B` 清零，修复或说明调整增加 `B`。自动迭代跳过同系列已存在的四段版本。发布时单独检查远端标签是否占用。

`Get-ExperienceVersionSeries.ps1` 统一提供标签、文件名前缀和更新日志标记。没有系列配置的旧仓库继续按原规则处理。普通 Git 提交与正式发布分别授权，详见[发布流程](GITHUB-PUBLISHING.md)。

## English

**Praxis 1.0** starts a new series at `1.0.0.0`. The identifier in `config/experience-version-series.json` scopes version calculations, tag names, release notes, audits and changelog sections. Earlier commits, tags and notes retain their original identities. The table above describes naming conventions. Check the repository's tags and releases for actual publication status.

`Get-ExperienceVersion.ps1` calculates `P.R.A.B`. The active series determines the public major `P` and the private minor `R` for that major. A verified feature increments `A` and resets `B`. A repair or documentation change increments `B`. Automatic increments skip occupied identities in the current series.

`Get-ExperienceVersionSeries.ps1` supplies the shared file prefix and section marker. Older repositories without a series file keep their legacy layout. Updating `main` and publishing a formal release require separate authorization. See the [publishing workflow](GITHUB-PUBLISHING.md).

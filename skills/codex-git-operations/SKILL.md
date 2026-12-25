---
name: codex-git-operations
description: "Git control: diagnose roots, branches, commits, merges, tags, releases, remotes, pushes, and PRs safely. Use when Git state is unclear, a release must be published, or history needs repair."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-git-operations"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-git-operations/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Git Operations

Use this skill to inspect or change a repository's Git state, including branch, index, history, remotes and publication.

## Repository workflow

For a large working tree on this host, start a read-only check with `F:\codex\scripts\Get-CodexGitChangedPaths.ps1 -RepositoryRoot <root> -Summary`. This checks the root and separates index, working tree and conflict counts. Use `-Paths` for exact paths, matching either end of a rename. Check the separate outside-selection fields for unrelated work. Counts cannot identify individual records. Include untracked files when checking for new files or a clean tree. Verify the full staged set before a commit.

1. Prove the repository root with `git rev-parse --show-toplevel`. Read branch and worktree status with `git --no-optional-locks status --short --branch`, and inspect the index separately with `git diff --cached --name-status`. Run queries against the proven root. Stop on a root mismatch. Check Git availability or executable resolution when diagnosis requires it.
2. For ordinary engineering work, follow the owning repository's Git workflow and checks. Review the intended diff and existing staged changes. Stage only approved repository-relative paths with `git add -- <paths>`. Check the actual staged path set and diff before commit. Preserve unrelated edits and staging. If pre-existing staged content would enter the commit, use a project-approved isolation method or resolve the scope before committing.
3. Determine authority separately for staging, local commit, and remote actions. A local commit request grants no push, tag, release, PR, remote reconfiguration, or history rewrite. Check the requested remote and branch before an authorized synchronization, and distinguish remote configuration from authentication. Use `codex/` for new branches unless the user specifies another convention. Destructive recovery and mixed-scope changes require explicit direction.
4. Base the result on the actual branch, staged or committed paths, and the applicable project checks. Scan the scoped diff for secrets. Follow the owning project's lifecycle and Git milestone closeout when applicable.

## Experience system

Open [Experience-system Git](references/experience-system-git.md) for F-codex experience-system commit, private Auto-Git, version or publication preflight, sync, release, publication checkpoints or recovery, and for the Global Experience Agent's registered Git or release gate. The reference identifies the existing controllers and publication checks. For a plain read-only status request, use the owning repository's inspection procedure.

## Recovery and network

Route unexpected Git failures to `codex-error-feedback`. Recheck scope and rerun applicable validation after the cause is repaired. Verify the repository-local index lock and active Git processes before any intervention. The guarded `scripts/Repair-CodexGitIndexLock.ps1` under this skill requires an empty, old lock with no active Git process. Apply the user and project authority boundary to mutation.

On this Windows host, use `scripts/Invoke-GitHubNetworkCommand.ps1` under this skill for GitHub-facing git or gh calls. See [scoped network proxy](subskills/scoped-network-proxy/SKILL.md) for proxy isolation.

For a bounded issue investigation and patch, use [issue repair](subskills/loopx-issue-fix/SKILL.md) only when requested. Git publication requires its own authority. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).

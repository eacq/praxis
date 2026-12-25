# Skill Trigger Cases

Regression corpus for owner routing. POS names the expected owner. A NEG request should select a different, neighboring owner. The local solution search replays both languages for registered owners with history disabled and a clean project. These checks measure the first suggested skill. They do not measure a model's final choice. Other local examples only participate in the metadata check.

## codex-self-evolution

- POS: 建立一套能自己发现问题和修正结果的循环
- POS: We start on a new client repository today, so route this work through the lifecycle and owner gates first.
- POS: Resume my paused documentation task and tell me which owner skill should carry it now.
- POS: Before we iterate on the Agent behavior, validate the change against the self-evolution gates.
- POS: This request cuts across three owners, decide the route and the resource gate before any work starts.
- NEG: The ask is still fuzzy, draft the goals, constraints, and acceptance criteria first.
- NEG: Slice this fuzzy extension work into ordered tickets with dependencies and checkpoints.
- NEG: Set up the initial lifecycle records for the new repo and settle the open events.
- NEG: Run the focused build check now that the tiny fix has landed.

## codex-information-gathering

- POS: 搜索相关论文并核实参考文献出处
- POS: The logs only show a symptom, gather and rank evidence from the repo and the docs before we decide.
- POS: My diagnosis has stalled, help me collect evidence from sessions and web sources first.
- POS: This claim needs a sourced basis, find and rank the supporting references for it.
- POS: Before choosing a library, compare evidence from the local files, the API docs, and the issue tracker.
- NEG: Study this unfamiliar build system and convert the verified findings into a practice change.
- NEG: Add this fact to the linked knowledge record and refresh the index view.
- NEG: Stop re-diagnosing the recurring crash and file the redacted report that pins its fingerprint.
- NEG: Pull the earlier auth provider switch thread out of the stored session archive.

## codex-requirement-authoring

- POS: 请先写清楚用户目标和验收标准
- POS: The ticket is vague, turn it into goals, assumptions, and a task brief we can implement.
- POS: Two teams contest the scope of this feature, write down the boundaries and constraints.
- POS: There are no acceptance criteria yet, draft them before any code gets written.
- POS: This idea arrived in one sentence, expand it into a requirement brief with a task contract.
- NEG: The requirement is clear, now sequence the four sessions and define the recovery checkpoints.
- NEG: The brief is approved, so implement the change and show the passing evidence.
- NEG: Record the new project requirements and reconcile them with the lifecycle state.
- NEG: Route this cross-owner initiative and open the resource gate for it.

## codex-task-execution

- POS: 照着失败用例修复导入功能并跑回归测试
- POS: The one-line fix is ready, apply it and prove it with the narrowest failing check first.
- POS: Write the regression test that reproduces this bug before you change the parser.
- POS: I am about to claim this task is done, give me the evidence that proves completion.
- POS: Make the smallest coherent change to the loader, then verify it with a focused command.
- NEG: Inspect this staged diff and say what must change before merge.
- NEG: Split the remaining work across sessions and mark the stopping point of every slice.
- NEG: The completion claim failed last time, log the recurring failure with a redacted report.
- NEG: Repair the Word document pagination so page four ends where the template says.

## codex-workflow-design

- POS: 帮我把这个流程做成能重复用的脚本
- POS: This migration will span three sessions, split it into named slices with blocking edges.
- POS: I cannot tell what runs first in this release, lay out the sequencing and the checkpoints.
- POS: Design a repeatable review workflow with inputs, outputs, and recovery points for the team.
- POS: The cleanup will span several days, define where each slice parks and how it restarts.
- NEG: Write the acceptance criteria that are missing from this vague request.
- NEG: Build the approved slice now and verify it with the focused test.
- NEG: Reconcile the project workflow records with the current lifecycle state.
- NEG: Turn this repeated manual sequence into a documented skill package.

## codex-credential-management

- POS: 把原来的登录令牌更换一下，不要打印内容
- POS: The GitHub CLI says authentication failed, diagnose the credential chain without printing the token.
- POS: We are switching the provider route for this client, update and verify the auth settings safely.
- POS: Rotate the API token for the diagram service and confirm the new value works.
- POS: The browser profile lost its login, fix the auth without exposing any secret value.
- NEG: Install the latest version of the diagram CLI and add it to PATH.
- NEG: The virtualenv broke after the package upgrade, rebuild it and audit the dependencies.
- NEG: The remote rejects the release tag because the branch is behind, fix the push.
- NEG: The password file is a hardcoded machine assumption in this skill, make it portable.

## codex-git-operations

- POS: 查一下本地分支落后远端几次提交
- POS: The repository root looks wrong and git status is confusing, diagnose the worktree state.
- POS: Tag the release, push the tag, and publish the release notes for the module.
- POS: I committed a large binary by mistake, repair the history without losing the other commits.
- POS: Merge the release branch into main, resolve the conflict, and open the PR.
- NEG: The push was rejected because the token expired, fix the credential route.
- NEG: Review the merge diff and list the blocking findings first.
- NEG: Move the scattered assets into the standard folder layout before we commit.
- NEG: Write the release runbook with a checkpoint before each of the next three pushes.

## codex-image-workflow

- POS: 给这组实验数据画一张可以放进论文的对比图
- POS: The report needs three diagrams, generate them and embed the final files in the document.
- POS: These screenshots are too heavy, convert them and verify the quality before reuse.
- POS: The chart looks clipped in the rendered page, verify the figure asset renders correctly.
- POS: Retire the old figure set and replace it with the new hosted image links.
- NEG: Repair the DOCX so the inserted figure sits inside the section that references it.
- NEG: Create the branded mascot pet with nine animation rows from these illustrations.
- NEG: Adjust the figure labels to the journal house style.
- NEG: Build the deck in PowerPoint with the new figures placed on separate slides.

## codex-file-organization

- POS: 需要把五个目录里的重复文件按主题归档
- POS: The downloads folder is a mess, plan a privacy-aware layout and show the preview before moving anything.
- POS: Our storage keeps growing, inventory the duplicates and propose the merge plan first.
- POS: Preview the folder rename plan so nothing private lands in the wrong tree.
- POS: The screenshots are scattered across four drives, build an inventory and a split plan.
- NEG: The knowledge index has fallen behind its source records, rebuild the derived pages.
- NEG: Consolidate these two overlapping skills into one owner-routed collection.
- NEG: Retire the old image assets and update the references in the docs.
- NEG: Capture the reusable naming lesson from this cleanup so the team stops repeating it.

## codex-tool-installation

- POS: 下载并安装本项目所需的插件
- POS: The required CLI is missing on this machine, install it and verify the version afterwards.
- POS: We need to change the pinned dependency version and check the install before and after.
- POS: Add the released plugin to the Codex setup and confirm the loader sees it.
- POS: Install the missing skill package and prove the install with a pre and post check.
- NEG: The API key for the new tool is invalid, fix the auth chain.
- NEG: Revise the skill so its frontmatter description covers the new trigger branches.
- NEG: Set up a reproducible Python interpreter for this script and audit its dependencies.
- NEG: Make the skill cloneable on another machine without the author path assumptions.

## codex-office-cli

- POS: 给这批调研报告做一张汇报用的PPT
- POS: Produce a quarterly budget workbook with three sheets and validate the formulas.
- POS: Build a ten-slide deck from this outline and render it so I can check the layout.
- POS: Inspect the attached DOCX and update the tables through OfficeCLI.
- POS: Render page three of the workbook to an image and check for clipped cells.
- NEG: Fix the DOCX pagination so page two starts at the new section break.
- NEG: Improve the abstract sentences in the DOCX while keeping the sense intact.
- NEG: Create the architecture diagram for section four of the report.
- NEG: Package the workbook output script as a reusable project workflow.

## codex-experience-capture

- POS: 对比两份报告，看看哪条经验是真的有效
- POS: This debugging session produced a reusable lesson, capture it before the context is lost.
- POS: The same packaging failure repeated twice, record the candidate lesson and validate it.
- POS: Promote the verified lesson from the handoff into the shared experience store.
- POS: Deduplicate these candidate lessons and keep the one that actually passes validation.
- NEG: Link the new lesson into the knowledge index and update the review card.
- NEG: The build error keeps returning, log it as a fingerprinted repair report.
- NEG: Study the upstream tool and turn the findings into a documented practice change.
- NEG: Initialize the project experience folder and reconcile the pending events.

## codex-project-optimization

- POS: 我准备开始一个新项目，帮我先把工作约定建起来
- POS: We are kicking off a new project, initialize the requirement and workflow records for it.
- POS: The project has drifted from its recorded state, reconcile the lifecycle files today.
- POS: Run the lifecycle checkpoint before the next milestone and list what is out of sync.
- POS: The retrospective notes and pending events disagree with the workspace, reconcile them.
- NEG: Route this new project through the owner and resource gates first.
- NEG: The kickoff brief lacks goals and scope, draft those before any planning.
- NEG: Turn the retrospective finding into a validated experience unit.
- NEG: Design the multi-session plan with blocking edges before the project starts.

## codex-architecture-iteration

- POS: 能否合并这两个模块？看下调用关系和各自负责什么
- POS: Two teams dispute where the parser module ends, record the boundary decision with evidence.
- POS: I propose merging the two adapter modules, evaluate the change and record the decision.
- POS: Split this oversized module into two owners and keep the contract documented.
- POS: Keep the correctness review and the performance review as separate axes in the decision record.
- NEG: Rank the diff concerns by severity and flag the ones that block merge.
- NEG: Turn the loose architecture idea into requirements and constraints first.
- NEG: Update the linked knowledge graph after the module rename.
- NEG: Design the migration workflow with checkpoints for each owner.

## codex-learning

- POS: 先比较本机已有的办法和开源社区的实践
- POS: I have never used this build tool, study it and convert what you verify into a practice note.
- POS: The documentation disagrees with the observed behavior, investigate and settle which is right.
- POS: Turn this verified lesson into a concrete change in how we run the checks.
- POS: Learn this upstream repository structure before we adopt any of its patterns.
- NEG: Collect the issue tracker evidence before the adoption decision.
- NEG: Add the verified lesson to the experience store with a validation record.
- NEG: Set up the CLI that the tutorial requires and check which release it runs.
- NEG: Revise the skill description to mention the new learning branch.

## codex-skill-packaging

- POS: 这两个技能职责重合，有没有精简的办法
- POS: We are adding a new owner skill, create the folder, frontmatter, and validation entries.
- POS: These two skills overlap, consolidate them into one collection and keep the routes stable.
- POS: Revise the skill body and make the package pass the validation script.
- POS: Document the installed skill collection and check the owner routing table stays consistent.
- NEG: Strip the local provider settings so the skill clones cleanly elsewhere.
- NEG: Install the packaged skill into the local Codex setup and verify the loader.
- NEG: Route this new capability request through the correct owner before packaging it.
- NEG: Record the skill design decision in the knowledge index.

## codex-knowledge-system

- POS: 把这段实验记录加进知识库并更新双向链接
- POS: This fact is repeated in three files, store it once and link the derived views to it.
- POS: The generated index drifted from the source records, refresh the derived view.
- POS: Run a review pass over the knowledge records and flag the stale cards.
- POS: Build the graph links for the new module records and keep the main index consistent.
- NEG: Capture this reusable lesson from the debugging session as an experience unit.
- NEG: Before the graph changes, pull the missing session notes and docs together.
- NEG: Recover the prior discussion about the index layout from local history.
- NEG: Record the architecture change decision with its evidence.

## codex-conversation-continuity

- POS: 把两次对话连接起来继续昨天没有做完的任务
- POS: My previous task disappeared after the provider switch, find it in the local history.
- POS: Recover the earlier conversation about the release checklist and summarize the decision.
- POS: Index the local session history so the old tasks become searchable again.
- POS: The topic we discussed last week is gone from this client, query the conversation catalog.
- NEG: The provider route changed and auth fails, fix the credential settings.
- NEG: Where does this client keep the rollback setting in its menu.
- NEG: Resume the paused migration task and route it to the right owner.
- NEG: Export the session transcripts into the linked knowledge index.

## codex-runtime-environments

- POS: 检查当前 conda 环境缺了哪些包
- POS: The Python environment drifted after the system upgrade, rebuild and audit it.
- POS: This script needs a reproducible interpreter, pin it and record the setup.
- POS: Audit the project dependencies and report which ones no longer resolve.
- POS: The PowerShell launcher picks the wrong interpreter on this machine, fix the environment selection.
- NEG: The binary is absent from the machine, add the tool and confirm its release.
- NEG: The shell cannot authenticate to the package registry, repair the credential.
- NEG: The script is now ready, execute it and confirm the output file.
- NEG: Keep the interpreter choice out of the skill so another machine can run it.

## codex-error-feedback

- POS: 这个故障上周也发生过，找出当时怎么处理的
- POS: This build failure has come back three times, write the redacted repair report with a fingerprint.
- POS: The generated report is wrong again, capture the defect and the verified fix.
- POS: A fix needs a recurrence fingerprint so we can tell whether it truly closed.
- POS: The workflow keeps producing the same slow result, turn it into a repair report with evidence.
- NEG: Review the fix diff and check whether the regression test covers it.
- NEG: Ship the narrow fix and confirm the failing check now passes.
- NEG: The incident is closed, save what it taught as a validated lesson.
- NEG: Gather evidence from the logs before we diagnose the failure.

## codex-skill-portability

- POS: 这份技能迁到另一台电脑需要带哪些东西
- POS: I want to share this skill with a teammate, remove the machine and account assumptions first.
- POS: The skill leaks first-use setup in its body, split the reusable workflow from the config.
- POS: The clone fails on another machine because of a hardcoded path, make the skill portable.
- POS: The skill hardcodes one provider, separate the account specifics from the workflow.
- NEG: Update the frontmatter description and run the package validation on the revised skill.
- NEG: Install the dependency that the skill needs on the new machine.
- NEG: The skill stores a token in plain text, rotate and secure the credential.
- NEG: The interpreter path inside the skill is stale, rebuild the environment.

## codex-exact-word-layout

- POS: 从学校的模板检查页眉、页脚和分页
- POS: The DOCX must match the journal template exactly, repair the sections and the headers.
- POS: Pagination breaks after the figure insertion, fix it so the caption stays with its page.
- POS: Render the document and compare the output pages with the required layout.
- POS: The table of contents page numbers are wrong, repair the fields and the page breaks.
- NEG: Polish the paragraph wording in the same DOCX without touching the layout.
- NEG: Create a new DOCX report from scratch with the supplied data.
- NEG: Regenerate the figure for the results section at print resolution.
- NEG: Turn the vague layout request into acceptance criteria before editing.

## codex-text-style

- POS: 帮我把中文机械论文改得更自然
- POS: Polish this paragraph so it reads better without changing the meaning.
- POS: Check the Chinese translation against the English source for accuracy and tone.
- POS: Revise the reviewer response so every claim stays sourced to the manuscript.
- POS: Tighten these bilingual captions so they match the journal style.
- NEG: Repair the caption numbering and the reference spacing in the DOCX.
- NEG: Build the response letter as a DOCX with the standard letter template.
- NEG: The prose is fine, write the missing acceptance criteria for the revision.
- NEG: Turn the revised argument into a linked knowledge record.

## codex-review

- POS: Review the staged changes and list the findings by severity before I commit.
- POS: The feature branch is nearly ready to merge, run a review and name the blockers.
- POS: Check the last commit for correctness issues and prioritize what must change.
- POS: Compare this branch against main and report the risks in the diff.
- NEG: Apply the blocking finding and re-run the focused test.
- NEG: Log the recurring review failure as a repair record with recurrence evidence.
- NEG: Decide whether the module boundary should change after the review comments.
- NEG: Push the reviewed branch and open the pull request.

## eac-desktop-tips

- POS: Where do I turn off background running in this desktop client.
- POS: How do I roll back to an earlier conversation in the client.
- POS: Why does the plugin market show an update that the client never applies.
- POS: The desktop pet stops appearing after I close the window, where is that setting.
- NEG: I need a brand new animated pet built from these sketches and packaged.
- NEG: My task list vanished after switching providers, recover it from local history.
- NEG: Install the missing MCP server package and verify it loads.
- NEG: Design a repeatable client setup workflow for the whole team.

## hatch-pet

- POS: Create a new animated pet from these character illustrations.
- POS: Repair the existing pet because two animation rows are out of order.
- POS: Assemble the 8x11 spritesheet with all nine rows and run the visual QA.
- POS: Build a branded mascot pet from our company colors and package it for Codex.
- NEG: Generate a mascot illustration for the README hero image.
- NEG: Where do I enable the desktop pet toggle in this client.
- NEG: Review the spritesheet assembly script diff for bugs.
- NEG: Document how the pet build works as a reusable skill collection.

---
name: verification-before-completion
description: Use when about to claim work is complete, fixed, or passing, before committing or creating PRs - requires running verification commands and confirming output before making any success claims; evidence before assertions always
---

# Verification Before Completion

Before claiming work is complete, fixed, or passing, including before a commit or PR, run the narrowest complete check that can prove the specific claim in the current task. For a fix, exercise the original symptom. For a new regression test, establish that it detects the defect and passes with the fix.

Read the exit code and command output, including failures and skipped checks. A prior log, an expected result, or a delegated report can guide the check. For delegated work, inspect the actual changes and verify the claimed behavior.

Report what ran, the observed result, and any acceptance criteria still unverified. If the check fails or cannot run, report that status and the available evidence. Limit each conclusion to the behavior, inputs, and environment the check covered.

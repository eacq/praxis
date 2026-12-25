---
name: codex-conversation-continuity
description: "Conversation catalog: build and query provider-independent local conversation history. Use when a prior task is missing after a switch, a topic must be recovered, or history needs indexing."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-conversation-continuity"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-conversation-continuity/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Conversation Continuity

Local Codex home supplies history. A sidebar, account, provider or model identifies a view or route, never authority. Do not inspect credentials, tokens, API keys or `auth.json`. Keep sessions in place even when a cataloged thread is invisible in the UI. Report that limitation without migrating or rewriting files.

## Find only the needed evidence

Resolve an exact thread or delivery receipt directly when available. Respect the current request and corrections. Recheck live project paths and hashes. Stop once the requested fact is verified.

- For a missing topic or thread, query by task, workspace or ID. Run commands from this skill directory. `py scripts/build_conversation_catalog.py --cached --query "provider switch"` uses the metadata snapshot and rebuilds once on a miss or unusable cache.
- Refresh before a provider switch and after the new state is committed with `py scripts/build_conversation_catalog.py --refresh`. Append `--query "terms"` to return just matching metadata. Check refreshed UTF-8 JSON with its creating Python runtime. Read [local history contract](references/local-history-contract.md) before schema or integration changes.
- Search the active and archived session metadata, local index and desktop pins/projects via the catalog. Open only matched session metadata, project records and summaries. Never copy raw messages to durable records.
- For Global Experience Agent work use the repository-local save point through `Invoke-GlobalExperienceAgent.ps1 -Mode Continue|Resume -SessionId <id>` with an authorized caller. Catalog hits and host labels do not supersede durable Agent state.

## Resume a compacted session

If the matched history has `compacted` records, supply private redacted pre/post notes and a separate private output. Run

```powershell
py scripts/build_context_inheritance.py "$matchedSession" --current-before "$currentBefore" --current-after "$currentAfter" --out "$privateHandoff"
```

Keep one bounded successor summary. Priority is current user instruction, verified current project pointers/hashes, current context, then historical summaries. Flag conflicts and cite session/window IDs. The builder favors current corrections and recent windows, presents retained facts chronologically and reports omissions, partial blocks and malformed records. Resolve material gaps at the matched source before relying on a handoff. Inspect raw boundaries only transiently for ambiguity. Never persist `replacement_history`, adjacent prompts, tool payloads, encrypted reasoning or credentials.

## Select a file to continue

First use the current user’s designated file. Otherwise find the last complete relevant delivery. Require an actual delivery record. Ignore recency, a tool write or a QA result alone. At interruption, cancellation or quota failure keep the branch diagnostic unless explicitly promoted. Verify the instruction, creating operation and delivery boundary.
If no delivery resolves the choice, use a verified project pointer, manifest and matching hash chain. Use timestamps, scripts or QA only to resolve remaining ambiguity.
Retain only the goal, decisions, permissions, evidence, remaining risks and next action in a private handoff.
Record only path, hash, session ID, selection basis and verification in the project. Verify expected matching metadata and private output. After utility edits run `python -m unittest discover -s skills/codex-conversation-continuity/scripts -p "test_*.py"` from the repository root. Confirm switch and artifact-selection records were preserved.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

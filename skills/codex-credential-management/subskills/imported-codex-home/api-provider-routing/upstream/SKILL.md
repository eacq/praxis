---
name: api-provider-routing
description: Use when configuring skills that require external APIs, deciding whether ZCHAT can replace OpenAI/Anthropic/Gemini/OpenRouter/Kling or publisher APIs, or auditing skill API keys and endpoint routing.
---

# API Provider Routing

> [Local dependencies](../../../../../../docs/SKILL-DEPENDENCIES.md) · The local routing references are absent. Use the credential owner for a redacted configuration check. Never infer stored secrets. Steps requiring missing files apply only to a verified complete copy.

Use this skill before editing any skill that requires an external API key or a
non-default provider. The goal is to route compatible model calls through the
user's available providers without pretending that unrelated API shapes are
interchangeable.

## Core Rule

ZCHAT is an OpenAI-format chat/completions and embeddings provider. It can
replace text-chat style OpenAI-compatible clients. It cannot automatically
replace:

- Google Gemini image generation through `google-genai`
- OpenAI audio transcription/speech endpoints
- Kling video-generation APIs
- OpenRouter image-generation routes
- Zotero APIs
- publisher APIs such as Elsevier or Springer
- scholarly service APIs such as Semantic Scholar, NCBI, AMiner, Crossref, or OpenAlex

If a task asks to "use ZCHAT instead", first check whether the original call is
chat/embeddings shaped. If not, add a documented fallback rather than silently
rewiring to the wrong endpoint.

## Local Routing Matrix

Read the full matrix in:

```text
references/local-api-routing.md
```

Current highlights:

- `academic-figure-generation`: already has ZCHAT/OpenAI-compatible text wiring and local matplotlib rendering fallback.
- `zchat-api-usage`: stores generic ZCHAT safety, endpoint, model, and Codex config rules.
- `ppt-generator`: Gemini image generation still requires `GEMINI_API_KEY`; transition prompt text/vision analysis can use `ZCHAT_API_KEY` through the patched OpenAI-compatible branch.
- `transcribe`: requires OpenAI audio transcription support; ZCHAT chat/embeddings docs are not enough.
- `nature-figure`: OpenRouter image generation is not equivalent to ZCHAT chat.
- `paper-fulltext-harvest`: publisher APIs are not LLM APIs and cannot be converted to ZCHAT.

## Configuration Policy

- Prefer environment variables over `.env` files when a key is shared across skills.
- Never print API keys or write real keys into skill documentation.
- Preserve existing `%USERPROFILE%\.codex\config.toml` sections when editing Codex provider config.
- Use the current private profile and the parent owner's routing rules. A compatible request shape alone cannot authorize a provider change, login, credential access, or paid fallback.
- Correct request-shape errors locally before retrying. Keep authentication state out of diagnostics and never merge provider credentials.

## Offline audit

From this SKILL.md directory, use an approved Python interpreter. The audit
returns relative paths, counts and up to 20 line numbers per matching file.
Use --offset with next_offset for more files. A missing tree is an error.

~~~powershell
python -B ./scripts/audit_skill_api_routes.py --limit 12
python -B ./scripts/check_api_env.py --process-only ZOTERO_USER_ID
~~~

The second example checks the selected process variable without querying the
Windows registry or printing its value. It does not verify credentials or connectivity.

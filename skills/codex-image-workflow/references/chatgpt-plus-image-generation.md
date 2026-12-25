# ChatGPT Plus Image Generation

This workflow uses the user's existing OpenAI/ChatGPT login through a visible browser session or a host-authorized Codex image tool. It is not an OpenAI API integration and must not read, export, copy, or store browser cookies, access tokens, passwords, or local account state.

## Capability boundary

- ChatGPT Plus provides broader ChatGPT web-app access, including image generation when available to the account. Model and tool availability can change; verify in the ChatGPT model/tool picker at use time.
- OpenAI API image generation is separate from ChatGPT Plus subscription billing. Use API workflows only when a real API key and API billing path are intentionally configured.
- Browser automation may open ChatGPT and paste or copy a prompt for visible user-approved work. Host-native generation may read a saved prompt file and call the platform image tool when that tool is available. Neither path may operate as a hidden credential extractor.
- A local Codex CLI handoff can be attempted only when the CLI is executable and already authenticated. If CLI execution fails or the plan/tool is unavailable, keep the prompt request folder and stop with a visible-login refresh or host-tool fallback.

## Project workflow

1. Delegate every image generation or image-edit request to
   `visual-design-agent` with the sanitized visual brief, source boundary,
   requested format, output location, acceptance criteria, and authority.
   The parent must not call the request script or image backend directly.
2. The delegated child decides whether a generated image materially improves
   the project or knowledge note and records the design brief and route plan.
3. The delegated child renders the prompt from direct text, a prompt file, or a template:
   `scripts/New-ChatGPTImageRequest.ps1 -DelegatedBy visual-design-agent -ProjectRoot <root> -PromptFile <file> -Purpose <purpose> -Destination <path>`.
4. For reusable requirements, prefer `-Template <name> -Set key=value` using the files under `prompt-templates/`.
5. Before any handoff, the request script rejects credential-like prompt content, user-profile paths, authenticated URLs, and destinations outside `ProjectRoot`. The delegated child records a millisecond-plus-unique-ID request directory under `.codex/images/chatgpt-plus/`, with `request.json` written as `requested` before any optional CLI handoff.
6. Generate the image through the host image tool, visible ChatGPT session, or `-InvokeCodexCli` when the local Codex CLI is executable and already authenticated. If login, plan, CLI, or tool access fails, stop and ask the parent to surface the typed authority boundary.
7. The delegated child saves the downloaded or generated image under the project or knowledge-vault image workspace, visually inspects the actual result, then runs `scripts/Complete-ImageGenerationRequest.ps1 -RequestFile <request.json> -OutputImage <image> -QaVerdict accepted|rejected -QaMethod <method> -QaSummary <summary> -QaChecks <checks> -Apply`. The completion gate verifies the file, format, dimensions, SHA-256, and required visual checks, then writes `completion.json`, `visual-qa.json`, and `provenance.md` and updates the request status.
8. If the image should be embedded broadly, pass it through the normal image workflow: verify, optionally host, rewrite links, and retain migration manifests.

## Safety rules

- Do not store account email, cookies, tokens, passwords, browser profile files, or ChatGPT conversation exports in Git.
- Do not upload confidential, private, paywalled, or unlicensed source images unless the user explicitly owns and authorizes that use.
- Do not promise stable batch generation, API limits, or reproducible seeds through the ChatGPT web UI.
- If the request requires unattended batch generation, use the official OpenAI API route instead of the Plus web route.
- Prompt templates are allowed in Git; rendered project prompts are allowed only when they contain no private source text, secrets, or account identifiers.
- The handoff contains only a project-relative output location and `prompt.md` label; absolute local artifact paths remain local request metadata and are not sent to the visible session.

## Sources checked 2026-07-15

- OpenAI Help Center: <https://help.openai.com/en/articles/6950777-what-is-chatgpt-plus>
- OpenAI image generation API guide: <https://platform.openai.com/docs/guides/image-generation>

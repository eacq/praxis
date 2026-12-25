import type { ReactNode } from "react";

const inlinePattern =
  /(!?\[\[[^\]\n]+\]\]|!\[[^\]]*\]\([^)]+\)|\*\*[^*]+\*\*|~~[^~]+~~|==[^=]+==|`[^`\n]+`|\[[^\]]+\]\([^)]+\)|_[^_\n]+_|\*[^*\n]+\*|#[^\s#]+)/g;

export function openWikilink(target: string): void {
  try {
    window.dispatchEvent(new CustomEvent("codex:wikilink", { detail: target }));
  } catch {
    // Navigation is best-effort; the link remains visible in the rendered markdown.
  }
}

export function openVaultAsset(target: string): void {
  try {
    window.dispatchEvent(new CustomEvent("codex:vault-asset", { detail: target }));
  } catch {
    // Asset loading is best-effort; the fallback remains visible.
  }
}

export type MarkdownImageSource = { kind: "vault" | "remote" | "data"; target: string };

export function resolveMarkdownImageSource(target: string): MarkdownImageSource | null {
  const value = target.trim();
  if (!value) return null;
  if (value.startsWith("data:image/")) return { kind: "data", target: value };
  if (/^https:\/\//i.test(value)) return isImageTarget(value) ? { kind: "remote", target: value } : null;
  return isImageTarget(value) ? { kind: "vault", target: value } : null;
}

export function isImageTarget(target: string): boolean {
  const value = target.trim();
  const path = value.split(/[?#]/, 1)[0];
  if (/\.(png|jpe?g|gif|webp|svg|avif|bmp|ico)$/i.test(path)) return true;
  try {
    const url = new URL(value);
    if (!/^https?:$/.test(url.protocol)) return false;
    const host = url.hostname.toLowerCase();
    const imageHost = host.startsWith("images.") || host.startsWith("img.") || host.includes("image") || host.includes("imgur.com");
    const imagePath = /\/(image|images|img|media|upload|uploads|attachment|attachments)(?:\/|$)/i.test(url.pathname);
    const imageQuery = [...url.searchParams.keys()].some((key) => /^(format|fm|image|img|mime|type|width|height)$/i.test(key));
    return imageHost || imagePath || imageQuery;
  } catch {
    return false;
  }
}

function openMarkdownTarget(target: string): void {
  try {
    window.dispatchEvent(new CustomEvent("codex:markdown-target", { detail: target }));
  } catch {
    // Navigation is best-effort; the target remains visible.
  }
}

function renderResolvedImage(source: MarkdownImageSource, alt: string, key: string): ReactNode {
  const label = alt || source.target;
  if (source.kind === "vault") {
    return (
      <button
        key={key}
        type="button"
        className="md-embedded-image"
        data-md-target={source.target}
        data-image-source-kind={source.kind}
        onClick={() => openVaultAsset(source.target)}
        title={`打开嵌入图片：${source.target}`}
      >
        <span className="md-image-fallback">打开图片：{label}</span>
      </button>
    );
  }
  return (
    <span key={key} className="md-image-frame" data-image-source-kind={source.kind}>
      <img
        className="md-image"
        src={source.target}
        alt={label}
        loading="lazy"
        onError={(event) => {
          event.currentTarget.dataset.imageError = "true";
          event.currentTarget.parentElement?.setAttribute("data-image-error", "true");
        }}
        onClick={() => openMarkdownTarget(source.target)}
      />
      <span className="md-image-fallback" role="img" aria-label={`${label} 不可用`}>
        图片暂时无法加载：{label}
      </span>
    </span>
  );
}

function inline(text: string, keyBase: string): ReactNode[] {
  const nodes: ReactNode[] = [];
  let last = 0;
  let index = 0;
  let match: RegExpExecArray | null;
  inlinePattern.lastIndex = 0;
  while ((match = inlinePattern.exec(text)) !== null) {
    if (match.index > last) nodes.push(text.slice(last, match.index));
    const token = match[0];
    const key = `${keyBase}-${index}`;
    if (token.startsWith("![[") || token.startsWith("[[")) {
      const embed = token.startsWith("![[");
      const raw = token.slice(embed ? 3 : 2, -2);
      const [target, label] = raw.split("|").map((part) => part.trim());
      const imageSource = embed ? resolveMarkdownImageSource(target ?? "") : null;
      nodes.push(imageSource ? renderResolvedImage(imageSource, label || target || "图片", key) :
        <a
          key={key}
          className={`md-wikilink${embed ? " md-wikilink-embed" : ""}`}
          href={`#${encodeURIComponent(target ?? "")}`}
          data-md-target={target ?? ""}
          title={`双向链接：${target ?? ""}`}
          onClick={(event) => {
            event.preventDefault();
            openWikilink(target ?? "");
          }}
        >
          {label || target}
        </a>,
      );
    } else if (token.startsWith("**")) {
      nodes.push(<strong key={key}>{token.slice(2, -2)}</strong>);
    } else if (token.startsWith("~~")) {
      nodes.push(<del key={key}>{token.slice(2, -2)}</del>);
    } else if (token.startsWith("==")) {
      nodes.push(<mark key={key}>{token.slice(2, -2)}</mark>);
    } else if (token.startsWith("`")) {
      nodes.push(<code key={key}>{token.slice(1, -1)}</code>);
    } else if (token.startsWith("![")) {
      const image = /^!\[([^\]]*)\]\(([^)]+)\)$/.exec(token);
      const alt = image?.[1] || "Obsidian image";
      const source = image?.[2]?.trim() || "";
      const imageSource = resolveMarkdownImageSource(source);
      nodes.push(imageSource ? renderResolvedImage(imageSource, alt, key) : <span key={key} className="md-image-fallback" role="img" aria-label={`${alt} 不可用`}>图片暂时无法加载：{alt}</span>);
    } else if (token.startsWith("[")) {
      const link = /\[([^\]]+)\]\(([^)]+)\)/.exec(token);
      nodes.push(
        <a key={key} href={link?.[2]} target="_blank" rel="noreferrer">
          {link?.[1] ?? token}
        </a>,
      );
    } else if (token.startsWith("_")) {
      nodes.push(<em key={key}>{token.slice(1, -1)}</em>);
    } else if (token.startsWith("*")) {
      nodes.push(<em key={key}>{token.slice(1, -1)}</em>);
    } else if (token.startsWith("#")) {
      nodes.push(
        <span key={key} className="md-tag" data-md-tag={token.slice(1)}>
          {token}
        </span>,
      );
    } else {
      nodes.push(token);
    }
    last = match.index + token.length;
    index += 1;
  }
  if (last < text.length) nodes.push(text.slice(last));
  return nodes;
}

function splitTableRow(line: string): string[] {
  return line
    .trim()
    .replace(/^\|/, "")
    .replace(/\|$/, "")
    .split("|")
    .map((cell) => cell.trim());
}

function isTableSeparator(line: string): boolean {
  return /^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)+\|?\s*$/.test(line);
}

interface TableState {
  rows: string[][];
  separatorSeen: boolean;
  startKey: number;
}

interface ListState {
  ordered: boolean;
  items: Array<{ text: string; checked: boolean | null }>;
  key: number;
}

const MARKDOWN_RENDER_CACHE_LIMIT = 32;
const markdownRenderCache = new Map<string, ReactNode[]>();

function markdownSourceKey(source: string): string {
  let hash = 2166136261;
  for (let index = 0; index < source.length; index += 1) {
    hash ^= source.charCodeAt(index);
    hash = Math.imul(hash, 16777619);
  }
  return `${source.length}:${(hash >>> 0).toString(16)}`;
}

export function renderMarkdown(source: string): ReactNode[] {
  const cacheKey = markdownSourceKey(String(source || ""));
  const cached = markdownRenderCache.get(cacheKey);
  if (cached) return cached;
  const raw = String(source || "").replace(/^---\r?\n[\s\S]*?\r?\n---\r?\n?/, "");
  const lines = raw.split(/\r?\n/);
  const out: ReactNode[] = [];
  let code: { lines: string[]; lang: string; key: number } | null = null;
  let paragraph: string[] = [];
  let list: ListState | null = null;
  let table: TableState | null = null;
  let callout: { type: string; lines: string[]; key: number } | null = null;

  const flushParagraph = (key: string) => {
    if (paragraph.length) {
      out.push(<p key={key}>{inline(paragraph.join(" "), `${key}-i`)}</p>);
      paragraph = [];
    }
  };
  const flushList = (key: string) => {
    if (list) {
      out.push(
        list.ordered ? (
          <ol key={key}>
            {list.items.map((item, i) => (
              <li key={`${key}-${i}`} className={item.checked === null ? undefined : "md-task"}>
                {item.checked === null ? (
                  inline(item.text, `${key}-${i}`)
                ) : (
                  <>
                    <input type="checkbox" checked={item.checked} readOnly tabIndex={-1} aria-label={item.checked ? "已完成" : "未完成"} />
                    {inline(item.text, `${key}-${i}`)}
                  </>
                )}
              </li>
            ))}
          </ol>
        ) : (
          <ul key={key}>
            {list.items.map((item, i) => (
              <li key={`${key}-${i}`} className={item.checked === null ? undefined : "md-task"}>
                {item.checked === null ? (
                  inline(item.text, `${key}-${i}`)
                ) : (
                  <>
                    <input type="checkbox" checked={item.checked} readOnly tabIndex={-1} aria-label={item.checked ? "已完成" : "未完成"} />
                    {inline(item.text, `${key}-${i}`)}
                  </>
                )}
              </li>
            ))}
          </ul>
        ),
      );
      list = null;
    }
  };
  const flushTable = (key: string) => {
    if (!table || table.rows.length === 0) return;
    const [head, ...body] = table.rows;
    out.push(
      <div className="md-table-wrap" key={key}>
        <table>
          {head && (
            <thead>
              <tr>
                {head.map((cell, i) => (
                  <th key={`${key}-h-${i}`}>{inline(cell, `${key}-h-${i}`)}</th>
                ))}
              </tr>
            </thead>
          )}
          <tbody>
            {body.map((row, r) => (
              <tr key={`${key}-r-${r}`}>
                {row.map((cell, c) => (
                  <td key={`${key}-c-${r}-${c}`}>{inline(cell, `${key}-c-${r}-${c}`)}</td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>,
    );
    table = null;
  };
  const flushCallout = (key: string) => {
    if (!callout) return;
    out.push(
      <blockquote className={`md-callout md-callout-${callout.type}`} key={key}>
        <strong className="md-callout-title">{callout.type}</strong>
        {callout.lines.map((line, i) => (
          <p key={`${key}-${i}`}>{inline(line, `${key}-${i}`)}</p>
        ))}
      </blockquote>,
    );
    callout = null;
  };

  const flushBlocks = (key: string) => {
    flushParagraph(`${key}p`);
    flushList(`${key}l`);
    flushTable(`${key}t`);
    flushCallout(`${key}c`);
  };

  lines.forEach((rawLine, index) => {
    const line = rawLine.trimEnd();
    if (code) {
      if (/^```/.test(line)) {
        const codeText = code.lines.join("\n");
        out.push(
          <div className="md-code-block" key={`c${code.key}`}>
            <div className="md-code-head">
              <span className="md-code-lang">{code.lang || "text"}</span>
              <button
                type="button"
                className="md-code-copy"
                onClick={(event) => {
                  const button = event.currentTarget;
                  void navigator.clipboard?.writeText(codeText).then(() => {
                    button.textContent = "已复制";
                    window.setTimeout(() => {
                      button.textContent = "复制";
                    }, 1400);
                  }).catch(() => {
                    // Clipboard is best-effort; the code remains readable.
                  });
                }}
              >
                复制
              </button>
            </div>
            <pre>
              <code>{codeText}</code>
            </pre>
          </div>,
        );
        code = null;
      } else {
        code.lines.push(line);
      }
      return;
    }
    if (/^```/.test(line)) {
      flushBlocks(`k${index}`);
      const lang = line.slice(3).trim().split(/\s+/)[0] || "";
      code = { lines: [], lang, key: index };
      return;
    }
    if (/^\s*$/.test(line)) {
      flushBlocks(`b${index}`);
      return;
    }
    const heading = /^(#{1,6})\s+(.*)$/.exec(line);
    if (heading) {
      flushBlocks(`h${index}`);
      const level = heading[1].length;
      const Tag = (["h1", "h2", "h3", "h4", "h5", "h6"] as const)[level - 1];
      out.push(<Tag key={`h${index}`}>{inline(heading[2], `h${index}`)}</Tag>);
      return;
    }
    if (/^(-{3,}|\*{3,}|_{3,})\s*$/.test(line)) {
      flushBlocks(`r${index}`);
      out.push(<hr key={`r${index}`} />);
      return;
    }
    const calloutMatch = /^>\s*\[!([a-z0-9-]+)\]\s*(.*)$/i.exec(line);
    if (calloutMatch) {
      flushParagraph(`p${index}`);
      flushList(`l${index}`);
      flushTable(`t${index}`);
      if (!callout) callout = { type: calloutMatch[1].toLowerCase(), lines: [], key: index };
      if (calloutMatch[2]) callout.lines.push(calloutMatch[2]);
      return;
    }
    if (callout && /^>\s?/.test(line)) {
      callout.lines.push(line.replace(/^>\s?/, ""));
      return;
    }
    if (/^>\s?/.test(line)) {
      flushParagraph(`p${index}`);
      flushList(`l${index}`);
      flushTable(`t${index}`);
      out.push(<blockquote key={`q${index}`}>{inline(line.replace(/^>\s?/, ""), `q${index}`)}</blockquote>);
      return;
    }
    if (/^\s*\|/.test(line) || (table && line.includes("|"))) {
      if (!table) table = { rows: [], separatorSeen: false, startKey: index };
      if (isTableSeparator(line)) {
        table.separatorSeen = true;
      } else {
        table.rows.push(splitTableRow(line));
      }
      return;
    }
    if (table) {
      flushBlocks(`t${index}`);
    }
    const task = /^\s*[-*]\s+\[([ xX])\]\s+(.*)$/.exec(line);
    if (task) {
      flushParagraph(`p${index}`);
      flushTable(`t${index}`);
      if (!list || list.ordered) list = { ordered: false, items: [], key: index };
      const checked = task[1].toLowerCase() === "x";
      list.items.push({ text: task[2], checked });
      return;
    }
    const bullet = /^[-*]\s+(.*)$/.exec(line);
    if (bullet) {
      flushParagraph(`p${index}`);
      flushTable(`t${index}`);
      if (!list || list.ordered) list = { ordered: false, items: [], key: index };
      list.items.push({ text: bullet[1], checked: null });
      return;
    }
    const ordered = /^\d+\.\s+(.*)$/.exec(line);
    if (ordered) {
      flushParagraph(`p${index}`);
      flushTable(`t${index}`);
      if (!list || !list.ordered) list = { ordered: true, items: [], key: index };
      list.items.push({ text: ordered[1], checked: null });
      return;
    }
    flushList(`l${index}`);
    paragraph.push(line);
  });
  flushBlocks("end");
  if (markdownRenderCache.size >= MARKDOWN_RENDER_CACHE_LIMIT) {
    const oldest = markdownRenderCache.keys().next().value;
    if (oldest) markdownRenderCache.delete(oldest);
  }
  markdownRenderCache.set(cacheKey, out);
  return out;
}

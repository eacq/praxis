import type { ReactElement } from "react";
import { describe, expect, test } from "vitest";
import { isImageTarget, renderMarkdown, resolveMarkdownImageSource } from "./markdown";

function flatten(nodes: unknown[]): ReactElement[] {
  const out: ReactElement[] = [];
  for (const node of nodes) {
    if (typeof node !== "object" || node === null) continue;
    const element = node as ReactElement;
    out.push(element);
    const children = (element.props as { children?: unknown })?.children;
    if (Array.isArray(children)) out.push(...flatten(children));
    else if (children !== undefined && children !== null && typeof children === "object") out.push(...flatten([children]));
  }
  return out;
}

describe("renderMarkdown", () => {
  test("renders [[wikilinks]] as bidirectional internal links", () => {
    const nodes = renderMarkdown("见 [[Agent Memory System]] 与 [外链](https://example.com)");
    const links = flatten(nodes).filter((node) => node.type === "a");
    const wiki = links.find((link) => (link.props as { "data-md-target"?: string })["data-md-target"] === "Agent Memory System");
    expect(wiki).toBeTruthy();
    expect((wiki?.props as { className?: string }).className).toBe("md-wikilink");
    const external = links.find((link) => (link.props as { href?: string }).href === "https://example.com");
    expect(external).toBeTruthy();
  });

  test("recognizes Obsidian image embeds and image-host query URLs", () => {
    const nodes = renderMarkdown("![[https://images.example.test/cache.webp?width=800#preview]]\n\n![图床](https://images.example.test/cache.webp?width=800#preview)");
    const flat = flatten(nodes);
    expect(flat.filter((node) => node.type === "img")).toHaveLength(2);
    expect(flat.some((node) => node.type === "img" && (node.props as { src?: string }).src?.includes("images.example.test/cache.webp"))).toBe(true);
  });

  test("recognizes image hosts without a file extension", () => {
    expect(isImageTarget("https://cdn.example.test/media/asset?id=42")).toBe(true);
    expect(isImageTarget("https://example.test/view?id=42")).toBe(false);
  });

  test("uses one image frame for remote markdown and embedded image sources", () => {
    const nodes = renderMarkdown("![[https://images.example.test/cache.webp?width=800]]\n\n![图床](https://images.example.test/cache.webp?width=800)");
    const frames = flatten(nodes).filter((node) => node.type === "span" && (node.props as { className?: string }).className === "md-image-frame");
    expect(frames).toHaveLength(2);
    expect(frames.every((node) => (node.props as { "data-image-source-kind"?: string })["data-image-source-kind"] === "remote")).toBe(true);
    expect(frames.every((node) => flatten([node]).some((child) => child.type === "img"))).toBe(true);
  });

  test("normalizes image sources for the shared asset resolver", () => {
    expect(resolveMarkdownImageSource("https://img.example.test/media/42")?.kind).toBe("remote");
    expect(resolveMarkdownImageSource("data:image/png;base64,abc")?.kind).toBe("data");
    expect(resolveMarkdownImageSource("attachments/diagram.png")?.kind).toBe("vault");
    expect(resolveMarkdownImageSource("https://example.test/view?id=42")).toBeNull();
  });

  test("preserves headings, lists, code and quotes with theme-safe markup", () => {
    const nodes = renderMarkdown("# 标题\n- 列表项\n```\ncode\n```\n> 引用");
    const types = nodes.map((node) => (typeof node === "object" && node !== null ? (node as ReactElement).type : typeof node));
    expect(types).toContain("h1");
    expect(types).toContain("ul");
    expect(types).toContain("blockquote");
    expect(flatten(nodes).some((node) => node.type === "pre")).toBe(true);
  });

  test("renders Obsidian-style tables, task lists, callouts and code copy controls", () => {
    const nodes = renderMarkdown(
      "| A | B |\n| --- | --- |\n| 1 | 2 |\n\n- [x] 已完成\n- [ ] 待办\n\n> [!note] 提示内容\n\n```ts\nconst x = 1;\n```",
    );
    const flat = flatten(nodes);
    expect(flat.some((node) => node.type === "table")).toBe(true);
    expect(flat.some((node) => node.type === "input" && (node.props as { checked?: boolean }).checked === true)).toBe(true);
    expect(flat.some((node) => node.type === "blockquote" && (node.props as { className?: string }).className?.startsWith("md-callout"))).toBe(true);
    expect(flat.some((node) => node.type === "button" && (node.props as { className?: string }).className === "md-code-copy")).toBe(true);
  });

  test("renders inline emphasis, highlight, strike and tags", () => {
    const nodes = renderMarkdown("**粗体** ~~删除~~ ==高亮== #标签 _斜体_");
    const flat = flatten(nodes);
    expect(flat.some((node) => node.type === "strong")).toBe(true);
    expect(flat.some((node) => node.type === "del")).toBe(true);
    expect(flat.some((node) => node.type === "mark")).toBe(true);
    expect(flat.some((node) => node.type === "em")).toBe(true);
    expect(flat.some((node) => node.type === "span" && (node.props as { className?: string }).className === "md-tag")).toBe(true);
  });
});

import { describe, expect, it } from "vitest";

describe("browser encoding boundary", () => {
  it("declares Chinese HTML metadata before application content", async () => {
    const html = await import("../index.html?raw");
    expect(html.default).toContain('<html lang="zh-CN">');
    expect(html.default).toMatch(/<meta charset="UTF-8"\s*\/>/i);
    expect(html.default.indexOf("<meta charset")).toBeLessThan(html.default.indexOf("<title>"));
  });
});

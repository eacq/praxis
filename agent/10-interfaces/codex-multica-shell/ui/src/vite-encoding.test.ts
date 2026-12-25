import { describe, expect, it } from "vitest";
import { ensureUtf8HtmlContentType } from "./encoding-boundary";

describe("Vite HTML encoding boundary", () => {
  it("adds UTF-8 when Vite replaces the initial HTML header", () => {
    expect(ensureUtf8HtmlContentType("text/html")).toBe("text/html; charset=utf-8");
    expect(ensureUtf8HtmlContentType("text/html; charset=UTF-8")).toBe("text/html; charset=UTF-8");
    expect(ensureUtf8HtmlContentType("application/json; charset=utf-8")).toBe("application/json; charset=utf-8");
    expect(ensureUtf8HtmlContentType(undefined)).toBeUndefined();
  });
});

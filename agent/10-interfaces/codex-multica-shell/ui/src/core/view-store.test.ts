import { describe, expect, it } from "vitest";
import { resolveInitialTheme } from "./view-store";

describe("workspace theme resolution", () => {
  it("follows the host theme when no explicit preference is stored", () => {
    expect(resolveInitialTheme(null, true)).toBe("dark");
    expect(resolveInitialTheme(null, false)).toBe("light");
  });

  it("lets an explicit stored preference win over the host", () => {
    expect(resolveInitialTheme("light", true)).toBe("light");
    expect(resolveInitialTheme("dark", false)).toBe("dark");
  });

  it("ignores malformed stored values and falls back to the host", () => {
    expect(resolveInitialTheme("auto", true)).toBe("dark");
    expect(resolveInitialTheme("", false)).toBe("light");
  });
});

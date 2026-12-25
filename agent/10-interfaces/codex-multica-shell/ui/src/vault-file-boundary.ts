const allowedVaultRoots = new Set(["knowledge-vault", "docs"]);

export function isAllowedVaultMarkdownPath(value: unknown): value is string {
  if (typeof value !== "string" || !value.endsWith(".md") || value.includes("\\")) return false;
  const segments = value.split("/");
  if (segments.length < 2 || !allowedVaultRoots.has(segments[0])) return false;
  return segments.every((segment) => Boolean(segment) && segment !== "." && segment !== "..");
}

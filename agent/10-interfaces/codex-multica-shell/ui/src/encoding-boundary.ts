export function ensureUtf8HtmlContentType(contentType: string | undefined): string | undefined {
  if (!contentType || !/^text\/html(?:;|$)/i.test(contentType) || /(?:^|;)\s*charset=/i.test(contentType)) {
    return contentType;
  }
  return `${contentType}; charset=utf-8`;
}

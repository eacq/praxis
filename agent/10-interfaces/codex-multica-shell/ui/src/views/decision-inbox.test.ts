import { describe, expect, it } from "vitest";
import { normalizeDecisionRequests } from "../core/workspace";

describe("Decision requests", () => {
  it("keeps a pending request with its question, kind and options", () => {
    const requests = normalizeDecisionRequests([
      {
        request_id: "dr-1",
        kind: "choose",
        status: "pending",
        question: "Which rollout lane should this work item use?",
        options: ["canary", "stable"],
        created_at: "2026-10-28T08:00:00Z",
        expires_at: "2026-11-04T08:00:00Z",
      },
    ]);
    expect(requests).toHaveLength(1);
    expect(requests[0]).toMatchObject({
      request_id: "dr-1",
      kind: "choose",
      status: "pending",
      options: ["canary", "stable"],
    });
  });

  it("drops entries without an id so a badge never renders an anonymous decision", () => {
    const requests = normalizeDecisionRequests([{ question: "orphan" }, { request_id: "dr-2", question: "kept" }]);
    expect(requests.map((request) => request.request_id)).toEqual(["dr-2"]);
  });

  it("defaults a missing kind and status to safe values", () => {
    const [request] = normalizeDecisionRequests([{ request_id: "dr-3" }]);
    expect(request.kind).toBe("ask");
    expect(request.status).toBe("pending");
    expect(request.options).toEqual([]);
    expect(request.answer_text).toBeNull();
  });

  it("returns an empty list for malformed payloads so the inspector stays renderable", () => {
    expect(normalizeDecisionRequests(undefined)).toEqual([]);
    expect(normalizeDecisionRequests(null)).toEqual([]);
    expect(normalizeDecisionRequests({ request_id: "dr-4" })).toEqual([]);
    expect(normalizeDecisionRequests(["dr-5"])).toEqual([]);
  });

  it("preserves recorded answers for decided requests", () => {
    const [request] = normalizeDecisionRequests([{ request_id: "dr-6", status: "answered", response_value: "approve", answer_text: "approved by the owner" }]);
    expect(request.status).toBe("answered");
    expect(request.response_value).toBe("approve");
    expect(request.answer_text).toBe("approved by the owner");
  });
});

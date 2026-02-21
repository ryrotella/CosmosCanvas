/**
 * Infer route integration tests — 2026-02-21
 * Tests POST /infer with mocked Anthropic client.
 * Validates tool call processing, state mutations, and broadcast calls.
 * All state functions now take sessionId as first parameter.
 */
import { describe, it, expect, beforeEach, vi } from "vitest";
import request from "supertest";
import express from "express";

const TEST_SESSION = "test-session";
let app;
let mockCreate;
let broadcastCalls;

beforeEach(async () => {
  vi.resetModules();

  // Track broadcast calls
  broadcastCalls = [];

  // Mock ioredis
  vi.doMock("ioredis", () => ({ default: vi.fn() }));
  delete process.env.REDIS_URL;

  // Mock the broadcast function from index.js (now takes sessionId as first arg)
  vi.doMock("../index.js", () => ({
    broadcast: (sessionId, msg) => broadcastCalls.push({ sessionId, ...msg }),
  }));

  // Mock Anthropic SDK — needs to work with `new Anthropic()`
  mockCreate = vi.fn();
  class MockAnthropic {
    constructor() {
      this.messages = { create: mockCreate };
    }
  }
  vi.doMock("@anthropic-ai/sdk", () => ({
    default: MockAnthropic,
  }));

  // Init state
  const stateModule = await import("../state.js");
  await stateModule.initRedis();

  // Seed a canvas item for tool tests (now with sessionId)
  await stateModule.upsertCanvasItem(TEST_SESSION, {
    id: "test-item-1",
    type: "text",
    content: "Tokyo flight options",
    position: { x: 100, y: 200 },
  });

  // Import infer route after mocks are in place
  const { inferRoute } = await import("../routes/infer.js");
  app = express();
  app.use(express.json());
  // Add session middleware matching the real backend
  app.use((req, res, next) => {
    req.sessionId = req.headers["x-session-user"] || req.query.user || TEST_SESSION;
    next();
  });
  app.use("/infer", inferRoute);
});

// ─── Basic request handling ───────────────────────────────────────────────────

describe("POST /infer - basics", () => {
  it("returns 400 when input is missing", async () => {
    const res = await request(app).post("/infer").send({});
    expect(res.status).toBe(400);
    expect(res.body.error).toMatch(/input is required/);
  });

  it("returns 400 when body is empty", async () => {
    const res = await request(app).post("/infer").send();
    expect(res.status).toBe(400);
  });

  it("returns ambient_label and tool_calls on success", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [{ type: "text", text: "Organizing your travel research" }],
    });

    const res = await request(app)
      .post("/infer")
      .send({ input: "Looking at flights to Tokyo" });

    expect(res.status).toBe(200);
    expect(res.body).toHaveProperty("ambient_label", "Organizing your travel research");
    expect(res.body).toHaveProperty("tool_calls");
    expect(res.body.tool_calls).toEqual([]);
  });

  it("handles Claude API errors gracefully", async () => {
    mockCreate.mockRejectedValueOnce(new Error("API rate limit exceeded"));

    const res = await request(app)
      .post("/infer")
      .send({ input: "test" });

    expect(res.status).toBe(500);
    expect(res.body.error).toMatch(/rate limit/);
  });
});

// ─── Ambient label ────────────────────────────────────────────────────────────

describe("POST /infer - ambient label", () => {
  it("broadcasts ambient label when text is returned", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [{ type: "text", text: "Noting this down" }],
    });

    await request(app).post("/infer").send({ input: "test" });

    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "ambient:label",
      text: "Noting this down",
    });
  });

  it("concatenates multiple text blocks", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        { type: "text", text: "Part one" },
        { type: "text", text: "part two" },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "test" });
    expect(res.body.ambient_label).toBe("Part one part two");
  });

  it("does not broadcast empty ambient label", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "tag_canvas_item",
          id: "call-1",
          input: { item_id: "test-item-1", tags: ["flight"] },
        },
      ],
    });

    await request(app).post("/infer").send({ input: "test" });

    const ambientBroadcasts = broadcastCalls.filter((c) => c.type === "ambient:label");
    expect(ambientBroadcasts).toHaveLength(0);
  });
});

// ─── Tool: tag_canvas_item ────────────────────────────────────────────────────

describe("POST /infer - tag_canvas_item tool", () => {
  it("tags an item and broadcasts", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "tag_canvas_item",
          id: "call-tag",
          input: { item_id: "test-item-1", tags: ["travel", "flights"] },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "flight options" });

    expect(res.body.tool_calls).toEqual([
      { tool: "tag_canvas_item", result: "Tagged item test-item-1" },
    ]);

    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:tag",
      item_id: "test-item-1",
      tags: ["travel", "flights"],
    });
  });
});

// ─── Tool: annotate_canvas_item ───────────────────────────────────────────────

describe("POST /infer - annotate_canvas_item tool", () => {
  it("annotates an item and broadcasts", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "annotate_canvas_item",
          id: "call-ann",
          input: { item_id: "test-item-1", note: "Consider budget airlines" },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "test" });

    expect(res.body.tool_calls[0].tool).toBe("annotate_canvas_item");
    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:annotate",
      item_id: "test-item-1",
      note: "Consider budget airlines",
    });
  });
});

// ─── Tool: group_canvas_items ─────────────────────────────────────────────────

describe("POST /infer - group_canvas_items tool", () => {
  it("groups items and broadcasts with group_id", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "group_canvas_items",
          id: "call-grp",
          input: { item_ids: ["test-item-1"], label: "Flight Options" },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "test" });

    expect(res.body.tool_calls[0].result).toMatch(/Grouped items as "Flight Options"/);

    const groupBroadcast = broadcastCalls.find((c) => c.type === "canvas:group");
    expect(groupBroadcast).toBeDefined();
    expect(groupBroadcast.group_id).toMatch(/^group-\d+$/);
    expect(groupBroadcast.label).toBe("Flight Options");
  });
});

// ─── Tool: connect_canvas_items ───────────────────────────────────────────────

describe("POST /infer - connect_canvas_items tool", () => {
  it("broadcasts connection with default subtle strength", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "connect_canvas_items",
          id: "call-conn",
          input: {
            from_item_id: "test-item-1",
            to_item_id: "other-item",
            label: "same destination",
          },
        },
      ],
    });

    await request(app).post("/infer").send({ input: "test" });

    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:connect",
      from_item_id: "test-item-1",
      to_item_id: "other-item",
      label: "same destination",
      strength: "subtle",
    });
  });

  it("uses provided strength value", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "connect_canvas_items",
          id: "call-conn2",
          input: {
            from_item_id: "a",
            to_item_id: "b",
            label: "critical link",
            strength: "strong",
          },
        },
      ],
    });

    await request(app).post("/infer").send({ input: "test" });

    const conn = broadcastCalls.find((c) => c.type === "canvas:connect");
    expect(conn.strength).toBe("strong");
  });
});

// ─── Tool: rearrange_canvas ───────────────────────────────────────────────────

describe("POST /infer - rearrange_canvas tool", () => {
  it("broadcasts rearrange moves", async () => {
    const moves = [
      { item_id: "test-item-1", x: 300, y: 400 },
    ];
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "rearrange_canvas",
          id: "call-rearr",
          input: { moves, reason: "Clustering flight options" },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "test" });

    expect(res.body.tool_calls[0].result).toMatch(/Rearranged 1 items/);
    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:rearrange",
      moves,
      reason: "Clustering flight options",
    });
  });
});

// ─── Tool: generate_overview ──────────────────────────────────────────────────

describe("POST /infer - generate_overview tool", () => {
  it("updates overview state and broadcasts", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "generate_overview",
          id: "call-ovw",
          input: {
            themes: ["Tokyo travel"],
            insights: ["Multiple flight options identified"],
            suggestions: ["Compare airline prices"],
          },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "test" });

    expect(res.body.tool_calls[0].result).toBe("Updated AI overview");
    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:overview",
      themes: ["Tokyo travel"],
      insights: ["Multiple flight options identified"],
      suggestions: ["Compare airline prices"],
    });
  });
});

// ─── Tool: answer_card_prompt ─────────────────────────────────────────────────

describe("POST /infer - answer_card_prompt tool", () => {
  it("annotates item and broadcasts card response", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "answer_card_prompt",
          id: "call-card",
          input: {
            item_id: "test-item-1",
            response: "ANA and JAL both fly direct from LAX to NRT.",
          },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "card_prompt: which airlines fly direct?" });

    expect(res.body.tool_calls[0].result).toMatch(/Answered card test-item-1/);
    expect(broadcastCalls).toContainEqual({
      sessionId: TEST_SESSION,
      type: "canvas:card_response",
      item_id: "test-item-1",
      response: "ANA and JAL both fly direct from LAX to NRT.",
    });
  });
});

// ─── Tool: update_user_profile ────────────────────────────────────────────────

describe("POST /infer - update_user_profile tool", () => {
  it("updates profile without broadcasting", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "update_user_profile",
          id: "call-prof",
          input: { key: "inferred_travel_style", value: "budget" },
        },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "I'm on a tight budget" });

    expect(res.body.tool_calls[0].result).toMatch(/Updated profile/);
    // No broadcast for profile updates
    const profileBroadcasts = broadcastCalls.filter(
      (c) => c.type && c.type.includes("profile")
    );
    expect(profileBroadcasts).toHaveLength(0);
  });
});

// ─── Multiple tools in one response ───────────────────────────────────────────

describe("POST /infer - multiple tools", () => {
  it("processes multiple tool calls sequentially", async () => {
    mockCreate.mockResolvedValueOnce({
      content: [
        {
          type: "tool_use",
          name: "tag_canvas_item",
          id: "call-1",
          input: { item_id: "test-item-1", tags: ["flight"] },
        },
        {
          type: "tool_use",
          name: "annotate_canvas_item",
          id: "call-2",
          input: { item_id: "test-item-1", note: "Direct flights available" },
        },
        { type: "text", text: "Organized your flight info" },
      ],
    });

    const res = await request(app).post("/infer").send({ input: "Tokyo flights" });

    expect(res.body.tool_calls).toHaveLength(2);
    expect(res.body.tool_calls[0].tool).toBe("tag_canvas_item");
    expect(res.body.tool_calls[1].tool).toBe("annotate_canvas_item");
    expect(res.body.ambient_label).toBe("Organized your flight info");

    // 2 tool broadcasts + 1 ambient
    expect(broadcastCalls).toHaveLength(3);
  });
});

// ─── Context forwarding ──────────────────────────────────────────────────────

describe("POST /infer - context", () => {
  it("adds input to recent_inputs", async () => {
    mockCreate.mockResolvedValueOnce({ content: [] });

    await request(app).post("/infer").send({ input: "track this input" });

    const stateModule = await import("../state.js");
    const state = await stateModule.getState(TEST_SESSION);
    expect(state.recent_inputs).toContain("track this input");
  });

  it("passes extra context to Claude", async () => {
    mockCreate.mockResolvedValueOnce({ content: [] });

    await request(app)
      .post("/infer")
      .send({ input: "test", context: "card_prompt: tell me more" });

    // Verify Claude was called with context in the message
    const callArgs = mockCreate.mock.calls[0][0];
    expect(callArgs.messages[0].content).toContain("card_prompt: tell me more");
  });
});

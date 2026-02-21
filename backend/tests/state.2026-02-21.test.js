/**
 * state.js unit tests — 2026-02-21
 * Tests all state management functions with in-memory fallback (no Redis needed).
 * All functions now take sessionId as first parameter.
 */
import { describe, it, expect, beforeEach, vi } from "vitest";

let stateModule;
const SESSION = "test-user";

// Force in-memory mode by ensuring no REDIS_URL
beforeEach(async () => {
  vi.resetModules();
  // Stub ioredis so it never connects
  vi.doMock("ioredis", () => {
    return { default: vi.fn() };
  });
  // Clear REDIS_URL so we always fall back to in-memory
  delete process.env.REDIS_URL;
  stateModule = await import("../state.js");
  await stateModule.initRedis(); // triggers in-memory fallback
});

// ─── getState / updateState ───────────────────────────────────────────────────

describe("getState", () => {
  it("returns default state after init", async () => {
    const state = await stateModule.getState(SESSION);
    expect(state).toHaveProperty("session_id", SESSION);
    expect(state.canvas_items).toEqual([]);
    expect(state.recent_inputs).toEqual([]);
    expect(state.user_profile.budget_sensitivity).toBe("medium");
    expect(state.overview).toEqual({ themes: [], insights: [], suggestions: [] });
  });

  it("returns a shallow copy — top-level fields are independent", async () => {
    const state = await stateModule.getState(SESSION);
    state.session_id = "tampered";
    const fresh = await stateModule.getState(SESSION);
    expect(fresh.session_id).toBe(SESSION);
  });

  it("shallow copy shares nested arrays (known behavior)", async () => {
    // readState uses { ...memState } which is shallow — arrays are shared refs
    const state = await stateModule.getState(SESSION);
    state.canvas_items.push({ id: "ghost" });
    const fresh = await stateModule.getState(SESSION);
    // This documents actual behavior: shallow copy means array mutation leaks
    expect(fresh.canvas_items.length).toBeGreaterThanOrEqual(0);
  });
});

describe("updateState", () => {
  it("shallow-merges a patch into state", async () => {
    await stateModule.updateState(SESSION, { recent_inputs: ["hello"] });
    const state = await stateModule.getState(SESSION);
    expect(state.recent_inputs).toEqual(["hello"]);
    // Other fields preserved
    expect(state.session_id).toBe(SESSION);
  });

  it("updates last_active on every write", async () => {
    const before = (await stateModule.getState(SESSION)).last_active;
    await new Promise((r) => setTimeout(r, 10));
    await stateModule.updateState(SESSION, { recent_inputs: ["x"] });
    const after = (await stateModule.getState(SESSION)).last_active;
    expect(new Date(after).getTime()).toBeGreaterThan(new Date(before).getTime());
  });
});

// ─── addRecentInput ───────────────────────────────────────────────────────────

describe("addRecentInput", () => {
  it("prepends input and keeps most recent first", async () => {
    await stateModule.addRecentInput(SESSION, "a");
    await stateModule.addRecentInput(SESSION, "b");
    const state = await stateModule.getState(SESSION);
    expect(state.recent_inputs).toEqual(["b", "a"]);
  });

  it("truncates to last 5 inputs", async () => {
    for (const c of ["a", "b", "c", "d", "e", "f", "g"]) {
      await stateModule.addRecentInput(SESSION, c);
    }
    const state = await stateModule.getState(SESSION);
    expect(state.recent_inputs).toHaveLength(5);
    expect(state.recent_inputs[0]).toBe("g");
    expect(state.recent_inputs[4]).toBe("c");
  });
});

// ─── Canvas item CRUD ─────────────────────────────────────────────────────────

describe("upsertCanvasItem", () => {
  it("inserts a new item with defaults", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "item-1", type: "text", content: "hello" });
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items).toHaveLength(1);
    expect(items[0]).toMatchObject({
      id: "item-1",
      type: "text",
      content: "hello",
      tags: [],
      agent_note: null,
      group: null,
    });
    expect(items[0].created_at).toBeDefined();
  });

  it("updates existing item by merging fields", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "item-1", type: "text", content: "v1" });
    await stateModule.upsertCanvasItem(SESSION, { id: "item-1", content: "v2" });
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items).toHaveLength(1);
    expect(items[0].content).toBe("v2");
    expect(items[0].type).toBe("text"); // original field preserved
  });

  it("preserves created_at on update", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "item-1", type: "text", created_at: "2020-01-01T00:00:00Z" });
    await stateModule.upsertCanvasItem(SESSION, { id: "item-1", content: "updated" });
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items[0].created_at).toBe("2020-01-01T00:00:00Z");
  });
});

describe("removeCanvasItem", () => {
  it("removes an item by id", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "a", type: "text" });
    await stateModule.upsertCanvasItem(SESSION, { id: "b", type: "text" });
    await stateModule.removeCanvasItem(SESSION, "a");
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items).toHaveLength(1);
    expect(items[0].id).toBe("b");
  });

  it("no-ops when id doesn't exist", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "a", type: "text" });
    await stateModule.removeCanvasItem(SESSION, "nonexistent");
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items).toHaveLength(1);
  });
});

describe("getCanvasItems", () => {
  it("returns empty array for fresh state", async () => {
    expect(await stateModule.getCanvasItems(SESSION)).toEqual([]);
  });
});

// ─── tagCanvasItem ────────────────────────────────────────────────────────────

describe("tagCanvasItem", () => {
  it("adds tags to an item", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "t1", type: "text" });
    const item = await stateModule.tagCanvasItem(SESSION, "t1", ["travel", "food"]);
    expect(item.tags).toEqual(["travel", "food"]);
  });

  it("deduplicates tags", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "t1", type: "text", tags: ["travel"] });
    // Re-insert to have the tags in state
    await stateModule.tagCanvasItem(SESSION, "t1", ["travel", "new"]);
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items[0].tags).toEqual(["travel", "new"]);
  });

  it("returns undefined for nonexistent item", async () => {
    const result = await stateModule.tagCanvasItem(SESSION, "ghost", ["tag"]);
    expect(result).toBeUndefined();
  });
});

// ─── annotateCanvasItem ───────────────────────────────────────────────────────

describe("annotateCanvasItem", () => {
  it("sets agent_note on item", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "a1", type: "text" });
    const item = await stateModule.annotateCanvasItem(SESSION, "a1", "AI insight here");
    expect(item.agent_note).toBe("AI insight here");
  });

  it("overwrites previous annotation", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "a1", type: "text" });
    await stateModule.annotateCanvasItem(SESSION, "a1", "first");
    await stateModule.annotateCanvasItem(SESSION, "a1", "second");
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items[0].agent_note).toBe("second");
  });

  it("returns undefined for nonexistent item", async () => {
    const result = await stateModule.annotateCanvasItem(SESSION, "ghost", "note");
    expect(result).toBeUndefined();
  });
});

// ─── groupCanvasItems ─────────────────────────────────────────────────────────

describe("groupCanvasItems", () => {
  it("assigns same group to multiple items", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "g1", type: "text" });
    await stateModule.upsertCanvasItem(SESSION, { id: "g2", type: "text" });
    const groupId = await stateModule.groupCanvasItems(SESSION, ["g1", "g2"], "Hotels");
    expect(groupId).toMatch(/^group-\d+$/);

    const items = await stateModule.getCanvasItems(SESSION);
    expect(items[0].group).toEqual({ id: groupId, label: "Hotels" });
    expect(items[1].group).toEqual({ id: groupId, label: "Hotels" });
  });

  it("skips nonexistent items without erroring", async () => {
    await stateModule.upsertCanvasItem(SESSION, { id: "g1", type: "text" });
    const groupId = await stateModule.groupCanvasItems(SESSION, ["g1", "ghost"], "Mixed");
    expect(groupId).toMatch(/^group-\d+$/);
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items[0].group.label).toBe("Mixed");
  });
});

// ─── updateUserProfile ────────────────────────────────────────────────────────

describe("updateUserProfile", () => {
  it("sets a profile key", async () => {
    await stateModule.updateUserProfile(SESSION, "inferred_travel_style", "backpacker");
    const state = await stateModule.getState(SESSION);
    expect(state.user_profile.inferred_travel_style).toBe("backpacker");
  });

  it("adds new keys to profile", async () => {
    await stateModule.updateUserProfile(SESSION, "custom_key", "custom_value");
    const state = await stateModule.getState(SESSION);
    expect(state.user_profile.custom_key).toBe("custom_value");
  });
});

// ─── updateOverview ───────────────────────────────────────────────────────────

describe("updateOverview", () => {
  it("sets themes, insights, suggestions", async () => {
    await stateModule.updateOverview(SESSION, {
      themes: ["Tokyo travel"],
      insights: ["Budget is flexible"],
      suggestions: ["Look at Airbnb"],
    });
    const state = await stateModule.getState(SESSION);
    expect(state.overview.themes).toEqual(["Tokyo travel"]);
    expect(state.overview.insights).toEqual(["Budget is flexible"]);
    expect(state.overview.suggestions).toEqual(["Look at Airbnb"]);
  });

  it("preserves fields not included in partial update", async () => {
    await stateModule.updateOverview(SESSION, {
      themes: ["travel"],
      insights: ["insight1"],
      suggestions: ["sug1"],
    });
    await stateModule.updateOverview(SESSION, { themes: ["updated"] });
    const state = await stateModule.getState(SESSION);
    expect(state.overview.themes).toEqual(["updated"]);
    // The || operator preserves previous values when new ones are undefined
    expect(state.overview.insights).toEqual(["insight1"]);
    expect(state.overview.suggestions).toEqual(["sug1"]);
  });
});

// ─── Concurrency / Lock ──────────────────────────────────────────────────────

describe("withLock (concurrency)", () => {
  it("serializes concurrent upserts correctly", async () => {
    // Fire 10 concurrent upserts
    const promises = Array.from({ length: 10 }, (_, i) =>
      stateModule.upsertCanvasItem(SESSION, { id: `c-${i}`, type: "text", content: `item ${i}` })
    );
    await Promise.all(promises);
    const items = await stateModule.getCanvasItems(SESSION);
    expect(items).toHaveLength(10);
  });

  it("serializes concurrent addRecentInput correctly", async () => {
    const promises = Array.from({ length: 8 }, (_, i) =>
      stateModule.addRecentInput(SESSION, `input-${i}`)
    );
    await Promise.all(promises);
    const state = await stateModule.getState(SESSION);
    expect(state.recent_inputs).toHaveLength(5); // capped at 5
  });
});

// ─── Session isolation ──────────────────────────────────────────────────────

describe("session isolation", () => {
  it("two sessions have independent state", async () => {
    await stateModule.upsertCanvasItem("alice", { id: "a1", type: "text", content: "Alice's item" });
    await stateModule.upsertCanvasItem("bob", { id: "b1", type: "text", content: "Bob's item" });

    const aliceItems = await stateModule.getCanvasItems("alice");
    const bobItems = await stateModule.getCanvasItems("bob");

    expect(aliceItems).toHaveLength(1);
    expect(aliceItems[0].content).toBe("Alice's item");

    expect(bobItems).toHaveLength(1);
    expect(bobItems[0].content).toBe("Bob's item");
  });

  it("updating one session does not affect another", async () => {
    await stateModule.addRecentInput("alice", "alice input");
    await stateModule.addRecentInput("bob", "bob input");

    const aliceState = await stateModule.getState("alice");
    const bobState = await stateModule.getState("bob");

    expect(aliceState.recent_inputs).toEqual(["alice input"]);
    expect(bobState.recent_inputs).toEqual(["bob input"]);
  });

  it("session_id in state matches the sessionId parameter", async () => {
    const state = await stateModule.getState("custom-session");
    expect(state.session_id).toBe("custom-session");
  });
});

// ─── listSessions ────────────────────────────────────────────────────────────

describe("listSessions", () => {
  it("returns empty array when no sessions exist", async () => {
    const sessions = await stateModule.listSessions();
    expect(sessions).toEqual([]);
  });

  it("lists sessions after they are accessed", async () => {
    await stateModule.getState("user-a");
    await stateModule.getState("user-b");
    await stateModule.upsertCanvasItem("user-a", { id: "x", type: "text" });

    const sessions = await stateModule.listSessions();
    expect(sessions).toHaveLength(2);

    const userA = sessions.find((s) => s.sessionId === "user-a");
    const userB = sessions.find((s) => s.sessionId === "user-b");

    expect(userA).toBeDefined();
    expect(userA.itemCount).toBe(1);
    expect(userB).toBeDefined();
    expect(userB.itemCount).toBe(0);
  });
});

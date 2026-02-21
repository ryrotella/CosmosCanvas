/**
 * State routes integration tests — 2026-02-21
 * Tests GET /state and PATCH /state
 * All requests use session middleware (default "test-session" or x-session-user header).
 */
import { describe, it, expect, beforeEach, vi } from "vitest";
import request from "supertest";
import { createTestApp } from "./helpers/app.js";

let app;

beforeEach(async () => {
  vi.resetModules();
  vi.doMock("ioredis", () => ({ default: vi.fn() }));
  delete process.env.REDIS_URL;

  const stateModule = await import("../state.js");
  await stateModule.initRedis();

  const { createTestApp: create } = await import("./helpers/app.js");
  app = create();
});

// ─── GET /state ───────────────────────────────────────────────────────────────

describe("GET /state", () => {
  it("returns full default state", async () => {
    const res = await request(app).get("/state");
    expect(res.status).toBe(200);
    expect(res.body).toHaveProperty("session_id", "test-session");
    expect(res.body).toHaveProperty("canvas_items");
    expect(res.body).toHaveProperty("recent_inputs");
    expect(res.body).toHaveProperty("user_profile");
    expect(res.body).toHaveProperty("overview");
    expect(res.body).toHaveProperty("last_active");
  });

  it("reflects changes after PATCH", async () => {
    await request(app)
      .patch("/state")
      .send({ recent_inputs: ["patched"] });

    const res = await request(app).get("/state");
    expect(res.body.recent_inputs).toEqual(["patched"]);
  });

  it("returns session-specific state via x-session-user header", async () => {
    const res = await request(app)
      .get("/state")
      .set("x-session-user", "custom-user");
    expect(res.body.session_id).toBe("custom-user");
  });
});

// ─── PATCH /state ─────────────────────────────────────────────────────────────

describe("PATCH /state", () => {
  it("merges allowed keys into state", async () => {
    const res = await request(app)
      .patch("/state")
      .send({
        user_profile: { inferred_travel_style: "luxury" },
        overview: { themes: ["beaches"] },
      });

    expect(res.status).toBe(200);
    expect(res.body.user_profile.inferred_travel_style).toBe("luxury");
    expect(res.body.overview.themes).toEqual(["beaches"]);
  });

  it("ignores disallowed keys", async () => {
    const res = await request(app)
      .patch("/state")
      .send({
        session_id: "hacked",        // not allowed
        user_profile: { budget_sensitivity: "high" }, // allowed
      });

    expect(res.status).toBe(200);
    expect(res.body.session_id).toBe("test-session"); // unchanged
    expect(res.body.user_profile.budget_sensitivity).toBe("high");
  });

  it("returns 400 when body is an array", async () => {
    const res = await request(app)
      .patch("/state")
      .send([{ user_profile: {} }]);

    expect(res.status).toBe(400);
    expect(res.body.error).toMatch(/JSON object/);
  });

  it("returns 400 when no valid keys provided", async () => {
    const res = await request(app)
      .patch("/state")
      .send({ session_id: "nope", last_active: "nope" });

    expect(res.status).toBe(400);
    expect(res.body.error).toMatch(/No valid keys/);
    expect(res.body.allowed).toEqual(
      expect.arrayContaining(["user_profile", "canvas_items", "recent_inputs", "overview"])
    );
  });

  it("returns 400 for empty object", async () => {
    const res = await request(app).patch("/state").send({});
    expect(res.status).toBe(400);
  });

  it("can patch canvas_items directly", async () => {
    const items = [
      { id: "direct-1", type: "text", content: "Direct patch" },
    ];
    const res = await request(app)
      .patch("/state")
      .send({ canvas_items: items });

    expect(res.status).toBe(200);
    expect(res.body.canvas_items).toHaveLength(1);
    expect(res.body.canvas_items[0].id).toBe("direct-1");
  });
});

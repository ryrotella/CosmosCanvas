/**
 * Canvas routes integration tests — 2026-02-21
 * Tests GET/POST/DELETE /canvas/items and POST /canvas/items/batch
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

  // Re-import app helper after state is initialized
  const { createTestApp: create } = await import("./helpers/app.js");
  app = create();
});

// ─── POST /canvas/items ───────────────────────────────────────────────────────

describe("POST /canvas/items", () => {
  it("creates a new canvas item", async () => {
    const res = await request(app)
      .post("/canvas/items")
      .send({ id: "item-1", type: "text", content: "Hello world" });

    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ok: true });
  });

  it("returns 400 when id is missing", async () => {
    const res = await request(app)
      .post("/canvas/items")
      .send({ type: "text", content: "no id" });

    expect(res.status).toBe(400);
    expect(res.body.error).toMatch(/id and type required/);
  });

  it("returns 400 when type is missing", async () => {
    const res = await request(app)
      .post("/canvas/items")
      .send({ id: "item-1", content: "no type" });

    expect(res.status).toBe(400);
  });

  it("upserts existing item", async () => {
    await request(app)
      .post("/canvas/items")
      .send({ id: "item-1", type: "text", content: "v1" });
    await request(app)
      .post("/canvas/items")
      .send({ id: "item-1", type: "text", content: "v2" });

    const res = await request(app).get("/canvas/items");
    expect(res.body).toHaveLength(1);
    expect(res.body[0].content).toBe("v2");
  });

  it("accepts items with position data", async () => {
    await request(app)
      .post("/canvas/items")
      .send({ id: "pos-1", type: "link", content: "https://example.com", position: { x: 100, y: 200 } });

    const res = await request(app).get("/canvas/items");
    expect(res.body[0].position).toEqual({ x: 100, y: 200 });
  });
});

// ─── GET /canvas/items ────────────────────────────────────────────────────────

describe("GET /canvas/items", () => {
  it("returns empty array initially", async () => {
    const res = await request(app).get("/canvas/items");
    expect(res.status).toBe(200);
    expect(res.body).toEqual([]);
  });

  it("returns all items after creation", async () => {
    await request(app).post("/canvas/items").send({ id: "a", type: "text", content: "A" });
    await request(app).post("/canvas/items").send({ id: "b", type: "image", content: "img.png" });

    const res = await request(app).get("/canvas/items");
    expect(res.body).toHaveLength(2);
    expect(res.body.map((i) => i.id).sort()).toEqual(["a", "b"]);
  });
});

// ─── POST /canvas/items/batch ─────────────────────────────────────────────────

describe("POST /canvas/items/batch", () => {
  it("creates multiple items", async () => {
    const res = await request(app)
      .post("/canvas/items/batch")
      .send({
        items: [
          { id: "b1", type: "text", content: "First" },
          { id: "b2", type: "link", content: "https://example.com" },
          { id: "b3", type: "image", content: "photo.jpg" },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ok: true, count: 3 });

    const items = await request(app).get("/canvas/items");
    expect(items.body).toHaveLength(3);
  });

  it("returns 400 when items is not an array", async () => {
    const res = await request(app)
      .post("/canvas/items/batch")
      .send({ items: "not an array" });

    expect(res.status).toBe(400);
    expect(res.body.error).toMatch(/items array required/);
  });

  it("skips items missing id or type", async () => {
    await request(app)
      .post("/canvas/items/batch")
      .send({
        items: [
          { id: "valid", type: "text", content: "ok" },
          { type: "text", content: "no id" },        // skipped
          { id: "no-type", content: "missing type" }, // skipped
        ],
      });

    const items = await request(app).get("/canvas/items");
    expect(items.body).toHaveLength(1);
    expect(items.body[0].id).toBe("valid");
  });
});

// ─── DELETE /canvas/items/:id ─────────────────────────────────────────────────

describe("DELETE /canvas/items/:id", () => {
  it("removes an existing item", async () => {
    await request(app).post("/canvas/items").send({ id: "del-1", type: "text" });
    const res = await request(app).delete("/canvas/items/del-1");
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ ok: true });

    const items = await request(app).get("/canvas/items");
    expect(items.body).toHaveLength(0);
  });

  it("succeeds even when item doesn't exist (idempotent)", async () => {
    const res = await request(app).delete("/canvas/items/nonexistent");
    expect(res.status).toBe(200);
  });
});

// ─── Session isolation via routes ────────────────────────────────────────────

describe("session isolation via x-session-user header", () => {
  it("different sessions have independent canvas items", async () => {
    // Add item for alice
    await request(app)
      .post("/canvas/items")
      .set("x-session-user", "alice")
      .send({ id: "a1", type: "text", content: "Alice's" });

    // Add item for bob
    await request(app)
      .post("/canvas/items")
      .set("x-session-user", "bob")
      .send({ id: "b1", type: "text", content: "Bob's" });

    // Verify isolation
    const aliceItems = await request(app)
      .get("/canvas/items")
      .set("x-session-user", "alice");
    expect(aliceItems.body).toHaveLength(1);
    expect(aliceItems.body[0].content).toBe("Alice's");

    const bobItems = await request(app)
      .get("/canvas/items")
      .set("x-session-user", "bob");
    expect(bobItems.body).toHaveLength(1);
    expect(bobItems.body[0].content).toBe("Bob's");
  });
});

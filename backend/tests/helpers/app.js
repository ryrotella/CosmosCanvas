/**
 * Test app factory — creates an Express app wired to real routes
 * but with in-memory state (no Redis, no WebSocket).
 * Includes session middleware matching the real backend.
 */
import express from "express";
import { canvasRoute } from "../../routes/canvas.js";
import { stateRoute } from "../../routes/state.js";

export function createTestApp() {
  const app = express();
  app.use(express.json({ limit: "10mb" }));

  // Session middleware — same logic as index.js
  app.use((req, res, next) => {
    req.sessionId = req.headers["x-session-user"] || req.query.user || "test-session";
    next();
  });

  app.use("/canvas", canvasRoute);
  app.use("/state", stateRoute);
  app.get("/health", (req, res) => res.json({ ok: true }));
  return app;
}

import { Router } from "express";
import { getState, updateState } from "../state.js";

const router = Router();

// Allowed top-level keys that can be patched
const ALLOWED_KEYS = new Set([
  "user_profile",
  "canvas_items",
  "recent_inputs",
  "overview",
  "calendar_events",
]);

router.get("/", async (req, res) => {
  res.json(await getState(req.sessionId));
});

router.patch("/", async (req, res) => {
  const body = req.body;

  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return res.status(400).json({ error: "Request body must be a JSON object" });
  }

  // Filter to only allowed keys
  const sanitized = {};
  for (const key of Object.keys(body)) {
    if (ALLOWED_KEYS.has(key)) {
      sanitized[key] = body[key];
    }
  }

  if (Object.keys(sanitized).length === 0) {
    return res.status(400).json({
      error: "No valid keys provided",
      allowed: [...ALLOWED_KEYS],
    });
  }

  const updated = await updateState(req.sessionId, sanitized);
  res.json(updated);
});

export { router as stateRoute };

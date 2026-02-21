import { Router } from "express";
import { upsertCanvasItem, removeCanvasItem, removeConnectionsForItem, getCanvasItems } from "../state.js";

const router = Router();

router.get("/items", async (req, res) => {
  res.json(await getCanvasItems(req.sessionId));
});

router.post("/items", async (req, res) => {
  const item = req.body;
  if (!item.id || !item.type) {
    return res.status(400).json({ error: "id and type required" });
  }
  await upsertCanvasItem(req.sessionId, item);
  res.json({ ok: true });
});

router.post("/items/batch", async (req, res) => {
  const { items } = req.body;
  if (!Array.isArray(items)) {
    return res.status(400).json({ error: "items array required" });
  }
  for (const item of items) {
    if (item.id && item.type) await upsertCanvasItem(req.sessionId, item);
  }
  res.json({ ok: true, count: items.length });
});

router.delete("/items/:id", async (req, res) => {
  await removeCanvasItem(req.sessionId, req.params.id);
  await removeConnectionsForItem(req.sessionId, req.params.id);
  res.json({ ok: true });
});

export { router as canvasRoute };

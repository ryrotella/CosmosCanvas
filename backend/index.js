import "dotenv/config";
import express from "express";
import cors from "cors";
import { WebSocketServer } from "ws";
import http from "http";
import { URL } from "url";
import { inferRoute } from "./routes/infer.js";
import { stateRoute } from "./routes/state.js";
import { canvasRoute } from "./routes/canvas.js";
import { analyzeRoute } from "./routes/analyze.js";
import { getState, initRedis, listSessions, getItemsWithoutIntelligence } from "./state.js";

const app = express();
const server = http.createServer(app);
const wss = new WebSocketServer({ server });

app.use(cors());
app.use(express.json({ limit: "10mb" }));

// Session middleware — extract session ID from header or query param
app.use((req, res, next) => {
  req.sessionId = req.headers["x-session-user"] || req.query.user || "demo-001";
  next();
});

// Per-session WebSocket clients: Map<sessionId, Set<WebSocket>>
const sessionClients = new Map();

wss.on("connection", async (ws, req) => {
  // Parse ?user= from upgrade URL
  const url = new URL(req.url, "http://localhost");
  const sessionId = url.searchParams.get("user") || "demo-001";
  ws._sessionId = sessionId;

  if (!sessionClients.has(sessionId)) {
    sessionClients.set(sessionId, new Set());
  }
  sessionClients.get(sessionId).add(ws);

  const totalClients = Array.from(sessionClients.values()).reduce((sum, s) => sum + s.size, 0);
  console.log(`[ws] Client connected for session "${sessionId}" (${totalClients} total)`);

  // Send session-specific state on connect
  const state = await getState(sessionId);
  ws.send(JSON.stringify({ type: "state", data: state }));

  ws.on("close", () => {
    const clients = sessionClients.get(sessionId);
    if (clients) {
      clients.delete(ws);
      if (clients.size === 0) sessionClients.delete(sessionId);
    }
    const remaining = Array.from(sessionClients.values()).reduce((sum, s) => sum + s.size, 0);
    console.log(`[ws] Client disconnected from session "${sessionId}" (${remaining} total)`);
  });
});

// Broadcast to a specific session's connected clients
export function broadcast(sessionId, message) {
  const clients = sessionClients.get(sessionId);
  if (!clients) return;
  const payload = JSON.stringify(message);
  for (const client of clients) {
    if (client.readyState === 1) {
      client.send(payload);
    }
  }
}

// Mount routes
app.use("/infer", inferRoute);
app.use("/state", stateRoute);
app.use("/canvas", canvasRoute);
app.use("/analyze", analyzeRoute);

// Session discovery endpoint
app.get("/sessions", async (req, res) => {
  const sessions = await listSessions();
  res.json(sessions);
});

// Health check
app.get("/health", (req, res) => res.json({ ok: true }));

const PORT = 3001;

// Batch analyze items missing intelligence (fire-and-forget on startup)
async function batchAnalyzeStartup() {
  try {
    const sessions = await listSessions();
    if (sessions.length === 0) return;

    for (const session of sessions) {
      const unanalyzed = await getItemsWithoutIntelligence(session.sessionId);
      if (unanalyzed.length === 0) continue;

      console.log(`[analyze] Batch: analyzing ${unanalyzed.length} items for session "${session.sessionId}"`);

      for (const item of unanalyzed) {
        try {
          const response = await fetch(`http://localhost:${PORT}/analyze/item`, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "x-session-user": session.sessionId,
            },
            body: JSON.stringify({
              item_id: item.id,
              type: item.type,
              content: item.content,
              user_goal: "general research",
            }),
          });
          if (response.ok) {
            console.log(`[analyze] Batch: done ${item.id}`);
          }
        } catch (err) {
          console.error(`[analyze] Batch error for ${item.id}:`, err.message);
        }
      }
    }
  } catch (err) {
    console.error("[analyze] Batch startup error:", err.message);
  }
}

// Initialize Redis then start server
initRedis().then(() => {
  server.listen(PORT, () => {
    console.log(`[server] Portal Canvas backend running on http://localhost:${PORT}`);
    console.log(`[ws] WebSocket server ready`);
    // Batch analyze after server is listening
    batchAnalyzeStartup();
  });
});

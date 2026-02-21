import Redis from "ioredis";

const REDIS_URL = process.env.REDIS_URL || "redis://localhost:6379/1";

let redis = null;
let connected = false;

// Per-session in-memory fallback if Redis unavailable
const memStates = new Map();

// Per-session async mutex to prevent concurrent read-modify-write races
const lockQueues = new Map();

function sessionKey(sessionId) {
  return `portal:session:${sessionId}`;
}

function withLock(sessionId, fn) {
  const prev = lockQueues.get(sessionId) || Promise.resolve();
  let resolve;
  lockQueues.set(sessionId, new Promise((r) => { resolve = r; }));
  return prev.then(fn).finally(resolve);
}

function defaultState(sessionId) {
  return {
    session_id: sessionId,
    user_profile: {
      inferred_travel_style: "unknown",
      budget_sensitivity: "medium",
      decisions_made: [],
      preferred_airlines: [],
      dietary_notes: "",
    },
    canvas_items: [],
    connections: [],
    recent_inputs: [],
    overview: {
      themes: [],
      insights: [],
      suggestions: [],
    },
    last_active: new Date().toISOString(),
  };
}

// Initialize Redis connection (session-agnostic — sessions are lazy-created)
export async function initRedis() {
  if (!REDIS_URL) {
    console.log("[state] No REDIS_URL — using in-memory state");
    return;
  }

  try {
    redis = new Redis(REDIS_URL, {
      maxRetriesPerRequest: 3,
      retryStrategy(times) {
        if (times > 3) return null;
        return Math.min(times * 200, 2000);
      },
    });

    redis.on("connect", () => {
      connected = true;
      console.log("[state] Redis connected");
    });

    redis.on("error", (err) => {
      console.error("[state] Redis error:", err.message);
      if (!connected) {
        console.log("[state] Falling back to in-memory state");
      }
    });

    // Wait for connection
    await new Promise((resolve) => {
      redis.once("ready", resolve);
      setTimeout(() => {
        if (!connected) {
          console.log("[state] Redis timeout — falling back to in-memory");
          resolve();
        }
      }, 5000);
    });

    if (connected) {
      console.log("[state] Redis ready — sessions will be created on first access");
    }
  } catch (err) {
    console.error("[state] Redis init error:", err.message);
  }
}

// Core read/write (session-scoped)
async function readState(sessionId) {
  // In-memory path
  if (!connected) {
    if (!memStates.has(sessionId)) {
      memStates.set(sessionId, defaultState(sessionId));
    }
    return { ...memStates.get(sessionId) };
  }

  // Redis path
  try {
    const raw = await redis.get(sessionKey(sessionId));
    if (raw) return JSON.parse(raw);
    // Lazy-create session
    const state = defaultState(sessionId);
    await redis.set(sessionKey(sessionId), JSON.stringify(state));
    return state;
  } catch {
    // Fallback to in-memory on read error
    if (!memStates.has(sessionId)) {
      memStates.set(sessionId, defaultState(sessionId));
    }
    return { ...memStates.get(sessionId) };
  }
}

async function writeState(sessionId, state) {
  state.last_active = new Date().toISOString();
  if (!connected) {
    memStates.set(sessionId, state);
    return;
  }
  try {
    await redis.set(sessionKey(sessionId), JSON.stringify(state));
  } catch (err) {
    console.error("[state] Write error:", err.message);
    memStates.set(sessionId, state);
  }
}

// Public API — all functions take sessionId as first parameter

export async function getState(sessionId) {
  return readState(sessionId);
}

export function updateState(sessionId, patch) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const updated = { ...state, ...patch };
    await writeState(sessionId, updated);
    return updated;
  });
}

export function addRecentInput(sessionId, input) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    state.recent_inputs = [input, ...state.recent_inputs].slice(0, 5);
    await writeState(sessionId, state);
  });
}

// Canvas items
export function upsertCanvasItem(sessionId, item) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const idx = state.canvas_items.findIndex((i) => i.id === item.id);
    if (idx !== -1) {
      state.canvas_items[idx] = { ...state.canvas_items[idx], ...item };
    } else {
      state.canvas_items.push({
        ...item,
        tags: item.tags || [],
        agent_note: item.agent_note || null,
        item_intelligence: item.item_intelligence || null,
        group: item.group || null,
        created_at: item.created_at || new Date().toISOString(),
      });
    }
    await writeState(sessionId, state);
  });
}

export function removeCanvasItem(sessionId, id) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    state.canvas_items = state.canvas_items.filter((i) => i.id !== id);
    await writeState(sessionId, state);
  });
}

export async function getCanvasItems(sessionId) {
  const state = await readState(sessionId);
  return state.canvas_items;
}

export function tagCanvasItem(sessionId, id, tags) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const item = state.canvas_items.find((i) => i.id === id);
    if (item) {
      item.tags = [...new Set([...(item.tags || []), ...tags])];
      await writeState(sessionId, state);
    }
    return item;
  });
}

export function annotateCanvasItem(sessionId, id, note) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const item = state.canvas_items.find((i) => i.id === id);
    if (item) {
      item.agent_note = note;
      await writeState(sessionId, state);
    }
    return item;
  });
}

export function groupCanvasItems(sessionId, ids, label) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const groupId = `group-${Date.now()}`;
    for (const id of ids) {
      const item = state.canvas_items.find((i) => i.id === id);
      if (item) item.group = { id: groupId, label };
    }
    await writeState(sessionId, state);
    return groupId;
  });
}

export function updateUserProfile(sessionId, key, value) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    state.user_profile[key] = value;
    await writeState(sessionId, state);
  });
}

// Overview state for central AI node
export function updateOverview(sessionId, overview) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    state.overview = {
      themes: overview.themes || state.overview?.themes || [],
      insights: overview.insights || state.overview?.insights || [],
      suggestions: overview.suggestions || state.overview?.suggestions || [],
    };
    await writeState(sessionId, state);
  });
}

// Item intelligence — per-item AI analysis from Haiku
export function setItemIntelligence(sessionId, itemId, intelligence) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    const item = state.canvas_items.find((i) => i.id === itemId);
    if (item) {
      item.item_intelligence = intelligence;
      await writeState(sessionId, state);
    }
    return item;
  });
}

export async function getItemsWithoutIntelligence(sessionId) {
  const state = await readState(sessionId);
  return state.canvas_items.filter((i) => !i.item_intelligence);
}

// Connections
export function addConnection(sessionId, connection) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    if (!state.connections) state.connections = [];
    // Prevent duplicates
    const exists = state.connections.some(
      (c) =>
        (c.from_item_id === connection.from_item_id && c.to_item_id === connection.to_item_id) ||
        (c.from_item_id === connection.to_item_id && c.to_item_id === connection.from_item_id)
    );
    if (!exists) {
      state.connections.push({
        id: `conn-${Date.now()}-${Math.floor(Math.random() * 9000 + 1000)}`,
        from_item_id: connection.from_item_id,
        to_item_id: connection.to_item_id,
        label: connection.label,
        strength: connection.strength || "subtle",
      });
      await writeState(sessionId, state);
    }
  });
}

export function removeConnectionsForItem(sessionId, itemId) {
  return withLock(sessionId, async () => {
    const state = await readState(sessionId);
    if (!state.connections) return;
    state.connections = state.connections.filter(
      (c) => c.from_item_id !== itemId && c.to_item_id !== itemId
    );
    await writeState(sessionId, state);
  });
}

// List all sessions (scan Redis keys or in-memory map)
export async function listSessions() {
  if (!connected) {
    const sessions = [];
    for (const [sessionId, state] of memStates) {
      sessions.push({
        sessionId,
        lastActive: state.last_active,
        itemCount: state.canvas_items.length,
      });
    }
    return sessions;
  }

  try {
    const keys = [];
    let cursor = "0";
    do {
      const [nextCursor, batch] = await redis.scan(cursor, "MATCH", "portal:session:*", "COUNT", 100);
      cursor = nextCursor;
      keys.push(...batch);
    } while (cursor !== "0");

    const sessions = [];
    for (const key of keys) {
      const raw = await redis.get(key);
      if (raw) {
        const state = JSON.parse(raw);
        const sessionId = key.replace("portal:session:", "");
        sessions.push({
          sessionId,
          lastActive: state.last_active,
          itemCount: state.canvas_items?.length || 0,
        });
      }
    }
    return sessions;
  } catch (err) {
    console.error("[state] listSessions error:", err.message);
    return [];
  }
}

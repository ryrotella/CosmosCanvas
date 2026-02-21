# Backend — Portal Canvas

## Quick Start

```bash
cd backend
npm install
node index.js
```

Server runs on `http://localhost:3001`. Requires `REDIS_URL` in `.env` (falls back to in-memory if unavailable).

## Multi-User Sessions

Every request is scoped to a session. The session ID is resolved in this order:

1. `x-session-user` HTTP header
2. `?user=` query parameter
3. Defaults to `"demo-001"`

**Frontend:** Open `http://localhost:5174?user=<yourname>` to get your own isolated canvas.

**WebSocket:** Connects with `?user=<name>` automatically. Broadcasts are scoped — you only receive events from your own session.

### Session discovery

```
GET /sessions
```

Returns all active sessions:

```json
[
  { "sessionId": "ryan", "lastActive": "2026-02-21T18:29:22Z", "itemCount": 5 },
  { "sessionId": "alice", "lastActive": "2026-02-21T18:30:00Z", "itemCount": 3 }
]
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/health` | Health check |
| `GET` | `/sessions` | List all active sessions |
| `GET` | `/state` | Get full session state |
| `PATCH` | `/state` | Patch session state (allowed keys: `user_profile`, `canvas_items`, `recent_inputs`, `overview`) |
| `GET` | `/canvas/items` | Get all canvas items |
| `POST` | `/canvas/items` | Create/update a canvas item (requires `id` + `type`) |
| `POST` | `/canvas/items/batch` | Create/update multiple items |
| `DELETE` | `/canvas/items/:id` | Delete a canvas item |
| `POST` | `/infer` | Send input to Claude for AI processing |

All endpoints respect the session ID from headers/query params.

## State Layer (`state.js`)

All state functions take `sessionId` as their first parameter:

```js
getState(sessionId)
updateState(sessionId, patch)
addRecentInput(sessionId, input)
upsertCanvasItem(sessionId, item)
removeCanvasItem(sessionId, id)
getCanvasItems(sessionId)
tagCanvasItem(sessionId, id, tags)
annotateCanvasItem(sessionId, id, note)
groupCanvasItems(sessionId, ids, label)
updateUserProfile(sessionId, key, value)
updateOverview(sessionId, overview)
listSessions()
```

Sessions are lazy-created on first access. Redis keys follow the pattern `portal:session:<sessionId>`.

In-memory fallback activates automatically if Redis is unavailable — each session gets its own isolated state in a `Map`.

## WebSocket

Connects at `ws://localhost:3001?user=<sessionId>`.

On connect, the server sends the full session state:

```json
{ "type": "state", "data": { ... } }
```

Subsequent messages are broadcast only to clients in the same session. Message types: `ambient:label`, `canvas:tag`, `canvas:annotate`, `canvas:group`, `canvas:connect`, `canvas:rearrange`, `canvas:overview`, `canvas:card_response`.

## AI Tools (via `/infer`)

Claude has 8 tools available: `tag_canvas_item`, `group_canvas_items`, `annotate_canvas_item`, `connect_canvas_items`, `rearrange_canvas`, `generate_overview`, `answer_card_prompt`, `update_user_profile`.

All tool results are broadcast to the session's WebSocket clients in real time.

## Tests

```bash
npx vitest        # watch mode
npx vitest run    # single run
```

73 tests covering state functions, route handlers, tool processing, and session isolation. Tests use in-memory state (no Redis needed).

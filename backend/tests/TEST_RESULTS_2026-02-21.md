# Backend Test Results — 2026-02-21 12:41:52

**Status:** ALL PASSING
**Framework:** Vitest v4.0.18
**Duration:** 271ms
**Total:** 66 tests across 4 files

---

## Summary

| File | Tests | Time | Status |
|---|---|---|---|
| `state.2026-02-21.test.js` | 27 | 36ms | PASS |
| `canvas.routes.2026-02-21.test.js` | 12 | 42ms | PASS |
| `state.routes.2026-02-21.test.js` | 8 | 32ms | PASS |
| `infer.routes.2026-02-21.test.js` | 19 | 65ms | PASS |

---

## state.2026-02-21.test.js — 27 tests

Unit tests for all state management functions (in-memory mode, no Redis).

### getState (3)
- [x] returns default state after init
- [x] returns a shallow copy — top-level fields are independent
- [x] shallow copy shares nested arrays (known behavior)

### updateState (2)
- [x] shallow-merges a patch into state
- [x] updates last_active on every write

### addRecentInput (2)
- [x] prepends input and keeps most recent first
- [x] truncates to last 5 inputs

### upsertCanvasItem (3)
- [x] inserts a new item with defaults
- [x] updates existing item by merging fields
- [x] preserves created_at on update

### removeCanvasItem (2)
- [x] removes an item by id
- [x] no-ops when id doesn't exist

### getCanvasItems (1)
- [x] returns empty array for fresh state

### tagCanvasItem (3)
- [x] adds tags to an item
- [x] deduplicates tags
- [x] returns undefined for nonexistent item

### annotateCanvasItem (3)
- [x] sets agent_note on item
- [x] overwrites previous annotation
- [x] returns undefined for nonexistent item

### groupCanvasItems (2)
- [x] assigns same group to multiple items
- [x] skips nonexistent items without erroring

### updateUserProfile (2)
- [x] sets a profile key
- [x] adds new keys to profile

### updateOverview (2)
- [x] sets themes, insights, suggestions
- [x] preserves fields not included in partial update

### withLock / concurrency (2)
- [x] serializes concurrent upserts correctly (10 parallel)
- [x] serializes concurrent addRecentInput correctly (8 parallel)

---

## canvas.routes.2026-02-21.test.js — 12 tests

Integration tests for canvas CRUD endpoints via supertest.

### POST /canvas/items (5)
- [x] creates a new canvas item
- [x] returns 400 when id is missing
- [x] returns 400 when type is missing
- [x] upserts existing item
- [x] accepts items with position data

### GET /canvas/items (2)
- [x] returns empty array initially
- [x] returns all items after creation

### POST /canvas/items/batch (3)
- [x] creates multiple items
- [x] returns 400 when items is not an array
- [x] skips items missing id or type

### DELETE /canvas/items/:id (2)
- [x] removes an existing item
- [x] succeeds even when item doesn't exist (idempotent)

---

## state.routes.2026-02-21.test.js — 8 tests

Integration tests for state GET/PATCH endpoints.

### GET /state (2)
- [x] returns full default state
- [x] reflects changes after PATCH

### PATCH /state (6)
- [x] merges allowed keys into state
- [x] ignores disallowed keys (session_id, last_active)
- [x] returns 400 when body is an array
- [x] returns 400 when no valid keys provided
- [x] returns 400 for empty object
- [x] can patch canvas_items directly

---

## infer.routes.2026-02-21.test.js — 19 tests

Integration tests for `/infer` with mocked Anthropic SDK. Validates tool call processing, broadcast dispatch, and ambient label handling.

### Basics (4)
- [x] returns 400 when input is missing
- [x] returns 400 when body is empty
- [x] returns ambient_label and tool_calls on success
- [x] handles Claude API errors gracefully (500)

### Ambient label (3)
- [x] broadcasts ambient label when text is returned
- [x] concatenates multiple text blocks
- [x] does not broadcast empty ambient label

### Tool: tag_canvas_item (1)
- [x] tags an item and broadcasts `canvas:tag`

### Tool: annotate_canvas_item (1)
- [x] annotates an item and broadcasts `canvas:annotate`

### Tool: group_canvas_items (1)
- [x] groups items and broadcasts with generated group_id

### Tool: connect_canvas_items (2)
- [x] broadcasts connection with default subtle strength
- [x] uses provided strength value

### Tool: rearrange_canvas (1)
- [x] broadcasts rearrange moves

### Tool: generate_overview (1)
- [x] updates overview state and broadcasts `canvas:overview`

### Tool: answer_card_prompt (1)
- [x] annotates item and broadcasts `canvas:card_response`

### Tool: update_user_profile (1)
- [x] updates profile without broadcasting

### Multiple tools (1)
- [x] processes multiple tool calls sequentially

### Context forwarding (2)
- [x] adds input to recent_inputs
- [x] passes extra context to Claude

---

## Known Issue Found

**Shallow copy in `readState()`**: Uses `{ ...memState }` which only shallow-copies top-level keys. Nested arrays (e.g., `canvas_items`) share references with the stored state. Not a bug in practice since all mutations go through `withLock`, but could cause issues if state is read and mutated outside the lock path.

---

## Run Command

```bash
cd backend && npm test
```

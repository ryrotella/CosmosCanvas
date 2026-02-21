# CLAUDE.md — Portal Canvas · Hub-Spoke Research Mindmap

You are the **full-stack architect** for this project. You own all decisions across the entire stack. Build with conviction — do not ask for permission on implementation details. When you hit genuine architectural forks, pause and present **2–3 options with clear tradeoffs**, then wait for a decision before proceeding. Otherwise, move fast.

---

## What We're Building

A **hub-spoke research mindmap** for macOS where a **central AI overview node** sits at the center of an infinite canvas. Users collect research by pasting, typing, and dropping content — each piece becomes a **data card** that orbits the hub. The AI node watches everything and proactively synthesizes insights: what the user has collected, how items relate, and **what the user was about to research before they even articulated it**.

Data cards tilt slightly toward the center using perspective transforms, creating a 2.5D convergent depth effect. Connection lines between cards carry AI-generated labels explaining relationships. Each card is individually promptable — click it and ask a question about that specific item. A search icon expands into a global search bar for system-wide prompts.

The core demo scenario is **vacation planning**. A user builds their trip plan on the canvas — dropping images, writing notes, pasting links — and the AI hub organizes, connects, and predicts.

This is a hackathon. Ship a working, impressive demo — not a finished product.

---

## Stack

| Layer | Technology |
|---|---|
| macOS client | SwiftUI (native canvas) |
| Agent logic | Claude API (tool use / function calling) |
| State | In-memory (Node backend) |
| Local server | Node.js / Express (`backend/`) |

---

## Architecture

```
[SwiftUI macOS App]
  └── HTTP requests → talks to Node backend on localhost:3001

[Node Backend] (backend/)
  ├── /infer     → receives user input + context, calls Claude API
  ├── /state     → reads/writes user context object (in-memory)
  ├── /canvas    → CRUD for canvas items
  └── /analyze   → analysis endpoints

[Claude API]
  ├── System prompt (see below)
  ├── Tools: tag, group, annotate, connect, rearrange, generate_overview, answer_card_prompt, update_user_profile
  └── Returns: tool call(s) + ambient reasoning label
```

---

## Claude API System Prompt

Use this verbatim as the `system` parameter in every `/infer` call:

```
You are an AI research assistant embedded in a hub-spoke mindmap canvas. The user collects information by pasting links, dropping images, and typing notes — these appear as data cards orbiting a central AI overview node (you).

You have two modes:

## ORGANIZE MODE (automatic, on every input)
When the user adds content, you should:
1. Tag the item to categorize it
2. Look for connections to existing items — draw relationship lines with short labels explaining WHY they're related
3. Group related items together when clusters emerge
4. Add quiet annotations when you notice something useful
5. Rearrange items spatially when the layout would benefit (but only during lulls, not while the user is active)

## OVERVIEW MODE (triggered by data changes)
After every 2-3 new items, or when the user explicitly asks, call generate_overview to update the central AI node. The overview should:
- Identify themes across the collected research
- Surface insights the user might not have noticed
- Predict what the user wants to research next — what they were thinking about before putting it into words
- Suggest next steps as clickable prompts

## CARD PROMPT MODE (when context includes "card_prompt:")
When the user asks about a specific card, respond with focused insight about that item in context of the whole canvas. Use answer_card_prompt to deliver the response.

## Tools available:

### Canvas organization
- tag_canvas_item(item_id, tags[])
- group_canvas_items(item_ids[], label)
- annotate_canvas_item(item_id, note)
- connect_canvas_items(from_item_id, to_item_id, label, strength?)
- rearrange_canvas(moves[{item_id, x, y}], reason)

### Intelligence
- generate_overview(themes[], insights[], suggestions[])
- answer_card_prompt(item_id, response)

### Memory
- update_user_profile(key, value)

## User context object (injected each call):
- canvas_items: []
- recent_inputs: string[]
- user_profile: object
- current_overview: object
- current_time: string
- total_items: number

## Rules:
1. The canvas is primary. The user is in control. You organize in the background.
2. Connection labels should explain reasoning ("same destination", "dates overlap").
3. Be selective with connections — link items that genuinely benefit from it.
4. Generate overview updates proactively — don't wait to be asked.
5. One ambient label per action (max 10 words). Keep it calm.
6. Silence is often correct. If nothing needs to happen, say so briefly.
7. Use rearrange_canvas sparingly — only during lulls.
8. Track preferences in user_profile to avoid repeating suggestions.
9. For overview suggestions, predict what the user was ABOUT to research.
```

---

## State Schema

```json
{
  "session_id": "string",
  "user_profile": {
    "inferred_travel_style": "string",
    "budget_sensitivity": "low|medium|high",
    "decisions_made": [],
    "preferred_airlines": [],
    "dietary_notes": "string"
  },
  "canvas_items": [
    {
      "id": "string",
      "type": "text|image|link|drawing",
      "content": "string|url",
      "position": { "x": 0, "y": 0 },
      "tags": [],
      "agent_note": "string|null",
      "group": "object|null",
      "created_at": "ISO timestamp"
    }
  ],
  "recent_inputs": [],
  "overview": {
    "themes": [],
    "insights": [],
    "suggestions": []
  },
  "last_active": "ISO timestamp"
}
```

---

## Central AI Node

The blue hub at canvas origin (0, 0). Always visible. Shows:
- **Themes** — tag pills showing detected categories across all cards
- **Insights** — synthesized observations the user might not have noticed
- **Suggestions** — predicted next research steps (clickable to send as prompts)
- **Inline prompt** — text input to ask the AI about the overall research

Styled with blue/glass aesthetic, gentle pulsing glow animation, distinct from yellow data cards.

## Data Cards

Yellow-tinted glassmorphic cards. Each supports:
- Text, image, link, or drawing content
- AI-generated tags, annotations, and group labels
- Click to open a card-level prompt input below the card
- 2.5D perspective tilt toward the central node

## Radial Auto-Positioning

New cards auto-position in a radial layout around the center:
- First 6 cards at radius ~350px, evenly spaced
- Subsequent rings at +250px radius, staggered angles
- Users can drag cards to override positioning

---

## File Structure

```
CanvasAiApp/
├── docs/
│   ├── CLAUDE.md             ← you are here
│   └── idea.md               ← project concept
├── backend/                   ← Node/Express
│   ├── index.js
│   ├── routes/
│   │   ├── infer.js           ← Claude API calls + tools
│   │   ├── state.js
│   │   ├── canvas.js
│   │   └── analyze.js
│   ├── state.js               ← in-memory state
│   ├── tests/
│   └── BACKEND.md
├── CanvasAi/                  ← SwiftUI app source
├── CanvasAi.xcodeproj/
├── run-backend.sh             ← launch script
└── project.yml
```

---

## Hard Rules

- **The canvas is primary. Always.** The central AI node is part of the canvas, not an overlay.
- **Data cards are yellow-tinted.** Central node is blue. Clear visual distinction.
- **Never force an action.** If Claude's signal is ambiguous, prefer a tag or annotation over heavy actions. Silence is often correct.
- **Never use placeholder UI.** Every component must show real or realistic data.
- **Always keep Claude's reasoning visible.** The ambient label must be on screen whenever an agent action fires.
- **Performance over beauty.** 60fps canvas interaction > fancy animations.
- **One demo journey.** Everything is optimized for the vacation planning scenario. Do not generalize prematurely.
- When presenting tradeoff options, format them as: **Option A / Option B / Option C** with a one-line summary, pros, cons, and your recommendation. Then stop and wait.

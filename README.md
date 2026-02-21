# Portal Canvas

> An AI-powered infinite canvas for research and planning, built at the **Claude Hackathon in NYC** with **AI Tinkerers** at **Betaworks**.

Portal Canvas is a hub-spoke research mindmap for macOS that combines Claude's intelligence with an infinite canvas interface. Drop in images, links, text, and notes — the AI watches your canvas and proactively finds connections, generates insights, and predicts what you'll research next.

## How It Works

1. Add research items to the canvas (paste links, drop images, type notes)
2. Items appear as yellow data cards orbiting a central blue AI hub
3. Claude analyzes your canvas in real-time:
   - Draws labeled relationship lines between connected items
   - Tags and groups related research
   - Synthesizes insights in the central hub
   - Predicts what you'll want to explore next
4. Ask the AI about specific cards or search across everything

## Tech Stack

| Layer | Technology |
|-------|-----------|
| macOS Client | SwiftUI (macOS 14.0+) |
| Backend | Node.js + Express.js |
| AI | Claude API (Anthropic SDK) with tool use |
| Realtime | WebSocket |
| State | Redis (optional) or in-memory |
| Build | XcodeGen |
| Tests | Vitest |

## Prerequisites

- **macOS 14.0+**
- **Xcode 16.0+**
- **Node.js 18+**
- **An Anthropic API key** — get one at [console.anthropic.com](https://console.anthropic.com)

## Setup & Run

### 1. Backend

```bash
cd backend
npm install
```

Create a `.env` file (or copy from the example):

```bash
cp .env.example .env
```

Add your Anthropic API key to `.env`:

```
ANTHROPIC_API_KEY=sk-ant-api03-your-key-here
```

Start the server:

```bash
npm run dev
```

The backend runs at `http://localhost:3001`.

### 2. iOS/macOS App

Open `CanvasAi.xcodeproj` in Xcode, select the macOS target, and run (Cmd+R).

> If you use [XcodeGen](https://github.com/yonaskolb/XcodeGen), you can regenerate the project from `project.yml`:
> ```bash
> xcodegen generate
> ```

### 3. Quick Start (both at once)

```bash
./run-backend.sh    # starts the backend
# then open Xcode and run the app
```

## Environment Variables

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `ANTHROPIC_API_KEY` | Yes | — | Your Anthropic API key |
| `REDIS_URL` | No | in-memory | Redis connection URL for persistent state |
| `PORT` | No | 3001 | Backend server port |

## Running Tests

```bash
cd backend
npm test          # watch mode
npm test run      # single run
```

## Architecture

```
┌──────────────────────────────────────────┐
│  macOS SwiftUI App                       │
│  Infinite canvas + data cards + AI hub   │
└──────────────┬───────────────────────────┘
               │ HTTP + WebSocket
               ▼
┌──────────────────────────────────────────┐
│  Node.js Backend (Express)               │
│  Session management, state, routes       │
└──────────────┬───────────────────────────┘
               │ API calls
               ▼
┌──────────────────────────────────────────┐
│  Claude API                              │
│  Tool use for canvas intelligence        │
└──────────────────────────────────────────┘
```

## Built At

**Claude Hackathon NYC** — hosted by [AI Tinkerers](https://www.aitinkerers.org/) at [Betaworks](https://www.betaworks.com/)

Built with Claude as the AI backbone and development partner.

## License

MIT

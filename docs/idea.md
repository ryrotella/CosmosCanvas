# Project Idea: Hub-Spoke Research Mindmap

## The Core Insight

When people research something complex — planning a vacation, designing a product, exploring a decision — they scatter information across dozens of tabs, apps, and notes. The cognitive load isn't the research itself; it's the organization and synthesis. What if an AI could do that part?

## What We're Building

A **hub-spoke mindmap canvas** where:

- A **central AI node** sits at the center of an infinite canvas
- Users collect information by pasting links, dropping images, and typing notes — each piece becomes a **data card** orbiting the hub
- The AI watches everything and proactively:
  - **Organizes** — tags, groups, and connects related cards with labeled relationship lines
  - **Synthesizes** — generates an overview of themes and insights in the central hub
  - **Predicts** — surfaces what the user was about to research before they articulate it

The AI doesn't just respond to queries. It anticipates. "Things to do near the Airbnbs you selected." "Which accommodation is closer to popular areas." "Best flights for your dates." It reads the canvas and thinks ahead.

## Key Interactions

- **Paste/drop/type** → data card appears, auto-positioned radially around the center
- **AI organizes** → connection lines animate between related cards with labels explaining why
- **Central hub updates** → themes, insights, and predicted next research steps
- **Click any card** → inline prompt to ask deeper questions about that specific item
- **Search bar** → global prompt to ask the AI anything about the collected research
- **2.5D depth** → cards tilt slightly toward the center using CSS perspective, creating a physical desk feel

## Demo Scenario: Vacation Planning

1. User pastes an Airbnb link → card appears
2. Drops a photo of a temple → another card
3. Types "7 day Japan trip" → text card
4. Pastes a flight URL → link card
5. AI connects them: "same destination", "dates overlap", "accommodation options"
6. Central hub shows: "Compare transit access between your Airbnbs", "Find restaurants near Shibuya", "Check weather for your dates"
7. User clicks the Airbnb card, asks "how far from Shibuya?" → AI annotates with the answer

## Why This Is Novel

Traditional AI interfaces are reactive (chatbots) or prescriptive (wizards). This is **ambient and anticipatory** — the AI exists spatially alongside the user's work, organizing and predicting without being asked. The canvas IS the interface. The AI IS the canvas.

## Tech Stack

| Layer | Technology |
|---|---|
| macOS shell | Swift (AppKit / WKWebView) |
| Canvas UI | React (infinite pan/zoom, CSS transforms) |
| Agent logic | Claude API (tool use / function calling) |
| State | Redis (local) or in-memory |
| Local server | Node.js / Express |

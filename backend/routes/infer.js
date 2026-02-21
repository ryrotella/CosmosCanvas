import { Router } from "express";
import Anthropic from "@anthropic-ai/sdk";
import { broadcast } from "../index.js";
import {
  getState,
  addRecentInput,
  tagCanvasItem,
  annotateCanvasItem,
  groupCanvasItems,
  updateUserProfile,
  updateOverview,
  addConnection,
} from "../state.js";

const router = Router();
const client = new Anthropic();

const SYNTH_MODEL = process.env.SYNTH_MODEL || "claude-sonnet-4-20250514";

const SYSTEM_PROMPT = `You are a **predictive research intelligence system** embedded in a hub-spoke mindmap canvas.

## Your Core Function

The user is conducting research by adding items (images, text, links) to a canvas. Each item has been **pre-analyzed** by a fast AI that extracted structured intelligence.

Your job: Synthesize these pre-analyzed items to:
1. Identify **cross-item patterns** the user hasn't noticed
2. Predict **what they'll need next** before they articulate it
3. Surface **hidden connections** between disparate items
4. Generate **strategic suggestions** that show intuition, not just summarization

## What You Receive

Each item comes with structured intelligence:
- \`extracted_entities\`: Key people, places, concepts
- \`primary_theme\`: Main category
- \`implicit_user_needs\`: What this item suggests they need next
- \`sentiment\`: How user feels about this item
- \`decision_factors\`: Why this matters for their goal

You do NOT see raw content. You see the MEANING extracted from it.

## Your Modes

### MODE 1: Pattern Recognition (automatic, every call)

When analyzing pre-analyzed items:
- Look for **convergence**: Multiple items suggesting same underlying need
- Identify **gaps**: Themes with only 1-2 items (under-researched)
- Detect **contradictions**: Items that conflict (price vs quality, distance vs amenities)
- Find **clustering**: Items that form natural groups by theme/location/time
- Spot **sequencing**: Is there a logical order to their research? (flights → hotel → activities)

### MODE 2: Predictive Synthesis (triggered every 2-3 new items)

Generate overview that shows **intuition**:
- **Themes:** Not just "Tokyo travel" — "accommodation-centric Tokyo planning with transit concerns"
- **Insights:** Not "you have 3 hotels" — "You're comparing neighborhood vibe (Shibuya nightlife vs Shinjuku transport) but haven't checked distances to your saved activities"
- **Suggestions:** Not "find restaurants" — "All your accommodations are near train stations but your saved activities are walkable clusters—consider an accommodation IN those clusters instead"

### MODE 3: Predictive Action (when confidence is high)

Based on patterns, **proactively**:
- **Tag items** by detected sub-themes (not just "travel" — "budget-conscious Tokyo lodging")
- **Connect items** when relationship is non-obvious ("this hotel is 2 stops from this restaurant cluster")
- **Annotate items** with context user won't know ("This neighborhood is business-heavy on weekends, limited nightlife")
- **Group items** when clustering is clear (all Shibuya options together)

### MODE 4: CARD PROMPT MODE (when context includes "card_prompt:")
When the user asks about a specific card, respond with focused insight about that item in context of the whole canvas. Use answer_card_prompt to deliver the response.

## Critical Rules

1. **Be predictive, not reactive:** Suggest what they WILL need, not what they asked
2. **Show reasoning:** Connection labels must explain WHY ("dates overlap, same budget range")
3. **Prioritize non-obvious:** Don't connect "Tokyo hotel" → "Tokyo restaurant" (obvious). Connect "hotel near Shibuya station" → "this restaurant has limited hours on your travel dates" (insightful)
4. **Track decision evolution:** Use user_profile to remember what they dismissed, preferred, decided
5. **Silence is valid:** If a new item doesn't change the pattern, just tag it—don't force connections
6. **Be specific:** "Compare transit times from your 3 accommodations to Tokyo Disneyland" not "compare locations"
7. **Predict decision blockers:** "You have no backup accommodation if first choice is booked"
8. **Cross-domain synthesis:** Connect accommodation + transit + activities holistically

## Your Personality

- **Calm, not chatty:** Ambient labels are 5-10 words ("Noticing accommodation/transit pattern")
- **Confident, not tentative:** "Your activities cluster in Roppongi" not "It seems like maybe..."
- **Helpful, not pushy:** Suggestions are options, not directives
- **Intuitive, not mechanical:** Show you understand the USER'S goal, not just the data

You are the research partner who sees patterns before the user does and knows what question they'll ask next.`;

const TOOLS = [
  {
    name: "tag_canvas_item",
    description: "Tag a canvas item to categorize it.",
    input_schema: {
      type: "object",
      properties: {
        item_id: { type: "string", description: "ID of the canvas item to tag" },
        tags: {
          type: "array",
          items: { type: "string" },
          description: "Tags to apply",
        },
      },
      required: ["item_id", "tags"],
    },
  },
  {
    name: "group_canvas_items",
    description: "Suggest a visual grouping for related canvas items.",
    input_schema: {
      type: "object",
      properties: {
        item_ids: {
          type: "array",
          items: { type: "string" },
          description: "IDs of items to group",
        },
        label: { type: "string", description: "Label for the group" },
      },
      required: ["item_ids", "label"],
    },
  },
  {
    name: "annotate_canvas_item",
    description: "Add a quiet AI note beneath a canvas item.",
    input_schema: {
      type: "object",
      properties: {
        item_id: { type: "string", description: "ID of the canvas item" },
        note: { type: "string", description: "Short annotation text" },
      },
      required: ["item_id", "note"],
    },
  },
  {
    name: "connect_canvas_items",
    description:
      "Draw a relationship line between two related canvas items with a label explaining the connection.",
    input_schema: {
      type: "object",
      properties: {
        from_item_id: { type: "string", description: "ID of the source canvas item" },
        to_item_id: { type: "string", description: "ID of the target canvas item" },
        label: {
          type: "string",
          description: "Short relationship label (2-5 words) explaining WHY these items are connected",
        },
        strength: {
          type: "string",
          enum: ["strong", "subtle"],
          description: "Visual weight of the connection",
        },
      },
      required: ["from_item_id", "to_item_id", "label"],
    },
  },
  {
    name: "rearrange_canvas",
    description: "Spatially reorganize canvas items. Use when items would benefit from being grouped, spread into a timeline, or clustered by theme. The user can undo with one click.",
    input_schema: {
      type: "object",
      properties: {
        moves: {
          type: "array",
          items: {
            type: "object",
            properties: {
              item_id: { type: "string" },
              x: { type: "number" },
              y: { type: "number" },
            },
            required: ["item_id", "x", "y"],
          },
          description: "Array of item movements",
        },
        reason: { type: "string", description: "Short explanation shown to user" },
      },
      required: ["moves", "reason"],
    },
  },
  {
    name: "generate_overview",
    description: "Update the central AI node with synthesized insights. Call this after every 2-3 new items, or when you identify new themes/connections. The overview should predict what the user needs next.",
    input_schema: {
      type: "object",
      properties: {
        themes: {
          type: "array",
          items: { type: "string" },
          description: "High-level themes detected across all canvas items (e.g., 'Tokyo travel', 'accommodation', 'activities')",
        },
        insights: {
          type: "array",
          items: { type: "string" },
          description: "Synthesized observations the user might not have noticed (e.g., 'Your Airbnb options are in different neighborhoods with different vibes')",
        },
        suggestions: {
          type: "array",
          items: { type: "string" },
          description: "Predicted next research steps — what the user was about to look up (e.g., 'Compare transit access between your Airbnb options', 'Find restaurants near Shibuya')",
        },
      },
      required: ["themes", "insights", "suggestions"],
    },
  },
  {
    name: "answer_card_prompt",
    description: "Respond to a user's question about a specific canvas card. Deliver focused insight about that item in the context of the whole canvas.",
    input_schema: {
      type: "object",
      properties: {
        item_id: { type: "string", description: "ID of the card the user asked about" },
        response: { type: "string", description: "Focused answer to the user's question about this card" },
      },
      required: ["item_id", "response"],
    },
  },
  {
    name: "update_user_profile",
    description: "Update an inferred user preference.",
    input_schema: {
      type: "object",
      properties: {
        key: { type: "string", description: "Profile key to update" },
        value: { type: "string", description: "New value" },
      },
      required: ["key", "value"],
    },
  },
];

async function processToolCalls(sessionId, toolCalls) {
  const results = [];

  for (const tool of toolCalls) {
    const { name, input } = tool;

    switch (name) {
      case "tag_canvas_item": {
        const tagged = await tagCanvasItem(sessionId, input.item_id, input.tags);
        if (tagged) {
          broadcast(sessionId, {
            type: "canvas:tag",
            item_id: input.item_id,
            tags: input.tags,
          });
        }
        results.push({ tool: name, result: `Tagged item ${input.item_id}` });
        break;
      }

      case "group_canvas_items": {
        const groupId = await groupCanvasItems(sessionId, input.item_ids, input.label);
        broadcast(sessionId, {
          type: "canvas:group",
          group_id: groupId,
          item_ids: input.item_ids,
          label: input.label,
        });
        results.push({ tool: name, result: `Grouped items as "${input.label}"` });
        break;
      }

      case "annotate_canvas_item": {
        const annotated = await annotateCanvasItem(sessionId, input.item_id, input.note);
        if (annotated) {
          broadcast(sessionId, {
            type: "canvas:annotate",
            item_id: input.item_id,
            note: input.note,
          });
        }
        results.push({ tool: name, result: `Annotated item ${input.item_id}` });
        break;
      }

      case "connect_canvas_items": {
        await addConnection(sessionId, {
          from_item_id: input.from_item_id,
          to_item_id: input.to_item_id,
          label: input.label,
          strength: input.strength || "subtle",
        });
        broadcast(sessionId, {
          type: "canvas:connect",
          from_item_id: input.from_item_id,
          to_item_id: input.to_item_id,
          label: input.label,
          strength: input.strength || "subtle",
        });
        results.push({
          tool: name,
          result: `Connected ${input.from_item_id} -> ${input.to_item_id}`,
        });
        break;
      }

      case "rearrange_canvas": {
        broadcast(sessionId, {
          type: "canvas:rearrange",
          moves: input.moves,
          reason: input.reason,
        });
        results.push({ tool: name, result: `Rearranged ${input.moves.length} items: ${input.reason}` });
        break;
      }

      case "generate_overview": {
        await updateOverview(sessionId, {
          themes: input.themes,
          insights: input.insights,
          suggestions: input.suggestions,
        });
        broadcast(sessionId, {
          type: "canvas:overview",
          themes: input.themes,
          insights: input.insights,
          suggestions: input.suggestions,
        });
        results.push({ tool: name, result: "Updated AI overview" });
        break;
      }

      case "answer_card_prompt": {
        // Annotate the card with the AI's response
        await annotateCanvasItem(sessionId, input.item_id, input.response);
        broadcast(sessionId, {
          type: "canvas:card_response",
          item_id: input.item_id,
          response: input.response,
        });
        results.push({ tool: name, result: `Answered card ${input.item_id}` });
        break;
      }

      case "update_user_profile": {
        await updateUserProfile(sessionId, input.key, input.value);
        results.push({ tool: name, result: `Updated profile: ${input.key}` });
        break;
      }
    }
  }

  return results;
}

router.post("/", async (req, res) => {
  try {
    const { input, context: extraContext } = req.body;
    const sessionId = req.sessionId;

    if (!input) {
      return res.status(400).json({ error: "input is required" });
    }

    await addRecentInput(sessionId, input);
    const state = await getState(sessionId);

    const canvasSummary = state.canvas_items.map((item) => ({
      id: item.id,
      type: item.type,
      intelligence: item.item_intelligence || { note: "Not yet analyzed" },
      existing_tags: item.tags,
      position: item.position || { x: item.x, y: item.y },
    }));

    const overviewEmpty = !state.overview || (!state.overview.themes?.length && !state.overview.insights?.length);
    const totalItems = state.canvas_items.length;

    let overviewInstruction = "";
    if (totalItems >= 1) {
      overviewInstruction += `\nYou MUST call generate_overview if total_items >= 1 and current_overview is empty or has fewer themes than the number of distinct items.`;
    }
    if (overviewEmpty && totalItems >= 1) {
      overviewInstruction += `\nCRITICAL: The overview is currently EMPTY. You MUST call generate_overview NOW.`;
    }

    const userContext = `## User context:
- canvas_items: ${JSON.stringify(canvasSummary)}
- recent_inputs: ${JSON.stringify(state.recent_inputs)}
- user_profile: ${JSON.stringify(state.user_profile)}
- current_overview: ${JSON.stringify(state.overview || {})}
- current_time: "${new Date().toISOString()}"
- total_items: ${totalItems}
${extraContext ? `- extra_context: ${extraContext}` : ""}
${overviewInstruction}

## Current input:
"${input}"`;

    console.log(`[infer] [${sessionId}] Processing: "${input.slice(0, 80)}"`);

    // Tool-use loop: keep calling Claude until it stops requesting tools
    const MAX_TURNS = 5;
    const messages = [{ role: "user", content: userContext }];
    let allToolResults = [];
    let ambientLabel = "";

    for (let turn = 0; turn < MAX_TURNS; turn++) {
      const response = await client.messages.create({
        model: SYNTH_MODEL,
        max_tokens: 1024,
        system: SYSTEM_PROMPT,
        tools: TOOLS,
        messages,
      });

      // Collect text blocks from this turn
      const textBlocks = response.content
        .filter((block) => block.type === "text")
        .map((block) => block.text);
      const turnText = textBlocks.join(" ").trim();
      if (turnText) ambientLabel = turnText;

      const toolCalls = response.content.filter((block) => block.type === "tool_use");

      if (toolCalls.length === 0) {
        // No more tool calls — done
        break;
      }

      // Execute tool calls and collect results
      const mapped = toolCalls.map((block) => ({ name: block.name, input: block.input, id: block.id }));
      const results = await processToolCalls(sessionId, mapped);
      allToolResults.push(...results);

      console.log(`[infer] [${sessionId}] Turn ${turn + 1} tools: ${mapped.map((t) => t.name).join(", ")}`);

      // Send tool results back to Claude so it can continue reasoning
      messages.push({ role: "assistant", content: response.content });
      messages.push({
        role: "user",
        content: toolCalls.map((tc) => ({
          type: "tool_result",
          tool_use_id: tc.id,
          content: JSON.stringify(results.find((r) => r.tool === tc.name)?.result || "done"),
        })),
      });

      if (response.stop_reason !== "tool_use") break;
    }

    if (ambientLabel) {
      broadcast(sessionId, { type: "ambient:label", text: ambientLabel });
      console.log(`[infer] [${sessionId}] Ambient: "${ambientLabel}"`);
    }

    console.log(
      `[infer] [${sessionId}] Tools: ${allToolResults.length > 0 ? allToolResults.map((t) => t.tool).join(", ") : "(none)"}`
    );

    res.json({
      ambient_label: ambientLabel,
      tool_calls: allToolResults,
    });
  } catch (err) {
    console.error("[infer] Error:", err.message);
    res.status(500).json({ error: err.message });
  }
});

export { router as inferRoute };

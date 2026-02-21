import { Router } from "express";
import Anthropic from "@anthropic-ai/sdk";
import { setItemIntelligence } from "../state.js";
import { broadcast } from "../index.js";

const router = Router();
const client = new Anthropic();

const FAST_MODEL = process.env.FAST_MODEL || "claude-haiku-4-5-20251001";

const ITEM_ANALYSIS_PROMPT = `You are an analytical assistant that extracts structured intelligence from research items.

Your task: Analyze THIS SINGLE ITEM and predict what the user needs based on it.

## Output Format (JSON only, no other text):

{
  "extracted_entities": ["Tokyo", "Shibuya", "apartment"],
  "primary_theme": "accommodation",
  "secondary_themes": ["location", "budget"],
  "implicit_user_needs": [
    "Compare this to other neighborhoods",
    "Understand transit from here"
  ],
  "sentiment": "positive|neutral|negative",
  "confidence_level": "high|medium|low",
  "spatial_context": "description of location/place if identifiable",
  "temporal_signals": ["any dates, seasons, timeframes mentioned"],
  "decision_factors": ["what makes this item important for decision-making"]
}

## Analysis Rules:

1. **For images with vision:** Describe what you see, extract visible text, identify location/objects, infer context
2. **For text:** Extract key concepts, detect user intent, identify questions/needs
3. **For links:** Infer topic from URL structure and title, predict why user saved this
4. **Implicit needs:** What would a researcher need NEXT after reviewing this item?
5. **Be specific:** "Compare Shibuya to Shinjuku nightlife" not "compare locations"
6. **Predict gaps:** What's missing that user hasn't thought of yet?

## Context Awareness:

- Item type: {{ITEM_TYPE}}
- User's broad goal (if known): {{USER_GOAL}}
- Current research phase: {{RESEARCH_PHASE}}

Think like a research assistant who anticipates needs before being asked.`;

// Analyze a single item with Haiku 4.5 (fast layer)
router.post("/item", async (req, res) => {
  try {
    const { item_id, type, content, user_goal } = req.body;
    const sessionId = req.sessionId;

    if (!item_id || !type || !content) {
      return res.status(400).json({ error: "item_id, type, and content are required" });
    }

    const analysisPrompt = ITEM_ANALYSIS_PROMPT
      .replace("{{ITEM_TYPE}}", type)
      .replace("{{USER_GOAL}}", user_goal || "general research")
      .replace("{{RESEARCH_PHASE}}", "active");

    let messages = [];

    if (type === "image" && content.startsWith("data:")) {
      // Image with vision API
      const mediaType = content.split(";")[0].split(":")[1];
      const base64Data = content.split(",")[1];
      messages.push({
        role: "user",
        content: [
          {
            type: "image",
            source: {
              type: "base64",
              media_type: mediaType,
              data: base64Data,
            },
          },
          { type: "text", text: analysisPrompt },
        ],
      });
    } else {
      // Text, link, or non-base64
      messages.push({
        role: "user",
        content: `${analysisPrompt}\n\n## Item Content:\n${content}`,
      });
    }

    console.log(`[analyze] [${sessionId}] Analyzing ${type} item: ${item_id}`);

    const response = await client.messages.create({
      model: FAST_MODEL,
      max_tokens: 1024,
      messages,
    });

    const responseText = response.content[0].text;

    // Parse JSON, tolerating markdown fences
    let intelligence;
    try {
      const cleaned = responseText.replace(/```json\n?/g, "").replace(/```\n?/g, "").trim();
      intelligence = JSON.parse(cleaned);
    } catch {
      console.error(`[analyze] Failed to parse intelligence JSON for ${item_id}:`, responseText.slice(0, 200));
      intelligence = {
        extracted_entities: [],
        primary_theme: "unknown",
        secondary_themes: [],
        implicit_user_needs: [],
        sentiment: "neutral",
        confidence_level: "low",
        spatial_context: "",
        temporal_signals: [],
        decision_factors: [],
        raw_response: responseText.slice(0, 500),
      };
    }

    // Store intelligence on the item
    await setItemIntelligence(sessionId, item_id, intelligence);

    // Broadcast to connected clients
    broadcast(sessionId, {
      type: "canvas:intelligence",
      item_id,
      intelligence,
    });

    console.log(`[analyze] [${sessionId}] Done: ${item_id} → theme="${intelligence.primary_theme}"`);

    res.json({ item_id, intelligence });
  } catch (err) {
    console.error("[analyze] Error:", err.message);
    res.status(500).json({ error: err.message });
  }
});

export { router as analyzeRoute };

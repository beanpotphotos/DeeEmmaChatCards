# Authoring Read-Aloud Story Cards (`DeeEmmaChatCards`)

This guide explains how human module authors and AI content-generation agents can format Fantasy Grounds Unity (FGU) Story `<frame>` read-aloud boxes so they work cleanly **with** `DeeEmmaChatCards` (as specialized collapsible Read-Aloud cards) **and without** it (as normal readable vanilla FGU chat text).

> **See also:** [README.md](README.md) (full feature & command overview) and [AGENTS.md](AGENTS.md) (dedicated AI agent & daemon integration spec).

---

## Scope & Strict Rules

1. **Senderless `<frame>` boxes only:**
   `DeeEmmaChatCards` applies Read-Aloud Story Card styling **only** to Story chat frames that have **no speaker (`<frameid>`)** (`mode="story"` or `"boxed"`, `sender=""`).
2. **`<frameid>` speaker boxes stay NPC dialogue:**
   If a Story `<frame>` has a speaker (`<frameid>Angry Goblin</frameid>`), it always renders as a standard NPC speech card — any `||` markers inside it are ignored so spoken dialogue and scene narration stay distinct.
3. **Never write raw `||` inside normal player chat** — the structured parser is scoped to senderless Story read-aloud frames (`mode="story"` / `"boxed"`).

---

## Format 1 — Single-Line Inline (`||`) *(Recommended for FGU's UI Story Editor)*

In FGU's in-app Story editor (`Ctrl+3`), a chat frame is a single paragraph (pressing `Enter` exits the frame). Use `||` as section separators so everything fits inside one `<frame>` block while reading cleanly in vanilla chat:

### 3-Part (`Title || Bullets || Full Description`)
```text
You step into a sunken amber vault humming with arcane energy. || - Well-lit (amber veins cast dim golden glow) - 60-ft ceiling supported by fractured obsidian pillars - DC 14 Perception: faint scratching behind the eastern tapestry || Cold air spills across your boots as you cross the threshold. Cracks of warm gold pulse slowly through the dark stone walls, illuminating dusty stone sarcophagi arranged in a broken circle around an overturned brazier.
```

### 2-Part (`Title || Full Description` — no bullets)
```text
Cold air spills from the cracked stone doorway ahead. || Beyond the archway, rough-hewn steps descend into pitch darkness. The faint scent of lamp oil and wet iron clings to the stairwell.
```

### Bullet Splitting Rules
- Middle section bullets can be separated by `- ` (dash + space) or `• ` (`U+2022`).
- Hyphenated words like `well-lit`, `semi-darkness`, or `half-elf` are **preserved intact** (splitting only happens at start of middle section or whitespace-preceded ` - `).
- Leading `Key: Value` prefixes inside a bullet (for example `- DC 14 Perception: faint scratching...`) automatically render with bold `Key:` labels when expanded!

### How It Looks Without `DeeEmmaChatCards`
Vanilla FGU simply prints the single readable paragraph in its normal `chatframe_story` box:
> `You step into a sunken amber vault... || - Well-lit ... || Cold air spills...`

---

## Format 2 — Multiline (`&#10;- `) *(Optional XML / `.mod` Generator Variant)*

When generating FGU module XML directly inside `<frame>` tags, `DeeEmmaChatCards` also recognizes multiline format (`Title`, `- ` bullets, blank line, prose). Note that FGU's `<formattedtext>` XML parser collapses raw unescaped newlines inside `<frame>` into spaces, so XML generators using multiline format should encode line breaks as `&#10;` (for most `.mod` pipelines, **Format 1 Inline `||` is simpler and recommended**):

```xml
<frame>You step into a sunken amber vault humming with arcane energy.
- Well-lit (amber veins cast dim golden glow)
- 60-ft ceiling supported by obsidian pillars
- DC 14 Perception: faint scratching behind the tapestry

Cold air spills across your boots as you cross the threshold. Cracks of warm gold pulse slowly through the dark stone walls, illuminating dusty sarcophagi around an overturned brazier.</frame>
```

- Line 1 (first non-bullet text line) -> **Collapsed Summary**
- Leading `- ` or `• ` lines -> **Bulleted Key Takeaways** inside drawer
- Remaining lines -> **Full Prose Description** inside drawer (blank lines preserve paragraph breaks)

---

## Unmarked Standard Read-Alouds (WotC / Third-Party Modules)

Any senderless `<frame>` without `||` or `\n- ` markup still gets the warm literary **READ ALOUD** frame and scroll icon:
- **`<= 140` characters:** Shown in full right away (no toggle needed).
- **`> 140` characters** (when `Options -> Dee Emma Chat Cards -> Collapse long read-alouds` is `On`, the default):
  - Collapsed summary shows the first sentence (or a clean word-boundary cutoff + `...` up to ~120 chars).
  - Expanding reveals **only the remaining text** with no repeated words on screen.
  - Copy Text & Drag always supply the complete original read-aloud text cleanly (with any `||` markup stripped on structured cards).

---

## Programmatic Lua API (For Companion Extensions like `Aladars AI Integration Bridge`)

Extensions can emit Dee Emma collapsible cards directly without going through Story frames:

```lua
if DeeEmmaChatCards and DeeEmmaChatCards.deliverTurnCard then
	DeeEmmaChatCards.deliverTurnCard({
		sender = "Dee Emma",       -- defaults to "Dee Emma" (auto-attaches portrait_dee_emma)
		badge = "DE",              -- optional fallback badge
		summary = "Short title shown when collapsed",
		steps = {
			"Location: The Amber Vault",
			"Well-lit by golden stone veins",
		},
		description = "Full multi-sentence narration shown when expanded.",
		links = {                  -- optional clickable record links
			{ class = "imagewindow", recordname = "image.id-00001", description = "Map: Amber Vault" },
		},
		secret = false,            -- true = GM-only
	}, vRecipients)                -- omit vRecipients for whole table
end
```

Inside FGU, run `/decc format` anytime to print a quick-reference cheat sheet in local chat.


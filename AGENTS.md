# AI Agent Integration & Content Authoring Spec (`DeeEmmaChatCards`)

> **Changing this extension?** Several agents work on it and the folder has no git history. Record every change (version, why, files and functions, build, install, backup path) in `CHANGELOG.md` in this folder, newest first.

This file is written specifically for **AI agents** (coding agents, module-generation pipelines, MCP bridges, and live AI DM daemons) creating content for **Fantasy Grounds Unity (5E)** with **Aladar's Assets: Dee Emma Chat Cards** active.

It covers **both** integration paths:
1. **Static FGU Module & Campaign Content** (Stories, Encounters, Reference Manuals, Items, NPCs, Characters)
2. **Live Programmatic Injection** (AI DM daemons, MCP bridges, and companion Lua extensions)

> **Deep Internals:** For an inverted-pyramid breakdown of how `DeeEmmaChatCards` overrides the `chat` window, handles OOB host/client races, and works around FGU Lua 5.1 / XML quirks, see [ARCHITECTURE.md](ARCHITECTURE.md).

---

## Path 1: Static FGU Content (Stories, Modules, Items, NPCs)

When writing FGU `<formattedtext>` XML (or editing records via an MCP bridge / Story editor), format **senderless `<frame>` boxes** using the **Single-Line Inline `||`** convention so `DeeEmmaChatCards` renders them as collapsible **READ ALOUD** parchment cards while vanilla FGU (without the extension) still displays clean, readable text.

### 1.1 Canonical 3-Part Inline Format *(Recommended Default)*
```xml
<frame>Summary || - Key: Value - Key: Value - Key: Value || Full Atmospheric Prose</frame>
```
- **Part 1 (Collapsed Summary):** 1–2 crisp sentences (`<= 140` chars recommended) giving immediate spatial orientation. Shown before expanding.
- **Part 2 (Bulleted Takeaways):** 2–4 pure-ASCII `- ` (`hyphen + space`) items. Leading `Key: Value` prefixes (e.g., `- Light: Dim amber glow`) automatically render with **bold** `Key:` labels when expanded. Hyphenated words (`well-lit`, `half-submerged`, `iron-bound`) are preserved intact.
- **Part 3 (Full Prose):** 2–4 sentences of sensory description shown below the bullets when expanded.

Example:
```xml
<frame>You step into a sunken amber vault humming with arcane energy. || - Light: Well-lit by pulsing golden wall veins - Architecture: 60-ft ceiling held by half-submerged obsidian pillars - Exits: Cracked arch north, narrow crawlway east || Cold, cedar-scented air spills across your boots as you cross the threshold. Veins of warm gold throb slowly through the dark stone, illuminating dusty sarcophagi around an overturned bronze brazier.</frame>
```

### 1.2 2-Part Inline Variants
- **Summary + Prose (no bullets):**
  ```xml
  <frame>Cold air spills from the cracked stone doorway ahead. || Rough-hewn limestone steps descend sharply into pitch darkness, carrying the damp scent of lamp oil and wet iron.</frame>
  ```
- **Summary + Bullets Only (no prose block):**
  ```xml
  <frame>Highpass Trail — Travel Summary || - Terrain: Steep shale switchbacks - Weather: Crisp wind, scattered sleet - Pace: 18 miles per day</frame>
  ```

### 1.3 Multiline Format (`&#10;` in XML)
`DeeEmmaChatCards` also parses newline-separated `<frame>` text (Line 1 = Summary, `- ` lines = Bullets, remaining lines = Prose). However, FGU's `<formattedtext>` XML parser collapses raw unescaped `\n` inside `<frame>` into spaces unless encoded as `&#10;`. **Always prefer Single-Line Inline `||`** for `.mod` builders, MCP writes, and FGU's Story editor (`Ctrl+3`).

### 1.4 Strict Rules for Module & Record Authoring
1. **Senderless `<frame>` ONLY for Read-Aloud Cards:**
   Only `<frame>` elements **without** `<frameid>` become Read-Aloud cards.
2. **Keep `<frameid>` Dialogue Clean (NO `||`):**
   If a `<frame>` has a speaker (`<frame><frameid>Goblin Boss</frameid>Drop your packs!</frame>`), `DeeEmmaChatCards` renders it as a normal NPC speech card and ignores `||`. Never place `||` inside `<frameid>` dialogue.
3. **Never Nest Block Tags Inside `<frame>`:**
   FGU's `formattedtext` parser does not allow `<p>`, `<list>`, `<ul>`, `<ol>`, or `<br>` inside `<frame>`. Keep `<frame>` single-paragraph plain/inline text.
4. **Never Leak DM Spoilers Inside Player `<frame>` Boxes:**
   Keep hidden DCs, trap triggers, creature tactics, and secret motives in `<p>` / `<list>` DM notes **outside** `</frame>`. Only observable sensory facts (or player-shareable item/trait cues) belong inside `<frame>`.
5. **Where `<frame>` Works:**
   Any FGU `<formattedtext>` field with clickable chat frames—Story entries (`encounter`), Reference Manual pages, Item descriptions (e.g., pre-coded effect syntax frames), NPC trait callouts, and Character notes.

---

## Path 2: Live Programmatic Injection (AI Daemons & Companion Extensions)

External AI DM daemons (such as an MCP-connected AI Dungeon Master or `Aladars AI Integration Bridge`) can emit rich collapsible cards directly via Lua without going through Story `<frame>` parsing.

### 2.1 Primary Lua Entry Point: `DeeEmmaChatCards.deliverTurnCard(tCard, vRecipients)`

Always guard with an existence check and fall back to standard `Comm.deliverChatMessage` if `DeeEmmaChatCards` is not loaded:

```lua
if DeeEmmaChatCards and DeeEmmaChatCards.deliverTurnCard then
	DeeEmmaChatCards.deliverTurnCard({
		sender = "Dee Emma",        -- string; defaults to "Dee Emma" (auto-attaches portrait_dee_emma)
		badge = "DE",               -- optional 2-char fallback badge if no icon/portrait
		icon = "",                  -- optional FGU icon resource name (overrides default portrait)
		timestamp = "",             -- optional; defaults to current local time (HH:MM AM/PM)
		summary = "Short 1-2 sentence hook visible when collapsed.",
		steps = {                   -- optional array of strings; "Key: Value" auto-bolds Key:
			"Location: The Sunken Amber Vault",
			"Light: Dim golden glow from stone veins",
		},
		description = "Full multi-sentence atmospheric narration revealed when expanded.",
		links = {                   -- optional clickable/draggable FGU record or URL shortcuts
			{ class = "imagewindow", recordname = "image.id-00001", description = "Map: Amber Vault" },
			{ class = "npc", recordname = "npc.id-00012", description = "Goblin Boss" },
		},
		expanded = nil,             -- optional boolean; nil respects user's DECC_DEFAULT_EXPANDED option
		secret = false,             -- true = GM-only (never sent to players)
		alsoLogToChat = true,       -- false suppresses native Chat tab mirror; nil respects user option
		fullLogInChat = false,      -- true forces full text in native Chat tab when DECC_SUMMARY_CHAT ~= "off"
		autoSwitch = false,         -- true switches local UI to the Dee Emma tab
	}, vRecipients)                 -- omit/nil = whole table; string or string[] = whisper target(s)
else
	-- Clean vanilla fallback when DeeEmmaChatCards is not installed
	local rMsg = { font = "narratorfont", sender = "Dee Emma", text = sPlainFallback, secret = false };
	if Comm and Comm.deliverChatMessage then
		Comm.deliverChatMessage(rMsg, vRecipients);
	end
end
```

### 2.2 Card Types Automatically Recognized from Chat / Engine Events
If your daemon or module emits standard FGU/CoreRPG chat messages, `DeeEmmaChatCards` automatically upgrades them into specialized cards:
- **Combat Round Plaques:** Senderless `[ROUND N]` messages -> centered double-rail gold plaque (`decc_card_round`).
- **Combat Turn Banners:** Senderless `[TURN] <ActorName>` (with optional `[EFFECTS: ...]`) -> faction-bordered turn card (`decc_card_combat_turn`) with PC turn tint.
- **Rest Dividers:** CoreRPG Long Rest / Short Rest party & individual messages -> styled rest divider (`decc_card_rest`).
- **Interactive Polls & Ready Checks:** `/vote <question>` (anonymous) and `/ready [prompt]` / `/readycheck [prompt]` (non-anonymous vertical player checklist).
- **Presence Notifications:** Player connect / disconnect events -> compact join/leave card (`decc_card_presence`).

### 2.3 Agent Pre-Flight Verification Checklist
Before shipping a generated `.mod` or emitting live cards:
1. Verify every Story/Reference read-aloud `<frame>` uses valid single-line `||` syntax (or `&#10;` if multiline) with **zero** nested block tags (`<p>`, `<list>`, `<br>`) and **zero** empty `||||` segments.
2. Verify `<frameid>` dialogue boxes contain **no** `||` markers.
3. Verify live `deliverTurnCard()` callers pass valid `class` / `recordname` pairs in `links` (never `class="effectsmall"` as a standalone popup) and gracefully fall back when `DeeEmmaChatCards` is nil.
4. In FGU, test with `/decc format`, `/decc test`, `/vote Test poll?`, and `/readycheck` after `/reload`.


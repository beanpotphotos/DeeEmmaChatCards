# Dee Emma Chat Cards

**By Aladar's Assets** | **Ruleset:** D&D 5E (Fantasy Grounds Unity)

**Dee Emma Chat Cards** upgrades Fantasy Grounds Unity's chat box with a chronological dual-feed interface (**`Chat` | `Dee Emma`**), turning walls of text, dice rolls, Story read-aloud boxes, polls, ready checks, and AI DM narrations into clean, scannable, expandable cards—while keeping CoreRPG's native `Chat` tab 100% intact.

---

## Key Features

### 1. Dual-Feed Tabbed Chat (`Chat` | `Dee Emma`)
- **`Dee Emma` tab (default):** Chronological stream of expandable action cards, dice boxes, portraits/tokens, shared record links, whispers, and dividers.
- **`Chat` tab:** Untouched native CoreRPG `<chatwindow>` for full compatibility with every ruleset feature and third-party extension.
- **Unread badge:** When viewing `Chat`, incoming cards increment an unread counter on the `Dee Emma` tab.
- **Master Kill Switch:** Turn off `Dee Emma tab & chat cards` in Options anytime to hide the tab bar and return to pure native chat without unloading the extension.

### 2. Combat, Dice & Tabletop Cards
- **Attacks, Saves, Skills, Checks, Initiative & Recharge:** Native polygon die icons, rolled expression, dropped-die dimming, outcome badges (`HIT`, `CRIT`, `MISS`, `SUCCESS`, `FAILURE`, `EVASION`, etc.), friendly-fire highlights, and expandable effect/modifier breakdowns.
- **Damage, Healing, Temp HP & Recovery:** Multi-target enrichment, resistance/immunity/vulnerability badges, `[TEMP ABSORBED]` absorption, and native radial total modifiers (Half / Double / Negate / Reset).
- **Effects & XP Batching:** Compact effect lifecycle cards with full clauses on expand; multi-PC XP awards automatically group into a single Party XP card.
- **Rollable Tables:** Multi-roll and cascading sub-table rolls collapse into a single summary card showing the final outcome and clickable record link, with every intermediate roll preserved in the drawer.
- **Round Plaques, Turn Banners & Rest Dividers:** Centered `[ROUND N]` plaques, faction-colored Combat Turn banners (`friend` / `neutral` / `foe`) with optional Active Character tint, and distinct Long Rest / Short Rest party & individual dividers.
- **Full Secrecy & Whisper Parity:** GM-only rolls, Tower rolls, and whispers respect all 5E visibility (`SHRR`) and secrecy rules.
- **Light & Dark Theme Adaptive:** Automatically adjusts ink and outcome contrast for both light and dark FGU themes.

### 3. Collapsible Read-Aloud Story Cards
- Senderless Story `<frame>` boxes render in a warm literary parchment frame (`READ ALOUD`) with a scroll icon.
- **Structured Markup (`||` or `\n- `):** Authors can supply a short collapsed **Summary**, bulleted **Key Landmarks**, and **Full Prose** in the expandable drawer—while staying 100% readable in vanilla FGU chat if the extension is unloaded.
- **Automatic Third-Party Support:** Unmarked read-aloud boxes from WotC or third-party modules over 140 characters automatically collapse cleanly at the first sentence (with zero repeated text when expanded).
- **`<frameid>` Dialogue Protection:** Speaker-attributed `<frame><frameid>NPC</frameid>...</frame>` boxes always remain normal NPC speech cards.
- See [AUTHORING_READ_ALOUD.md](AUTHORING_READ_ALOUD.md) for the complete module & Story editor guide.

### 4. Interactive Table Utilities (`/vote`, `/ready`, `/readycheck`) & Presence
- **`/vote [question]`:** Posts an **anonymous** poll card with live `Yes` / `No` / `Clear` buttons and state-sorted icons (`Yes`, `No`, `Waiting`) so voter choices remain private.
- **`/ready [prompt]` / `/readycheck [prompt]`:** Posts a **non-anonymous** vertical checklist showing every connected player's name beside a live checkbox (`Waiting` / `Ready`) and a header counter (`2 / 4 Ready` → `ALL READY`). Players can toggle their own box; the GM can toggle any box.
- **Player Join / Leave Cards:** Compact notifications appear in the feed whenever a player connects to or disconnects from the server.
- **`/emote` Character Cards & Auto-Color:** `/emote` messages render with the character's portrait and a 25%-opacity fill of their character color. Characters joining with default black (`#000000`) are automatically assigned a distinct non-black color (reroll anytime with `/decc shuffle`).

---

## Slash Commands

| Command | Who | Description |
| :--- | :--- | :--- |
| `/vote [question]` | Any | Start an anonymous Yes/No poll card |
| `/ready [prompt]` | Any | Start a non-anonymous vertical player Ready Check card |
| `/readycheck [prompt]` | Any | Alias for `/ready` |
| `/decc manual` / `/decc guide` | Any | Open the in-game User Manual (with live clickable examples) |
| `/decc cards` / `/decc on` | Any | Switch to the `Dee Emma` tab |
| `/decc chat` / `/decc off` | Any | Switch to the native `Chat` tab |
| `/decc expandall` | Any | Expand all collapsible cards in the feed |
| `/decc collapseall` | Any | Collapse all collapsible cards in the feed |
| `/decc clear` | Any | Clear the `Dee Emma` card feed (native `Chat` preserved) |
| `/decc shuffle [player]` | Any / GM | Randomize your character color (or all/matching connected players as GM) |
| `/decc format` | Any | Print the Read-Aloud Story markup cheat sheet in chat |
| `/decc test` / `/decc demo` | Any | Post sample collapsible cards to test layout |
| `/decc status` | Any | Print active card counts and extension state |

---

## Options (`Options -> Dee Emma Chat Cards`)

| Option | Values | Default | Scope |
| :--- | :--- | :--- | :--- |
| **Dee Emma tab & chat cards** | `On` / `Off` | `On` | Campaign |
| **Default chat tab** | `Dee Emma` / `Chat` | `Dee Emma` | Per-user |
| **Dee Emma log in native Chat tab** | `1-line summary` / `Full text` / `Off` | `1-line summary` | Per-user |
| **Active character turn tint** | `Off` / `25%` / `50%` / `75%` | `50%` | Per-user |
| **Default card state** | `Collapsed` / `Expanded` | `Collapsed` | Per-user |
| **Collapse long read-alouds** | `On` / `Off` | `On` | Per-user |

---

## For Module Authors & AI Agents
- **Humans & Story Editors:** Read [AUTHORING_READ_ALOUD.md](AUTHORING_READ_ALOUD.md).
- **AI Agents & Daemon / Extension Developers:** Read [AGENTS.md](AGENTS.md) for both static FGU XML authoring rules and the live `DeeEmmaChatCards.deliverTurnCard()` injection API.
- **How It Works Under the Hood:** Read [ARCHITECTURE.md](ARCHITECTURE.md) for an inverted-pyramid breakdown of the dual-feed architecture, OOB sync, extension-conflict hardening, and FGU Lua 5.1 internals.

---

## Building & Testing

Run the offline XML + Lua 5.1 verification suite (`lupa` required) and package `dist/DeeEmmaChatCards.ext`:

```powershell
.\build.ps1
```

Or run the test harness directly:

```powershell
python tests/test_ecc.py
```

The build script packages only Forge-allowed runtime assets (`.xml`, `.lua`, `.png`, `.jpg`, `.webp`, `.ttf`, `.fgf`), excluding `tests/`, `dist/`, `screenshots/`, and documentation files.

---

## License

MIT License — see [LICENSE](LICENSE).



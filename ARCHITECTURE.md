# Architecture & FGU Internals (`DeeEmmaChatCards`)

*An inverted-pyramid technical explainer for humans and AI agents: start at the top for the big picture, and keep reading down into the exact Fantasy Grounds Unity (FGU) Lua 5.1, XML layout, and multiplayer OOB mechanics.*

---

## Level 1 — The 30-Second Overview *(Human Summary)*

Vanilla FGU's `<basicchatwindow>` is a C++ append-only log: once a line is printed, you cannot collapse it, expand it, reflow it, or update its `HIT`/`MISS` badge in place.

**Dee Emma Chat Cards** solves this by overriding CoreRPG's `chat` window (`xml/desktop_decc_chat.xml`) with two stacked views sharing the same `chatbox` frame:
1. **`Chat` tab:** CoreRPG's real, untouched `<basicchatwindow name="chat" />`. Nothing in native chat is broken or replaced.
2. **`Dee Emma` tab:** A `<windowlist name="decc_cards" />` where **every message, roll, Story box, poll, or turn banner is a live FGU `windowinstance`** (`decc_card_attack`, `decc_card_turn`, `decc_card_roll`, `decc_card_plain`, `decc_card_vote`, `decc_card_ready`, `decc_card_emote`, `decc_card_presence`, `decc_card_round`, `decc_card_combat_turn`, `decc_card_rest`).

Because each card is a real window instance:
- Cards can **collapse and expand** a drawer on click without re-printing anything.
- Cards can **update live in place** (e.g., `/vote` tallies, `/readycheck` checkboxes, XP party batching, cascading sub-table absorption, and delayed `HIT`/`MISS` outcomes from reaction extensions).
- Turning off **Dee Emma tab & chat cards** in Options hides the tab bar and drops back to pure native `Chat` without unloading the extension.

---

## Level 2 — How Messages & Rolls Flow Through the Extension

```text
  [Player / GM Action]
         │
         ├──► ActionsManager.resolveAction() hook ──► Host/Client OOB (decc_attack_card / decc_action_card / decc_roll_card)
         │                                                 │
         │                                                 ▼
         │                                       Creates live card + queues 1-shot suppression rule
         │
         └──► ChatManager.registerReceiveMessageCallback(onReceiveMessage)
                   │
                   ├──► Delayed [Attack ...] banner? ──► tryAbsorbApplyBanner() patches card in place, then suppresses line
                   ├──► Matches 1-shot suppression?   ──► Dropped from Dee Emma tab (native Chat tab still keeps it)
                   ├──► Table / Apply / Effect / XP?  ──► Absorbed into recent card or rendered as specialized card
                   ├──► [ROUND N] / [TURN] / Rest?    ──► Rendered as plaque / faction turn card / rest divider
                   ├──► mode == "emote"?              ──► decc_card_emote (portrait + 25% character color tint)
                   ├──► mode == "story" (senderless)? ──► parseStoryReadAloud() -> decc_card_turn (parchment READ ALOUD)
                   └──► Everything else               ──► decc_card_plain (portrait, links, whisper styling, drag/copy)
```

### Why `onReceiveMessage` Always Returns `nil`
`ChatManager.registerReceiveMessageCallback` is strictly a passive observer. Returning `true` from `onReceiveMessage` would block CoreRPG's native `Chat` window or other extensions from seeing the message. Instead, `DeeEmmaChatCards` **never** blocks native chat—it reads `msg`, decides whether to create or update a card in `decc_cards`, and returns `nil`.

### Preventing Duplicates Between Hooks (`_tSuppressEntries`)
A single 5E attack or roll produces **two** signals:
1. `ActionsManager.resolveAction(rSource, rTarget, rRoll)` (which has structured dice, modifiers, `rSource`, `rTarget`, `bSecret`, `bTower`).
2. One or more chat lines delivered to `onReceiveMessage(msg)` (`[ATTACK (M)] Dagger...` and `[Attack (M)] Dagger [18] -> [Target] [HIT]`).

When `handleAttackCardOOB` / `handleActionCardOOB` builds the card from `resolveAction`, it registers a short-lived (`15s`) entry in `_tSuppressEntries` (`rawTexts`, `rawPrefix`, or `applyAttack`). When `onReceiveMessage` sees the matching native chat line, `consumeSuppression` drops it from `decc_cards` so you don't get a card *plus* a duplicate plain-text card.

---

## Level 3 — Host vs. Client Timing & Third-Party Extension Hardening

In multiplayer FGU, **order of arrival is not guaranteed** and **third-party extensions often defer or alter rolls**:

1. **Client vs. Host Roll Order:**
   - On the **Host**, FGU applies damage/attacks *inside* `ActionsManager.resolveAction`, so the `[Damage]` / `[Attack]` apply banner can arrive in `onReceiveMessage` **before** our `onResolveAction` wrapper finishes building the card (`_nResolveDepth > 0`).
   - On a **Client**, the native roll line or apply banner can arrive before or after the Host's OOB card (`isOwnRollCardPending` checks `_nResolveDepth > 0` and recent placeholder plain cards so a new banner never steals an older card).
2. **Deferred Resolution & `[EFFECTS]` Mismatches (e.g. *5E Reactions*):**
   - A client rolling an attack can emit its card *before* the Host finishes checking reactions (`sResult == ""`).
   - Later, the Host emits `[Attack (M)] Dagger [18]\n[Actor]\n-> [Target]\n[HIT]`, where `[EFFECTS]` or reaction modifiers may cause the banner total (`18`) to differ from the card's rolled total (`22`).
   - **Solution:** In `onReceiveMessage`, `[Attack ...]` apply banners are routed through `tryAbsorbApplyBanner` **before** `consumeSuppression` can discard them. `bannerMatchesCard` uses a **2-pass match** (case-insensitive `sender` + `target` + exact `nTotal` first; if no exact total match, fallback to `sender` + `target` regardless of total) and allows `[Attack ...]` banners to re-update an already-absorbed attack card if a reaction flips `HIT` ↔ `MISS`.
3. **0-Dice Fixed Actions (e.g. *Lay On Hands*):**
   - Fixed heals/damage (`aDice = {}`, `nMod = 5`) still go through `ActionsManager.resolveAction` (or arrive as standalone `[Heal] ... [5]` banners). `onResolveAction` only skips 0-dice rolls when `classifyRoll(rRoll) == "generic"`, and `tryAbsorbApplyBanner` includes a standalone fallback if a `[Heal]` / `[Damage]` / `[Temporary Hit Points]` apply banner arrives with no preceding roll card.

---

## Level 4 — FGU Lua 5.1 & Engine Minutia *(Deep Reference for AI Agents)*

Every rule below corresponds to a real FGU engine constraint enforced in this codebase and verified by `tests/test_ecc.py`:

### 4.1 Lua 5.1 Sandbox & Load-Order Rules
- **No Lua 5.2+ features:** No `goto`, no `//` integer division, no `bit32`, and use `unpack or table.unpack` (`table.unpack` is nil in FGU's Lua 5.1 runtime; `unpack` is global).
- **Zero engine globals at file scope:** During extension load, FGU executes top-level Lua before ruleset/desktop globals (`Interface`, `OptionsManager`, `ChatManager`, `ActionsManager`, `OOBManager`, `User`, `DB`) are guaranteed ready. Never call engine globals outside functions (`onInit()`, `onTabletopInit()`, callbacks). `tests/test_ecc.py` enforces this by loading every `.lua` file into an empty sandbox (`L_clean`).
- **OOB Host vs. Client Routing:**
  - `Comm.deliverOOBMessage(msg, "")` sends **only to the Host**.
  - `Comm.deliverOOBMessage(msg, tUsers)` sends **only to the listed connected usernames** (never loops back onto Host).
  - Never rely on `Comm.deliverOOBMessage(msg)` with no target when Host and Clients need different payloads (`sShowResult`, `sResultGMOnly`, `sForClientsOnly = "1"`).

### 4.2 `<windowlist>` & `windowinstance` Rules
- **Use `createWindowWithClass`, never `.createWindow(`:** FGU's `<windowlist>` inside unbound cards uses `list.createWindowWithClass("class_name")` (for `decc_cards`, `links`, and `player_list`).
- **Dynamic row height via `sizer`:** A `<windowlist>` sizes each child window from the bounding box of its controls. Every card ends with `<genericcontrol name="sizer">` whose `top` anchor is updated in `onCardLayout()` / `onSummaryLayout()` / `onBodyLayout()`. If `sizer` isn't moved below wrapped text or an expanded drawer, the card clips or overlaps.
- **Wrapping `<stringcontrol>` rule:** Any `<stringcontrol>` expected to wrap onto multiple lines **must** declare `<multilinespacing>16</multilinespacing>` (or `18`) and **must NOT** set `height="..."` on its `<anchored>` tag. A fixed `height` on `<anchored>` disables dynamic height growth in FGU.
- **Dual-tab visibility without layout warnings:** In `xml/desktop_decc_chat.xml`, both `<basicchatwindow name="chat" />` and `<windowlist name="decc_cards" />` anchor directly to `contentanchor` and `bottomanchor` (never to each other). Toggling `setVisible(true/false)` never triggers `"anchoring to an uncalculated control"` warnings.

### 4.3 Widgets, Icons & Custom Rich-Text Layout (`setRichText`)
- **No `bitmap=` XML attribute on controls:** Use `<genericcontrol>` + `addBitmapWidget({ name = ..., icon = ..., w = ..., h = ... })` in Lua, and `pcall(function() w.destroy(); end)` before re-creating widgets during in-place updates.
- **Why `setRichText` exists (`scripts/manager_decc.lua`):** FGU's `<formattedtextcontrol>` is awkward inside dynamically toggled card drawers without a DB node and doesn't support inline highlight strips (`decc_highlight`). Instead, `decc_card_turn` and `decc_card_attack` use `<template name="decc_rich_body">` (`genericcontrol`) and `setRichText(cControl, aSegments, nWidth, nLineHeight, nTopPad)` to measure and place word-level `textwidget`s (`RICH_WIDGET_PREFIX`) and background `bitmapwidget`s (`RICH_BG_PREFIX`), reflowing automatically whenever `onFirstLayout()` or `onLayoutSizeChanged()` fires.
- **Custom 9-slice frames (`graphics/graphics_decc.xml`):** All custom borders (`decc_frame_story`, `decc_frame_turn_*`, `decc_frame_rest_*`, `decc_frame_round_plaque`) use `<framedef>` with `<offset>` 9-slice insets. `_open` variants leave a transparent interior so a `<genericcontrol name="bg_tint">` can render `setBackColor("AARRGGBB")` behind the text.

### 4.4 CoreRPG / 5E Engine Quirks Handled by DECC
- **`/vote` is C++ engine-only:** CoreRPG has no Lua `/vote` handler. DECC registers `Comm.registerSlashHandler("vote", ...)` in Lua and syncs anonymous state-sorted ballots (`poll_check`, `poll_negative`, `poll_empty`) via `decc_vote_start` / `decc_vote_cast` / `decc_vote_sync`.
- **`/emote` wipes `msg.sender`:** CoreRPG's `ChatIdentityManager.onDeliverMessage` sets `msg.sender = ""`, prepends `"<DisplayName> "` to `msg.text`, and sets `msg.sActorNode`. `onReceiveMessage` resolves the actor from `msg.sActorNode` (or Combat Tracker prefix) to fetch both their portrait and `User.getIdentityColor` for the 25% (`#40RRGGBB`) tint.
- **Default character/GM color is `#FF000000`:** CoreRPG stores identity colors in `CampaignRegistry.colortables[sCharID]` (`""` for GM) and defaults missing entries to `UserManager.DEFAULT_USER_COLOR = "FF000000"`. DECC detects default black on `onTabletopInit`, `onIdentityStateChange`, and `onIdentityActivation` and assigns an unused color from `AUTO_COLOR_PALETTE` (32 colors) via `UserManager.setIdentityColor("FF" .. rgb)`.
- **`formattedtext` `<frame>` collapses raw `\n`:** FGU strips raw unescaped newlines inside Story `<frame>` XML unless encoded as `&#10;`, which is why Single-Line Inline `||` (`parseStoryReadAloud`) is the primary Story authoring format.
- **`<announcement>` caching:** FGU caches the `<announcement>` string/icon from initial campaign launch across `/reload`. Never embed a hardcoded version number in `<announcement>`.

### 4.5 Offline Verification Harness (`tests/test_ecc.py`)
`tests/test_ecc.py` runs in Python + `lupa` (LuaJIT/Lua 5.4 with Lua 5.1 `unpack` shimmed) and verifies:
1. XML well-formedness and file existence for every `<includefile>`, `<script>`, `<icon>`, and `<framedef>` in `extension.xml`, `graphics_decc.xml`, and `windowclass_decc_cards.xml`.
2. Zero file-scope engine globals across all `.lua` files (`L_clean`).
3. End-to-end simulation of every card class, OOB ordering, client/host race, secrecy/whisper parity, `/vote`, `/readycheck`, `/emote`, presence, auto-color, Read-Aloud parsing, and in-game User Manual XML validity.


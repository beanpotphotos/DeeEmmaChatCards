# Changelog

All notable changes to **Dee Emma Chat Cards (5E)** are documented in this file.

## 1.1.4 — 2026-12-15

### Added
- **`NO TARGET` Badge:** Untargeted attack rolls now display an amber `NO TARGET` badge where `HIT`/`MISS` normally appears (natural 20/1 still show `CRITICAL HIT`/`FUMBLE`).
- **0-Dice Action Roll Support:** Fixed/flat actions with no dice (e.g. *Lay On Hands* flat HP heals) now render full action cards and absorb dragged apply banners cleanly.
- **Standalone Apply-Banner Fallback:** Dragged `[Heal]`, `[Damage]`, and `[Temporary Hit Points]` apply banners with no preceding roll card now render as structured action cards instead of plain text.

### Fixed
- **Client-Side / Deferred Attack `HIT`/`MISS` Enrichment:** Hardened `parseApplyBanner`, `bannerMatchesCard`, and `onReceiveMessage` so delayed `[Attack ...]` banners (e.g. from reaction or reroll extensions that defer resolution or adjust totals via `[EFFECTS]`) update the existing client attack card in place instead of being discarded or printed raw below it.
- **Case-Insensitive Matching & Reaction Flips:** `bannerMatchesCard` now compares actor/target names case-insensitively and allows `[Attack ...]` banners to re-update an already-resolved attack card if a reaction changes the outcome.

## 1.1.3 — 2026-12-11

### Fixed
- **Loose Dice Attribution:** Player-rolled loose dice from the dice tray (with no `rSource`) now display the player's active character name and portrait (`ActorManager.getActiveActor()`), matching native FGU chat behavior.

## 1.1.2 — 2026-12-11

### Added
- **Optional Linked Ready-Check Hooks:** Added `addReadyListener`, `removeReadyListener`, `setReadyLinked`, `isReadyLinked`, `startLocalReadyCheck`, `showLinkedReadyCheck`, and `pollReadyFallback` in `scripts/manager_decc.lua` so companion extensions can optionally bridge `/readycheck` state externally while falling back cleanly to local checks.

## 1.1.1 — 2026-12-06

### Added
- **Forge-Ready Packaging & Branding:** Added `Aladar's Assets` logo announcement (`extension.xml`), in-game User Manual (`/decc manual` / `decc_manual`), `README.md`, `AGENTS.md`, and Forge-compliant `.ext` asset filtering in `build.ps1`.
- **Interactive Utilities & Presence:** Added anonymous `/vote` polls (`decc_card_vote`), non-anonymous vertical `/ready` / `/readycheck` player checklists (`decc_card_ready`), player join/leave cards (`decc_card_presence`), `/emote` portrait cards with 25% character-color tint (`decc_card_emote`), and automatic non-black 32-color assignment + `/decc shuffle`.

## 1.1.0 — 2026-11-25

### Added
- **Collapsible Read-Aloud Story Cards:** Added `decc_frame_story` / `decc_icon_story`, inline `||` and multiline `\n- ` markup parsing, automatic collapsing for unmarked third-party read-alouds over 140 characters (`DECC_COLLAPSE_STORY`), `<frameid>` speaker-frame exclusion, `/decc format`, and `AUTHORING_READ_ALOUD.md`.

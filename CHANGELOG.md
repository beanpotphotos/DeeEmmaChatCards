# Dee Emma Chat Cards: change log

Every agent or person who changes this extension adds a dated entry here: the version change, why, every file and
function touched, how it was built and installed, and where the previous build is backed up. Newest first. This
folder has no git history, so this file is the record.

## 1.1.4 (2026-12-12): "NO TARGET" badge on untargeted attacks

**Who:** Claude Code session in this folder, at Mike's request.

**Why:** a user reported PC attacks "not saying hit or miss". FGU only decides hit/miss when the attack has a
target; untargeted attacks left the outcome badge blank, which looked broken.

**Changed:** `scripts/decc_card_attack.lua`, `computeVisualState()`: an attack card with no target and no
crit/fumble/out-of-range result now shows an amber "NO TARGET" badge where HIT/MISS normally goes. Natural 20/1
still show CRITICAL HIT/FUMBLE. Saves unchanged (a save has no target; one rolled without a DC keeps its "SAVE" badge).
`extension.xml` 1.1.3 -> 1.1.4; test version check updated.

**Tests:** suite 0 failures. Not verified live. **Build:** `dist\DeeEmmaChatCards.ext` only; not installed or published.

## 1.1.3 (2026-12-11): loose dice show the player's character, not their username

**Who:** Claude Code session in this folder, at Mike's request.

**Why:** a player rolling a loose die from the dice tray (no actor on the roll) got a card headed with their FGU
username. Native chat shows their active character instead (CoreRPG `ActionsManager.createActionMessage` uses
`ActorManager.getActiveActor()` when a player's roll has no source). Cards now do the same.

**Changed:** `scripts/manager_decc.lua`
- New local `getDisplayActorForRoll(rSource)`: returns `rSource`; if nil and not host, `ActorManager.getActiveActor()`.
  Display only; the roll, visibility and secrecy logic still use the real `rSource`.
- Used for the sender name and portrait in `buildActorHeaderForRoll` (table rolls) and in `onResolveAction`.
- Host/GM rolls unchanged (still the GM identity). No character selected: unchanged (username).
- `extension.xml` 1.1.2 -> 1.1.3; `tests/test_ecc.py` version check updated. The 1.1.2 ready-check hooks are untouched.

**Tests:** suite 0 failures. Not yet verified live with a player client.

**Build/install:** `build.ps1` packages to `dist\DeeEmmaChatCards.ext` only (it no longer deploys into FGU). Not
installed and not published.

## 1.1.2 (2026-12-11): optional ready-check link hooks

**Who:** the Claude session working on the DragonSpire bridge from Mike's laptop (Remote Control), during the
DragonSpire authority build. Change log written later the same day (about 16:10 UTC) at Mike's request; no code was
changed while writing it.

**When (UTC, 2026-12-11):**
- 07:18:41: the source folder was backed up to a zip, and the installed 1.1.1 .ext was backed up (paths below).
- 07:22:16: the three changed files were saved.
- 07:27:11: `dist/DeeEmmaChatCards.ext` (1.1.2) was built.
- 07:39:10: 1.1.2 was installed into FGU's extensions folder, and the 1.1.1 file it replaced was backed up again.

**Why:** the DragonSpire authority system has a table-wide ready check: the game pauses and resumes when everyone is
ready. It uses DECC's `/readycheck` card as its door in FGU, so the same check shows in FGU, on the web and in
Discord, and a tick in any of them counts everywhere. The design is in
`C:\Users\mpolc\AppData\Roaming\SmiteWorks\Fantasy Grounds\_fgu_dev_nexus\docs\architecture\authority-and-pause-2026-12-11.md`,
tracked as BACKLOG AU7 and AU15 in that repo's `docs/BACKLOG.md`. DECC is a standalone paid Forge product, so the
hooks are optional and nothing in DECC needs DragonSpire.

**Who calls the hooks:** only the DragonSpire bridge extension (Aladar's AI Integration Bridge), in its source part
`src/ai_bridge/568_ready_hold.lua`. It was added in bridge commit 4824168 (0.27.420), and commit cfd9eac fixed the
bridge's probe for DECC. FGU's `type()` of a script package returns the package's name, not "table", so the bridge
now checks for DECC's members instead. DECC itself calls nothing in the bridge.

### Files changed (complete: diff of the installed 1.1.2 .ext against the 1.1.1 backup)

The .ext differs from 1.1.1 in exactly three files. The source folder also has an updated test file (not shipped in
the .ext; `build.ps1` excludes `tests/`).

**1. `extension.xml`**
- `<version>1.1.1</version>` changed to `<version>1.1.2</version>`. Nothing else changed: description, load order
  (150) and includes are as in 1.1.1. There is no separate build-number line.

**2. `scripts/manager_decc.lua`** (the `DeeEmmaChatCards` package)

New, in the block headed "Optional ready-check link hooks (v1.1.2)", placed just before `buildReadyRoster`:
- `READY_LINK_WAIT = 5` (local): seconds to wait for a linked check before falling back to a local one.
- Local state: `_aReadyListeners` (list of functions), `_bReadyLinked` (false), `_tLinkedPending` (nil, or
  `{sSender, sPrompt, sUser, nAt}`), `_tReadyOwners` (check id -> {row key -> owner FGU username}, kept on every client).
- `addReadyListener(fn)` (public): registers `fn(sAction, tInfo)`, which runs on the host inside pcall. Duplicates
  are ignored. Returns false if `fn` is not a function, otherwise true. The events are:
  - `"start"` `{id, prompt, user, sender, linked}`. The id is `""` when linked, because no local check exists yet.
  - `"tick"` / `"untick"` `{id, key, user, linked}`.
  - `"clear"` `{id, user, linked}`: a local check reached all ready.
  - In every event, `user` is the acting FGU username, or `""` for the host.
  - A listener that returns `true` to a linked `"start"` promises a linked check soon.
- `removeReadyListener(fn)` (public): removes it.
- `isReadyLinked()` (public): returns the linked flag.
- `notifyReady(sAction, tInfo)` (local): calls every listener in pcall. Errors go to `logError("readyListener", …)`.
  Returns true if any listener returned true.
- `hostUserOf(sActorKey)` (local): turns DECC's actor key into an FGU username (`"GM"` becomes `""`).
- `setReadyLinked(bOn)` (public): turns linked mode on or off. Turning it off while a linked start is pending runs
  that start as a local check at once.
- `pollReadyFallback()` (public): on the host, a pending linked start older than `READY_LINK_WAIT` seconds is
  dropped. DECC then posts "[DECC]: No linked ready check answered; running a local one." and runs a local check.
  Returns true when it fired. DECC calls this itself (see `onReceiveMessage` and `toggleReadyCheck` below), and a
  linked extension may call it from its own clock.
- `startLocalReadyCheck(sSenderIn, sPromptIn, sUser)` (public): the body of the old `handleReadyStartOOB`, moved
  here unchanged. It makes the id `ready_<time>_<seq>`, defaults the sender to "GM" and the prompt to "Are you
  ready?", stores the check in `_tReadyChecks`, logs it and broadcasts the sync OOB. New in it: it tells listeners
  `"start"` (linked = false), but only when there are listeners. Returns the check id.
- `showLinkedReadyCheck(t)` (public, host only): draws or updates a card from outside data.
  - Argument shape: `t = {id, prompt, roster = {{key, name, owner}}, ready = {[key] = true}, status}`, where status
    is "open", "cleared", "done" or "unpaused".
  - It clears a pending linked start, builds the rows (name defaults to key), keeps the old prompt when `prompt` is
    empty, marks the check `bLinked`, and broadcasts the sync OOB.
  - A status other than "open" closes the card everywhere and forgets the check. A non-open status for an unknown id
    does nothing.
  - Returns false for no id or not host, otherwise true.

Changed:
- `onReceiveMessage(msg)`: first calls `pollReadyFallback()` in pcall, so a due fallback runs on the next chat
  activity. With nothing pending, it returns at once.
- `makeReadySyncPayload(tCheck)` (local): only for a linked check, it also sends `sLinked = "1"`, `sStatus` and
  `sOwner<i>` for each row.
- `handleReadyStartOOB(msgOOB)` (the `/readycheck` OOB on the host): now calls `pollReadyFallback()` first. When
  linked mode is on and there is at least one listener, it tells them a linked `"start"`. If one returns true, it
  stores `_tLinkedPending` and stops there. In every other case it calls `startLocalReadyCheck(...)`, which is the
  1.1.1 behaviour.
- `handleReadyToggleOOB(msgOOB)` (a tick reaching the host):
  - On a linked check: only the host (`"GM"`) or the row's owner (case-insensitive) is passed on, as
    `"tick"`/`"untick"` (linked = true). The local state is not changed; the outside system answers with
    `showLinkedReadyCheck`. A forged tick from anyone else is dropped.
  - On a local check: as in 1.1.1. In addition it tells listeners `"tick"`/`"untick"`, and `"clear"` when all are
    ready, only when there are listeners.
- `handleReadySyncOOB(msgOOB)` (every client):
  - A linked sync whose status is not "open" removes the card's pending entry and closes the card.
  - Otherwise it reads `sOwner<i>` into `_tReadyOwners[checkId]` for linked checks (nil for local ones), and passes
    `bLinked` to the card.
- `toggleReadyCheck(sCheckId, sTargetKey)` (a click on a row): now calls `pollReadyFallback()` in pcall. On a linked check,
  "my row" means the row's owner equals the local FGU username. On a local check it is the old `actor == target`
  test.
- `processReadySlashCommand(sCommand, sParams)`: sends the prompt as typed (possibly `""`) plus
  `sUser = getLocalVoterKey()`. The "Are you ready?" default moved into `startLocalReadyCheck`, so the result is the
  same.

**3. `scripts/decc_card_ready.lua`** (the `decc_card_ready` window)
- In `setData`, a linked check (`bLinked == true`) with no sender no longer shows "GM: " before the prompt. The
  prompt line and the text log line show just the prompt when the sender is empty. Local checks still default the
  sender to "GM", exactly as in 1.1.1.

**Source only, not shipped: `tests/test_ecc.py`**
- The version check now expects 1.1.2.
- New case "8ae2. Ready-check link hooks: listener events, linked card from data, owner-only ticks, close, 5 s
  fallback, inert when removed". It checks:
  - an unlinked `/readycheck` still makes a local card and tells the listener (linked = false);
  - a linked start taken by the listener makes no local card;
  - `showLinkedReadyCheck` draws the rows and the prompt;
  - only the owner can tick, and a forged tick is refused;
  - an update keeps the prompt, and "cleared" closes the card;
  - the fallback does not fire early, and fires after 5 s;
  - a declining listener gets a local check at once;
  - after `setReadyLinked(false)` and `removeReadyListener`, no events are sent.
- Suite result on 2026-12-11: 0 failures. Run it with `py -3.12 tests\test_ecc.py`, or with `build.ps1`, which uses
  the FG-MCP-Server venv Python.

### Standalone guarantee (no DragonSpire, nothing registered)

With no listener registered and `setReadyLinked` never called, DECC behaves exactly as 1.1.1:
- `handleReadyStartOOB` goes straight to `startLocalReadyCheck`, because the `_bReadyLinked and
  #_aReadyListeners > 0` test is false. `startLocalReadyCheck` is the 1.1.1 body, and its only addition is guarded
  by `#_aReadyListeners > 0`.
- `handleReadyToggleOOB` takes the 1.1.1 path, because no check is `bLinked`: only `showLinkedReadyCheck` makes
  linked checks. The added `notifyReady` calls are all guarded by `#_aReadyListeners > 0`.
- `pollReadyFallback` returns at once, because `_tLinkedPending` is only set on a linked, taken start.
- Sync payloads carry no new fields for a local check, and the card shows "GM: <prompt>" as before.
- Tests that cover this: every 1.1.1 ready-check case still passes ("8ae. Anonymous /vote & Non-Anonymous /ready
  (/readycheck) vertical player checklist"), and the end of "8ae2" checks that after `setReadyLinked(false)` and
  `removeReadyListener` a `/readycheck` sends no events and still makes a local card.

### Linked behaviour (when the bridge registers a listener and calls setReadyLinked(true))

- `/readycheck` in FGU goes to the listener. The bridge then sends the outside check back with
  `showLinkedReadyCheck`: id, prompt, roster rows with owners, ready map and status.
- Who can tick: the row's owner (an FGU username) or the host. Clients refuse other rows with "You can only toggle
  your own Ready Check box", and the host drops forged toggles. Ticks are not applied locally; the outside system
  confirms them by sending an updated `showLinkedReadyCheck`.
- Fallback: if no linked check arrives within about 5 s (`READY_LINK_WAIT`), checked on the next chat activity, row
  click or a call from the linked extension, DECC posts a notice and runs a normal local check. If the listener
  declines (does not return true), the local check runs at once.
- Status "done", "cleared" or "unpaused" closes the card on every client and forgets the check.

### Backups, build and install

- 1.1.1, the installed .ext as it was before 1.1.2 (both files are byte-identical):
  - `C:\Users\mpolc\AppData\Roaming\SmiteWorks\Fantasy Grounds\_backups\DeeEmmaChatCards.ext.1.1.1-before-1.1.2-install-20261211`
  - `C:\Users\mpolc\AppData\Roaming\SmiteWorks\Fantasy Grounds\_backups\DeeEmmaChatCards.ext.bak-20261211`
- 1.1.1 source folder, before any edit:
  `C:\Users\mpolc\Documents\Development\FGU Projects\DeeEmmaChatCards_backup_20261211.zip` (its paths use
  backslashes; most unzip tools handle that).
- Build: `build.ps1` in this folder. It runs the test suite and then zips the `.xml`, `.lua`, `.png`, `.jpg`,
  `.jpeg`, `.webp`, `.ttf` and `.fgf` files (skipping `tests`, `dist` and `screenshots`) into
  `dist\DeeEmmaChatCards.ext`.
- Install: that file was copied to
  `C:\Users\mpolc\AppData\Roaming\SmiteWorks\Fantasy Grounds\extensions\DeeEmmaChatCards.ext`. The installed file
  and `dist\DeeEmmaChatCards.ext` have the same MD5, e10ed2b99e40f2c8d8a3153af1db4be2 (161,541 bytes).
- To roll back: close FGU, copy the `.1.1.1-before-1.1.2-install-20261211` file over
  `extensions\DeeEmmaChatCards.ext`, and restore the source from the zip.

### Not done

- Publishing 1.1.2 to the Forge is Mike's step and has not been done.
- No other DECC file was changed, and nothing outside the ready check was touched.

--
-- In-game User Manual window (windowclass: decc_manual).
-- Opened via /decc manual (or /decc guide) or the Dee Emma tab right-click menu.
-- Includes live clickable <frame> examples so purchasers can test Read-Aloud
-- collapsible cards and NPC dialogue directly from the manual.
--

local MANUAL_XML = [[
<h>Dee Emma Chat Cards — User Manual</h>
<p><b>By Aladar's Assets</b> (D&amp;D 5E). Upgrades Fantasy Grounds Unity's chat box with a chronological dual-feed interface (<b>Chat | Dee Emma</b>), expandable combat and roleplay cards, interactive polls, ready checks, and collapsible Read-Aloud Story cards while keeping CoreRPG's native <b>Chat</b> tab 100% intact.</p>

<h>1. Slash Commands</h>
<list>
	<li><b>/decc manual</b> (or <b>/decc guide</b>) — Open this in-game User Manual.</li>
	<li><b>/decc format</b> — Print the Read-Aloud Story markup cheat sheet in chat.</li>
	<li><b>/decc shuffle</b> — Assign a fresh non-black character color (auto-assigned on join).</li>
	<li><b>/decc cards</b> | <b>/decc chat</b> — Switch between the Dee Emma and native Chat tabs.</li>
	<li><b>/decc expandall</b> | <b>/decc collapseall</b> — Expand or collapse all cards in the feed.</li>
	<li><b>/decc clear</b> — Clear the Dee Emma card feed (native Chat history is preserved).</li>
	<li><b>/decc test</b> | <b>/decc demo</b> — Post sample collapsible turn cards.</li>
	<li><b>/vote [question]</b> — Start an <b>anonymous</b> Yes/No poll card with live tallies.</li>
	<li><b>/ready [prompt]</b> | <b>/readycheck [prompt]</b> — Start a <b>non-anonymous</b> vertical player checklist showing who is ready.</li>
</list>

<h>2. Live Interactive Read-Aloud Examples (Click Chat Icons Below!)</h>
<p>Click the speech/chat icon on any box below to send it straight to the <b>Dee Emma</b> tab and see how it renders:</p>

<p><b>Example A — 3-Part Inline (Summary || Bullets || Full Prose):</b></p>
<frame>You step into a sunken amber vault humming with arcane energy. || - Light: Well-lit by pulsing golden wall veins - Landmarks: Fractured obsidian pillars, four stone sarcophagi, overturned brazier - Exits: Cracked arch north, narrow crawlway east || Cold, cedar-scented air spills across your boots as you cross the threshold. Thin veins of warm gold pulse slowly through the dark stone, illuminating dusty sarcophagi arranged around a toppled brazier.</frame>

<p><b>Example B — 2-Part Inline (Summary || Full Prose):</b></p>
<frame>Cold air spills from the cracked stone doorway ahead. || Rough-hewn limestone steps descend sharply into pitch darkness, carrying the damp scent of old lamp oil, wet iron, and cedar ash.</frame>

<p><b>Example C — NPC Speaker Box (Stays Standard Dialogue):</b></p>
<frame><frameid>Goblin Lookout</frameid>Hold it right there! Drop your packs and keep your hands where I can see them!</frame>

<h>3. Authoring Read-Aloud Story Cards</h>
<p>In FGU's Story editor (<b>Ctrl+3</b>) or module XML, format any <b>senderless</b> chat frame using <b>||</b> separators:</p>
<list>
	<li><b>3-Part:</b> Summary || - Bullet 1 - Bullet 2 || Full Description</li>
	<li><b>2-Part:</b> Summary || Full Description (or Summary || - Bullet 1 - Bullet 2)</li>
	<li><b>Auto-Bold Labels:</b> Bullets starting with <b>Key: Value</b> (like <i>- Light: Dim</i>) automatically bold <b>Key:</b> when expanded.</li>
	<li><b>Vanilla Compatibility:</b> If a player or DM disables the extension, <b>||</b> frames still read cleanly as normal FGU Story chat text.</li>
	<li><b>Unmarked Third-Party Boxes:</b> Any senderless Story frame over 140 characters automatically collapses at the first sentence (configurable in <b>Options -&gt; Dee Emma Chat Cards</b>).</li>
	<li><b>Speaker Frames Protected:</b> Boxes with an assigned speaker (<b>&lt;frameid&gt;</b>) always stay normal NPC speech cards and ignore <b>||</b>.</li>
</list>

<h>4. For AI Agents &amp; Companion Extensions</h>
<p>Inside this extension's folder you will find complete machine-readable and human-readable specifications:</p>
<list>
	<li><b>README.md</b> — Full feature list, Options reference, and quick start.</li>
	<li><b>AUTHORING_READ_ALOUD.md</b> — Complete Story &amp; module XML markup guide.</li>
	<li><b>AGENTS.md</b> — Dedicated guide for AI agents (Claude, Gemini, Codex, MCP bridges, and live AI DM daemons) covering both static module XML authoring and programmatic live card injection via <b>DeeEmmaChatCards.deliverTurnCard(tCard, vRecipients)</b>.</li>
</list>
]];

function onInit()
	if text and text.setValue then
		text.setValue(MANUAL_XML);
	end
end


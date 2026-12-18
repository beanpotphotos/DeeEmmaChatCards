--
-- DeeEmmaChatCards manager script (global: DeeEmmaChatCards).
-- Chronological dual-feed Tabbed Chat Box ([ Chat ] | [ Dee Emma ]):
--   * "Chat" tab is CoreRPG's real, untouched native <chatwindow>.
--   * "Dee Emma" tab (default) renders native-style dieboxes, portraits/tokens,
--     action icons, native fonts/frames, shared record links, and drag-and-drop
--     chronologically alongside expandable multi-part Cory / Dee Emma turn cards.
--   * All observers are pcall-isolated and never block or mutate native chat.
--   * Zero engine globals called at file scope; strictly Lua 5.1 compatible.
--

OOB_TURN_CARD = "decc_turn_card";
OOB_ROLL_CARD = "decc_roll_card";
OOB_ATTACK_CARD = "decc_attack_card";
OOB_ACTION_CARD = "decc_action_card";
OOB_VOTE_START = "decc_vote_start";
OOB_VOTE_CAST = "decc_vote_cast";
OOB_VOTE_SYNC = "decc_vote_sync";
OOB_READY_START = "decc_ready_start";
OOB_READY_TOGGLE = "decc_ready_toggle";
OOB_READY_SYNC = "decc_ready_sync";
OOB_USER_PRESENCE = "decc_user_presence";
OOB_SHUFFLE_COLOR = "decc_shuffle_color";
OPTION_ENABLED = "DECC_ENABLED";
OPTION_DEFAULT_TAB = "DECC_DEFAULT_TAB";
OPTION_SUMMARY_CHAT = "DECC_SUMMARY_CHAT";
OPTION_TURN_TINT = "DECC_TURN_TINT";
OPTION_DEFAULT_EXPANDED = "DECC_DEFAULT_EXPANDED";
OPTION_COLLAPSE_STORY = "DECC_COLLAPSE_STORY";
PORTRAIT_DEE_EMMA = "portrait_dee_emma";
MAX_CARDS = 250;
RICH_WIDGET_PREFIX = "decc_rt_";
local RICH_BG_PREFIX = "decc_rt_bg_";
RICH_WORD_GAP = 4;

local CLASS_TURN = "decc_card_turn";
local CLASS_ROLL = "decc_card_roll";
local CLASS_ATTACK = "decc_card_attack";
local CLASS_PLAIN = "decc_card_plain";
local CLASS_ROUND = "decc_card_round";
local CLASS_COMBAT_TURN = "decc_card_combat_turn";
local CLASS_REST = "decc_card_rest";
local CLASS_VOTE = "decc_card_vote";
local CLASS_READY = "decc_card_ready";
local CLASS_PRESENCE = "decc_card_presence";
local CLASS_EMOTE = "decc_card_emote";

local _wChat = nil;
local _sActiveTab = "cards";
local _nUnread = 0;
local _nOrder = 0;
local _nCardSeq = 0;
local _tPending = {};
local _tCards = {};
local _tCardMeta = {};
local _tRichState = {};
local _tSuppressEntries = {};
local _tLocalTurnIds = {};
local _fOrigResolveAction = nil;
local _nResolveDepth = 0;
local _nTableDepth = 0;
local _tTableSession = nil;
local _aPendingTables = {};
local _tRecentXPCard = nil;
local _tVotes = {};
local _tVoteCards = {};
local _nVoteSeq = 0;
local _tReadyChecks = {};
local _tReadyCards = {};
local _nReadySeq = 0;
local _tRecentPresence = {};

local function trim(s)
	local sOut = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
	return sOut;
end

local function isDeeEmmaSender(sSender)
	return trim(sSender):lower():find("^dee%s*emma") ~= nil;
end

local function logError(sTag, err)
	if Debug and Debug.console then
		Debug.console("[DECC] " .. tostring(sTag) .. ": " .. tostring(err));
	end
end

local function makeSignature(sSender, sText)
	return trim(sSender) .. "\n" .. trim(sText);
end

local function nowSeconds()
	local n = 0;
	pcall(function()
		if os and os.time then
			n = os.time() or 0;
		end
	end);
	return n;
end

local function pruneSuppressions(nNow)
	for i = #_tSuppressEntries, 1, -1 do
		if _tSuppressEntries[i].exp <= nNow then
			table.remove(_tSuppressEntries, i);
		end
	end
end

-- Register a 1-shot suppression rule that matches either exact sender+text signatures
-- or raw roll description text, and evaporates as soon as one matching message passes.
local function addOneShotSuppression(tRule)
	local nNow = nowSeconds();
	pruneSuppressions(nNow);
	tRule.exp = nNow + 15;
	table.insert(_tSuppressEntries, tRule);
end

local function isApplyAttackBanner(sRawText, nTotal, sLabel, sTarget)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean:sub(1, 7) ~= "[Attack" then
		return false;
	end
	if (sLabel or "") ~= "" and sClean:find(sLabel, 1, true) == nil then
		return false;
	end
	local sTotTag = (nTotal ~= nil) and ("[" .. tostring(nTotal) .. "]") or "";
	if sTotTag ~= "" and sClean:find(sTotTag, 1, true) ~= nil then
		return true;
	end
	-- CoreRPG msgShort omits [nTotal] when outcomes are hidden; match only if no other roll's [total] appears on line 1.
	local sFirstLine = sClean:match("^([^\r\n]+)") or sClean;
	if sFirstLine:find("%[%d+%]", 1, false) ~= nil then
		return false;
	end
	if (sTarget or "") ~= "" then
		return sClean:find("-> [" .. sTarget .. "]", 1, true) ~= nil;
	end
	return (sLabel or "") ~= "";
end

local function matchesRawRule(r, sRawText)
	if not r or (sRawText or "") == "" then
		return false;
	end
	if r.rawTexts and r.rawTexts[sRawText] then
		return true;
	end
	if (r.rawText ~= nil) and (r.rawText ~= "") and (r.rawText == sRawText) then
		return true;
	end
	if (r.rawPrefix ~= nil) and (r.rawPrefix ~= "") and (sRawText:sub(1, #r.rawPrefix) == r.rawPrefix) then
		return true;
	end
	if r.applyAttack and isApplyAttackBanner(sRawText, r.applyTotal, r.applyLabel, r.applyTarget) then
		return true;
	end
	return false;
end

local function consumeSuppression(sSig, sRawText)
	local nNow = nowSeconds();
	pruneSuppressions(nNow);
	for i = 1, #_tSuppressEntries do
		local r = _tSuppressEntries[i];
		if (r.sigs and r.sigs[sSig]) or matchesRawRule(r, sRawText) then
			table.remove(_tSuppressEntries, i);
			return true;
		end
	end
	return false;
end

local function closeMatchingRecentPlainCard(fnMatches, bIncludeBannerCards)
	for i = #_tCards, math.max(1, #_tCards - 10), -1 do
		local w = _tCards[i];
		local tMeta = _tCardMeta[w];
		local bEligible = tMeta and ((tMeta.sClass == CLASS_PLAIN)
			or (bIncludeBannerCards and (tMeta.sClass == CLASS_ATTACK) and tMeta.tData and (tMeta.tData.bFromApplyBanner == true)));
		if bEligible and fnMatches(tMeta) then
			table.remove(_tCards, i);
			_tCardMeta[w] = nil;
			pcall(function() w.close(); end);
			return true;
		end
	end
	return false;
end

function copyToClipboard(sText)
	if Interface and Interface.clipboardSetText then
		pcall(Interface.clipboardSetText, tostring(sText or ""));
		return true;
	end
	return false;
end

-- ===== Initialization & Options =====

function isEnabled()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_ENABLED);
		if sVal == "off" then
			return false;
		end
	end
	return true;
end

function getDefaultTab()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_DEFAULT_TAB);
		if sVal == "chat" or sVal == "cards" then
			return sVal;
		end
	end
	return "cards";
end

function getSummaryChatMode()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_SUMMARY_CHAT);
		if sVal == "summary" or sVal == "full" or sVal == "off" then
			return sVal;
		end
	end
	return "summary";
end

function getTurnTintOpacity()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_TURN_TINT);
		if sVal == "off" or sVal == "25" or sVal == "50" or sVal == "75" then
			return sVal;
		end
	end
	return "50";
end

function isDefaultExpanded()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_DEFAULT_EXPANDED);
		if sVal == "expanded" then
			return true;
		end
	end
	return false;
end

function isCollapseLongStory()
	if OptionsManager and OptionsManager.getOption then
		local sVal = OptionsManager.getOption(OPTION_COLLAPSE_STORY);
		if sVal == "off" then
			return false;
		end
	end
	return true;
end

function isDarkTheme()
	local bDark = false;
	pcall(function()
		if ColorManager and ColorManager.getUIColor then
			local sFull = tostring(ColorManager.getUIColor("usage_full") or ""):gsub("^#", "");
			if #sFull == 8 then
				sFull = sFull:sub(3, 8);
			end
			if #sFull == 6 then
				local r = tonumber(sFull:sub(1, 2), 16) or 0;
				local g = tonumber(sFull:sub(3, 4), 16) or 0;
				local b = tonumber(sFull:sub(5, 6), 16) or 0;
				bDark = (0.299 * r + 0.587 * g + 0.114 * b) > 140;
			end
		end
	end);
	return bDark;
end

function onInit()
	if OptionsManager and OptionsManager.registerOption2 then
		OptionsManager.registerOption2(OPTION_ENABLED, false, "option_header_decc",
			"option_label_DECC_ENABLED", "option_entry_cycler",
			{ labels = "option_val_decc_off", values = "off", baselabel = "option_val_decc_on", baseval = "on", default = "on" });
		OptionsManager.registerOption2(OPTION_DEFAULT_TAB, true, "option_header_decc",
			"option_label_DECC_DEFAULT_TAB", "option_entry_cycler",
			{ labels = "option_val_decc_tab_chat", values = "chat", baselabel = "option_val_decc_tab_cards", baseval = "cards", default = "cards" });
		OptionsManager.registerOption2(OPTION_SUMMARY_CHAT, true, "option_header_decc",
			"option_label_DECC_SUMMARY_CHAT", "option_entry_cycler",
			{ labels = "option_val_decc_full|option_val_decc_off", values = "full|off", baselabel = "option_val_decc_summary", baseval = "summary", default = "summary" });
		OptionsManager.registerOption2(OPTION_TURN_TINT, true, "option_header_decc",
			"option_label_DECC_TURN_TINT", "option_entry_cycler",
			{ labels = "option_val_decc_tint_off|option_val_decc_tint_25|option_val_decc_tint_75", values = "off|25|75", baselabel = "option_val_decc_tint_50", baseval = "50", default = "50" });
		OptionsManager.registerOption2(OPTION_DEFAULT_EXPANDED, true, "option_header_decc",
			"option_label_DECC_DEFAULT_EXPANDED", "option_entry_cycler",
			{ labels = "option_val_decc_expanded", values = "expanded", baselabel = "option_val_decc_collapsed", baseval = "collapsed", default = "collapsed" });
		OptionsManager.registerOption2(OPTION_COLLAPSE_STORY, true, "option_header_decc",
			"option_label_DECC_COLLAPSE_STORY", "option_entry_cycler",
			{ labels = "option_val_decc_off", values = "off", baselabel = "option_val_decc_on", baseval = "on", default = "on" });
	end

	if OptionsManager and OptionsManager.registerCallback then
		OptionsManager.registerCallback(OPTION_ENABLED, onEnabledOptionChanged);
		OptionsManager.registerCallback(OPTION_TURN_TINT, onTurnTintOptionChanged);
	end

	_sActiveTab = isEnabled() and getDefaultTab() or "chat";

	if OOBManager and OOBManager.registerOOBMsgHandler then
		OOBManager.registerOOBMsgHandler(OOB_TURN_CARD, handleTurnCardOOB);
		OOBManager.registerOOBMsgHandler(OOB_ROLL_CARD, handleRollCardOOB);
		OOBManager.registerOOBMsgHandler(OOB_ATTACK_CARD, handleAttackCardOOB);
		OOBManager.registerOOBMsgHandler(OOB_ACTION_CARD, handleActionCardOOB);
		OOBManager.registerOOBMsgHandler(OOB_VOTE_START, handleVoteStartOOB);
		OOBManager.registerOOBMsgHandler(OOB_VOTE_CAST, handleVoteCastOOB);
		OOBManager.registerOOBMsgHandler(OOB_VOTE_SYNC, handleVoteSyncOOB);
		OOBManager.registerOOBMsgHandler(OOB_READY_START, handleReadyStartOOB);
		OOBManager.registerOOBMsgHandler(OOB_READY_TOGGLE, handleReadyToggleOOB);
		OOBManager.registerOOBMsgHandler(OOB_READY_SYNC, handleReadySyncOOB);
		OOBManager.registerOOBMsgHandler(OOB_USER_PRESENCE, handleUserPresenceOOB);
		OOBManager.registerOOBMsgHandler(OOB_SHUFFLE_COLOR, handleShuffleColorOOB);
	end

	if User and User.addEventHandler then
		User.addEventHandler("onLogin", onUserLogin);
		User.addEventHandler("onIdentityStateChange", onIdentityStateChangeColor);
		User.addEventHandler("onIdentityActivation", onIdentityActivationColor);
	end

	if ChatManager and ChatManager.registerReceiveMessageCallback then
		ChatManager.registerReceiveMessageCallback(onReceiveMessage);
	end

	if ActionsManager and ActionsManager.resolveAction then
		_fOrigResolveAction = ActionsManager.resolveAction;
		ActionsManager.resolveAction = onResolveAction;
	end

	if Comm and Comm.registerSlashHandler then
		Comm.registerSlashHandler("decc", processSlashCommand,
			"[manual|format|shuffle|cards|chat|test|demo|expandall|collapseall|clear|status]");
		Comm.registerSlashHandler("vote", processVoteSlashCommand, "[question]");
		Comm.registerSlashHandler("ready", processReadySlashCommand, "[optional prompt]");
		Comm.registerSlashHandler("readycheck", processReadySlashCommand, "[optional prompt]");
	end
end

-- ===== Tab State & Visibility =====

function getActiveTab()
	return _sActiveTab;
end

function getUnreadCount()
	return _nUnread;
end

function applyTabVisibility()
	if not _wChat then
		return;
	end
	local bEnabled = isEnabled();
	local bCards = bEnabled and (_sActiveTab == "cards");
	pcall(function()
		if _wChat.decc_tab_bar then
			_wChat.decc_tab_bar.setVisible(bEnabled);
			_wChat.decc_tab_bar.setAnchoredHeight(bEnabled and 24 or 0);
		end
		if _wChat.tab_chat then _wChat.tab_chat.setVisible(bEnabled); end
		if _wChat.tab_cards then _wChat.tab_cards.setVisible(bEnabled); end
		if _wChat.decc_cards then _wChat.decc_cards.setVisible(bCards); end
		if _wChat.decc_scroll then _wChat.decc_scroll.setVisible(bCards); end
		if _wChat.chat then _wChat.chat.setVisible(not bCards); end
		if _wChat.chatscroll then _wChat.chatscroll.setVisible(not bCards); end
	end);
end

function updateTabUI()
	if not _wChat then
		return;
	end
	local bCards = (_sActiveTab == "cards");
	local sBaseLabel = "Dee Emma";
	if Interface and Interface.getString then
		local sRes = Interface.getString("decc_tab_cards");
		if sRes and sRes ~= "" then
			sBaseLabel = sRes;
		end
	end
	local sCardsLabel = (_nUnread > 0) and (sBaseLabel .. " (" .. tostring(_nUnread) .. ")") or sBaseLabel;
	pcall(function()
		if _wChat.tab_chat then _wChat.tab_chat.setValue(bCards and 0 or 1); end
		if _wChat.tab_cards then
			_wChat.tab_cards.setValue(bCards and 1 or 0);
			if _wChat.tab_cards.setStateText then
				_wChat.tab_cards.setStateText(0, sCardsLabel, sCardsLabel);
				_wChat.tab_cards.setStateText(1, sCardsLabel, sCardsLabel);
			end
		end
	end);
end

local function scrollToCard(w)
	if not (_wChat and _wChat.decc_cards and w) then
		return;
	end
	local bOk = pcall(function() _wChat.decc_cards.scrollToWindow(w, nil, true); end);
	if not bOk then
		pcall(function() _wChat.decc_cards.scrollToWindow(w); end);
	end
end

function onEnabledOptionChanged()
	if isEnabled() then
		_sActiveTab = getDefaultTab();
		if _sActiveTab == "cards" then
			_nUnread = 0;
		end
		applyTabVisibility();
		updateTabUI();
		if (_sActiveTab == "cards") and (#_tCards > 0) then
			scrollToCard(_tCards[#_tCards]);
		end
	else
		_tSuppressEntries = {};
		_tLocalTurnIds = {};
		_nTableDepth = 0;
		_tTableSession = nil;
		_aPendingTables = {};
		_tRecentXPCard = nil;
		_sActiveTab = "chat";
		applyTabVisibility();
		updateTabUI();
	end
end

function onTurnTintOptionChanged()
	for _, w in ipairs(_tCards) do
		local tMeta = _tCardMeta[w];
		if tMeta and (tMeta.sClass == CLASS_COMBAT_TURN) and w.refreshTint then
			pcall(w.refreshTint);
		end
	end
end

function setActiveTab(sTab)
	if sTab == "on" then
		sTab = "cards";
	elseif sTab == "off" then
		sTab = "chat";
	end
	if sTab ~= "chat" and sTab ~= "cards" then
		return false;
	end
	if (not isEnabled()) and (sTab == "cards") then
		_sActiveTab = "chat";
		applyTabVisibility();
		updateTabUI();
		return false;
	end
	_sActiveTab = sTab;
	if _sActiveTab == "cards" then
		_nUnread = 0;
	end
	applyTabVisibility();
	updateTabUI();
	if (_sActiveTab == "cards") and (#_tCards > 0) then
		scrollToCard(_tCards[#_tCards]);
	end
	return true;
end

function registerChatWindow(wChat)
	_wChat = wChat;
	if not isEnabled() then
		_sActiveTab = "chat";
		_tPending = {};
	end
	applyTabVisibility();
	updateTabUI();
	local aWaiting = _tPending;
	_tPending = {};
	for _, tEntry in ipairs(aWaiting) do
		addCard(tEntry.sClass, tEntry.tData, tEntry.sSig, tEntry.sRawText);
	end
	if (_sActiveTab == "cards") and (#_tCards > 0) then
		scrollToCard(_tCards[#_tCards]);
	end
end

function unregisterChatWindow(wChat)
	if _wChat == wChat then
		_wChat = nil;
	end
	_tCards = {};
	_tCardMeta = {};
end

-- ===== Multi-part turn card API =====

function deriveBadge(sSender)
	sSender = trim(sSender);
	if sSender == "" then
		return "DM";
	end
	local aWords = {};
	for sWord in sSender:gmatch("%S+") do
		table.insert(aWords, sWord);
	end
	if #aWords >= 2 then
		return (aWords[1]:sub(1, 1) .. aWords[2]:sub(1, 1)):upper();
	end
	if #aWords[1] >= 2 then
		return aWords[1]:sub(1, 2):upper();
	end
	return aWords[1]:sub(1, 1):upper();
end

local function normalizeSteps(vSteps)
	local aSteps = {};
	if type(vSteps) == "table" then
		for _, v in ipairs(vSteps) do
			local s = trim(v);
			if s ~= "" then
				table.insert(aSteps, s);
			end
		end
	elseif type(vSteps) == "string" then
		for sLine in (vSteps .. "\n"):gmatch("([^\r\n]*)\r?\n") do
			local sClean = trim(sLine):gsub("^%-%s+", "");
			if sClean ~= "" then
				table.insert(aSteps, sClean);
			end
		end
	end
	return aSteps;
end

local function normalizeLinks(vLinks)
	local aLinks = {};
	if type(vLinks) ~= "table" then
		return aLinks;
	end
	for _, item in ipairs(vLinks) do
		if type(item) == "table" then
			local sClass = trim(item.class or item.sClass);
			local sRecord = trim(item.recordname or item.sRecord);
			local sDesc = trim(item.description or item.sDesc);
			if sClass ~= "" or sRecord ~= "" then
				table.insert(aLinks, {
					sClass = sClass,
					sRecord = sRecord,
					sDesc = sDesc,
				});
			end
		end
	end
	return aLinks;
end

function composePlainFallback(tCard)
	local aParts = {};
	local sSummary = trim(tCard and (tCard.summary or tCard.sSummary) or "");
	if sSummary ~= "" then
		table.insert(aParts, sSummary);
	end
	local aSteps = normalizeSteps(tCard and (tCard.steps or tCard.aSteps));
	for _, sStep in ipairs(aSteps) do
		table.insert(aParts, "- " .. sStep);
	end
	local sDesc = trim(tCard and (tCard.description or tCard.sDescription) or "");
	local sOut = table.concat(aParts, "\n");
	if sDesc ~= "" then
		if sOut ~= "" then
			sOut = sOut .. "\n\n" .. sDesc;
		else
			sOut = sDesc;
		end
	end
	return sOut;
end

local function defaultTimestamp()
	local sTime = "";
	pcall(function()
		if os and os.date then
			sTime = os.date("%I:%M %p");
		end
	end);
	return sTime;
end

function deliverTurnCard(tCard, vRecipients)
	if type(tCard) ~= "table" then
		return nil;
	end
	_nCardSeq = _nCardSeq + 1;
	local sCardId = trim(tCard.cardId) ~= "" and trim(tCard.cardId) or ("decc_" .. tostring(_nCardSeq));
	local sSender = trim(tCard.sender);
	local sBadge = trim(tCard.badge) ~= "" and trim(tCard.badge) or deriveBadge(sSender);
	if sSender == "" then
		sSender = "Dee Emma";
	end
	local sIcon = trim(tCard.icon or tCard.portrait);
	if sIcon == "" and isDeeEmmaSender(sSender) then
		sIcon = PORTRAIT_DEE_EMMA;
	end
	local sTime = trim(tCard.timestamp) ~= "" and trim(tCard.timestamp) or defaultTimestamp();
	local sSummary = trim(tCard.summary);
	local aSteps = normalizeSteps(tCard.steps);
	local aLinks = normalizeLinks(tCard.links);
	local sDescription = trim(tCard.description);
	local bSecret = (tCard.secret == true);
	local bExpanded = (tCard.expanded == true);

	if sSummary == "" and #aSteps > 0 then
		sSummary = table.remove(aSteps, 1);
	elseif sSummary == "" and sDescription ~= "" then
		sSummary = sDescription;
		sDescription = "";
	end

	local msgOOB = {
		type = OOB_TURN_CARD,
		sCardId = sCardId,
		sBadge = sBadge,
		sIcon = sIcon,
		sSender = sSender,
		sTime = sTime,
		sSummary = sSummary,
		sStepCount = tostring(#aSteps),
		sLinkCount = tostring(#aLinks),
		sDescription = sDescription,
		sExpanded = bExpanded and "1" or "0",
		sSecret = bSecret and "1" or "0",
	};
	for i, sStep in ipairs(aSteps) do
		msgOOB["sStep" .. i] = sStep;
	end
	for i, tLink in ipairs(aLinks) do
		msgOOB["sLink" .. i .. "Class"] = tLink.sClass;
		msgOOB["sLink" .. i .. "Record"] = tLink.sRecord;
		msgOOB["sLink" .. i .. "Desc"] = tLink.sDesc;
	end

	local sLogMode = getSummaryChatMode();
	if tCard.alsoLogToChat == false then
		sLogMode = "off";
	elseif tCard.fullLogInChat == true then
		sLogMode = "full";
	elseif tCard.alsoLogToChat == true and sLogMode == "off" then
		sLogMode = "summary";
	end

	if not isEnabled() then
		local sFallback = (sLogMode == "summary") and sSummary or composePlainFallback({
			summary = sSummary,
			steps = aSteps,
			description = sDescription,
		});
		if sFallback == "" then
			sFallback = sSummary;
		end
		if sFallback ~= "" and Comm then
			local rChat = {
				font = "narratorfont",
				sender = sSender,
				text = sFallback,
				secret = bSecret,
			};
			if sIcon ~= "" then
				rChat.assets = { { type = "icon", name = sIcon, w = 40, h = 40 } };
			end
			if bSecret and Comm.addChatMessage then
				Comm.addChatMessage(rChat);
			elseif Comm.deliverChatMessage then
				if vRecipients then
					Comm.deliverChatMessage(rChat, vRecipients);
				else
					Comm.deliverChatMessage(rChat);
				end
			elseif Comm.addChatMessage then
				Comm.addChatMessage(rChat);
			end
		end
		return sCardId;
	end

	local sChatText = "";
	if sLogMode == "full" then
		sChatText = composePlainFallback({
			summary = sSummary,
			steps = aSteps,
			description = sDescription,
		});
	elseif sLogMode == "summary" then
		sChatText = sSummary;
	end

	local bHasTargetedRecipients = (not bSecret) and vRecipients
		and ((type(vRecipients) == "string" and vRecipients ~= "")
			or (type(vRecipients) == "table" and next(vRecipients) ~= nil));

	_tLocalTurnIds[sCardId] = (sChatText ~= "");
	if sChatText ~= "" then
		local sSig = makeSignature(sSender, sChatText);
		addOneShotSuppression({ sigs = { [sSig] = true } });
	end

	if Comm and Comm.deliverOOBMessage then
		if bSecret then
			Comm.deliverOOBMessage(msgOOB, "");
		elseif bHasTargetedRecipients then
			msgOOB.sWhisper = "1";
			Comm.deliverOOBMessage(msgOOB, vRecipients);
			if Session and Session.IsHost then
				handleTurnCardOOB(msgOOB);
			end
		else
			Comm.deliverOOBMessage(msgOOB);
		end
	else
		handleTurnCardOOB(msgOOB);
	end

	if sChatText ~= "" and Comm then
		local rChat = {
			font = "narratorfont",
			sender = sSender,
			text = sChatText,
			secret = bSecret,
		};
		if sIcon ~= "" then
			rChat.assets = { { type = "icon", name = sIcon, w = 40, h = 40 } };
		end
		if bSecret and Comm.addChatMessage then
			Comm.addChatMessage(rChat);
		elseif Comm.deliverChatMessage then
			if vRecipients then
				Comm.deliverChatMessage(rChat, vRecipients);
			else
				Comm.deliverChatMessage(rChat);
			end
		elseif Comm.addChatMessage then
			Comm.addChatMessage(rChat);
		end
	end

	if tCard.autoSwitch == true then
		setActiveTab("cards");
	end

	return sCardId;
end

function handleTurnCardOOB(msgOOB)
	if not isEnabled() then
		return nil;
	end
	if type(msgOOB) ~= "table" then
		return nil;
	end
	if trim(msgOOB.sIcon) == "" and isDeeEmmaSender(msgOOB.sSender) then
		msgOOB.sIcon = PORTRAIT_DEE_EMMA;
	end
	local sCardId = tostring(msgOOB.sCardId or "");
	local bLocalSent = (_tLocalTurnIds[sCardId] ~= nil);
	_tLocalTurnIds[sCardId] = nil;

	local aSteps = {};
	local nCount = tonumber(msgOOB.sStepCount) or 0;
	for i = 1, nCount do
		if msgOOB["sStep" .. i] then
			table.insert(aSteps, msgOOB["sStep" .. i]);
		end
	end
	local sSummary = trim(msgOOB.sSummary);
	local sFull = composePlainFallback({
		summary = sSummary,
		steps = aSteps,
		description = msgOOB.sDescription,
	});
	local sSigSum = makeSignature(msgOOB.sSender, sSummary);
	local sSigFull = makeSignature(msgOOB.sSender, sFull);

	if not bLocalSent then
		local bReplaced = closeMatchingRecentPlainCard(function(tMeta)
			return (tMeta.sSig == sSigSum) or (tMeta.sSig == sSigFull);
		end);
		if not bReplaced then
			local tSigs = {};
			if sSummary ~= "" then tSigs[sSigSum] = true; end
			if sFull ~= "" then tSigs[sSigFull] = true; end
			if next(tSigs) ~= nil then
				addOneShotSuppression({ sigs = tSigs });
			end
		end
	end

	local w = addCard(CLASS_TURN, msgOOB);
	if _sActiveTab ~= "cards" then
		_nUnread = _nUnread + 1;
		updateTabUI();
	end
	return w;
end

-- ===== Asset, Icon & Dice Formatting Helpers =====

function resolveDieIcon(sType, sExplicitIcon)
	local sExplicit = trim(sExplicitIcon);
	if sExplicit ~= "" then
		return sExplicit;
	end
	local s = trim(sType):lower();
	if s:sub(1, 1) == "-" then
		s = s:sub(2);
	end
	if s == "" then
		return "die_general_icon";
	end
	if s == "d100" then
		return "d10icon";
	end
	local sSide = s:match("^d(%d+)$");
	if sSide then
		local nSide = tonumber(sSide);
		if nSide == 4 or nSide == 6 or nSide == 8 or nSide == 10 or nSide == 12 or nSide == 20 then
			return "d" .. sSide .. "icon";
		end
		if nSide == 0 or nSide == 2 or nSide == 3 then
			return "d6icon";
		end
		if nSide == 5 then
			return "d10icon";
		end
		return "die_general_icon";
	end
	local sPrefix, sColSide = s:match("^([rgbp])(%d+)$");
	if sPrefix and sColSide then
		if sColSide == "100" then
			sColSide = "10";
		end
		local nSide = tonumber(sColSide);
		if nSide == 4 or nSide == 6 or nSide == 8 or nSide == 10 or nSide == 12 or nSide == 20 then
			return "d" .. sColSide .. sPrefix .. "icon";
		end
	end
	return "die_general_icon";
end

function formatDiceExpression(aDice, nMod)
	nMod = tonumber(nMod) or 0;
	if type(aDice) == "table" and trim(aDice.expr) ~= "" then
		local s = trim(aDice.expr);
		if nMod ~= 0 then
			return s .. ((nMod > 0 and "+" or "") .. tostring(nMod));
		end
		return s;
	end

	if DiceManager and DiceManager.convertDiceToString then
		local bOk, s = pcall(DiceManager.convertDiceToString, aDice, nMod, true);
		if bOk and trim(s) ~= "" then
			return trim(s);
		end
	elseif StringManager and StringManager.convertDiceToString then
		local bOk, s = pcall(StringManager.convertDiceToString, aDice, nMod, true);
		if bOk and trim(s) ~= "" then
			return trim(s);
		end
	end

	local aOrder = {};
	local tCounts = {};
	if type(aDice) == "table" then
		for _, d in ipairs(aDice) do
			local sType = (type(d) == "table") and trim(d.type) or trim(d);
			if sType ~= "" then
				if not tCounts[sType] then
					table.insert(aOrder, sType);
					tCounts[sType] = 0;
				end
				tCounts[sType] = tCounts[sType] + 1;
			end
		end
	end

	local aParts = {};
	for _, sType in ipairs(aOrder) do
		local n = tCounts[sType];
		if n > 1 then
			table.insert(aParts, tostring(n) .. sType);
		else
			table.insert(aParts, sType);
		end
	end
	local sOut = table.concat(aParts, "+");
	if sOut == "" then
		sOut = "dice";
	end
	if nMod ~= 0 then
		sOut = sOut .. ((nMod > 0 and "+" or "") .. tostring(nMod));
	end
	return sOut;
end

function computeRollTotal(rRoll)
	if type(rRoll) ~= "table" then
		return 0;
	end
	if ActionsManager and ActionsManager.total then
		local bOk, n = pcall(ActionsManager.total, rRoll);
		if bOk and type(n) == "number" then
			return n;
		end
	end
	local nTotal = tonumber(rRoll.nMod) or 0;
	if type(rRoll.aDice) == "table" then
		for _, d in ipairs(rRoll.aDice) do
			if type(d) == "table" and not d.dropped then
				nTotal = nTotal + (tonumber(d.value) or tonumber(d.result) or 0);
			end
		end
	end
	return nTotal;
end

local function extractActorAsset(rActor)
	if ChatIdentityManager then
		local tAsset = nil;
		if rActor and ChatIdentityManager.getActorAsset then
			local bOk, res = pcall(ChatIdentityManager.getActorAsset, rActor);
			if bOk then tAsset = res; end
		elseif ChatIdentityManager.getDefaultAsset then
			local bOk, res = pcall(ChatIdentityManager.getDefaultAsset);
			if bOk then tAsset = res; end
		end
		if type(tAsset) == "table" and trim(tAsset.name) ~= "" then
			local sType = (tAsset.type == "icon") and "icon" or "token";
			return sType, trim(tAsset.name);
		end
	end
	if Session and Session.IsHost then
		return "icon", "portrait_gm_token";
	end
	return "", "";
end

function extractMessageAssets(msg)
	local sAssetType, sAssetName, sBadgeIcon = "", "", "";
	if type(msg) ~= "table" then
		return sAssetType, sAssetName, sBadgeIcon;
	end

	if type(msg.assets) == "table" then
		for _, a in ipairs(msg.assets) do
			if type(a) == "table" and trim(a.name) ~= "" then
				local sName = trim(a.name);
				local sType = (a.type == "icon") and "icon" or "token";
				if sName == "dicetower_icon" or sName == "gmdieicon" or sName == "indicator_whisper" then
					if sAssetName == "" then
						sAssetType, sAssetName = "icon", sName;
					elseif sBadgeIcon == "" then
						sBadgeIcon = sName;
					end
				elseif sAssetName == "" then
					sAssetType, sAssetName = sType, sName;
				end
			elseif type(a) == "string" and trim(a) ~= "" and sAssetName == "" then
				sAssetType, sAssetName = "icon", trim(a);
			end
		end
	end

	local sMsgIcon = "";
	if type(msg.icon) == "table" then
		for _, v in ipairs(msg.icon) do
			if trim(v) ~= "" then
				sMsgIcon = trim(v);
				break;
			end
		end
	elseif type(msg.icon) == "string" then
		sMsgIcon = trim(msg.icon);
	end

	if sMsgIcon ~= "" then
		if sAssetName == "" then
			sAssetType, sAssetName = "icon", sMsgIcon;
		elseif sMsgIcon ~= sAssetName and sBadgeIcon == "" then
			sBadgeIcon = sMsgIcon;
		end
	end

	if sAssetName == "" and isDeeEmmaSender(msg.sender) then
		sAssetType, sAssetName = "icon", PORTRAIT_DEE_EMMA;
	end

	if msg.secret and sAssetName ~= "" and sBadgeIcon == "" and sAssetName ~= "gmdieicon" then
		sBadgeIcon = "gmdieicon";
	end

	return sAssetType, sAssetName, sBadgeIcon;
end

-- ===== Chronological chat & roll observers (strictly non-blocking) =====

local function isRollSecret(rRoll)
	if rRoll and rRoll.bSecret then
		return true;
	end
	if Session and Session.IsHost and OptionsManager and OptionsManager.isOption then
		local bOk, bOff = pcall(OptionsManager.isOption, "REVL", "off");
		if bOk and bOff then
			return true;
		end
	end
	return false;
end

local function classifyRoll(rRoll)
	local sType = trim(rRoll and rRoll.sType):lower();
	local sDesc = trim(rRoll and rRoll.sDesc);
	local sSaveType = trim(rRoll and rRoll.sSaveType):lower();

	if sType == "attack" then
		return "attack";
	elseif sType == "death" or sType == "death_auto" or sSaveType == "death" or (sDesc:find("^%[DEATH") ~= nil) then
		return "death";
	elseif sType == "concentration" or sSaveType == "concentration" or (sDesc:find("^%[CONCENTRATION") ~= nil) then
		return "concentration";
	elseif sType == "systemshock" or sType == "systemshockresult" or (sDesc:find("^%[SYSTEM SHOCK") ~= nil) then
		return "systemshock";
	elseif sType == "save" or sType == "save_auto" then
		return "save";
	elseif sType == "check" then
		return "check";
	elseif sType == "skill" then
		return "skill";
	elseif sType == "init" then
		return "init";
	elseif sType == "damage" then
		return "damage";
	elseif sType == "heal" then
		if trim(rRoll and rRoll.healtype):lower() == "temp" or (sDesc:find("%[TEMP%]") ~= nil) then
			return "temphp";
		end
		return "heal";
	elseif sType == "recovery" then
		return "recovery";
	elseif sType == "recharge" then
		return "recharge";
	elseif sType == "table" or (sDesc:find("^%[TABLE%]") ~= nil) then
		return "table";
	end
	return "roll";
end

local function parsePrimaryLabel(sDesc, rRoll)
	local sLabel = trim(rRoll and rRoll.sLabel);
	if sLabel == "" and sDesc ~= "" then
		sLabel = trim(sDesc:match("^%[[^]]+%]%s*([^%[\r\n]+)"));
	end
	return sLabel;
end

local function parseRollDetails(rRoll, sCategory, nTotal)
	local sDesc = trim(rRoll and rRoll.sDesc);
	local sLabel = parsePrimaryLabel(sDesc, rRoll);
	local sRange = trim(rRoll and rRoll.sRange);
	if sRange == "" then
		sRange = trim(sDesc:match("^%[[^]]*%((%w+)%)%]"));
	end
	if (sCategory == "roll") and (sLabel == "") and (sDesc ~= "") then
		if sDesc:sub(1, 1) ~= "[" then
			sLabel = trim(sDesc:match("^([^%[\r\n]+)"));
		end
	end

	local sSaveSource = "";
	if sCategory == "save" then
		local sSaveDesc = trim(rRoll and rRoll.sSaveDesc);
		if sSaveDesc ~= "" then
			sSaveSource = trim(sSaveDesc:match("%[[^]]*%]%s*([^%[\r\n]+)"));
		end
	end

	local sTargetDC = "";
	if sCategory == "recharge" then
		sTargetDC = trim(sDesc:match("%[RECHARGE%s+(%d+)%+%]"));
	elseif rRoll and rRoll.nTarget ~= nil and tonumber(rRoll.nTarget) and tonumber(rRoll.nTarget) > 0 then
		sTargetDC = tostring(tonumber(rRoll.nTarget));
	else
		sTargetDC = trim(sDesc:match("%[vs%.?%s*DC%s*(%d+)%]"));
	end

	local sResult = trim(rRoll and rRoll.sResult):lower();
	if sResult == "" then
		if sCategory == "recharge" and sTargetDC ~= "" then
			sResult = (nTotal >= (tonumber(sTargetDC) or 0)) and "recharged" or "norecharge";
		elseif (sCategory == "check" or sCategory == "skill" or sCategory == "save" or sCategory == "concentration" or sCategory == "systemshock") and sTargetDC ~= "" then
			sResult = (nTotal >= (tonumber(sTargetDC) or 0)) and "success" or "failure";
		elseif sCategory == "damage" and ((rRoll and rRoll.bCritical == true) or (sDesc:find("%[CRITICAL%]") ~= nil)) then
			sResult = "crit";
		end
	end

	local sDamageTypes = "";
	if sCategory == "damage" then
		local aTypes = {};
		for sDt in sDesc:gmatch("%[TYPE:%s*([^%]]+)%]") do
			local sClean = trim(sDt);
			if sClean ~= "" then
				table.insert(aTypes, sClean);
			end
		end
		sDamageTypes = table.concat(aTypes, ", ");
	end

	return {
		sLabel = sLabel,
		sRange = sRange,
		sSaveSource = sSaveSource,
		sTargetDC = sTargetDC,
		sResult = sResult,
		sDamageTypes = sDamageTypes,
	};
end

local function shouldSkipRollTag(sBracket)
	for _, sPat in ipairs({
		"^%[ATTACK", "^%[DAMAGE", "^%[HEAL", "^%[FHEAL", "^%[REGEN",
		"^%[RECOVERY", "^%[RECHARGE", "^%[SAVE", "^%[CHECK", "^%[SKILL",
		"^%[INIT", "^%[DEATH", "^%[CONCENTRATION", "^%[SYSTEM SHOCK",
		"^%[TYPE:", "^%[vs%.?%s*DC",
	}) do
		if sBracket:find(sPat) ~= nil then
			return true;
		end
	end
	for _, sExact in ipairs({
		"[HIT]", "[MISS]", "[CRITICAL HIT]", "[AUTOMATIC MISS]",
		"[SUCCESS]", "[FAILURE]", "[CRITICAL SUCCESS]", "[CRITICAL FAILURE]",
		"[RECHARGED]",
	}) do
		if sBracket == sExact then
			return true;
		end
	end
	return false;
end

local function extractRollTags(rRoll)
	local aTags = {};
	local tSeen = {};
	local function addTag(sRawTag)
		local s = trim(sRawTag);
		if s == "" or tSeen[s] or shouldSkipRollTag(s) then
			return;
		end
		tSeen[s] = true;
		table.insert(aTags, s);
	end

	local sDesc = tostring(rRoll and rRoll.sDesc or "");
	for sBracket in sDesc:gmatch("%b[]") do
		addTag(sBracket);
	end
	if type(rRoll and rRoll.aMessages) == "table" then
		for _, m in ipairs(rRoll.aMessages) do
			local sm = trim(m);
			if sm ~= "" then
				if sm:sub(1, 1) == "[" then
					for sBracket in sm:gmatch("%b[]") do
						addTag(sBracket);
					end
				else
					addTag(sm);
				end
			end
		end
	end
	return table.concat(aTags, " ");
end

local function cloneTable(t)
	local tCopy = {};
	if type(t) ~= "table" then
		return tCopy;
	end
	for k, v in pairs(t) do
		tCopy[k] = v;
	end
	return tCopy;
end

local function isActorFriend(rActor)
	if not rActor then
		return false;
	end
	if ActorManager and ActorManager.isFaction then
		local bOk, bFriend = pcall(ActorManager.isFaction, rActor, "friend");
		if bOk and bFriend ~= nil then
			return bFriend == true;
		end
	end
	return rActor.sFaction == "friend";
end

local function getActorFaction(rActor)
	if not rActor then
		return "";
	end
	if ActorManager and ActorManager.getFaction then
		local bOk, sFac = pcall(ActorManager.getFaction, rActor);
		if bOk and trim(sFac) ~= "" then
			return trim(sFac):lower();
		end
	end
	if isActorFriend(rActor) then
		return "friend";
	end
	local sRawFac = trim(rActor.sFaction):lower();
	if sRawFac ~= "" then
		return sRawFac;
	end
	if ActorManager and ActorManager.isPC then
		local bOkPC, bPC = pcall(ActorManager.isPC, rActor);
		if bOkPC and bPC == true then
			return "friend";
		end
	end
	return "";
end

local function isSameActor(rSource, rTarget)
	if not (rSource and rTarget) then
		return false;
	end
	if rSource == rTarget then
		return true;
	end
	local sSrcCT, sTgtCT = "", "";
	local sSrcCreature, sTgtCreature = "", "";
	if ActorManager and ActorManager.getCTNodeName then
		local b1, a = pcall(ActorManager.getCTNodeName, rSource);
		local b2, b = pcall(ActorManager.getCTNodeName, rTarget);
		if b1 then sSrcCT = trim(a); end
		if b2 then sTgtCT = trim(b); end
	end
	if (sSrcCT ~= "") and (sTgtCT ~= "") then
		return sSrcCT == sTgtCT;
	end
	if ActorManager and ActorManager.getCreatureNodeName then
		local b1, a = pcall(ActorManager.getCreatureNodeName, rSource);
		local b2, b = pcall(ActorManager.getCreatureNodeName, rTarget);
		if b1 then sSrcCreature = trim(a); end
		if b2 then sTgtCreature = trim(b); end
	end
	if (sSrcCreature ~= "") and (sTgtCreature ~= "") then
		return sSrcCreature == sTgtCreature;
	end
	if (sSrcCT == "") and (sTgtCT == "") and (sSrcCreature == "") and (sTgtCreature == "") then
		local s1 = trim(rSource.sName);
		local s2 = trim(rTarget.sName);
		return (s1 ~= "") and (s1 == s2);
	end
	return false;
end

local function isFriendlyFire(rSource, rTarget)
	if not (rSource and rTarget) then
		return false;
	end
	if isSameActor(rSource, rTarget) then
		return true;
	end
	local sSrcFac = getActorFaction(rSource);
	local sTgtFac = getActorFaction(rTarget);
	return (sSrcFac == sTgtFac) and ((sSrcFac == "friend") or (sSrcFac == "foe"));
end

local function isActorPC(rActor)
	if not rActor then
		return false;
	end
	if ActorManager and ActorManager.isPC then
		local bOk, bPC = pcall(ActorManager.isPC, rActor);
		if bOk and bPC ~= nil then
			return bPC == true;
		end
	end
	return rActor.bPC == true;
end

local function isActorVisible(rActor)
	if not rActor then
		return true;
	end
	if ActorManager and ActorManager.isVisible then
		local bOk, bVis = pcall(ActorManager.isVisible, rActor);
		if bOk and bVis ~= nil then
			return bVis == true;
		end
	end
	return true;
end

local function actorInvolvesFriendly(rSource, rTarget)
	if (not rSource) or isActorFriend(rSource) then
		return true;
	end
	if (not rTarget) or isActorFriend(rTarget) then
		return true;
	end
	return false;
end

local function getShowResultToPlayer(rSource, rTarget)
	if ActionsManager and ActionsManager.getShowResultToPlayer then
		local bOk, bRes = pcall(ActionsManager.getShowResultToPlayer, rSource, rTarget);
		if bOk and bRes ~= nil then
			return bRes == true;
		end
	end

	local bFriendAny = actorInvolvesFriendly(rSource, rTarget);
	local bFriendOnly = ((not rSource) or isActorFriend(rSource)) and ((not rTarget) or isActorFriend(rTarget));
	local sOptSHRR = "";
	if OptionsManager and OptionsManager.getOption then
		local bOkOpt, sVal = pcall(OptionsManager.getOption, "SHRR");
		if bOkOpt then
			sOptSHRR = tostring(sVal or "");
		end
	end

	local bShow = true;
	if sOptSHRR == "off" then
		bShow = false;
	elseif sOptSHRR == "pc" then
		bShow = bFriendAny;
	elseif sOptSHRR == "pconly" then
		bShow = bFriendOnly;
	end

	if bShow and rTarget and not isActorVisible(rTarget) then
		bShow = false;
	end
	return bShow;
end

local function sanitizeTagsForPlayer(sTags)
	local aKeep = {};
	for sTag in tostring(sTags or ""):gmatch("%b[]") do
		if not (sTag:find("^%[DEF EFFECTS") or sTag == "[CONVERTED TO CRIT]" or sTag == "[OUT OF RANGE]"
			or sTag == "[EVASION]" or sTag == "[AVOIDANCE]" or sTag == "[RESISTED]"
			or sTag == "[IMMUNE]" or sTag == "[VULNERABLE]" or sTag:find("^%[TEMP ABSORBED")) then
			table.insert(aKeep, sTag);
		end
	end
	return table.concat(aKeep, " ");
end

local function deliverActionCardOOB(rSource, rVisTarget, rRoll, msgHost, fnHandler)
	local bSecret = (msgHost.sSecret == "1");
	local bTower = (type(rRoll) == "table" and rRoll.bTower == true);
	local bIsActionCard = (msgHost.type == OOB_ATTACK_CARD or msgHost.type == OOB_ACTION_CARD);
	local bIsHost = (Session and Session.IsHost == true);

	local function sendToHostOnly(msg)
		if bIsHost then
			return fnHandler(msg);
		elseif Comm and Comm.deliverOOBMessage then
			Comm.deliverOOBMessage(msg, "");
			return nil;
		else
			return fnHandler(msg);
		end
	end

	local function sendToPlayers(msg)
		if not (Comm and Comm.deliverOOBMessage) then
			if not bIsHost then
				fnHandler(msg);
			end
			return;
		end
		if bIsHost then
			if User and User.getActiveUsers then
				local bOkU, tUsers = pcall(User.getActiveUsers);
				if bOkU and type(tUsers) == "table" and #tUsers > 0 then
					Comm.deliverOOBMessage(msg, tUsers);
				end
			end
		else
			msg.sForClientsOnly = "1";
			Comm.deliverOOBMessage(msg);
		end
	end

	if bSecret or bTower then
		if bIsActionCard then
			msgHost.sShowResult = "1";
			msgHost.sResultGMOnly = "1";
		end
		return sendToHostOnly(msgHost);
	end

	local bShowToPlayer = getShowResultToPlayer(rSource, rVisTarget);
	if bShowToPlayer then
		local msgPlayer = cloneTable(msgHost);
		if bIsActionCard then
			msgHost.sShowResult = "1";
			msgHost.sResultGMOnly = "0";
			msgPlayer.sShowResult = "1";
			msgPlayer.sResultGMOnly = "0";
			msgPlayer.sTargetAC = "";
			if msgPlayer.sCategory == "table" then
				msgPlayer.sClientSuppressTable = "1";
			end
		end
		local wHost = sendToHostOnly(msgHost);
		sendToPlayers(msgPlayer);
		return wHost;
	end

	if bIsActionCard then
		msgHost.sShowResult = "1";
		msgHost.sResultGMOnly = "1";
		if trim(msgHost.sBadgeIcon) == "" then
			msgHost.sBadgeIcon = "gmdieicon";
		end
	end
	local wHost = sendToHostOnly(msgHost);

	if actorInvolvesFriendly(rSource, rVisTarget) then
		local msgPlayer = cloneTable(msgHost);
		if bIsActionCard then
			msgPlayer.sResult = "";
			msgPlayer.sOutOfRange = "0";
			msgPlayer.sShowResult = "0";
			msgPlayer.sTargetAC = "";
			msgPlayer.sTargetDC = "";
			msgPlayer.sResultGMOnly = "0";
			if not (isSameActor(rSource, rVisTarget) or (isActorFriend(rSource) and isActorFriend(rVisTarget))) then
				msgPlayer.sFriendlyFire = "0";
			end
			msgPlayer.sTags = sanitizeTagsForPlayer(msgHost.sTags);
			if msgPlayer.sBadgeIcon == "gmdieicon" then
				msgPlayer.sBadgeIcon = "";
			end
			if msgPlayer.sCategory == "table" then
				msgPlayer.sClientSuppressTable = "1";
			end
		end
		sendToPlayers(msgPlayer);
	end
	return wHost;
end

local function resolveVisibilityTarget(rSource, rTarget, rRoll, sCategory)
	if (sCategory == "save" or sCategory == "concentration" or sCategory == "systemshock")
		and (trim(rRoll and rRoll.sSource) ~= "") and ActorManager and ActorManager.resolveActor then
		local bOkOrg, rOrigin = pcall(ActorManager.resolveActor, rRoll.sSource);
		if bOkOrg and rOrigin then
			return rOrigin;
		end
	end
	return rTarget;
end

local EFFECT_STATUS_MAP = {
	["EXPIRED"] = "expired",
	["REMOVED"] = "removed",
	["DISABLED"] = "disabled",
	["DEACTIVATED"] = "deactivated",
	["ALREADY EXISTS"] = "exists",
	["STRONGER EFFECT EXISTS"] = "stronger",
	["TARGET IMMUNE"] = "immune",
	["TARGET PARTIALLY IMMUNE"] = "partial_immune",
	["UPDATED"] = "updated",
	["REPLACED SHORTER"] = "updated",
	["REPLACED WEAKER"] = "updated",
	["SINGLE MOD USED"] = "used",
	["ALLOWS SAVE"] = "allowsave",
};

local function findActorByDisplayName(sName)
	local sWant = trim(sName);
	if sWant == "" then
		return nil;
	end
	local aCTNodes = nil;
	if CombatManager and CombatManager.getCombatantNodes then
		local bOk, res = pcall(CombatManager.getCombatantNodes);
		if bOk and type(res) == "table" then
			aCTNodes = res;
		end
	end
	if not aCTNodes then
		return nil;
	end
	for _, nodeCT in pairs(aCTNodes) do
		local rActor = nil;
		if ActorManager and ActorManager.resolveActor then
			local bOkA, resA = pcall(ActorManager.resolveActor, nodeCT);
			if bOkA then rActor = resA; end
		end
		if rActor then
			local sDisp = "";
			if ActorManager.getDisplayName then
				local bOkN, resN = pcall(ActorManager.getDisplayName, rActor);
				if bOkN then sDisp = trim(resN); end
			end
			if sDisp == "" then
				sDisp = trim(rActor.sName);
			end
			if sDisp == sWant then
				return rActor;
			end
		end
	end
	return nil;
end

local function splitEffectClauses(sEffectRaw)
	local sShort = "";
	local sClauses = "";
	local nSemi = sEffectRaw:find(";", 1, true);
	if nSemi then
		sShort = trim(sEffectRaw:sub(1, nSemi - 1));
		sClauses = trim(sEffectRaw:sub(nSemi + 1));
	else
		sShort = trim(sEffectRaw);
	end
	if sShort:sub(-1) == "*" then
		sShort = trim(sShort:sub(1, -2));
	end
	return sShort, sClauses;
end

function parseEffectMessage(sRawText, sMsgIcon)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean == "" then
		return nil;
	end
	sClean = sClean:gsub("\r\n", "\n"):gsub("\r", "\n");

	local sEffBracket, sRest = sClean:match("^Effect%s*(%b[])(.*)$");
	if sEffBracket then
		local sEffInner = trim(sEffBracket:sub(2, -2));
		if sEffInner:sub(1, 1) == "'" then
			sEffInner = sEffInner:sub(2);
			if sEffInner:sub(-1) == "'" then
				sEffInner = sEffInner:sub(1, -2);
			end
			sEffInner = trim(sEffInner);
		end
		local sShortEffect, sEffectClauses = splitEffectClauses(sEffInner);
		sRest = trim(sRest);

		local sStatus = "effect";
		local sTarget = "";
		local sSource = "";
		local sExtraDetail = "";
		local sNextEffect = "";

		local sToTgt, sTailTo = sRest:match("^%->%s*%[to%s+([^%]]+)%](.*)$");
		if sToTgt then
			sStatus = "applied";
			sTarget = trim(sToTgt);
			sSource = trim((sTailTo or ""):match("%[by%s+([^%]]+)%]") or "");
		else
			local sRightBracket, sTailRight = sRest:match("^%->%s*(%b[])(.*)$");
			if sRightBracket then
				local sRightInner = trim(sRightBracket:sub(2, -2));
				local sTail = sTailRight or "";
				sTarget = trim(sTail:match("%[on%s+([^%]]+)%]") or "");
				sSource = trim(sTail:match("%[by%s+([^%]]+)%]") or "");
				local sStrippedTail = sTail:gsub("%[on%s+[^%]]+%]", ""):gsub("%[by%s+[^%]]+%]", "");
				local aExtra = {};
				for sBrk in sStrippedTail:gmatch("%b[]") do
					local sIn = trim(sBrk:sub(2, -2));
					if sIn ~= "" then
						table.insert(aExtra, sIn);
					end
				end
				sExtraDetail = table.concat(aExtra, "; ");

				local sMapped = EFFECT_STATUS_MAP[sRightInner:upper()];
				if sMapped then
					sStatus = sMapped;
				else
					sStatus = "transition";
					sNextEffect = sRightInner;
				end
			else
				sTarget = trim(sRest:match("%[on%s+([^%]]+)%]") or "");
				sSource = trim(sRest:match("%[by%s+([^%]]+)%]") or "");
			end
		end

		return {
			sStatus = sStatus,
			sEffectRaw = sEffInner,
			sShortEffect = sShortEffect,
			sEffectClauses = sEffectClauses,
			sTarget = sTarget,
			sSource = sSource,
			sExtraDetail = sExtraDetail,
			sNextEffect = sNextEffect,
		};
	end

	local sIconLow = trim(sMsgIcon):lower();
	if (sIconLow == "action_effect") and (sClean:find("^%[EFFECT%]") ~= nil) then
		local sBody = trim(sClean:gsub("^%[EFFECT%]%s*", ""));
		local sShortEffect, sEffectClauses = splitEffectClauses(sBody);
		return {
			sStatus = "untargeted",
			sEffectRaw = sBody,
			sShortEffect = sShortEffect,
			sEffectClauses = sEffectClauses,
			sTarget = "",
			sSource = "",
			sExtraDetail = "",
			sNextEffect = "",
		};
	end

	return nil;
end

local function extractStepDice(aRawDice)
	local aDice = {};
	for _, d in ipairs(aRawDice or {}) do
		if type(d) == "table" then
			table.insert(aDice, {
				sType = tostring(d.type or "d"),
				nVal = tonumber(d.value) or tonumber(d.result) or 0,
				bDropped = (d.dropped == true),
				sColor = tostring(d.iconcolor or ""),
				sIcon = tostring(d.icon or ""),
			});
		end
	end
	return aDice;
end

local function previewTableRoll(rRoll, nTotal)
	local tOut = {
		bHasDB = false,
		bHasSubtables = false,
		aSubtablePaths = {},
		nExpectedChatLines = 0,
	};
	if not (type(rRoll) == "table" and trim(rRoll.sNodeTable) ~= ""
			and TableManager and TableManager.getResults and DB and DB.findNode) then
		return tOut;
	end
	local bOk, nodeTable = pcall(DB.findNode, rRoll.sNodeTable);
	if (not bOk) or (not nodeTable) then
		return tOut;
	end
	tOut.bHasDB = true;
	local nColumn = 0;
	local sDesc = tostring(rRoll.sDesc or "");
	local sCol = sDesc:match("^%[%w+%]%s+[^%[]+%[(%d+)%s+%-");
	if sCol then
		nColumn = tonumber(sCol) or 0;
	end
	local bOkRes, aResults = pcall(TableManager.getResults, nodeTable, nTotal, nColumn);
	if (not bOkRes) or type(aResults) ~= "table" then
		return tOut;
	end
	local sOutput = trim(rRoll.sOutput):lower();
	local bChatOutput = (sOutput == "" or sOutput == "chat");
	for _, v in ipairs(aResults) do
		if type(v) == "table" then
			local sClass = trim(v.sClass);
			local sRec = trim(v.sRecord);
			local sTxt = trim(v.sText);
			local aRowSubtables = {};
			if sClass == "table" and sRec ~= "" then
				table.insert(aRowSubtables, sRec);
			end
			if sTxt ~= "" and TableManager.findTable then
				for sTag in sTxt:gmatch("%[([^%]]+)%]") do
					local bIsMath = false;
					local sPot = sTag:match("^(.+)x$") or sTag;
					if DiceManager and DiceManager.isDiceMathString then
						local bOkDM, bDM = pcall(DiceManager.isDiceMathString, sPot);
						if bOkDM and bDM then
							bIsMath = true;
						end
					end
					if not bIsMath then
						local bOkTbl, nodeSub = pcall(TableManager.findTable, sTag);
						if bOkTbl and nodeSub and DB.getPath then
							local bOkP, sSubPath = pcall(DB.getPath, nodeSub);
							if bOkP and trim(sSubPath) ~= "" then
								table.insert(aRowSubtables, trim(sSubPath));
							end
						end
					end
				end
			end
			for _, sSubPath in ipairs(aRowSubtables) do
				tOut.bHasSubtables = true;
				table.insert(tOut.aSubtablePaths, sSubPath);
			end
			if bChatOutput and (sTxt ~= "" or (sClass ~= "" and sClass ~= "table")) then
				tOut.nExpectedChatLines = tOut.nExpectedChatLines + 1;
			end
		end
	end
	return tOut;
end

function computeTableFinalSummary(aSteps, sRootLabel, sOutput, aShortcuts)
	local aLeafTexts = {};
	local aLeafSteps = {};
	for _, st in ipairs(aSteps or {}) do
		local sTxt = trim(st.sText);
		if (not st.bHasSubtables) and sTxt ~= "" then
			table.insert(aLeafTexts, sTxt);
			table.insert(aLeafSteps, st);
		end
	end
	if #aLeafTexts == 0 then
		for i = #(aSteps or {}), 1, -1 do
			local st = aSteps[i];
			local sTxt = trim(st.sText);
			if sTxt ~= "" then
				table.insert(aLeafTexts, sTxt);
				table.insert(aLeafSteps, st);
				break;
			end
		end
	end

	local sFinal = table.concat(aLeafTexts, "; ");
	if sFinal == "" and #(aShortcuts or {}) > 0 then
		sFinal = trim(aShortcuts[1].sDesc or aShortcuts[1].description or "");
	end
	if sFinal == "" then
		local sOutLow = trim(sOutput):lower();
		local sLbl = trim(sRootLabel);
		if sOutLow == "story" and sLbl ~= "" then
			sFinal = "Story: " .. sLbl;
		elseif sOutLow == "parcel" and sLbl ~= "" then
			sFinal = "Parcel: " .. sLbl;
		elseif sOutLow == "encounter" and sLbl ~= "" then
			sFinal = "Encounter: " .. sLbl;
		end
	end

	local nTotal = 0;
	local sExpr = "d20";
	local aDice = {};
	local tBadgeStep = (#aLeafSteps == 1) and aLeafSteps[1] or (aSteps and aSteps[1]);
	if tBadgeStep then
		nTotal = tonumber(tBadgeStep.nTotal) or 0;
		sExpr = tostring(tBadgeStep.sExpr or "d20");
		if type(tBadgeStep.aDice) == "table" then
			aDice = tBadgeStep.aDice;
		end
	end
	return sFinal, nTotal, sExpr, aDice;
end

local function mergeLinkList(aDst, aSrc)
	local tSeen = {};
	for _, l in ipairs(aDst) do
		tSeen[tostring(l.sClass or "") .. "|" .. tostring(l.sRecord or "") .. "|" .. tostring(l.sDesc or "")] = true;
	end
	for _, l in ipairs(aSrc or {}) do
		local sKey = tostring(l.sClass or "") .. "|" .. tostring(l.sRecord or "") .. "|" .. tostring(l.sDesc or "");
		if not tSeen[sKey] then
			tSeen[sKey] = true;
			table.insert(aDst, l);
		end
	end
end

-- Display-only actor for a roll's card header. Like CoreRPG's createActionMessage: a player's roll with no actor
-- (e.g. a loose die from the dice tray) is shown as that player's active character, not their username.
local function getDisplayActorForRoll(rSource)
	if rSource then
		return rSource;
	end
	if Session and (not Session.IsHost) and ActorManager and ActorManager.getActiveActor then
		local bOk, rActive = pcall(ActorManager.getActiveActor);
		if bOk and rActive then
			return rActive;
		end
	end
	return nil;
end

local function buildActorHeaderForRoll(rSource, rRoll, bSecret)
	local sSender = "";
	if rSource and ChatIdentityManager and ChatIdentityManager.getSenderDisplayName then
		local bOkName, s = pcall(ChatIdentityManager.getSenderDisplayName, getDisplayActorForRoll(rSource), rRoll and rRoll.sUser);
		if bOkName then sSender = trim(s); end
	end
	if sSender == "" and type(rSource) == "table" then
		sSender = trim(rSource.sName);
	end
	if sSender == "" then
		if Session and Session.IsHost then
			if ChatIdentityManager and ChatIdentityManager.getGMIdentity then
				local bOkGM, s = pcall(ChatIdentityManager.getGMIdentity);
				if bOkGM then sSender = trim(s); end
			end
			if sSender == "" then sSender = "GM"; end
		elseif User and User.getUsername then
			sSender = trim(User.getUsername());
		end
	end

	local sAssetType, sAssetName = extractActorAsset(getDisplayActorForRoll(rSource));
	local sBadgeIcon = "";
	if rRoll and rRoll.bTower then
		sBadgeIcon = "dicetower_icon";
	elseif bSecret then
		sBadgeIcon = "gmdieicon";
	end
	return sSender, sAssetType, sAssetName, sBadgeIcon;
end

local function prunePendingTables(nNow)
	for i = #_aPendingTables, 1, -1 do
		if _aPendingTables[i].exp <= nNow then
			table.remove(_aPendingTables, i);
		end
	end
end

local function findAsyncTableParent(sNodeTable, bSecret)
	local nNow = nowSeconds();
	prunePendingTables(nNow);
	if trim(sNodeTable) == "" then
		return nil;
	end
	for _, tPending in ipairs(_aPendingTables) do
		if tPending.bSecret == bSecret then
			for idx, sPath in ipairs(tPending.aExpectedSubtables or {}) do
				if sPath == trim(sNodeTable) then
					table.remove(tPending.aExpectedSubtables, idx);
					return tPending;
				end
			end
		end
	end
	return nil;
end

function onResolveAction(rSource, rTarget, rRoll)
	if not isEnabled() then
		return _fOrigResolveAction(rSource, rTarget, rRoll);
	end
	local bIsTableRoll = (type(rRoll) == "table")
		and ((trim(rRoll.sType):lower() == "table") or (trim(rRoll.sDesc):find("^%[TABLE%]") ~= nil));

	if bIsTableRoll then
		local bHasDie = false;
		if type(rRoll.aDice) == "table" then
			for _, d in ipairs(rRoll.aDice) do
				if type(d) == "table" then
					bHasDie = true;
					break;
				end
			end
		end
		if not bHasDie then
			return _fOrigResolveAction(rSource, rTarget, rRoll);
		end

		local tStep = nil;
		local tPrevStep = nil;
		local tAsyncParent = nil;
		local bPrepOk, prepErr = pcall(function()
			local sRawDesc = trim(rRoll.sDesc);
			local sTableName = parsePrimaryLabel(sRawDesc, rRoll);
			local nTotal = tonumber(rRoll.nTotal) or computeRollTotal(rRoll);
			local nMod = tonumber(rRoll.nMod) or 0;
			local sExpr = formatDiceExpression(rRoll.aDice, nMod);
			local bSecret = isRollSecret(rRoll);
			local sOutput = trim(rRoll.sOutput):lower();
			local tPreview = previewTableRoll(rRoll, nTotal);

			tStep = {
				sTable = sTableName,
				sNodeTable = trim(rRoll.sNodeTable),
				sExpr = sExpr,
				nTotal = nTotal,
				nMod = nMod,
				aDice = extractStepDice(rRoll.aDice),
				sRawDesc = sRawDesc,
				bHasDB = tPreview.bHasDB,
				bHasSubtables = tPreview.bHasSubtables,
				aSubtablePaths = tPreview.aSubtablePaths,
				nExpectedChatLines = tPreview.nExpectedChatLines,
				aResults = {},
				sText = "",
			};

			_nTableDepth = _nTableDepth + 1;
			if _nTableDepth == 1 then
				tAsyncParent = findAsyncTableParent(tStep.sNodeTable, bSecret);
				local sSender, sAssetType, sAssetName, sBadgeIcon = buildActorHeaderForRoll(rSource, rRoll, bSecret);
				_tTableSession = {
					sSender = sSender,
					sTime = defaultTimestamp(),
					bSecret = bSecret,
					bTower = (rRoll.bTower == true),
					sOutput = sOutput,
					sAssetType = sAssetType,
					sAssetName = sAssetName,
					sBadgeIcon = sBadgeIcon,
					rSource = rSource,
					rRoll = rRoll,
					aSteps = { tStep },
					tCurrentStep = tStep,
					aShortcuts = {},
				};
			else
				if _tTableSession then
					tPrevStep = _tTableSession.tCurrentStep;
					if tPrevStep then
						tPrevStep.bHasSubtables = true;
					end
					table.insert(_tTableSession.aSteps, tStep);
					_tTableSession.tCurrentStep = tStep;
				end
			end
		end);
		if not bPrepOk then
			logError("onResolveAction.tablePrep", prepErr);
		end

		local aResults = nil;
		local bOrigOk, origErr = pcall(function()
			aResults = { _fOrigResolveAction(rSource, rTarget, rRoll) };
		end);

		if _nTableDepth > 0 then
			_nTableDepth = _nTableDepth - 1;
			if _tTableSession and _nTableDepth > 0 then
				_tTableSession.tCurrentStep = tPrevStep;
			end
		end

		local bFinOk, finErr = pcall(function()
			if _nTableDepth == 0 and _tTableSession then
				local tSess = _tTableSession;
				_tTableSession = nil;

				for _, st in ipairs(tSess.aSteps) do
					local aTexts = {};
					for _, rRes in ipairs(st.aResults) do
						if trim(rRes.sText) ~= "" then
							table.insert(aTexts, trim(rRes.sText));
						end
					end
					st.sText = table.concat(aTexts, "; ");
				end

				if tAsyncParent and tAsyncParent.wCard then
					if tAsyncParent.wCard.appendTableSteps then
						tAsyncParent.wCard.appendTableSteps(tSess.aSteps, tSess.aShortcuts);
					end
					local nBaseIdx = tAsyncParent.nTotalSteps or 0;
					tAsyncParent.nTotalSteps = nBaseIdx + #tSess.aSteps;
					for i, st in ipairs(tSess.aSteps) do
						local nRem = (st.nExpectedChatLines or 0) - #(st.aResults or {});
						for _ = 1, math.max(0, nRem) do
							table.insert(tAsyncParent.aPendingSlots, { nStepIdx = nBaseIdx + i });
						end
						for _, sp in ipairs(st.aSubtablePaths or {}) do
							local bFoundStep = false;
							for j = i + 1, #tSess.aSteps do
								if tSess.aSteps[j].sNodeTable == sp then
									bFoundStep = true;
									break;
								end
							end
							if not bFoundStep then
								table.insert(tAsyncParent.aExpectedSubtables, sp);
							end
						end
					end
					tAsyncParent.exp = nowSeconds() + 4;
					return;
				end

				local tRoot = tSess.aSteps[1] or {};
				local sFinalResult, nBadgeTotal, sBadgeExpr, aBadgeDice = computeTableFinalSummary(
					tSess.aSteps,
					tRoot.sTable or "",
					tSess.sOutput or "",
					tSess.aShortcuts or {}
				);
				local msgOOB = {
					type = OOB_ACTION_CARD,
					sCategory = "table",
					sRollType = "table",
					sSender = tSess.sSender,
					sTime = tSess.sTime,
					sTarget = "",
					sLabel = tostring(tRoot.sTable or ""),
					sRange = "",
					sSaveSource = "",
					sSaveOrigin = "",
					sTargetDC = "",
					sDamageTypes = "",
					sResult = "",
					sOutOfRange = "0",
					sFriendlyFire = "0",
					sShowResult = "1",
					sResultGMOnly = "0",
					sTargetAC = "",
					sTags = "",
					sRawDesc = tostring(tRoot.sRawDesc or ""),
					sTargetLine = "",
					sExpr = sBadgeExpr,
					sTotal = tostring(nBadgeTotal),
					sMod = tostring(tRoot.nMod or 0),
					sSecret = tSess.bSecret and "1" or "0",
					sTower = tSess.bTower and "1" or "0",
					sAssetType = tSess.sAssetType,
					sAssetName = tSess.sAssetName,
					sBadgeIcon = tSess.sBadgeIcon,
					sTableResult = sFinalResult,
					sTableOutput = tostring(tSess.sOutput or ""),
					sTableStepCount = tostring(#tSess.aSteps),
					sLinkCount = tostring(#tSess.aShortcuts),
					sDieCount = tostring(#aBadgeDice),
				};

				for j, sd in ipairs(aBadgeDice) do
					msgOOB["sDie" .. j .. "Type"] = tostring(sd.sType or "d");
					msgOOB["sDie" .. j .. "Val"] = tostring(sd.nVal or 0);
					msgOOB["sDie" .. j .. "Drop"] = sd.bDropped and "1" or "0";
					msgOOB["sDie" .. j .. "Color"] = tostring(sd.sColor or "");
					msgOOB["sDie" .. j .. "Icon"] = tostring(sd.sIcon or "");
				end

				for i, st in ipairs(tSess.aSteps) do
					msgOOB["sTableStep" .. i .. "Table"] = tostring(st.sTable or "");
					msgOOB["sTableStep" .. i .. "Expr"] = tostring(st.sExpr or "d20");
					msgOOB["sTableStep" .. i .. "Total"] = tostring(st.nTotal or 0);
					msgOOB["sTableStep" .. i .. "Text"] = tostring(st.sText or "");
					msgOOB["sTableStep" .. i .. "Sub"] = st.bHasSubtables and "1" or "0";
					msgOOB["sTableStep" .. i .. "DiceCount"] = tostring(#(st.aDice or {}));
					for j, sd in ipairs(st.aDice or {}) do
						local sPfx = "sTableStep" .. i .. "D" .. j;
						msgOOB[sPfx .. "Type"] = tostring(sd.sType or "d");
						msgOOB[sPfx .. "Val"] = tostring(sd.nVal or 0);
						msgOOB[sPfx .. "Drop"] = sd.bDropped and "1" or "0";
						msgOOB[sPfx .. "Color"] = tostring(sd.sColor or "");
						msgOOB[sPfx .. "Icon"] = tostring(sd.sIcon or "");
					end
				end

				for i, tLink in ipairs(tSess.aShortcuts) do
					msgOOB["sLink" .. i .. "Class"] = tostring(tLink.sClass or "");
					msgOOB["sLink" .. i .. "Record"] = tostring(tLink.sRecord or "");
					msgOOB["sLink" .. i .. "Desc"] = tostring(tLink.sDesc or "");
				end

				local wCreated = deliverActionCardOOB(tSess.rSource, nil, tSess.rRoll, msgOOB, handleActionCardOOB);
				if wCreated then
					local aPendingSlots = {};
					local aExpectedSubtables = {};
					local bHasAnyDB = false;
					local nTotalCaptured = 0;
					for i, st in ipairs(tSess.aSteps) do
						if st.bHasDB then bHasAnyDB = true; end
						nTotalCaptured = nTotalCaptured + #(st.aResults or {});
						local nRem = (st.nExpectedChatLines or 0) - #(st.aResults or {});
						for _ = 1, math.max(0, nRem) do
							table.insert(aPendingSlots, { nStepIdx = i });
						end
						for _, sp in ipairs(st.aSubtablePaths or {}) do
							local bMatchedSync = false;
							for j = i + 1, #tSess.aSteps do
								if tSess.aSteps[j].sNodeTable == sp then
									bMatchedSync = true;
									break;
								end
							end
							if not bMatchedSync then
								table.insert(aExpectedSubtables, sp);
							end
						end
					end
					if (#aPendingSlots == 0) and (not bHasAnyDB) and tSess.bSecret and (nTotalCaptured == 0)
							and ((tSess.sOutput or "") == "" or tSess.sOutput == "chat") and (#tSess.aSteps > 0) then
						table.insert(aPendingSlots, { nStepIdx = #tSess.aSteps });
					end
					if (#aPendingSlots > 0) or (#aExpectedSubtables > 0) or (tSess.bSecret and (tSess.sOutput or "") ~= "" and #(tSess.aShortcuts or {}) == 0) then
						prunePendingTables(nowSeconds());
						table.insert(_aPendingTables, {
							wCard = wCreated,
							bSecret = tSess.bSecret,
							sOutput = tSess.sOutput or "",
							nTotalSteps = #tSess.aSteps,
							aPendingSlots = aPendingSlots,
							aExpectedSubtables = aExpectedSubtables,
							exp = nowSeconds() + 4,
						});
					end
				end
			end
		end);
		if not bFinOk then
			_tTableSession = nil;
			_nTableDepth = 0;
			logError("onResolveAction.tableFinish", finErr);
		end
		if not bOrigOk then
			error(origErr);
		end
		local fnUnpack = unpack or table.unpack;
		return fnUnpack(aResults or {});
	end

	_nResolveDepth = _nResolveDepth + 1;
	local aResults = {};
	local bOrigOk, origErr = pcall(function()
		aResults = { _fOrigResolveAction(rSource, rTarget, rRoll) };
	end);
	_nResolveDepth = math.max(0, _nResolveDepth - 1);
	if not bOrigOk then
		error(origErr);
	end
	local bOk, err = pcall(function()
		if type(rRoll) ~= "table" then
			return;
		end
		local bHasDie = false;
		if type(rRoll.aDice) == "table" then
			for _, d in ipairs(rRoll.aDice) do
				if type(d) == "table" then
					bHasDie = true;
					break;
				end
			end
		end
		local sPreCat = classifyRoll(rRoll);
		if (not bHasDie) and (sPreCat == "generic") then
			return;
		end

		local sSender = "";
		if rSource and ChatIdentityManager and ChatIdentityManager.getSenderDisplayName then
			local bOkName, s = pcall(ChatIdentityManager.getSenderDisplayName, getDisplayActorForRoll(rSource), rRoll.sUser);
			if bOkName then sSender = trim(s); end
		end
		if sSender == "" and type(rSource) == "table" then
			sSender = trim(rSource.sName);
		end
		if sSender == "" then
			if Session and Session.IsHost then
				if ChatIdentityManager and ChatIdentityManager.getGMIdentity then
					local bOkGM, s = pcall(ChatIdentityManager.getGMIdentity);
					if bOkGM then sSender = trim(s); end
				end
				if sSender == "" then sSender = "GM"; end
			elseif User and User.getUsername then
				sSender = trim(User.getUsername());
			end
		end

		local sRawDesc = trim(rRoll.sDesc);
		local sTargetName = "";
		local sTargetLine = "";
		if rTarget and ActorManager and ActorManager.getDisplayName then
			local bOkTgt, sTgt = pcall(ActorManager.getDisplayName, rTarget);
			if bOkTgt and trim(sTgt) ~= "" then
				sTargetName = trim(sTgt);
				sTargetLine = "[at " .. sTargetName .. "]";
			end
		elseif rTarget and type(rTarget) == "table" and trim(rTarget.sName) ~= "" then
			sTargetName = trim(rTarget.sName);
			sTargetLine = "[at " .. sTargetName .. "]";
		end

		local sRollType = tostring(rRoll.sType or "number");
		local sCategory = classifyRoll(rRoll);
		local nTotal = tonumber(rRoll.nTotal) or computeRollTotal(rRoll);
		local nEffectiveMod = (tonumber(rRoll.nMod) or 0) + (tonumber(rRoll.nAtkEffectsBonus) or 0);
		local sExpr = formatDiceExpression(rRoll.aDice, nEffectiveMod);
		local tParsed = parseRollDetails(rRoll, sCategory, nTotal);
		local bSecret = isRollSecret(rRoll);
		if (sCategory == "concentration") and Session and Session.IsHost and isActorPC(rSource) and (not rRoll.bSecret) and (not rRoll.bTower) then
			bSecret = false;
		end

		local sAssetType, sAssetName = extractActorAsset(getDisplayActorForRoll(rSource));
		local sBadgeIcon = "";
		if rRoll.bTower then
			sBadgeIcon = "dicetower_icon";
		elseif bSecret then
			sBadgeIcon = "gmdieicon";
		end

		local rVisTarget = resolveVisibilityTarget(rSource, rTarget, rRoll, sCategory);
		local sSaveOrigin = "";
		if (sCategory == "save") and rVisTarget then
			if ActorManager and ActorManager.getDisplayName then
				local bOkOrgName, sOrgName = pcall(ActorManager.getDisplayName, rVisTarget);
				if bOkOrgName then sSaveOrigin = trim(sOrgName); end
			end
			if (sSaveOrigin == "") and type(rVisTarget) == "table" then
				sSaveOrigin = trim(rVisTarget.sName);
			end
		end

		local bFriendlyFire = ((sCategory == "attack") or (sCategory == "damage") or (sCategory == "save")) and isFriendlyFire(rSource, rVisTarget);
		local sOOBType = (sCategory == "attack") and OOB_ATTACK_CARD or OOB_ACTION_CARD;
		local msgOOB = {
			type = sOOBType,
			sCategory = sCategory,
			sRollType = sRollType,
			sSender = sSender,
			sTime = defaultTimestamp(),
			sTarget = sTargetName,
			sLabel = tParsed.sLabel,
			sRange = tParsed.sRange,
			sSaveSource = tParsed.sSaveSource,
			sSaveOrigin = sSaveOrigin,
			sTargetDC = tParsed.sTargetDC,
			sDamageTypes = tParsed.sDamageTypes,
			sResult = tParsed.sResult,
			sOutOfRange = rRoll.bOutOfRange and "1" or "0",
			sFriendlyFire = bFriendlyFire and "1" or "0",
			sShowResult = "1",
			sResultGMOnly = "0",
			sTargetAC = (sCategory == "attack" and rRoll.nDefenseVal ~= nil) and tostring(rRoll.nDefenseVal) or "",
			sTags = extractRollTags(rRoll),
			sRawDesc = sRawDesc,
			sTargetLine = sTargetLine,
			sExpr = sExpr,
			sTotal = tostring(nTotal),
			sMod = tostring(nEffectiveMod),
			sSecret = bSecret and "1" or "0",
			sTower = rRoll.bTower and "1" or "0",
			sAssetType = sAssetType,
			sAssetName = sAssetName,
			sBadgeIcon = sBadgeIcon,
			sDieCount = tostring(#rRoll.aDice),
		};

		local nDieIdx = 0;
		for _, d in ipairs(rRoll.aDice) do
			if type(d) == "table" then
				nDieIdx = nDieIdx + 1;
				local nVal = tonumber(d.value) or tonumber(d.result) or 0;
				msgOOB["sDie" .. nDieIdx .. "Type"] = tostring(d.type or "d");
				msgOOB["sDie" .. nDieIdx .. "Val"] = tostring(nVal);
				msgOOB["sDie" .. nDieIdx .. "Drop"] = d.dropped and "1" or "0";
				msgOOB["sDie" .. nDieIdx .. "Color"] = tostring(d.iconcolor or "");
				msgOOB["sDie" .. nDieIdx .. "Icon"] = tostring(d.icon or "");
			end
		end
		msgOOB.sDieCount = tostring(nDieIdx);

		deliverActionCardOOB(rSource, rVisTarget, rRoll, msgOOB, handleActionCardOOB);
	end);
	if not bOk then
		logError("onResolveAction", err);
	end
	local fnUnpack = unpack or table.unpack;
	return fnUnpack(aResults);
end

function parseApplyBanner(sRawText)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean == "" then
		return nil;
	end
	local aLines = {};
	for sLine in sClean:gmatch("[^\r\n]+") do
		local st = trim(sLine);
		if st ~= "" then
			table.insert(aLines, st);
		end
	end
	local sFirstLine = aLines[1] or "";
	local sLower = sFirstLine:lower();
	local sBannerCat = nil;
	if sLower:find("^%[damage") then
		sBannerCat = "damage";
	elseif sLower:find("^%[heal") then
		sBannerCat = "heal";
	elseif sLower:find("^%[temporary hit points") then
		sBannerCat = "temphp";
	elseif sLower:find("^%[recovery") then
		sBannerCat = "recovery";
	elseif sLower:find("^%[save") then
		sBannerCat = "save";
	elseif sLower:find("^%[concentration") then
		sBannerCat = "concentration";
	elseif sLower:find("^%[system shock") then
		sBannerCat = "systemshock";
	elseif sLower:find("^%[attack") then
		sBannerCat = "attack";
	else
		return nil;
	end

	local sDC = sFirstLine:match("%[vs DC (%d+)%]");
	local sNoDC = trim(sFirstLine:gsub("%s*%[vs DC %d+%]", ""));
	local nApplied = tonumber(sNoDC:match("%[(%d+)%]%s*$"));

	local sActor = "";
	local sTarget = "";
	local bSeenArrow = false;
	local aNotes = {};
	for i = 2, #aLines do
		local sLine = aLines[i];
		local sTgt = sLine:match("^%->%s*%[([^%]]+)%]");
		if sTgt then
			bSeenArrow = true;
			sTarget = trim(sTgt);
		elseif (sActor == "") and (not bSeenArrow) and sLine:match("^%[[^%]]+%]$")
			and not (sLine == "[SUCCESS]" or sLine == "[FAILURE]" or sLine == "[CRITICAL SUCCESS]"
				or sLine == "[CRITICAL FAILURE]" or sLine == "[HIT]" or sLine == "[MISS]"
				or sLine == "[CRITICAL HIT]" or sLine == "[AUTOMATIC MISS]" or sLine == "[FUMBLE]"
				or sLine == "[OUT OF RANGE]" or sLine == "[HALF]" or sLine == "[MAX]"
				or sLine == "[EVASION]" or sLine == "[AVOIDANCE]" or sLine == "[RESISTED]"
				or sLine == "[IMMUNE]" or sLine == "[VULNERABLE]" or sLine == "[INSTANT DEATH]") then
			sActor = trim(sLine:sub(2, -2));
		else
			table.insert(aNotes, sLine);
		end
	end

	return {
		sCategory = sBannerCat,
		sFirstLine = sFirstLine,
		nApplied = nApplied,
		nDC = sDC or "",
		sActor = sActor,
		sTarget = sTarget,
		aNotes = aNotes,
	};
end

local function buildApplyUpdate(tBanner, tCardData, bSecret)
	local tUpdate = {};
	if bSecret then
		tUpdate.bGMOnly = true;
	end
	if (tBanner.nDC or "") ~= "" then
		tUpdate.sTargetDC = tBanner.nDC;
	end
	if trim(tCardData.sTarget) == "" and trim(tBanner.sTarget) ~= "" then
		tUpdate.sTarget = trim(tBanner.sTarget);
	end
	local aNotes = tBanner.aNotes or {};
	local sNotesStr = table.concat(aNotes, " ");
	if sNotesStr ~= "" then
		tUpdate.sAppliedNotes = sNotesStr;
	end

	for _, sNote in ipairs(aNotes) do
		if sNote == "[CRITICAL SUCCESS]" then
			tUpdate.sResult = "critsuccess";
		elseif sNote == "[CRITICAL FAILURE]" then
			tUpdate.sResult = "critfailure";
		elseif sNote == "[SUCCESS]" then
			tUpdate.sResult = "success";
		elseif sNote == "[FAILURE]" then
			tUpdate.sResult = "failure";
		elseif sNote == "[CRITICAL HIT]" then
			tUpdate.sResult = "crit";
		elseif sNote == "[AUTOMATIC MISS]" or sNote == "[FUMBLE]" then
			tUpdate.sResult = "fumble";
		elseif sNote == "[HIT]" then
			tUpdate.sResult = "hit";
		elseif sNote == "[MISS]" then
			tUpdate.sResult = "miss";
		elseif sNote == "[OUT OF RANGE]" then
			tUpdate.bOutOfRange = true;
		end
	end

	if tBanner.sCategory == "attack" then
		tUpdate.bShowResult = true;
		return tUpdate;
	end

	if tBanner.nApplied ~= nil then
		tUpdate.nApplied = tBanner.nApplied;
		if sNotesStr ~= "" then
			tUpdate.sAppliedLine = tostring(tBanner.nApplied) .. " (" .. sNotesStr .. ")";
		elseif tBanner.nApplied ~= tonumber(tCardData.nTotal) then
			tUpdate.sAppliedLine = tostring(tBanner.nApplied);
		else
			tUpdate.sAppliedLine = tostring(tBanner.nApplied) .. " applied";
		end
	elseif sNotesStr ~= "" then
		tUpdate.sAppliedLine = sNotesStr;
	end

	return tUpdate;
end

local function bannerMatchesCard(tBanner, tData, bAllowTotalMismatch)
	if not (tBanner and tData) then
		return false;
	end
	local sCardCat = tostring(tData.sCategory or "attack"):lower();
	if sCardCat ~= tBanner.sCategory then
		return false;
	end
	local sCardTarget = trim(tData.sTarget):lower();
	local sCardSender = trim(tData.sSender):lower();
	local sBannerTarget = trim(tBanner.sTarget):lower();
	local sBannerActor = trim(tBanner.sActor):lower();
	if tBanner.sCategory == "attack" then
		if (sBannerTarget ~= "") and (sCardTarget ~= "") and (sCardTarget ~= sBannerTarget) then
			return false;
		end
		if (sBannerActor ~= "") and (sCardSender ~= "") and (sCardSender ~= sBannerActor) then
			return false;
		end
		if (not bAllowTotalMismatch) and (tBanner.nApplied ~= nil) and (tonumber(tData.nTotal) ~= nil) and (tonumber(tData.nTotal) ~= tonumber(tBanner.nApplied)) then
			return false;
		end
		return true;
	elseif tBanner.sCategory == "damage" or tBanner.sCategory == "heal" or tBanner.sCategory == "temphp" then
		if sBannerTarget == "" then
			return false;
		end
		if (sCardTarget ~= "") and (sCardTarget ~= sBannerTarget) then
			return false;
		end
		if (sBannerActor ~= "") and (sCardSender ~= "") and (sCardSender ~= sBannerActor) then
			return false;
		end
		return true;
	else
		if (sBannerActor ~= "") and (sCardSender ~= "") and (sCardSender ~= sBannerActor) then
			return false;
		end
		return true;
	end
end

-- True when the banner's own roll card has not been created yet. On the host, FGU applies
-- damage inside ActionsManager.resolveAction, so the banner arrives before our card is built.
-- On clients, the native roll line arrives first (as a placeholder plain card), then the banner,
-- then our card OOB. In both cases the banner must wait for its own card rather than attach to
-- an older card that happens to share the same sender/target.
local ROLL_HEADER_FOR_BANNER = {
	attack = "[ATTACK",
	damage = "[DAMAGE", heal = "[HEAL", temphp = "[HEAL", recovery = "[RECOVERY",
	save = "[SAVE", concentration = "[CONCENTRATION", systemshock = "[SYSTEM SHOCK",
};
local function isOwnRollCardPending(tBanner)
	if _nResolveDepth > 0 then
		return true;
	end
	local sHeader = ROLL_HEADER_FOR_BANNER[tBanner.sCategory];
	if not sHeader then
		return false;
	end
	for i = #_tCards, math.max(1, #_tCards - 2), -1 do
		local tMeta = _tCardMeta[_tCards[i]];
		if tMeta and tMeta.sClass == CLASS_PLAIN then
			local sRaw = trim(tostring(tMeta.sRawText or ""):gsub("^%(GM only%)%s*", ""));
			if (sRaw:sub(1, #sHeader) == sHeader) and (sRaw:find("[\r\n]%->") == nil) then
				return true;
			end
		end
	end
	return false;
end

local function tryAbsorbApplyBanner(sRawText, bSecret)
	local tBanner = parseApplyBanner(sRawText);
	if not tBanner then
		return false;
	end
	local bOwnCardPending = isOwnRollCardPending(tBanner);
	for i = #_tCards, (bOwnCardPending and (#_tCards + 1) or math.max(1, #_tCards - 11)), -1 do
		local w = _tCards[i];
		local tMeta = _tCardMeta[w];
		if tMeta and (tMeta.sClass == CLASS_ATTACK) and (not tMeta.bApplyAbsorbed) and bannerMatchesCard(tBanner, tMeta.tData, false) then
			tMeta.bApplyAbsorbed = true;
			if (tBanner.nApplied ~= nil) or (#(tBanner.aNotes or {}) > 0) then
				local tUpdate = buildApplyUpdate(tBanner, tMeta.tData or {}, bSecret);
				if w.applyOutcomeUpdate then
					w.applyOutcomeUpdate(tUpdate);
				end
			end
			return true;
		end
	end
	if (not bOwnCardPending) and tBanner.sCategory == "attack" then
		-- Mismatched-total fallback ONLY patches unresolved cards (sResult == "") so rapid
		-- consecutive attacks can never overwrite an already-stamped HIT/MISS badge.
		for i = #_tCards, math.max(1, #_tCards - 11), -1 do
			local w = _tCards[i];
			local tMeta = _tCardMeta[w];
			local sCurRes = tMeta and tMeta.tData and trim(tMeta.tData.sResult) or "";
			if tMeta and (tMeta.sClass == CLASS_ATTACK) and (not tMeta.bApplyAbsorbed) and (sCurRes == "") and bannerMatchesCard(tBanner, tMeta.tData, true) then
				tMeta.bApplyAbsorbed = true;
				local tUpdate = buildApplyUpdate(tBanner, tMeta.tData or {}, bSecret);
				if w.applyOutcomeUpdate then
					w.applyOutcomeUpdate(tUpdate);
				end
				return true;
			end
		end
		-- Exact-total reaction flip (e.g. Shield changing HIT -> MISS on the same roll).
		for i = #_tCards, math.max(1, #_tCards - 11), -1 do
			local w = _tCards[i];
			local tMeta = _tCardMeta[w];
			if tMeta and (tMeta.sClass == CLASS_ATTACK) and bannerMatchesCard(tBanner, tMeta.tData, false) then
				tMeta.bApplyAbsorbed = true;
				local tUpdate = buildApplyUpdate(tBanner, tMeta.tData or {}, bSecret);
				if w.applyOutcomeUpdate then
					w.applyOutcomeUpdate(tUpdate);
				end
				return true;
			end
		end
	end
	if (tBanner.sCategory == "heal" or tBanner.sCategory == "damage" or tBanner.sCategory == "temphp")
			and (tBanner.nApplied ~= nil) then
		local sSender = trim(tBanner.sActor) ~= "" and trim(tBanner.sActor) or trim(tBanner.sTarget);
		local sAssetType, sAssetName = "", "";
		local rActor = findActorByDisplayName(sSender);
		if rActor then
			sAssetType, sAssetName = extractActorAsset(rActor);
		end
		local sLabel = trim(tBanner.sFirstLine:gsub("^%[[^%]]+%]%s*", ""):gsub("%s*%[%d+%]%s*$", ""));
		local tUpdate = buildApplyUpdate(tBanner, { nTotal = tBanner.nApplied }, bSecret);
		addCard(CLASS_ATTACK, {
			sCategory = tBanner.sCategory,
			sRollType = tBanner.sCategory,
			sSender = sSender,
			sTime = defaultTimestamp(),
			sTarget = trim(tBanner.sTarget),
			sLabel = sLabel,
			sRawDesc = sRawText,
			sAppliedLine = tUpdate.sAppliedLine or "",
			sAppliedNotes = tUpdate.sAppliedNotes or "",
			nApplied = tBanner.nApplied,
			sExpr = tostring(tBanner.nApplied),
			nTotal = tBanner.nApplied,
			nMod = tBanner.nApplied,
			bShowResult = true,
			bResultGMOnly = bSecret,
			bSecret = bSecret,
			sAssetType = sAssetType,
			sAssetName = sAssetName,
			sBadgeIcon = bSecret and "gmdieicon" or "",
			aDice = {},
			bFromApplyBanner = true,
		}, nil, sRawText);
		return true;
	end
	return false;
end

function handleActionCardOOB(msgOOB)
	if not isEnabled() then
		return nil;
	end
	if type(msgOOB) ~= "table" then
		return nil;
	end
	if (msgOOB.sForClientsOnly == "1") and Session and Session.IsHost then
		return nil;
	end
	local sCategory = trim(msgOOB.sCategory):lower();
	if sCategory == "" then
		sCategory = "attack";
	end
	local sRawDesc = trim(msgOOB.sRawDesc);
	local sNoModDesc = trim(sRawDesc:gsub(" %[MOD:[^]]*%]", ""));
	local sNoMultDesc = trim(sNoModDesc:gsub(" %[MULT:[^]]*%]", ""));
	local sTargetLine = trim(msgOOB.sTargetLine);
	local sLabel = trim(msgOOB.sLabel);
	local sTarget = trim(msgOOB.sTarget);
	local nTotal = tonumber(msgOOB.sTotal) or 0;

	local tRawTexts = {};
	for _, sBase in ipairs({ sRawDesc, sNoModDesc, sNoMultDesc }) do
		if sBase ~= "" then
			tRawTexts[sBase] = true;
			if sTargetLine ~= "" then
				tRawTexts[sBase .. "\n" .. sTargetLine] = true;
			end
		end
	end

	if next(tRawTexts) ~= nil then
		local sPrefix = (sNoMultDesc ~= "") and sNoMultDesc or sNoModDesc;
		local bReplaced = closeMatchingRecentPlainCard(function(tMeta)
			local rt = tMeta.sRawText or "";
			return (tRawTexts[rt] == true) or (sPrefix ~= "" and rt:sub(1, #sPrefix) == sPrefix);
		end);
		if not bReplaced then
			addOneShotSuppression({ rawTexts = tRawTexts, rawPrefix = sPrefix });
		end
	end

	if sCategory == "attack" and (sTarget ~= "" or trim(msgOOB.sResult) ~= "" or msgOOB.sOutOfRange == "1") then
		local bClosedApply = closeMatchingRecentPlainCard(function(tMeta)
			return isApplyAttackBanner(tMeta.sRawText or "", nTotal, sLabel, sTarget);
		end);
		if not bClosedApply then
			addOneShotSuppression({
				applyAttack = true,
				applyLabel = sLabel,
				applyTarget = sTarget,
				applyTotal = nTotal,
			});
		end
	end

	local sRange = trim(msgOOB.sRange):upper();
	local sRangeLabel = "";
	if sRange == "M" then
		sRangeLabel = " (Melee)";
	elseif sRange == "R" then
		sRangeLabel = " (Ranged)";
	elseif sRange ~= "" then
		sRangeLabel = " (" .. sRange .. ")";
	end
	local sWeapon = (sLabel ~= "") and (sLabel .. sRangeLabel) or "";

	local aDice = {};
	local nCount = tonumber(msgOOB.sDieCount) or 0;
	for i = 1, nCount do
		local sType = msgOOB["sDie" .. i .. "Type"];
		if sType then
			table.insert(aDice, {
				sType = sType,
				nVal = tonumber(msgOOB["sDie" .. i .. "Val"]) or 0,
				bDropped = (msgOOB["sDie" .. i .. "Drop"] == "1"),
				sColor = tostring(msgOOB["sDie" .. i .. "Color"] or ""),
				sIcon = tostring(msgOOB["sDie" .. i .. "Icon"] or ""),
			});
		end
	end

	local aTableSteps = nil;
	local aLinks = nil;
	if sCategory == "table" then
		aTableSteps = {};
		local nSteps = tonumber(msgOOB.sTableStepCount) or 0;
		for i = 1, nSteps do
			local aStepDice = {};
			local nStepDice = tonumber(msgOOB["sTableStep" .. i .. "DiceCount"]) or 0;
			for j = 1, nStepDice do
				local sPfx = "sTableStep" .. i .. "D" .. j;
				local sST = msgOOB[sPfx .. "Type"];
				if sST then
					table.insert(aStepDice, {
						sType = sST,
						nVal = tonumber(msgOOB[sPfx .. "Val"]) or 0,
						bDropped = (msgOOB[sPfx .. "Drop"] == "1"),
						sColor = tostring(msgOOB[sPfx .. "Color"] or ""),
						sIcon = tostring(msgOOB[sPfx .. "Icon"] or ""),
					});
				end
			end
			table.insert(aTableSteps, {
				sTable = tostring(msgOOB["sTableStep" .. i .. "Table"] or ""),
				sExpr = tostring(msgOOB["sTableStep" .. i .. "Expr"] or "d20"),
				nTotal = tonumber(msgOOB["sTableStep" .. i .. "Total"]) or 0,
				sText = tostring(msgOOB["sTableStep" .. i .. "Text"] or ""),
				bHasSubtables = (msgOOB["sTableStep" .. i .. "Sub"] == "1"),
				aDice = aStepDice,
			});
		end
		aLinks = {};
		local nLinkCount = tonumber(msgOOB.sLinkCount) or 0;
		for i = 1, nLinkCount do
			local sLClass = tostring(msgOOB["sLink" .. i .. "Class"] or "");
			local sLRec = tostring(msgOOB["sLink" .. i .. "Record"] or "");
			local sLDesc = tostring(msgOOB["sLink" .. i .. "Desc"] or "");
			if sLClass ~= "" or sLRec ~= "" then
				table.insert(aLinks, {
					sClass = sLClass,
					sRecord = sLRec,
					sDesc = sLDesc,
				});
			end
		end
		if msgOOB.sClientSuppressTable == "1" then
			local tSuppressSet = {};
			local sFinalRes = trim(msgOOB.sTableResult);
			if sFinalRes ~= "" then
				tSuppressSet[sFinalRes] = true;
			end
			for _, st in ipairs(aTableSteps) do
				local stTxt = trim(st.sText);
				if stTxt ~= "" then
					tSuppressSet[stTxt] = true;
				end
			end
			for sLineText, _ in pairs(tSuppressSet) do
				local bClosed = closeMatchingRecentPlainCard(function(tMeta)
					return trim(tMeta.sRawText or "") == sLineText;
				end);
				if not bClosed then
					addOneShotSuppression({ rawTexts = { [sLineText] = true } });
				end
			end
		end
	end

	local tCardData = {
		sCategory = sCategory,
		sRollType = tostring(msgOOB.sRollType or sCategory),
		sSender = tostring(msgOOB.sSender or ""),
		sTime = tostring(msgOOB.sTime or defaultTimestamp()),
		sTarget = sTarget,
		sLabel = sLabel,
		sWeapon = sWeapon,
		sSaveSource = tostring(msgOOB.sSaveSource or ""),
		sSaveOrigin = tostring(msgOOB.sSaveOrigin or ""),
		sTargetDC = tostring(msgOOB.sTargetDC or ""),
		sDamageTypes = tostring(msgOOB.sDamageTypes or ""),
		sResult = tostring(msgOOB.sResult or ""),
		bOutOfRange = (msgOOB.sOutOfRange == "1"),
		bShowResult = (msgOOB.sShowResult ~= "0"),
		bResultGMOnly = (msgOOB.sResultGMOnly == "1"),
		bFriendlyFire = (msgOOB.sFriendlyFire == "1"),
		sTargetAC = tostring(msgOOB.sTargetAC or ""),
		sTags = tostring(msgOOB.sTags or ""),
		sRawDesc = sRawDesc,
		sExpr = tostring(msgOOB.sExpr or "d20"),
		nTotal = nTotal,
		nMod = tonumber(msgOOB.sMod) or 0,
		bSecret = (msgOOB.sSecret == "1"),
		sAssetType = tostring(msgOOB.sAssetType or ""),
		sAssetName = tostring(msgOOB.sAssetName or ""),
		sBadgeIcon = tostring(msgOOB.sBadgeIcon or ""),
		sTableResult = tostring(msgOOB.sTableResult or ""),
		sTableOutput = tostring(msgOOB.sTableOutput or ""),
		aTableSteps = aTableSteps,
		aLinks = aLinks,
		aDice = aDice,
	};

	local bRetroAbsorbed = false;
	if sCategory ~= "attack" and sCategory ~= "table" then
		local tRetroBanner = nil;
		local bRetroSecret = false;
		local bClosed = closeMatchingRecentPlainCard(function(tMeta)
			local tb = parseApplyBanner(tMeta.sRawText or "");
			if tb and bannerMatchesCard(tb, tCardData) then
				tRetroBanner = tb;
				bRetroSecret = (tMeta.tData and tMeta.tData.bSecret == true);
				return true;
			end
			return false;
		end, true);
		if bClosed and tRetroBanner then
			bRetroAbsorbed = true;
			if (tRetroBanner.nApplied ~= nil) or (#(tRetroBanner.aNotes or {}) > 0) then
				local tUpd = buildApplyUpdate(tRetroBanner, tCardData, bRetroSecret);
				for k, v in pairs(tUpd) do
					if k == "bGMOnly" then
						if v == true and Session and Session.IsHost and trim(tCardData.sBadgeIcon) == "" then
							tCardData.sBadgeIcon = "gmdieicon";
							tCardData.bResultGMOnly = true;
						end
					elseif v ~= nil and v ~= "" then
						tCardData[k] = v;
					end
				end
			end
		end
	end

	local w = addCard(CLASS_ATTACK, tCardData);
	if w and bRetroAbsorbed and _tCardMeta[w] then
		_tCardMeta[w].bApplyAbsorbed = true;
	end
	return w;
end

function handleAttackCardOOB(msgOOB)
	return handleActionCardOOB(msgOOB);
end

function handleRollCardOOB(msgOOB)
	if not isEnabled() then
		return nil;
	end
	if type(msgOOB) ~= "table" then
		return nil;
	end
	if (msgOOB.sForClientsOnly == "1") and Session and Session.IsHost then
		return nil;
	end
	local sRawDesc = trim(msgOOB.sRawDesc);
	local sTargetLine = trim(msgOOB.sTargetLine);
	local tRawTexts = {};
	if sRawDesc ~= "" then
		tRawTexts[sRawDesc] = true;
		if sTargetLine ~= "" then
			tRawTexts[sRawDesc .. "\n" .. sTargetLine] = true;
		end
	end

	if next(tRawTexts) ~= nil then
		local bReplaced = closeMatchingRecentPlainCard(function(tMeta)
			return tMeta.sRawText and (tRawTexts[tMeta.sRawText] == true);
		end);
		if not bReplaced then
			addOneShotSuppression({ rawTexts = tRawTexts });
		end
	end

	local aDice = {};
	local nCount = tonumber(msgOOB.sDieCount) or 0;
	for i = 1, nCount do
		local sType = msgOOB["sDie" .. i .. "Type"];
		if sType then
			table.insert(aDice, {
				sType = sType,
				nVal = tonumber(msgOOB["sDie" .. i .. "Val"]) or 0,
				bDropped = (msgOOB["sDie" .. i .. "Drop"] == "1"),
				sColor = tostring(msgOOB["sDie" .. i .. "Color"] or ""),
				sIcon = tostring(msgOOB["sDie" .. i .. "Icon"] or ""),
			});
		end
	end

	return addCard(CLASS_ROLL, {
		sSender = tostring(msgOOB.sSender or ""),
		sDescBody = sRawDesc,
		sRawDesc = sRawDesc,
		sTargetLine = sTargetLine,
		sExpr = tostring(msgOOB.sExpr or "dice"),
		nTotal = tonumber(msgOOB.sTotal) or 0,
		nMod = tonumber(msgOOB.sMod) or 0,
		sRollType = tostring(msgOOB.sRollType or "number"),
		sFont = tostring(msgOOB.sFont or "systemfont"),
		bSecret = (msgOOB.sSecret == "1"),
		sAssetType = tostring(msgOOB.sAssetType or ""),
		sAssetName = tostring(msgOOB.sAssetName or ""),
		sBadgeIcon = tostring(msgOOB.sBadgeIcon or ""),
		aDice = aDice,
	});
end

local function extractMsgIconString(msg)
	local sMsgIcon = "";
	if type(msg.icon) == "table" then
		for _, v in ipairs(msg.icon) do
			if trim(v) ~= "" then
				sMsgIcon = trim(v);
				break;
			end
		end
	elseif type(msg.icon) == "string" then
		sMsgIcon = trim(msg.icon);
	end
	return sMsgIcon;
end

function parseXPMessage(sRawText, sMsgIcon)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean == "" then
		return nil;
	end

	local sNum, sUnit, sTarget = sClean:match("^%[([%-%d,]+)%s+([^%]]+)%]%s*%->%s*(.+)$");
	if sNum and sUnit and sTarget then
		local sLocalXP = "xp";
		if Interface and Interface.getString then
			local bOk, sRes = pcall(Interface.getString, "xp");
			if bOk and trim(sRes) ~= "" then
				sLocalXP = trim(sRes):lower();
			end
		end
		local sUnitLow = trim(sUnit):lower();
		if (sUnitLow == "xp") or (sUnitLow == sLocalXP) then
			local nXP = tonumber((sNum:gsub(",", "")));
			if nXP ~= nil then
				return {
					sKind = "pc",
					nXP = nXP,
					sXPText = sNum,
					sTarget = trim(sTarget),
					sRaw = sClean,
				};
			end
		end
	end

	local sPartyPrefix = "";
	if Interface and Interface.getString then
		local bOk, sRes = pcall(Interface.getString, "ps_message_xpaward");
		if bOk and trim(sRes) ~= "" then
			sPartyPrefix = trim(sRes);
		end
	end
	if sPartyPrefix == "" then
		sPartyPrefix = "Awarded XP to the Party.";
	end

	if sClean:sub(1, #sPartyPrefix) == sPartyPrefix then
		local sRest = sClean:sub(#sPartyPrefix + 1);
		local sPartyNum = sRest:match("^%s*%(([%-%d,]+)%)%s*$");
		if sPartyNum then
			local nXP = tonumber((sPartyNum:gsub(",", "")));
			if nXP ~= nil then
				return {
					sKind = "party",
					nXP = nXP,
					sXPText = sPartyNum,
					sSummary = sClean,
					sRaw = sClean,
				};
			end
		end
	end

	return nil;
end

local function parseRestMessage(sRawText, sSender, sFont)
	local sF = trim(sFont):lower();
	if sF ~= "" and sF ~= "systemfont" and sF ~= "narratorfont" then
		return nil;
	end
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean == "" then
		return nil;
	end
	local sKey = sClean:gsub("%.+$", ""):lower();
	local sSpeaker = trim(sSender);

	local function resLow(sResKey, sFallback)
		if Interface and Interface.getString then
			local bOk, sVal = pcall(Interface.getString, sResKey);
			if bOk and trim(sVal) ~= "" then
				return trim(sVal):gsub("%.+$", ""):lower();
			end
		end
		return sFallback;
	end

	local aSpecs = {
		{ sRes = "message_restallshort", sFall = "party taking short rest", sType = "short", bParty = true, sTitle = "SHORT REST", sSub = "The party takes a Short Rest" },
		{ sRes = "message_restalllong", sFall = "party taking long rest", sType = "long", bParty = true, sTitle = "LONG REST", sSub = "The party takes a Long Rest" },
		{ sRes = "message_restallextended", sFall = "party taking extended rest", sType = "long", bParty = true, sTitle = "EXTENDED REST", sSub = "The party takes an Extended Rest" },
		{ sRes = "message_restallovernight", sFall = "party taking overnight rest", sType = "long", bParty = true, sTitle = "OVERNIGHT REST", sSub = "The party takes an Overnight Rest" },
		{ sRes = "message_restshort", sFall = "taking short rest", sType = "short", bParty = false, sTitle = "SHORT REST", sSubVerb = "takes a Short Rest" },
		{ sRes = "message_restlong", sFall = "taking long rest", sType = "long", bParty = false, sTitle = "LONG REST", sSubVerb = "takes a Long Rest" },
		{ sRes = "message_restextended", sFall = "taking extended rest", sType = "long", bParty = false, sTitle = "EXTENDED REST", sSubVerb = "takes an Extended Rest" },
		{ sRes = "message_restovernight", sFall = "taking overnight rest", sType = "long", bParty = false, sTitle = "OVERNIGHT REST", sSubVerb = "takes an Overnight Rest" },
	};

	for _, tSpec in ipairs(aSpecs) do
		local sResTxt = resLow(tSpec.sRes, tSpec.sFall);
		if sKey == tSpec.sFall or sKey == sResTxt then
			local sSub = tSpec.sSub or ((sSpeaker ~= "") and (sSpeaker .. " " .. tSpec.sSubVerb) or sClean);
			return {
				sRestType = tSpec.sType,
				bParty = tSpec.bParty,
				sTitle = tSpec.sTitle,
				sSubtitle = sSub,
				sRaw = sRawText,
			};
		end
	end
	return nil;
end

local function isTableResultMessage(msg, sRawText, aShortcuts, sMsgIcon)
	if type(msg) ~= "table" or trim(msg.sender) ~= "" then
		return false;
	end
	local sFont = trim(msg.font);
	if sFont ~= "" and sFont ~= "systemfont" then
		return false;
	end
	if (sRawText == "") and (#(aShortcuts or {}) == 0) then
		return false;
	end
	if sRawText:sub(1, 6) == "[DECC]:" then
		return false;
	end
	if trim(sMsgIcon) ~= "" then
		return false;
	end
	if parseApplyBanner(sRawText) or parseEffectMessage(sRawText, sMsgIcon) or parseXPMessage(sRawText, sMsgIcon) or parseRestMessage(sRawText, msg.sender, msg.font) then
		return false;
	end
	return true;
end

local function fillShortcutDescriptions(aShortcuts, sRawText)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	for _, tLink in ipairs(aShortcuts or {}) do
		if trim(tLink.sDesc) == "" and sClean ~= "" then
			tLink.sDesc = sClean;
		end
	end
end

local function tryAbsorbTableResult(msg, sRawText, aShortcuts, sMsgIcon)
	if #_aPendingTables == 0 then
		return false;
	end
	prunePendingTables(nowSeconds());
	if not isTableResultMessage(msg, sRawText, aShortcuts, sMsgIcon) then
		return false;
	end
	local bSecret = (msg.secret == true);
	for idx, tPending in ipairs(_aPendingTables) do
		if (tPending.bSecret == bSecret) and (#(tPending.aPendingSlots or {}) > 0) then
			local tSlot = table.remove(tPending.aPendingSlots, 1);
			fillShortcutDescriptions(aShortcuts, sRawText);
			if tPending.wCard and tPending.wCard.absorbTableResult then
				tPending.wCard.absorbTableResult(tSlot.nStepIdx, sRawText, aShortcuts);
			end
			if (#tPending.aPendingSlots == 0) and (#(tPending.aExpectedSubtables or {}) == 0) then
				table.remove(_aPendingTables, idx);
			end
			return true;
		end
	end
	return false;
end

local function normalizeCustomColor(sRaw)
	local s = trim(sRaw):gsub("^#", ""):upper();
	if s == "" then
		return "";
	end
	local sRGB = "";
	if #s == 8 then
		local sAlpha = s:sub(1, 2);
		if sAlpha == "00" then
			return "";
		end
		sRGB = s:sub(3, 8);
	elseif #s == 6 then
		sRGB = s;
	else
		return "";
	end
	if not sRGB:match("^%x%x%x%x%x%x$") then
		return "";
	end
	if sRGB == "000000" then
		return "";
	end
	return sRGB;
end

local function getPlayerIdentityColor(rActor)
	if type(rActor) ~= "table" then
		return "";
	end
	local sCreature = trim(rActor.sCreatureNode);
	if sCreature == "" and ActorManager and ActorManager.getCreatureNodeName then
		local bOkC, resC = pcall(ActorManager.getCreatureNodeName, rActor);
		if bOkC then sCreature = trim(resC); end
	end
	local sIdentity = sCreature:match("^charsheet%.([^.]+)$");
	if (sIdentity or "") == "" then
		return "";
	end

	if User and User.getIdentityColor then
		local bOkU, sColU = pcall(User.getIdentityColor, sIdentity);
		if bOkU then
			local sNorm = normalizeCustomColor(sColU);
			if sNorm ~= "" then
				return sNorm;
			end
		end
	end
	if CharacterListManager and CharacterListManager.getActivatedIdentity then
		local bOkCL, tData = pcall(CharacterListManager.getActivatedIdentity, "charsheet." .. sIdentity);
		if bOkCL and type(tData) == "table" then
			local sNorm = normalizeCustomColor(tData.sColor);
			if sNorm ~= "" then
				return sNorm;
			end
		end
	end
	if User and User.getCurrentIdentity and UserManager and UserManager.getIdentityColor then
		local bOkCur, sCur = pcall(User.getCurrentIdentity);
		if bOkCur and trim(sCur) == sIdentity then
			local bOkUM, sColUM = pcall(UserManager.getIdentityColor);
			if bOkUM then
				local sNorm = normalizeCustomColor(sColUM);
				if sNorm ~= "" then
					return sNorm;
				end
			end
		end
	end
	if CampaignRegistry and type(CampaignRegistry.colortables) == "table" then
		local tCol = CampaignRegistry.colortables[sIdentity];
		if type(tCol) == "table" then
			local sNorm = normalizeCustomColor(tCol.color);
			if sNorm ~= "" then
				return sNorm;
			end
		end
	end
	return "";
end

local function parseRoundMessage(sRawText, sMsgIcon)
	local sClean = trim(tostring(sRawText or ""):gsub("^%(GM only%)%s*", ""));
	if sClean == "" then
		return nil;
	end
	local sInner = sClean:match("^%[(.-)%]$");
	if not sInner then
		return nil;
	end
	local sTagPart, sNum = sInner:match("^(%S+)%s+(%d+)$");
	if not (sTagPart and sNum) then
		return nil;
	end
	local sExpected = "ROUND";
	if Interface and Interface.getString then
		local bOk, sRes = pcall(Interface.getString, "combat_tag_round");
		if bOk and trim(sRes) ~= "" then
			sExpected = trim(sRes);
		end
	end
	local sUp = sTagPart:upper();
	if sUp ~= "ROUND" and sUp ~= sExpected:upper() then
		return nil;
	end
	return {
		nRound = tonumber(sNum),
		sTag = sUp,
		sRaw = sRawText,
	};
end

local function parseCombatTurnMessage(sRawText, sMsgIcon)
	local sNorm = tostring(sRawText or ""):gsub("\r\n", "\n"):gsub("\r", "\n");
	local aLines = {};
	for sLine in sNorm:gmatch("[^\n]+") do
		local sT = trim(sLine);
		if sT ~= "" then
			table.insert(aLines, sT);
		end
	end
	if #aLines == 0 then
		return nil;
	end
	local sFirst = trim(aLines[1]:gsub("^%(GM only%)%s*", ""));
	local sTagPart, sActorName = sFirst:match("^%[([^%]]+)%]%s*(.+)$");
	if not (sTagPart and trim(sActorName) ~= "") then
		return nil;
	end
	local sExpected = "TURN";
	if Interface and Interface.getString then
		local bOk, sRes = pcall(Interface.getString, "combat_tag_turn");
		if bOk and trim(sRes) ~= "" then
			sExpected = trim(sRes);
		end
	end
	local sUp = sTagPart:upper();
	if sUp ~= "TURN" and sUp ~= sExpected:upper() then
		return nil;
	end
	local aEffects = {};
	for i = 2, #aLines do
		table.insert(aEffects, aLines[i]);
	end
	return {
		sActorName = trim(sActorName),
		aEffects = aEffects,
		sRaw = sRawText,
	};
end

local function splitInlineBullets(sMid)
	local aOut = {};
	local sWork = trim(sMid):gsub("\r\n", "\n"):gsub("\r", "\n");
	if sWork == "" then
		return aOut;
	end
	sWork = sWork:gsub("\226\128\162%s*", "\n- ");
	sWork = sWork:gsub("%s+%-%s+", "\n- ");
	for sLine in (sWork .. "\n"):gmatch("([^\n]*)\n") do
		local sItem = trim(sLine):gsub("^%-%s+", "");
		sItem = trim(sItem);
		if sItem ~= "" then
			table.insert(aOut, sItem);
		end
	end
	return aOut;
end

local function splitUnmarkedReadAloud(sText)
	local nLen = #sText;
	local nDotStart, nDotEnd = sText:find("[%.!?]%s+", 20);
	if nDotStart and nDotStart <= 120 then
		local sFirst = trim(sText:sub(1, nDotStart));
		local sRem = trim(sText:sub(nDotEnd + 1));
		if sFirst ~= "" and sRem ~= "" then
			return sFirst, sRem;
		end
	end
	local nLimit = math.min(120, nLen);
	local nCut = nil;
	for i = nLimit, 60, -1 do
		if sText:sub(i, i):match("%s") then
			nCut = i;
			break;
		end
	end
	if not nCut then
		nCut = nLimit;
	end
	local sHead = trim(sText:sub(1, nCut));
	local sTail = trim(sText:sub(nCut + 1));
	if sTail == "" then
		return sHead, "";
	end
	return sHead .. "...", "..." .. sTail;
end

function parseStoryReadAloud(sRawText, sMode, sSender)
	local sM = trim(sMode):lower();
	if (sM ~= "story" and sM ~= "boxed") or trim(sSender) ~= "" or trim(sRawText) == "" then
		return nil;
	end

	-- Case 1: Inline || format (2-part or 3-part) for FGU single-paragraph Story frames.
	if sRawText:find("||", 1, true) then
		local aParts = {};
		local nStart = 1;
		while true do
			local nSep = sRawText:find("||", nStart, true);
			if nSep then
				table.insert(aParts, sRawText:sub(nStart, nSep - 1));
				nStart = nSep + 2;
			else
				table.insert(aParts, sRawText:sub(nStart));
				break;
			end
		end
		local sSummary = trim(aParts[1]);
		local aSteps = {};
		local sDesc = "";
		if #aParts >= 3 then
			aSteps = splitInlineBullets(aParts[2]);
			sDesc = trim(table.concat(aParts, " ", 3));
		else
			local sPart2 = trim(aParts[2]);
			if sPart2:find("^%-%s+") or sPart2:find("^\226\128\162") then
				aSteps = splitInlineBullets(sPart2);
			else
				sDesc = sPart2;
			end
		end
		if sSummary == "" and #aSteps > 0 then
			sSummary = table.remove(aSteps, 1);
		end
		return {
			sSummary = sSummary,
			aSteps = aSteps,
			sDescription = sDesc,
			sCopyText = composePlainFallback({ summary = sSummary, steps = aSteps, description = sDesc }),
			bStructured = true,
		};
	end

	-- Case 2: Multiline \n- or \n• format (XML / .mod generators).
	local sNorm = sRawText:gsub("\r\n", "\n"):gsub("\r", "\n");
	if sNorm:find("\n", 1, true) and (sNorm:find("\n%s*%-%s+") or sNorm:find("^%s*%-%s+")
			or sNorm:find("\n%s*\226\128\162") or sNorm:find("^%s*\226\128\162")) then
		local sSummary = "";
		local aSteps = {};
		local aDescBlocks = {};
		local aCurPara = {};
		for sLine in (sNorm .. "\n"):gmatch("([^\n]*)\n") do
			local sClean = trim(sLine);
			if sClean == "" then
				if #aCurPara > 0 then
					table.insert(aDescBlocks, table.concat(aCurPara, " "));
					aCurPara = {};
				end
			else
				local sBullet = sClean:match("^%-%s+(.+)$") or sClean:match("^\226\128\162%s*(.+)$");
				if sBullet and trim(sBullet) ~= "" then
					table.insert(aSteps, trim(sBullet));
				elseif sSummary == "" then
					sSummary = sClean;
				else
					table.insert(aCurPara, sClean);
				end
			end
		end
		if #aCurPara > 0 then
			table.insert(aDescBlocks, table.concat(aCurPara, " "));
		end
		if sSummary == "" and #aSteps > 0 then
			sSummary = table.remove(aSteps, 1);
		end
		local sDesc = table.concat(aDescBlocks, "\n\n");
		return {
			sSummary = sSummary,
			aSteps = aSteps,
			sDescription = sDesc,
			sCopyText = composePlainFallback({ summary = sSummary, steps = aSteps, description = sDesc }),
			bStructured = true,
		};
	end

	-- Case 3: Standard unmarked third-party read-aloud box.
	if isCollapseLongStory() and #sRawText > 140 then
		local sSummary, sRem = splitUnmarkedReadAloud(sRawText);
		return {
			sSummary = sSummary,
			aSteps = {},
			sDescription = sRem,
			sCopyText = sRawText,
			bStructured = false,
		};
	end
	return {
		sSummary = sRawText,
		aSteps = {},
		sDescription = "",
		sCopyText = sRawText,
		bStructured = false,
	};
end

function onReceiveMessage(msg)
	if pollReadyFallback then
		pcall(pollReadyFallback);
	end
	if not isEnabled() then
		return nil;
	end
	local bOk, err = pcall(function()
		if type(msg) ~= "table" then
			return;
		end
		local aShortcuts = normalizeLinks(msg.shortcuts);
		if type(msg.dice) == "table" and #msg.dice > 0 then
			if #aShortcuts > 0 then
				if _tTableSession ~= nil then
					mergeLinkList(_tTableSession.aShortcuts, aShortcuts);
				elseif #_aPendingTables > 0 then
					prunePendingTables(nowSeconds());
					local bMsgSecret = (msg.secret == true);
					for idx, tPending in ipairs(_aPendingTables) do
						if (tPending.bSecret == bMsgSecret) and ((tPending.sOutput or "") ~= "") then
							if tPending.wCard and tPending.wCard.absorbTableResult then
								tPending.wCard.absorbTableResult(nil, "", aShortcuts);
							end
							if (#(tPending.aPendingSlots or {}) == 0) and (#(tPending.aExpectedSubtables or {}) == 0) then
								table.remove(_aPendingTables, idx);
							end
							break;
						end
					end
				end
			end
			return;
		end

		local sText = tostring(msg.text or "");
		local sRawText = trim(sText);
		if (sRawText == "") and (#aShortcuts == 0) then
			return;
		end

		local sSender = tostring(msg.sender or "");
		local sSig = makeSignature(sSender, sText);
		local tPreBanner = parseApplyBanner(sRawText);
		if tPreBanner and tPreBanner.sCategory == "attack" and tryAbsorbApplyBanner(sRawText, msg.secret == true) then
			consumeSuppression(sSig, sRawText);
			return;
		end
		if consumeSuppression(sSig, sRawText) then
			return;
		end
		if trim(sSender) == "" and (sRawText:find("^%[Vote%] ") or sRawText:find("^%[Ready Check%] ")) then
			return;
		end
		if trim(sSender) == "" then
			local tPresence = parsePresenceChatMessage(sRawText);
			if tPresence then
				local sKey = tPresence.sUser .. "|" .. (tPresence.bJoined and "1" or "0");
				if (_tRecentPresence[sKey] or 0) > nowSeconds() then
					_tRecentPresence[sKey] = nil;
					return;
				end
				addCard(CLASS_PRESENCE, {
					sUser = tPresence.sUser,
					bJoined = tPresence.bJoined,
					sTime = defaultTimestamp(),
				}, sSig, sRawText);
				return;
			end
		end

		local sMsgIcon = extractMsgIconString(msg);

		if _tTableSession ~= nil and isTableResultMessage(msg, sRawText, aShortcuts, sMsgIcon) then
			local sCleanLine = trim(sRawText:gsub("^%(GM only%)%s*", ""));
			fillShortcutDescriptions(aShortcuts, sCleanLine);
			if _tTableSession.tCurrentStep then
				table.insert(_tTableSession.tCurrentStep.aResults, {
					sText = sCleanLine,
					aShortcuts = aShortcuts,
				});
			end
			mergeLinkList(_tTableSession.aShortcuts, aShortcuts);
			return;
		end

		if tryAbsorbTableResult(msg, sRawText, aShortcuts, sMsgIcon) then
			return;
		end

		if tryAbsorbApplyBanner(sRawText, msg.secret == true) then
			return;
		end

		local tEff = parseEffectMessage(sRawText, sMsgIcon);
		if tEff then
			local sPrimarySender = "";
			if tEff.sStatus == "applied" and tEff.sSource ~= "" then
				sPrimarySender = tEff.sSource;
			elseif tEff.sTarget ~= "" then
				sPrimarySender = tEff.sTarget;
			elseif trim(sSender) ~= "" then
				sPrimarySender = trim(sSender);
			else
				sPrimarySender = "Effect";
			end

			local sAssetType, sAssetName = "", "";
			local rPrimary = findActorByDisplayName(sPrimarySender);
			if rPrimary then
				sAssetType, sAssetName = extractActorAsset(rPrimary);
			end
			local sBadgeIcon = (msg.secret == true) and "gmdieicon" or "";

			local sAppliedDetail = "";
			if tEff.sNextEffect ~= "" then
				sAppliedDetail = tEff.sNextEffect;
			elseif tEff.sExtraDetail ~= "" then
				sAppliedDetail = tEff.sExtraDetail;
			end

			addCard(CLASS_ATTACK, {
				sCategory = "effect",
				sRollType = "effect",
				sSender = sPrimarySender,
				sTime = defaultTimestamp(),
				sTarget = tEff.sTarget,
				sLabel = tEff.sShortEffect,
				sSaveOrigin = tEff.sSource,
				sTags = tEff.sEffectClauses,
				sResult = tEff.sStatus,
				sAppliedLine = sAppliedDetail,
				sRawDesc = sRawText,
				sAppliedNotes = "",
				sExpr = "",
				nTotal = 0,
				nMod = 0,
				bShowResult = true,
				bResultGMOnly = (msg.secret == true),
				bSecret = (msg.secret == true),
				sAssetType = sAssetType,
				sAssetName = sAssetName,
				sBadgeIcon = sBadgeIcon,
				aDice = {},
			}, sSig, sRawText);
			return;
		end

		local tXP = parseXPMessage(sRawText, sMsgIcon);
		if tXP then
			local nNow = nowSeconds();
			if _tRecentXPCard and (_tRecentXPCard.exp or 0) <= nNow then
				_tRecentXPCard = nil;
			end

			local sAssetType, sAssetName, sBadgeIcon = extractMessageAssets(msg);
			if sAssetName == "" or sAssetName == "xp" then
				sAssetType, sAssetName = "icon", "portrait_gm_token";
			end
			if (msg.secret == true) and sBadgeIcon == "" then
				sBadgeIcon = "gmdieicon";
			end

			local sGMName = trim(sSender);
			if sGMName == "" then
				if ChatIdentityManager and ChatIdentityManager.getGMIdentity then
					local bOkGM, s = pcall(ChatIdentityManager.getGMIdentity);
					if bOkGM then sGMName = trim(s); end
				end
				if sGMName == "" then
					sGMName = "GM";
				end
			end

			if tXP.sKind == "pc" then
				local tRec = {
					sName = tXP.sTarget,
					nXP = tXP.nXP,
					sXPText = tXP.sXPText,
					sRaw = tXP.sRaw,
				};
				if _tRecentXPCard and (not _tRecentXPCard.bFinalized)
						and (_tRecentXPCard.bSecret == (msg.secret == true))
						and _tRecentXPCard.wCard and _tRecentXPCard.wCard.absorbXPEntry then
					_tRecentXPCard.wCard.absorbXPEntry(tRec);
					_tRecentXPCard.exp = nNow + 3;
					return;
				end
				local wXP = addCard(CLASS_ATTACK, {
					sCategory = "xp",
					sRollType = "xp",
					sSender = sGMName,
					sTime = defaultTimestamp(),
					sLabel = "XP Award",
					sXPSummary = "",
					nXPTotal = tXP.nXP,
					aXPRecipients = { tRec },
					sRawDesc = sRawText,
					sAppliedNotes = "",
					sExpr = "",
					nTotal = 0,
					nMod = 0,
					bShowResult = true,
					bResultGMOnly = (msg.secret == true),
					bSecret = (msg.secret == true),
					sAssetType = sAssetType,
					sAssetName = sAssetName,
					sBadgeIcon = sBadgeIcon,
					aDice = {},
				}, sSig, sRawText);
				if wXP then
					_tRecentXPCard = {
						wCard = wXP,
						bFinalized = false,
						bSecret = (msg.secret == true),
						exp = nNow + 3,
					};
				end
				return;
			elseif tXP.sKind == "party" then
				if _tRecentXPCard and (not _tRecentXPCard.bFinalized)
						and (_tRecentXPCard.bSecret == (msg.secret == true))
						and _tRecentXPCard.wCard and _tRecentXPCard.wCard.finalizePartyXP then
					_tRecentXPCard.wCard.finalizePartyXP(tXP.sSummary, tXP.nXP, sAssetType, sAssetName);
					_tRecentXPCard.bFinalized = true;
					return;
				end
				local wXP = addCard(CLASS_ATTACK, {
					sCategory = "xp",
					sRollType = "xp",
					sSender = sGMName,
					sTime = defaultTimestamp(),
					sLabel = "XP Award",
					sXPSummary = tXP.sSummary,
					nXPTotal = tXP.nXP,
					aXPRecipients = {},
					sRawDesc = sRawText,
					sAppliedNotes = "",
					sExpr = "",
					nTotal = 0,
					nMod = 0,
					bShowResult = true,
					bResultGMOnly = (msg.secret == true),
					bSecret = (msg.secret == true),
					sAssetType = sAssetType,
					sAssetName = sAssetName,
					sBadgeIcon = sBadgeIcon,
					aDice = {},
				}, sSig, sRawText);
				if wXP then
					_tRecentXPCard = {
						wCard = wXP,
						bFinalized = true,
						bSecret = (msg.secret == true),
						exp = nNow + 3,
					};
				end
				return;
			end
		end

		if trim(sSender) == "" then
			local tRound = parseRoundMessage(sRawText, sMsgIcon);
			if tRound then
				addCard(CLASS_ROUND, {
					nRound = tRound.nRound,
					sLabel = tRound.sTag,
					sRawText = sRawText,
					sTime = defaultTimestamp(),
					bSecret = (msg.secret == true),
				}, sSig, sRawText);
				return;
			end

			local tCTurn = parseCombatTurnMessage(sRawText, sMsgIcon);
			if tCTurn then
				local rActor = findActorByDisplayName(tCTurn.sActorName);
				local sFaction = "neutral";
				local sAssetType, sAssetName = "icon", "turn_flag";
				local sPlayerColor = "";
				if rActor then
					sFaction = getActorFaction(rActor);
					if sFaction ~= "friend" and sFaction ~= "foe" then
						sFaction = "neutral";
					end
					sAssetType, sAssetName = extractActorAsset(rActor);
					if trim(sAssetName) == "" then
						sAssetType, sAssetName = "icon", "turn_flag";
					end
					sPlayerColor = getPlayerIdentityColor(rActor);
				end
				local sBadgeIcon = (msg.secret == true) and "gmdieicon" or "";

				addCard(CLASS_COMBAT_TURN, {
					sActorName = tCTurn.sActorName,
					sFaction = sFaction,
					sPlayerColor = sPlayerColor,
					aEffects = tCTurn.aEffects,
					sRawText = sRawText,
					sTime = defaultTimestamp(),
					bSecret = (msg.secret == true),
					sAssetType = sAssetType,
					sAssetName = sAssetName,
					sBadgeIcon = sBadgeIcon,
				}, sSig, sRawText);
				return;
			end
		end

		local tRest = parseRestMessage(sRawText, sSender, tostring(msg.font or ""));
		if tRest then
			local sAssetType, sAssetName = "", "";
			if not tRest.bParty then
				local sMsgAT, sMsgAN = extractMessageAssets(msg);
				if sMsgAN ~= "" then
					sAssetType, sAssetName = sMsgAT, sMsgAN;
				elseif trim(sSender) ~= "" then
					local rRestActor = findActorByDisplayName(sSender);
					if rRestActor then
						sAssetType, sAssetName = extractActorAsset(rRestActor);
					end
				end
			end
			addCard(CLASS_REST, {
				sRestType = tRest.sRestType,
				bParty = tRest.bParty,
				sTitle = tRest.sTitle,
				sSubtitle = tRest.sSubtitle,
				sSender = trim(sSender),
				sRawText = sRawText,
				sTime = defaultTimestamp(),
				bSecret = (msg.secret == true),
				sAssetType = sAssetType,
				sAssetName = sAssetName,
			}, sSig, sRawText);
			return;
		end

		local sAssetType, sAssetName, sBadgeIcon = extractMessageAssets(msg);

		if tostring(msg.mode or ""):lower() == "emote" then
			local rEmoteActor = nil;
			local sActorNode = trim(msg.sActorNode);
			if sActorNode ~= "" and ActorManager and ActorManager.resolveActor then
				local bOkA, resA = pcall(ActorManager.resolveActor, sActorNode);
				if bOkA and type(resA) == "table" then
					rEmoteActor = resA;
				end
			end
			if (not rEmoteActor) and trim(sSender) ~= "" and trim(sSender):lower() ~= "gm" then
				rEmoteActor = findActorByDisplayName(sSender);
			end
			if (not rEmoteActor) and CombatManager and CombatManager.getCombatantNodes and ActorManager and ActorManager.resolveActor then
				local bOkCT, aCT = pcall(CombatManager.getCombatantNodes);
				if bOkCT and type(aCT) == "table" then
					for _, nodeCT in pairs(aCT) do
						local bOkR, rCand = pcall(ActorManager.resolveActor, nodeCT);
						if bOkR and type(rCand) == "table" then
							local sDisp = "";
							if ActorManager.getDisplayName then
								local bOkN, resN = pcall(ActorManager.getDisplayName, rCand);
								if bOkN then sDisp = trim(resN); end
							end
							if sDisp == "" then sDisp = trim(rCand.sName); end
							if sDisp ~= "" and sRawText:sub(1, #sDisp + 1) == (sDisp .. " ") then
								rEmoteActor = rCand;
								break;
							end
						end
					end
				end
			end

			local sActorName = trim(sSender);
			local sPlayerColor = "";
			if rEmoteActor then
				local sAT, sAN = extractActorAsset(rEmoteActor);
				if trim(sAN) ~= "" then
					sAssetType, sAssetName = sAT, sAN;
				end
				sPlayerColor = getPlayerIdentityColor(rEmoteActor);
				if ActorManager and ActorManager.getDisplayName then
					local bOkN, resN = pcall(ActorManager.getDisplayName, rEmoteActor);
					if bOkN and trim(resN) ~= "" then
						sActorName = trim(resN);
					end
				end
				if sActorName == "" then
					sActorName = trim(rEmoteActor.sName);
				end
			end
			if sAssetName == "" and sActorName:lower() == "gm" then
				sAssetType, sAssetName = "icon", "portrait_gm_token";
			end
			if sPlayerColor == "" and (sActorName == "" or sActorName:lower() == "gm") and UserManager and UserManager.getIdentityColor then
				local bOkGM, sGMCol = pcall(UserManager.getIdentityColor);
				if bOkGM then
					sPlayerColor = normalizeCustomColor(sGMCol);
				end
			end

			local sEmoteText = sRawText;
			if sActorName ~= "" and sActorName:lower() ~= "gm" and sRawText:sub(1, #sActorName + 1) ~= (sActorName .. " ") then
				sEmoteText = sActorName .. " " .. sRawText;
			end

			addCard(CLASS_EMOTE, {
				sActorName = sActorName,
				sText = sEmoteText,
				sTime = defaultTimestamp(),
				bSecret = (msg.secret == true),
				sAssetType = sAssetType,
				sAssetName = sAssetName,
				sBadgeIcon = sBadgeIcon,
				sPlayerColor = sPlayerColor,
			}, sSig, sRawText);
			return;
		end

		local tStory = parseStoryReadAloud(sRawText, tostring(msg.mode or ""), sSender);
		if tStory then
			addCard(CLASS_TURN, {
				bStoryBox = true,
				sSender = "READ ALOUD",
				sIcon = "decc_icon_story",
				sTime = defaultTimestamp(),
				sSummary = tStory.sSummary,
				aSteps = tStory.aSteps,
				sDescription = tStory.sDescription,
				sCopyText = tStory.sCopyText,
				aLinks = aShortcuts,
				bSecret = (msg.secret == true),
			}, sSig, sRawText);
			return;
		end

		addCard(CLASS_PLAIN, {
			sSender = sSender,
			sTime = defaultTimestamp(),
			sText = sText,
			sRawText = sRawText,
			sFont = tostring(msg.font or "chatfont"),
			sMode = tostring(msg.mode or ""),
			bSecret = (msg.secret == true),
			sAssetType = sAssetType,
			sAssetName = sAssetName,
			sBadgeIcon = sBadgeIcon,
			aShortcuts = aShortcuts,
			sDragType = tostring(msg.type or "string"),
			sDragDesc = sText,
		}, sSig, sRawText);
	end);
	if not bOk then
		logError("onReceiveMessage", err);
	end
end

-- ===== Windowlist management =====

local function isAtBottom()
	if not _wChat or not _wChat.decc_cards then
		return true;
	end
	local bAt = true;
	pcall(function()
		local _, _, _, nTotal, nTop, nSeen = _wChat.decc_cards.getScrollState();
		if nTotal and nTop and nSeen then
			bAt = (nTop + nSeen) >= (nTotal - 40);
		end
	end);
	return bAt;
end

function addCard(sClass, tData, sSig, sRawText)
	if not (_wChat and _wChat.decc_cards) then
		table.insert(_tPending, {
			sClass = sClass or CLASS_PLAIN,
			tData = tData or {},
			sSig = sSig,
			sRawText = sRawText,
		});
		while #_tPending > MAX_CARDS do
			table.remove(_tPending, 1);
		end
		return nil;
	end

	local bFollow = isAtBottom();
	local w = _wChat.decc_cards.createWindowWithClass(sClass or CLASS_PLAIN);
	if not w then
		return nil;
	end

	_nOrder = _nOrder + 1;
	_tCardMeta[w] = {
		nOrder = _nOrder,
		sClass = sClass or CLASS_PLAIN,
		tData = tData or {},
		sSig = sSig,
		sRawText = sRawText,
	};
	table.insert(_tCards, w);

	if w.setData then
		w.setData(tData or {});
	end

	while #_tCards > MAX_CARDS do
		local wOld = table.remove(_tCards, 1);
		_tCardMeta[wOld] = nil;
		pcall(function() wOld.close(); end);
	end

	pcall(function() _wChat.decc_cards.applySort(); end);
	if bFollow then
		scrollToCard(w);
	end
	return w;
end

function onCardExpanded(w)
	scrollToCard(w);
end

function sortCompare(w1, w2)
	local m1, m2 = _tCardMeta[w1], _tCardMeta[w2];
	return ((m1 and m1.nOrder) or 0) > ((m2 and m2.nOrder) or 0);
end

function forgetCard(w)
	_tCardMeta[w] = nil;
	for sId, wCard in pairs(_tVoteCards) do
		if wCard == w then
			_tVoteCards[sId] = nil;
		end
	end
	for sId, wCard in pairs(_tReadyCards) do
		if wCard == w then
			_tReadyCards[sId] = nil;
		end
	end
	for i = #_tCards, 1, -1 do
		if _tCards[i] == w then
			table.remove(_tCards, i);
			break;
		end
	end
end

function clearCards()
	_tPending = {};
	_nUnread = 0;
	local aOld = _tCards;
	_tCards = {};
	_tCardMeta = {};
	_tVoteCards = {};
	_tReadyCards = {};
	for _, w in ipairs(aOld) do
		pcall(function() w.close(); end);
	end
	if _wChat and _wChat.decc_cards and _wChat.decc_cards.closeAll then
		pcall(function() _wChat.decc_cards.closeAll(); end);
	end
	updateTabUI();
end

function expandAll()
	local n = 0;
	for _, w in ipairs(_tCards) do
		local m = _tCardMeta[w];
		if m and (m.sClass == CLASS_TURN or m.sClass == CLASS_ATTACK) and w.setExpanded and w.setExpanded(true) then
			n = n + 1;
		end
	end
	return n;
end

function collapseAll()
	local n = 0;
	for _, w in ipairs(_tCards) do
		local m = _tCardMeta[w];
		if m and (m.sClass == CLASS_TURN or m.sClass == CLASS_ATTACK) and w.setExpanded and w.setExpanded(false) then
			n = n + 1;
		end
	end
	return n;
end

function onPlainCardDrag(w, draginfo)
	local m = _tCardMeta[w];
	if not (m and draginfo) then
		return nil;
	end
	local t = m.tData or {};
	local bOk = pcall(function()
		local sType = trim(t.sDragType);
		if sType == "" then
			sType = t.nDragTotal and "number" or "string";
		end
		draginfo.setType(sType);
		draginfo.setDescription(tostring(t.sDragDesc or t.sText or ""));
		if t.nDragTotal ~= nil then
			draginfo.setNumberData(tonumber(t.nDragTotal) or 0);
		else
			draginfo.setStringData(tostring(t.sDragDesc or t.sText or ""));
		end
	end);
	if not bOk then
		return nil;
	end
	if ActionsManager and ActionsManager.onChatDragStart then
		pcall(ActionsManager.onChatDragStart, draginfo);
	end
	return true;
end

-- ===== Full Drag-and-Drop Parity onto Dee Emma Tab =====

local function buildActiveChatMessage(sText, sFont, rOverrideActor)
	local rActor = nil;
	if type(rOverrideActor) == "table" then
		rActor = rOverrideActor;
	elseif ChatIdentityManager and ChatIdentityManager.getCurrentActor then
		local bOk, res = pcall(ChatIdentityManager.getCurrentActor);
		if bOk then rActor = res; end
	end

	local msg = nil;
	if ChatManager and ChatManager.createBaseMessage then
		local bOk, res = pcall(ChatManager.createBaseMessage, rActor);
		if bOk and type(res) == "table" then
			msg = res;
		end
	end
	msg = msg or {};
	if trim(msg.sender) == "" then
		if Session and Session.IsHost then
			if ChatIdentityManager and ChatIdentityManager.getGMIdentity then
				local bOk, s = pcall(ChatIdentityManager.getGMIdentity);
				if bOk then msg.sender = trim(s); end
			end
			if trim(msg.sender) == "" then msg.sender = "GM"; end
		elseif User and User.getUsername then
			msg.sender = trim(User.getUsername());
		end
	end
	msg.font = sFont or "chatfont";
	msg.text = tostring(sText or "");
	return msg;
end

function onDrop(draginfo)
	if not isEnabled() then
		return (ChatManager and ChatManager.onDrop and ChatManager.onDrop(draginfo)) or nil;
	end
	if not draginfo then
		return false;
	end
	if ChatManager and ChatManager.onDrop then
		local ok, r = pcall(ChatManager.onDrop, draginfo);
		if ok and r then
			return true;
		elseif not ok then
			logError("onDrop.ChatManager", r);
		end
	end
	if ActionsManager and ActionsManager.actionDrop then
		local ok, r = pcall(ActionsManager.actionDrop, draginfo);
		if ok and r then
			return true;
		elseif not ok then
			logError("onDrop.ActionsManager", r);
		end
	end

	local sType = "";
	pcall(function() sType = tostring(draginfo.getType() or ""); end);

	if sType == "shortcut" then
		local sClass, sRecord = "", "";
		local sDesc = "";
		pcall(function()
			sClass, sRecord = draginfo.getShortcutData();
			sDesc = trim(draginfo.getDescription());
		end);
		sClass = trim(sClass);
		sRecord = trim(sRecord);
		if sClass == "" and sRecord == "" then
			return false;
		end
		if sDesc == "" and sRecord ~= "" and DB and DB.findNode and DB.getValue then
			pcall(function()
				local node = DB.findNode(sRecord);
				if node then
					sDesc = trim(DB.getValue(node, "name", ""));
					if sDesc == "" then
						sDesc = trim(DB.getValue(node, "nonid_name", ""));
					end
				end
			end);
		end
		if sDesc == "" then
			sDesc = (sClass ~= "") and sClass or "Shared Link";
		end
		local rOwnerActor = nil;
		local sCharPath = sRecord:match("^(charsheet%.[^.]+)%..+$");
		if sCharPath and ActorManager and ActorManager.resolveActor then
			local bOkA, resA = pcall(ActorManager.resolveActor, sCharPath);
			if bOkA and type(resA) == "table" and trim(resA.sName) ~= "" then
				rOwnerActor = resA;
			end
		end
		local rMsg = buildActiveChatMessage(sDesc, "chatfont", rOwnerActor);
		rMsg.shortcuts = {
			{
				class = sClass,
				recordname = sRecord,
				description = sDesc,
			},
		};
		if Comm and Comm.deliverChatMessage then
			Comm.deliverChatMessage(rMsg);
		elseif Comm and Comm.addChatMessage then
			Comm.addChatMessage(rMsg);
		end
		return true;
	elseif sType == "dice" then
		local aDice, nMod, sDesc = nil, 0, "";
		pcall(function()
			aDice = draginfo.getDieList();
			nMod = tonumber(draginfo.getNumberData()) or 0;
			sDesc = trim(draginfo.getDescription());
		end);
		if type(aDice) == "table" and #aDice > 0 and ActionsManager and ActionsManager.performAction then
			ActionsManager.performAction(draginfo, nil, {
				sType = "dice",
				sDesc = sDesc,
				aDice = aDice,
				nMod = nMod,
			});
			return true;
		end
	elseif sType == "string" then
		local sText = "";
		pcall(function()
			sText = trim(draginfo.getStringData());
			if sText == "" then
				sText = trim(draginfo.getDescription());
			end
		end);
		if sText ~= "" and Comm and Comm.deliverChatMessage then
			Comm.deliverChatMessage(buildActiveChatMessage(sText, "chatfont"));
			return true;
		end
	elseif sType == "number" then
		local nVal, sDesc = 0, "";
		pcall(function()
			nVal = tonumber(draginfo.getNumberData()) or 0;
			sDesc = trim(draginfo.getDescription());
		end);
		local sText = (sDesc ~= "") and (sDesc .. " (" .. tostring(nVal) .. ")") or tostring(nVal);
		if Comm and Comm.deliverChatMessage then
			Comm.deliverChatMessage(buildActiveChatMessage(sText, "chatfont"));
			return true;
		end
	end

	return false;
end

-- ===== Rich text helper (word-wrapping widgets inside a genericcontrol) =====

function releaseControlState(...)
	for _, cControl in ipairs({ ... }) do
		if cControl then
			_tRichState[cControl] = nil;
		end
	end
end

function clearRichText(cControl)
	if not cControl then
		return;
	end
	for _, sPrefix in ipairs({ RICH_WIDGET_PREFIX, RICH_BG_PREFIX }) do
		local nIndex = 1;
		while true do
			local wgt = cControl.findWidget(sPrefix .. nIndex);
			if not wgt then
				break;
			end
			wgt.destroy();
			nIndex = nIndex + 1;
		end
	end
	local wMeasure = cControl.findWidget("decc_rt_m");
	if wMeasure then
		wMeasure.destroy();
	end
	_tRichState[cControl] = nil;
end

function setRichText(cControl, aSegments, nWidth, nLineHeight, nTopPad)
	clearRichText(cControl);
	if not cControl then
		return 0;
	end

	nWidth = math.max(80, tonumber(nWidth) or 300);
	nLineHeight = tonumber(nLineHeight) or 18;
	nTopPad = tonumber(nTopPad) or 0;

	local nX = 0;
	local nY = nTopPad;
	local nIndex = 0;
	local nBgIndex = 0;
	local bHasContent = false;

	for _, tSeg in ipairs(aSegments or {}) do
		local nIndent = tonumber(tSeg.nIndent) or 0;
		local nTopGap = tonumber(tSeg.nTopGap) or 0;
		local sFont = tSeg.sFont or "sheettext";
		local sBgColor = tostring(tSeg.sBgColor or "");

		if tSeg.bNewLine and bHasContent then
			nX = nIndent;
			nY = nY + nLineHeight + nTopGap;
		elseif not bHasContent then
			nX = nIndent;
		end

		local bFirstLine = true;
		local sRaw = tostring(tSeg.sText or "");
		if sBgColor ~= "" then
			local aRuns = {};
			local tCurrentRun = nil;
			for sLine in sRaw:gmatch("[^\r\n]+") do
				if not bFirstLine and bHasContent then
					nX = nIndent;
					nY = nY + nLineHeight;
					tCurrentRun = nil;
				end
				bFirstLine = false;
				for sWord in sLine:gmatch("%S+") do
					local wMeasure = cControl.addTextWidget({
						name = "decc_rt_m",
						font = sFont,
						text = sWord,
						position = "topleft",
						x = 0,
						y = 0,
					});
					local nWordWidth = (wMeasure and wMeasure.getSize()) or (#sWord * 7);
					if wMeasure then
						wMeasure.destroy();
					end
					if bHasContent and (nX > nIndent) and ((nX + nWordWidth) > nWidth) then
						nX = nIndent;
						nY = nY + nLineHeight;
						tCurrentRun = nil;
					end
					if (not tCurrentRun) or (tCurrentRun.nRunY ~= nY) then
						tCurrentRun = {
							nRunY = nY,
							nStartX = nX,
							nEndX = nX + nWordWidth,
							aWords = {},
						};
						table.insert(aRuns, tCurrentRun);
					else
						tCurrentRun.nEndX = nX + nWordWidth;
					end
					table.insert(tCurrentRun.aWords, {
						sWord = sWord,
						nX = nX,
						nY = nY,
						nW = nWordWidth,
					});
					bHasContent = true;
					nX = nX + nWordWidth + RICH_WORD_GAP;
				end
			end

			for _, tRun in ipairs(aRuns) do
				local nBgL = math.max(0, tRun.nStartX - 3);
				local nBgR = math.min(nWidth, tRun.nEndX + 3);
				local nBgW = math.max(4, nBgR - nBgL);
				local nTile = math.max(14, nLineHeight - 1);
				local nCy = tRun.nRunY + math.floor(nLineHeight / 2);
				if nBgW <= nTile then
					nBgIndex = nBgIndex + 1;
					local wBg = cControl.addBitmapWidget({
						name = RICH_BG_PREFIX .. nBgIndex,
						icon = "decc_highlight",
						position = "topleft",
						x = nBgL + math.floor(nBgW / 2),
						y = nCy,
						w = nBgW,
						h = nTile,
					});
					if wBg then
						pcall(function() wBg.setColor(sBgColor); end);
					end
				else
					local nStep = math.max(1, nTile - 1);
					local nPos = nBgL;
					while nPos < nBgR do
						local nTileL = math.min(nPos, nBgR - nTile);
						nBgIndex = nBgIndex + 1;
						local wBg = cControl.addBitmapWidget({
							name = RICH_BG_PREFIX .. nBgIndex,
							icon = "decc_highlight",
							position = "topleft",
							x = nTileL + math.floor(nTile / 2),
							y = nCy,
							w = nTile,
							h = nTile,
						});
						if wBg then
							pcall(function() wBg.setColor(sBgColor); end);
						end
						if (nTileL + nTile) >= nBgR then
							break;
						end
						nPos = nTileL + nStep;
					end
				end
				for _, tW in ipairs(tRun.aWords) do
					nIndex = nIndex + 1;
					local wWord = cControl.addTextWidget({
						name = RICH_WIDGET_PREFIX .. nIndex,
						font = sFont,
						text = tW.sWord,
						position = "topleft",
						x = tW.nX + math.floor(tW.nW / 2),
						y = tW.nY + math.floor(nLineHeight / 2),
					});
					if wWord and tSeg.sColor then
						pcall(function() wWord.setColor(tSeg.sColor); end);
					end
				end
			end
		else
			for sLine in sRaw:gmatch("[^\r\n]+") do
				if not bFirstLine and bHasContent then
					nX = nIndent;
					nY = nY + nLineHeight;
				end
				bFirstLine = false;
				for sWord in sLine:gmatch("%S+") do
					nIndex = nIndex + 1;
					local wWord = cControl.addTextWidget({
						name = RICH_WIDGET_PREFIX .. nIndex,
						font = sFont,
						text = sWord,
						position = "topleft",
						x = 0,
						y = 0,
					});
					if wWord then
						if tSeg.sColor then
							pcall(function() wWord.setColor(tSeg.sColor); end);
						end
						local nWordWidth = wWord.getSize() or 0;
						if bHasContent and (nX > nIndent) and ((nX + nWordWidth) > nWidth) then
							nX = nIndent;
							nY = nY + nLineHeight;
						end
						wWord.setPosition("topleft",
							nX + math.floor(nWordWidth / 2),
							nY + math.floor(nLineHeight / 2));
						bHasContent = true;
						nX = nX + nWordWidth + RICH_WORD_GAP;
					end
				end
			end
		end
	end

	_tRichState[cControl] = { nWords = nIndex, nBgs = nBgIndex };
	if not bHasContent then
		return 0;
	end
	return nY + nLineHeight;
end

-- ===== Anonymous /vote & Non-Anonymous /ready (/readycheck) =====

local function getLocalVoterKey()
	if Session and Session.IsHost then
		return "GM";
	end
	if User and User.getUsername then
		local bOk, sUser = pcall(User.getUsername);
		if bOk and trim(sUser) ~= "" then
			return trim(sUser);
		end
	end
	return "Player";
end

local function getLocalSpeakerName()
	if Session and Session.IsHost then
		if ChatIdentityManager and ChatIdentityManager.getGMIdentity then
			local bOk, sId = pcall(ChatIdentityManager.getGMIdentity);
			if bOk and trim(sId) ~= "" then
				return trim(sId);
			end
		end
		return "GM";
	end
	if ChatIdentityManager and ChatIdentityManager.getCurrentIdentity then
		local bOk, sId = pcall(ChatIdentityManager.getCurrentIdentity);
		if bOk and trim(sId) ~= "" then
			return trim(sId);
		end
	end
	return getLocalVoterKey();
end

local function sendOOBToHost(msg, fnHostHandler)
	if Session and Session.IsHost then
		if fnHostHandler then
			fnHostHandler(msg);
		end
	elseif Comm and Comm.deliverOOBMessage then
		Comm.deliverOOBMessage(msg, "");
	end
end

local function broadcastOOBToAll(msg, fnHandler)
	if Session and Session.IsHost then
		if fnHandler then
			fnHandler(msg);
		end
		if Comm and Comm.deliverOOBMessage and User and User.getActiveUsers then
			local bOkU, tUsers = pcall(User.getActiveUsers);
			if bOkU and type(tUsers) == "table" and #tUsers > 0 then
				Comm.deliverOOBMessage(msg, tUsers);
			end
		end
	elseif Comm and Comm.deliverOOBMessage then
		Comm.deliverOOBMessage(msg);
	elseif fnHandler then
		fnHandler(msg);
	end
end

local function logInteractiveNotice(sText)
	if getSummaryChatMode() == "off" then
		return;
	end
	local sLine = tostring(sText or "");
	addOneShotSuppression({ sigs = { [makeSignature("", sLine)] = true } });
	if Comm and Comm.deliverChatMessage then
		local rChat = { font = "systemfont", text = sLine };
		if Session and Session.IsHost then
			Comm.deliverChatMessage(rChat);
		elseif Comm.addChatMessage then
			Comm.addChatMessage(rChat);
		end
	elseif Comm and Comm.addChatMessage then
		Comm.addChatMessage({ font = "systemfont", text = sLine });
	end
end

local function makeVoteSyncPayload(tVote)
	local nYes, nNo = 0, 0;
	for _, sChoice in pairs(tVote.tBallots or {}) do
		if sChoice == "yes" then
			nYes = nYes + 1;
		elseif sChoice == "no" then
			nNo = nNo + 1;
		end
	end
	local msg = {
		type = OOB_VOTE_SYNC,
		sVoteId = tVote.sId,
		sSender = tVote.sSender,
		sPrompt = tVote.sPrompt,
		sTime = tVote.sTime,
		sAssetType = tVote.sAssetType,
		sAssetName = tVote.sAssetName,
		nYes = tostring(nYes),
		nNo = tostring(nNo),
		nExpected = tostring(tVote.nExpected),
	};
	for sVoter, sChoice in pairs(tVote.tBallots or {}) do
		if sChoice == "yes" or sChoice == "no" then
			msg["sVote_" .. sVoter] = sChoice;
		end
	end
	return msg;
end

function handleVoteStartOOB(msgOOB)
	if not (Session and Session.IsHost) or type(msgOOB) ~= "table" then
		return;
	end
	_nVoteSeq = _nVoteSeq + 1;
	local sVoteId = "vote_" .. tostring(os.time()) .. "_" .. tostring(_nVoteSeq);
	local sSender = trim(msgOOB.sSender);
	if sSender == "" then sSender = "GM"; end
	local sPrompt = trim(msgOOB.sPrompt);
	if sPrompt == "" then sPrompt = "Vote"; end
	local nUsers = 0;
	if User and User.getActiveUsers then
		local bOkU, tUsers = pcall(User.getActiveUsers);
		if bOkU and type(tUsers) == "table" then
			nUsers = #tUsers;
		end
	end
	local tVote = {
		sId = sVoteId,
		sSender = sSender,
		sPrompt = sPrompt,
		sTime = defaultTimestamp(),
		sAssetType = "icon",
		sAssetName = "portrait_gm_token",
		nExpected = 1 + nUsers,
		tBallots = {},
	};
	_tVotes[sVoteId] = tVote;
	logInteractiveNotice(string.format("[Vote] %s: %s", sSender, sPrompt));
	broadcastOOBToAll(makeVoteSyncPayload(tVote), handleVoteSyncOOB);
end

function handleVoteCastOOB(msgOOB)
	if not (Session and Session.IsHost) or type(msgOOB) ~= "table" then
		return;
	end
	local sVoteId = trim(msgOOB.sVoteId);
	local sVoterKey = trim(msgOOB.sVoterKey);
	local sChoice = trim(msgOOB.sChoice):lower();
	local tVote = _tVotes[sVoteId];
	if not tVote or sVoterKey == "" then
		return;
	end
	if sChoice == "yes" or sChoice == "no" then
		tVote.tBallots[sVoterKey] = sChoice;
	else
		tVote.tBallots[sVoterKey] = nil;
	end
	broadcastOOBToAll(makeVoteSyncPayload(tVote), handleVoteSyncOOB);
end

function handleVoteSyncOOB(msgOOB)
	if type(msgOOB) ~= "table" then
		return;
	end
	local sVoteId = trim(msgOOB.sVoteId);
	if sVoteId == "" then
		return;
	end
	local sMyKey = getLocalVoterKey();
	local sMyVote = trim(msgOOB["sVote_" .. sMyKey]);
	local tData = {
		sVoteId = sVoteId,
		sSender = trim(msgOOB.sSender),
		sPrompt = trim(msgOOB.sPrompt),
		sTime = trim(msgOOB.sTime),
		sAssetType = trim(msgOOB.sAssetType),
		sAssetName = trim(msgOOB.sAssetName),
		nYes = tonumber(msgOOB.nYes) or 0,
		nNo = tonumber(msgOOB.nNo) or 0,
		nExpected = tonumber(msgOOB.nExpected) or 1,
		sMyVote = sMyVote,
	};

	local wExisting = _tVoteCards[sVoteId];
	if wExisting and wExisting.setData then
		pcall(function() wExisting.setData(tData); end);
		return;
	end

	for _, tEntry in ipairs(_tPending) do
		if tEntry.sClass == CLASS_VOTE and tEntry.tData and tEntry.tData.sVoteId == sVoteId then
			tEntry.tData = tData;
			return;
		end
	end

	local w = addCard(CLASS_VOTE, tData);
	if w then
		_tVoteCards[sVoteId] = w;
	end
	if _sActiveTab ~= "cards" then
		_nUnread = _nUnread + 1;
		updateTabUI();
	end
end

function castVote(sVoteId, sChoice)
	local sId = trim(sVoteId);
	if sId == "" then
		return;
	end
	sendOOBToHost({
		type = OOB_VOTE_CAST,
		sVoteId = sId,
		sVoterKey = getLocalVoterKey(),
		sChoice = trim(sChoice):lower(),
	}, handleVoteCastOOB);
end

function processVoteSlashCommand(sCommand, sParams)
	local sPrompt = trim(sParams);
	if sPrompt == "" then
		sPrompt = "Vote";
	end
	sendOOBToHost({
		type = OOB_VOTE_START,
		sSender = getLocalSpeakerName(),
		sPrompt = sPrompt,
	}, handleVoteStartOOB);
end

-- ===== Optional ready-check link hooks (v1.1.2) =====
-- For other extensions that want to mirror the table's ready check somewhere
-- else (another app, a web page, a voice bot). All of it is inert unless an
-- extension calls these: with no listener and linked = false, /ready and
-- /readycheck behave exactly as before.
--   addReadyListener(fn)       fn(sAction, tInfo), pcall'd, on the host:
--       "start"  {id, prompt, user, sender, linked}   ("" id when linked: no local check yet)
--       "tick" / "untick" {id, key, user, linked}
--       "clear"  {id, user, linked}                    (a local check reached all ready)
--     user is the acting FGU username, "" for the host. A listener returning true
--     to a linked "start" promises a linked check (showLinkedReadyCheck) soon.
--   setReadyLinked(bOn)        on: /readycheck goes to the listeners; when none takes
--       it, or no linked check arrives within READY_LINK_WAIT s, a local check runs.
--   showLinkedReadyCheck(t)    t = {id, prompt, roster = {{key, name, owner}},
--       ready = {key = true}, status = "open"|"cleared"|"done"|"unpaused"}: draw / update
--       the card from that data; a status other than "open" closes it. Ticks on a linked
--       card go to the listeners (only the row's owner or the host may tick).
--   pollReadyFallback()        run a due fallback now (DECC calls it itself on chat
--       activity; a linked extension may call it from its own clock).
local READY_LINK_WAIT = 5;
local _aReadyListeners = {};
local _bReadyLinked = false;
local _tLinkedPending = nil;
local _tReadyOwners = {};

function addReadyListener(fn)
	if type(fn) ~= "function" then
		return false;
	end
	for _, f in ipairs(_aReadyListeners) do
		if f == fn then
			return true;
		end
	end
	table.insert(_aReadyListeners, fn);
	return true;
end

function removeReadyListener(fn)
	for i = #_aReadyListeners, 1, -1 do
		if _aReadyListeners[i] == fn then
			table.remove(_aReadyListeners, i);
		end
	end
end

function isReadyLinked()
	return _bReadyLinked == true;
end

local function notifyReady(sAction, tInfo)
	local bTaken = false;
	for _, fn in ipairs(_aReadyListeners) do
		local bOk, vRet = pcall(fn, sAction, tInfo);
		if bOk and vRet == true then
			bTaken = true;
		elseif not bOk then
			logError("readyListener", vRet);
		end
	end
	return bTaken;
end

local function hostUserOf(sActorKey)
	local s = trim(sActorKey);
	if s == "GM" then
		return "";
	end
	return s;
end

function setReadyLinked(bOn)
	_bReadyLinked = (bOn == true);
	if not _bReadyLinked and _tLinkedPending then
		local p = _tLinkedPending;
		_tLinkedPending = nil;
		startLocalReadyCheck(p.sSender, p.sPrompt, p.sUser);
	end
end

function pollReadyFallback()
	local p = _tLinkedPending;
	if not p or not (Session and Session.IsHost) then
		return false;
	end
	if (os.time() - (p.nAt or 0)) < READY_LINK_WAIT then
		return false;
	end
	_tLinkedPending = nil;
	sendLocalNotice("[DECC]: No linked ready check answered; running a local one.");
	startLocalReadyCheck(p.sSender, p.sPrompt, p.sUser);
	return true;
end

local function buildReadyRoster()
	local aUsers = {};
	if User and User.getActiveUsers then
		local bOkU, tUsers = pcall(User.getActiveUsers);
		if bOkU and type(tUsers) == "table" then
			for _, u in ipairs(tUsers) do
				local sU = trim(u);
				if sU ~= "" then
					table.insert(aUsers, sU);
				end
			end
		end
	end
	table.sort(aUsers, function(a, b) return a:lower() < b:lower(); end);

	local aPlayers = {};
	for _, sUser in ipairs(aUsers) do
		local sDisplay = sUser;
		if User and User.getCurrentIdentity then
			local bOkI, sIdentity = pcall(User.getCurrentIdentity, sUser);
			if bOkI and trim(sIdentity) ~= "" then
				local sCharName = "";
				if User.getIdentityLabel then
					local bOkL, sLbl = pcall(User.getIdentityLabel, sIdentity);
					if bOkL then sCharName = trim(sLbl); end
				end
				if sCharName == "" and DB and DB.getValue then
					local bOkD, sDn = pcall(DB.getValue, "charsheet." .. trim(sIdentity) .. ".name", "");
					if bOkD then sCharName = trim(sDn); end
				end
				if sCharName ~= "" and sCharName:lower() ~= sUser:lower() then
					sDisplay = sUser .. " (" .. sCharName .. ")";
				end
			end
		end
		table.insert(aPlayers, {
			sKey = sUser,
			sName = sDisplay,
			bReady = false,
		});
	end

	if #aPlayers == 0 then
		table.insert(aPlayers, {
			sKey = "GM",
			sName = "GM",
			bReady = false,
		});
	end
	return aPlayers;
end

local function makeReadySyncPayload(tCheck)
	local aPlayers = tCheck.aPlayers or {};
	local msg = {
		type = OOB_READY_SYNC,
		sCheckId = tCheck.sId,
		sSender = tCheck.sSender,
		sPrompt = tCheck.sPrompt,
		sTime = tCheck.sTime,
		nCount = tostring(#aPlayers),
	};
	if tCheck.bLinked then
		msg.sLinked = "1";
		msg.sStatus = tostring(tCheck.sStatus or "open");
	end
	for i, r in ipairs(aPlayers) do
		msg["sKey" .. i] = tostring(r.sKey or "");
		msg["sName" .. i] = tostring(r.sName or "");
		msg["sReady" .. i] = (r.bReady == true) and "1" or "0";
		if tCheck.bLinked then
			msg["sOwner" .. i] = tostring(r.sOwner or "");
		end
	end
	return msg;
end

function startLocalReadyCheck(sSenderIn, sPromptIn, sUser)
	_nReadySeq = _nReadySeq + 1;
	local sCheckId = "ready_" .. tostring(os.time()) .. "_" .. tostring(_nReadySeq);
	local sSender = trim(sSenderIn);
	if sSender == "" then sSender = "GM"; end
	local sPrompt = trim(sPromptIn);
	if sPrompt == "" then sPrompt = "Are you ready?"; end
	local tCheck = {
		sId = sCheckId,
		sSender = sSender,
		sPrompt = sPrompt,
		sTime = defaultTimestamp(),
		aPlayers = buildReadyRoster(),
		bAnnouncedAllReady = false,
	};
	_tReadyChecks[sCheckId] = tCheck;
	logInteractiveNotice(string.format("[Ready Check] %s: %s", sSender, sPrompt));
	broadcastOOBToAll(makeReadySyncPayload(tCheck), handleReadySyncOOB);
	if #_aReadyListeners > 0 then
		notifyReady("start", { id = sCheckId, prompt = sPrompt, user = trim(sUser), sender = sSender, linked = false });
	end
	return sCheckId;
end

function handleReadyStartOOB(msgOOB)
	if not (Session and Session.IsHost) or type(msgOOB) ~= "table" then
		return;
	end
	pollReadyFallback();
	local sSender = trim(msgOOB.sSender);
	local sPrompt = trim(msgOOB.sPrompt);
	local sUser = hostUserOf(msgOOB.sUser);
	if _bReadyLinked and #_aReadyListeners > 0 then
		local bTaken = notifyReady("start", { id = "", prompt = sPrompt, user = sUser, sender = sSender, linked = true });
		if bTaken then
			_tLinkedPending = { sSender = sSender, sPrompt = sPrompt, sUser = sUser, nAt = os.time() };
			return;
		end
	end
	startLocalReadyCheck(sSender, sPrompt, sUser);
end

function showLinkedReadyCheck(t)
	if not (Session and Session.IsHost) or type(t) ~= "table" then
		return false;
	end
	local sId = trim(t.id);
	if sId == "" then
		return false;
	end
	_tLinkedPending = nil;
	local sStatus = trim(t.status):lower();
	if sStatus == "" then sStatus = "open"; end
	local tReady = (type(t.ready) == "table") and t.ready or {};
	local aPlayers = {};
	for _, r in ipairs((type(t.roster) == "table") and t.roster or {}) do
		if type(r) == "table" and trim(r.key) ~= "" then
			local sKey = trim(r.key);
			local sName = trim(r.name);
			table.insert(aPlayers, {
				sKey = sKey,
				sName = (sName ~= "") and sName or sKey,
				sOwner = trim(r.owner),
				bReady = (tReady[sKey] == true),
			});
		end
	end
	local tCheck = _tReadyChecks[sId];
	if not tCheck then
		if sStatus ~= "open" then
			return true;
		end
		tCheck = { sId = sId, sSender = "", sTime = defaultTimestamp(), bLinked = true };
		_tReadyChecks[sId] = tCheck;
	end
	local sPrompt = trim(t.prompt);
	if sPrompt ~= "" or not tCheck.sPrompt then
		tCheck.sPrompt = (sPrompt ~= "") and sPrompt or "Are you ready?";
	end
	tCheck.aPlayers = aPlayers;
	tCheck.sStatus = sStatus;
	broadcastOOBToAll(makeReadySyncPayload(tCheck), handleReadySyncOOB);
	if sStatus ~= "open" then
		_tReadyChecks[sId] = nil;
	end
	return true;
end

function handleReadyToggleOOB(msgOOB)
	if not (Session and Session.IsHost) or type(msgOOB) ~= "table" then
		return;
	end
	local sCheckId = trim(msgOOB.sCheckId);
	local sTargetKey = trim(msgOOB.sTargetKey);
	local sActorKey = trim(msgOOB.sActorKey);
	local tCheck = _tReadyChecks[sCheckId];
	if not tCheck or sTargetKey == "" then
		return;
	end
	if tCheck.bLinked then
		for _, r in ipairs(tCheck.aPlayers or {}) do
			if r.sKey == sTargetKey then
				local sOwner = trim(r.sOwner);
				if sActorKey == "GM" or (sOwner ~= "" and sActorKey:lower() == sOwner:lower()) then
					notifyReady((r.bReady == true) and "untick" or "tick",
						{ id = sCheckId, key = sTargetKey, user = hostUserOf(sActorKey), linked = true });
				end
				return;
			end
		end
		return;
	end
	if sActorKey ~= "GM" and sActorKey ~= sTargetKey then
		return;
	end
	local nReady, nTotal = 0, #(tCheck.aPlayers or {});
	for _, r in ipairs(tCheck.aPlayers or {}) do
		if r.sKey == sTargetKey then
			r.bReady = not (r.bReady == true);
			if #_aReadyListeners > 0 then
				notifyReady(r.bReady and "tick" or "untick",
					{ id = sCheckId, key = sTargetKey, user = hostUserOf(sActorKey), linked = false });
			end
		end
		if r.bReady == true then
			nReady = nReady + 1;
		end
	end
	broadcastOOBToAll(makeReadySyncPayload(tCheck), handleReadySyncOOB);
	if nTotal > 0 and nReady == nTotal and not tCheck.bAnnouncedAllReady then
		tCheck.bAnnouncedAllReady = true;
		logInteractiveNotice(string.format("[Ready Check] All %d player(s) are ready!", nTotal));
		if #_aReadyListeners > 0 then
			notifyReady("clear", { id = sCheckId, user = hostUserOf(sActorKey), linked = false });
		end
	elseif nReady < nTotal then
		tCheck.bAnnouncedAllReady = false;
	end
end

function handleReadySyncOOB(msgOOB)
	if type(msgOOB) ~= "table" then
		return;
	end
	local sCheckId = trim(msgOOB.sCheckId);
	if sCheckId == "" then
		return;
	end
	local bLinked = (tostring(msgOOB.sLinked or "") == "1");
	local sStatus = trim(msgOOB.sStatus):lower();
	if bLinked and sStatus ~= "" and sStatus ~= "open" then
		_tReadyOwners[sCheckId] = nil;
		for i = #_tPending, 1, -1 do
			local tEntry = _tPending[i];
			if tEntry.sClass == CLASS_READY and tEntry.tData and tEntry.tData.sCheckId == sCheckId then
				table.remove(_tPending, i);
			end
		end
		local wOld = _tReadyCards[sCheckId];
		_tReadyCards[sCheckId] = nil;
		if wOld then
			pcall(function() wOld.close(); end);
		end
		return;
	end
	local nCount = math.max(0, tonumber(msgOOB.nCount) or 0);
	local aPlayers = {};
	local tOwners = bLinked and {} or nil;
	for i = 1, nCount do
		local sKey = trim(msgOOB["sKey" .. i]);
		table.insert(aPlayers, {
			sKey = sKey,
			sName = trim(msgOOB["sName" .. i]),
			bReady = (tostring(msgOOB["sReady" .. i] or "0") == "1"),
		});
		if tOwners then
			tOwners[sKey] = trim(msgOOB["sOwner" .. i]);
		end
	end
	_tReadyOwners[sCheckId] = tOwners;
	local tData = {
		sCheckId = sCheckId,
		sSender = trim(msgOOB.sSender),
		sPrompt = trim(msgOOB.sPrompt),
		sTime = trim(msgOOB.sTime),
		aPlayers = aPlayers,
		bLinked = bLinked,
	};

	local wExisting = _tReadyCards[sCheckId];
	if wExisting and wExisting.setData then
		pcall(function() wExisting.setData(tData); end);
		return;
	end

	for _, tEntry in ipairs(_tPending) do
		if tEntry.sClass == CLASS_READY and tEntry.tData and tEntry.tData.sCheckId == sCheckId then
			tEntry.tData = tData;
			return;
		end
	end

	local w = addCard(CLASS_READY, tData);
	if w then
		_tReadyCards[sCheckId] = w;
	end
	if _sActiveTab ~= "cards" then
		_nUnread = _nUnread + 1;
		updateTabUI();
	end
end

function toggleReadyCheck(sCheckId, sTargetKey)
	local sId = trim(sCheckId);
	local sTarget = trim(sTargetKey);
	if sId == "" or sTarget == "" then
		return;
	end
	pcall(pollReadyFallback);
	local sActor = getLocalVoterKey();
	local tOwners = _tReadyOwners[sId];
	local bMine = (sActor == sTarget);
	if tOwners then
		local sOwner = trim(tOwners[sTarget]);
		bMine = (sOwner ~= "" and sActor:lower() == sOwner:lower());
	end
	if not (Session and Session.IsHost) and not bMine then
		sendLocalNotice("[DECC]: You can only toggle your own Ready Check box.");
		return;
	end
	sendOOBToHost({
		type = OOB_READY_TOGGLE,
		sCheckId = sId,
		sActorKey = sActor,
		sTargetKey = sTarget,
	}, handleReadyToggleOOB);
end

function processReadySlashCommand(sCommand, sParams)
	sendOOBToHost({
		type = OOB_READY_START,
		sSender = getLocalSpeakerName(),
		sPrompt = trim(sParams),
		sUser = getLocalVoterKey(),
	}, handleReadyStartOOB);
end

function parsePresenceChatMessage(sRawText)
	local sClean = trim(sRawText);
	local sJoinedUser = sClean:match("^'([^']+)'%s+connected%.?$") or sClean:match("^(%S+)%s+connected%.?$");
	if sJoinedUser and trim(sJoinedUser) ~= "" then
		return { sUser = trim(sJoinedUser), bJoined = true };
	end
	local sLeftUser = sClean:match("^'([^']+)'%s+disconnected%.?$") or sClean:match("^(%S+)%s+disconnected%.?$");
	if sLeftUser and trim(sLeftUser) ~= "" then
		return { sUser = trim(sLeftUser), bJoined = false };
	end
	return nil;
end

function handleUserPresenceOOB(msgOOB)
	if not isEnabled() or type(msgOOB) ~= "table" then
		return;
	end
	local sUser = trim(msgOOB.sUser);
	if sUser == "" then
		return;
	end
	local bJoined = (tostring(msgOOB.sJoined or "0") == "1");
	local sKey = sUser .. "|" .. (bJoined and "1" or "0");
	_tRecentPresence[sKey] = nowSeconds() + 3;
	addCard(CLASS_PRESENCE, {
		sUser = sUser,
		bJoined = bJoined,
		sTime = trim(msgOOB.sTime) ~= "" and trim(msgOOB.sTime) or defaultTimestamp(),
	});
	if _sActiveTab ~= "cards" then
		_nUnread = _nUnread + 1;
		updateTabUI();
	end
end

function onUserLogin(sUser, bActivated)
	if not (Session and Session.IsHost) then
		return;
	end
	local sName = trim(sUser);
	if sName == "" then
		return;
	end
	broadcastOOBToAll({
		type = OOB_USER_PRESENCE,
		sUser = sName,
		sJoined = (bActivated == true) and "1" or "0",
		sTime = defaultTimestamp(),
	}, handleUserPresenceOOB);
end

-- ===== Automatic Non-Black Character Color & /decc shuffle =====

local AUTO_COLOR_PALETTE = {
	"2E6FE8", -- Royal Blue
	"248F4E", -- Emerald
	"C93B3B", -- Crimson
	"C98A1A", -- Amber Gold
	"8447C9", -- Amethyst
	"1A8F99", -- Teal
	"D95B38", -- Coral
	"4D54C7", -- Indigo
	"3E7B27", -- Forest
	"C74375", -- Rose
	"B5652A", -- Copper
	"2952A3", -- Cobalt
	"7A3B69", -- Plum
	"2B8C72", -- Jade
	"E06C75", -- Salmon
	"3B9AE1", -- Cerulean
	"6A994E", -- Moss Green
	"9B5DE5", -- Violet
	"D4A017", -- Ochre
	"008080", -- Deep Cyan
	"A63446", -- Burgundy
	"5C6BC0", -- Periwinkle
	"8D6E63", -- Umber
	"26A69A", -- Seafoam
	"E67E22", -- Tangerine
	"7E57C2", -- Lavender
	"43A047", -- Leaf Green
	"EC407A", -- Magenta
	"0288D1", -- Azure
	"9E9D24", -- Olive Gold
	"6D4C41", -- Chestnut
	"546E7A", -- Slate Blue
};

local function isDefaultBlackColor(sCol)
	local sHex = trim(sCol):gsub("^#", ""):upper();
	return sHex == "" or sHex == "FF000000" or sHex == "000000" or sHex == "00000000";
end

local function pickDistinctPaletteColor(sExcludeRGB)
	local tUsed = {};
	if trim(sExcludeRGB) ~= "" then
		tUsed[trim(sExcludeRGB):upper()] = true;
	end
	if User and User.getActiveUsers and User.getCurrentIdentity and User.getIdentityColor then
		local bOkU, aUsers = pcall(User.getActiveUsers);
		if bOkU and type(aUsers) == "table" then
			for _, sUser in ipairs(aUsers) do
				local bOkI, sId = pcall(User.getCurrentIdentity, sUser);
				if bOkI and trim(sId) ~= "" then
					local bOkC, sCol = pcall(User.getIdentityColor, sId);
					if bOkC then
						local sNorm = normalizeCustomColor(sCol);
						if sNorm ~= "" then
							tUsed[sNorm:upper()] = true;
						end
					end
				end
			end
		end
	end

	local aAvailable = {};
	for _, sRGB in ipairs(AUTO_COLOR_PALETTE) do
		if not tUsed[sRGB] then
			table.insert(aAvailable, sRGB);
		end
	end
	if #aAvailable == 0 then
		for _, sRGB in ipairs(AUTO_COLOR_PALETTE) do
			if sRGB ~= trim(sExcludeRGB):upper() then
				table.insert(aAvailable, sRGB);
			end
		end
	end
	if #aAvailable == 0 then
		return AUTO_COLOR_PALETTE[1];
	end
	return aAvailable[math.random(1, #aAvailable)];
end

function assignAutoIdentityColor(bForceShuffle)
	if not isEnabled() then
		return nil;
	end
	if not (UserManager and UserManager.setIdentityColor) then
		return nil;
	end
	local sCurId = "";
	if User and User.getCurrentIdentity then
		local bOkI, resI = pcall(User.getCurrentIdentity);
		if bOkI then sCurId = trim(resI); end
	end
	if (sCurId == "") and not (Session and Session.IsHost) then
		return nil;
	end

	local sCurRaw = "";
	if UserManager.getIdentityColor then
		local bOkC, resC = pcall(UserManager.getIdentityColor);
		if bOkC then sCurRaw = trim(resC); end
	end
	if sCurRaw == "" and sCurId ~= "" and User and User.getIdentityColor then
		local bOkU, resU = pcall(User.getIdentityColor, sCurId);
		if bOkU then sCurRaw = trim(resU); end
	end

	if (not bForceShuffle) and (not isDefaultBlackColor(sCurRaw)) then
		return nil;
	end

	local sExclude = normalizeCustomColor(sCurRaw);
	local sNewRGB = pickDistinctPaletteColor(sExclude);
	local bOkSet = pcall(UserManager.setIdentityColor, "FF" .. sNewRGB);
	if bOkSet then
		return sNewRGB;
	end
	return nil;
end

function onTabletopInit()
	assignAutoIdentityColor(false);
	registerDebugWithMCPBridge();
end

-- ===== Developer Diagnostics (only active when the FG MCP Bridge extension is loaded) =====

function debugDumpCards(nLast)
	local nCount = math.max(1, math.min(tonumber(nLast) or 10, MAX_CARDS));
	local aOut = {};
	for i = math.max(1, #_tCards - nCount + 1), #_tCards do
		local tMeta = _tCardMeta[_tCards[i]] or {};
		local t = tMeta.tData or {};
		table.insert(aOut, {
			nIndex = i,
			sClass = tostring(tMeta.sClass or ""),
			sCategory = tostring(t.sCategory or ""),
			sSender = tostring(t.sSender or ""),
			sTarget = tostring(t.sTarget or ""),
			sLabel = tostring(t.sLabel or ""),
			sTotal = tostring(t.nTotal or ""),
			sApplied = tostring(t.nApplied or ""),
			sAppliedLine = tostring(t.sAppliedLine or ""),
			bApplyAbsorbed = (tMeta.bApplyAbsorbed == true),
			sRawText = tostring(tMeta.sRawText or t.sRawDesc or ""):sub(1, 300),
		});
	end
	return aOut;
end

function registerDebugWithMCPBridge()
	if not (FGMCPBridge and FGMCPBridge.registerFunction) then
		return;
	end
	pcall(function()
		if FGMCPBridge.registerPackage then
			FGMCPBridge.registerPackage("DeeEmmaChatCards", DeeEmmaChatCards);
		end
		FGMCPBridge.registerFunction("DeeEmmaChatCards.debugDumpCards", debugDumpCards, {
			access = "read",
			signature = "debugDumpCards(nLast)",
			description = "Read-only list of the most recent Dee Emma cards and their metadata",
		});
	end);
end

function onIdentityStateChangeColor(sIdentity, sUser, sKey, sValue)
	if Session and Session.IsHost then
		return;
	end
	local sLocalUser = (Session and Session.UserName) or "";
	if trim(sUser) == trim(sLocalUser) and sKey == "current" and sValue == true then
		assignAutoIdentityColor(false);
	end
end

function onIdentityActivationColor(sIdentity, sUser, bActivated)
	if not (Session and Session.IsHost) or not bActivated then
		return;
	end
	local sId = trim(sIdentity);
	local sTargetUser = trim(sUser);
	if sId == "" or sTargetUser == "" then
		return;
	end
	local sCurCol = "";
	if User and User.getIdentityColor then
		local bOk, res = pcall(User.getIdentityColor, sId);
		if bOk then sCurCol = trim(res); end
	end
	if isDefaultBlackColor(sCurCol) and Comm and Comm.deliverOOBMessage then
		Comm.deliverOOBMessage({
			type = OOB_SHUFFLE_COLOR,
			sOnlyIfDefault = "1",
		}, sTargetUser);
	end
end

function handleShuffleColorOOB(msgOOB)
	if (Session and Session.IsHost) or type(msgOOB) ~= "table" then
		return;
	end
	local bOnlyDefault = (tostring(msgOOB.sOnlyIfDefault or "0") == "1");
	local sRGB = assignAutoIdentityColor(not bOnlyDefault);
	if sRGB and not bOnlyDefault then
		sendLocalNotice("[DECC]: Character color shuffled to #" .. sRGB .. ".");
	end
end

-- ===== Slash commands =====

function sendLocalNotice(sText)
	if Comm and Comm.addChatMessage then
		Comm.addChatMessage({ font = "systemfont", text = tostring(sText or "") });
	end
end

function postSampleCard(bAutoSwitch)
	return deliverTurnCard({
		badge = "DE",
		sender = "Dee Emma",
		timestamp = "09:25 PM",
		summary = "Marda waits quietly in the damp amber cathedral as the crystalline hum fills the vault.",
		steps = {
			"Location: The Subterranean Amber-Crypt",
			"Marda waits near the quicklime seams",
		},
		description = "The subterranean cavern is thick with the scent of ozone and warm resin. Around you, the glowing golden veins pulse in rhythm with a slow, heavy heartbeat deep beneath the floor. You hold your ground, watching the intricate geometry of the amber rib-layers shimmer under the pale cavern light.",
		autoSwitch = (bAutoSwitch ~= false),
	});
end

function postDemoSequence()
	if Comm and Comm.addChatMessage then
		Comm.addChatMessage({
			sender = "Marda",
			text = "I hold near the quicklime seams and listen closely.",
		});
	end
	postSampleCard(false);
	deliverTurnCard({
		badge = "CT",
		sender = "Combat Turn",
		summary = "Goblin Boss lunges from the stalagmites with a scimitar strike (14 vs AC 16, miss).",
		steps = {
			"Goblin Boss moves 20 ft. along the east ledge",
			"Melee Attack: Scimitar -> Marda (14 vs AC 16: Miss)",
			"Goblin Boss uses Nimble Escape (Disengage)",
		},
		description = "Steel scrapes harshly across stone as the goblin boss darts back into the amber shadows, teeth bared and shield raised.",
		links = {
			{ class = "url", recordname = "https://www.fantasygrounds.com", description = "Reference: Fantasy Grounds" },
		},
		autoSwitch = true,
	});
end

function openManual()
	if Interface and Interface.openWindow then
		Interface.openWindow("decc_manual", "");
		return true;
	end
	return false;
end

function processSlashCommand(sCommand, sParams)
	local sVerb = trim(sParams):lower():match("^(%S*)") or "";
	if sVerb == "manual" or sVerb == "guide" then
		openManual();
	elseif sVerb == "chat" or sVerb == "off" then
		setActiveTab("chat");
		sendLocalNotice("[DECC]: Switched to native Chat tab.");
	elseif sVerb == "cards" or sVerb == "on" then
		if not isEnabled() then
			sendLocalNotice("[DECC]: Dee Emma tab is disabled in Options (Dee Emma Chat Cards -> Dee Emma tab & chat cards).");
			return;
		end
		setActiveTab("cards");
	elseif sVerb == "clear" then
		clearCards();
		sendLocalNotice("[DECC]: Dee Emma feed cleared (native Chat tab preserved).");
	elseif sVerb == "test" then
		postSampleCard(true);
	elseif sVerb == "demo" then
		postDemoSequence();
	elseif sVerb == "expandall" then
		if not isEnabled() then
			sendLocalNotice("[DECC]: Dee Emma tab is disabled in Options (Dee Emma Chat Cards -> Dee Emma tab & chat cards).");
			return;
		end
		local n = expandAll();
		setActiveTab("cards");
		sendLocalNotice("[DECC]: Expanded " .. tostring(n) .. " turn card(s).");
	elseif sVerb == "collapseall" then
		if not isEnabled() then
			sendLocalNotice("[DECC]: Dee Emma tab is disabled in Options (Dee Emma Chat Cards -> Dee Emma tab & chat cards).");
			return;
		end
		local n = collapseAll();
		sendLocalNotice("[DECC]: Collapsed " .. tostring(n) .. " turn card(s).");
	elseif sVerb == "format" or sVerb == "help" then
		sendLocalNotice("[DECC Read-Aloud Story Format] (senderless Story <frame> boxes only; <frameid> stays NPC speech):\n"
			.. "  Inline (FGU UI Story Ctrl+3): Title || - Bullet 1 - Bullet 2 || Full description  (or 2-part: Title || Full description)\n"
			.. "  Multiline (XML/.mod): Line 1 = Title, '- ' lines = Bullets, blank line + prose = Description\n"
			.. "  Unmarked >140 chars: auto-collapses first sentence; drawer shows remainder. Full spec: AUTHORING_READ_ALOUD.md");
	elseif sVerb == "shuffle" then
		local sArg = trim(sParams:gsub("^%s*%S+%s*", ""));
		if Session and Session.IsHost then
			local nShuffled = 0;
			local sLocalRGB = assignAutoIdentityColor(true);
			if sLocalRGB then
				nShuffled = nShuffled + 1;
			end
			if Comm and Comm.deliverOOBMessage and User and User.getActiveUsers then
				local bOkU, aUsers = pcall(User.getActiveUsers);
				if bOkU and type(aUsers) == "table" then
					local aTargets = {};
					for _, sU in ipairs(aUsers) do
						if sArg == "" or sU:lower():find(sArg:lower(), 1, true) then
							table.insert(aTargets, sU);
						end
					end
					if #aTargets > 0 then
						Comm.deliverOOBMessage({
							type = OOB_SHUFFLE_COLOR,
							sOnlyIfDefault = "0",
						}, aTargets);
						nShuffled = nShuffled + #aTargets;
					end
				end
			end
			if nShuffled > 0 then
				sendLocalNotice("[DECC]: Shuffled character color for " .. tostring(nShuffled) .. " active user(s).");
			else
				sendLocalNotice("[DECC]: No active player character found to shuffle.");
			end
		else
			local sRGB = assignAutoIdentityColor(true);
			if sRGB then
				sendLocalNotice("[DECC]: Character color shuffled to #" .. sRGB .. ".");
			else
				sendLocalNotice("[DECC]: Activate a character first to shuffle its color.");
			end
		end
	elseif sVerb == "" or sVerb == "status" then
		local nTurn, nAtk, nRoll, nPlain = 0, 0, 0, 0;
		for _, w in ipairs(_tCards) do
			local m = _tCardMeta[w];
			if m and m.sClass == CLASS_TURN then
				nTurn = nTurn + 1;
			elseif m and m.sClass == CLASS_ATTACK then
				nAtk = nAtk + 1;
			elseif m and m.sClass == CLASS_ROLL then
				nRoll = nRoll + 1;
			else
				nPlain = nPlain + 1;
			end
		end
		sendLocalNotice(string.format(
			"[DECC]: Enabled=%s | Tab=%s | %d item(s) (%d turn, %d attack, %d rolls, %d plain, %d unread) | /decc [manual|format|cards|chat|test|demo|expandall|collapseall|clear]",
			isEnabled() and "on" or "off (inert)", _sActiveTab, #_tCards, nTurn, nAtk, nRoll, nPlain, _nUnread));
	else
		sendLocalNotice("[DECC]: Usage: /decc [manual|format|cards|chat|test|demo|expandall|collapseall|clear|status]");
	end
end

--
-- Windowclass script for decc_card_vote.
-- Renders an anonymous /vote poll card with live-updating tally icons (check / X / empty)
-- and clickable Yes / No / Clear buttons for the local user.
--

local _tData = nil;
local _sVoteId = "";
local _sPlainText = "";
local _wAvatarWidget = nil;
local _aBallotWidgets = {};

local function trimStr(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
end

local function clearBallotWidgets()
	for _, w in ipairs(_aBallotWidgets) do
		pcall(function() w.destroy(); end);
	end
	_aBallotWidgets = {};
end

local function clearAvatar()
	if _wAvatarWidget then
		pcall(function() _wAvatarWidget.destroy(); end);
		_wAvatarWidget = nil;
	end
end

function onInit()
	if registerMenuItem then
		local sCopy = (Interface and Interface.getString and Interface.getString("decc_menu_copy")) or "";
		registerMenuItem(sCopy ~= "" and sCopy or "Copy Text", "chatclipboard", 2);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 2 and DeeEmmaChatCards and DeeEmmaChatCards.copyToClipboard then
		DeeEmmaChatCards.copyToClipboard(getPlainText());
	end
end

function onClose()
	clearAvatar();
	clearBallotWidgets();
	if DeeEmmaChatCards and DeeEmmaChatCards.forgetCard then
		DeeEmmaChatCards.forgetCard(self);
	end
end

function getPlainText()
	return _sPlainText;
end

function onCardDrag(draginfo)
	if not draginfo then
		return nil;
	end
	pcall(function()
		draginfo.setType("string");
		draginfo.setDescription(getPlainText());
		draginfo.setStringData(getPlainText());
	end);
	return true;
end

function castVote(sChoice)
	if _sVoteId ~= "" and DeeEmmaChatCards and DeeEmmaChatCards.castVote then
		DeeEmmaChatCards.castVote(_sVoteId, sChoice);
	end
end

function onCardLayout()
	pcall(function()
		local nTop = 10;
		local _, nSenderH = sender.getSize();
		nSenderH = math.max(20, nSenderH or 20);
		local nHeaderBot = math.max(42, nTop + nSenderH + 4);

		if prompt_text then
			prompt_text.setAnchor("top", "", "top", "absolute", nHeaderBot);
		end
		local _, nPromptH = prompt_text.getSize();
		nPromptH = math.max(18, nPromptH or 18);

		local nStripTop = nHeaderBot + nPromptH + 8;
		if tally_strip then
			tally_strip.setAnchor("top", "", "top", "absolute", nStripTop);
		end
		local nStripH = 22;

		local nLabelTop = nStripTop + nStripH + 4;
		if tally_label then
			tally_label.setAnchor("top", "", "top", "absolute", nLabelTop);
		end
		local _, nLabelH = tally_label.getSize();
		nLabelH = math.max(16, nLabelH or 16);

		local nBtnTop = nLabelTop + nLabelH + 8;
		if btn_yes then btn_yes.setAnchor("top", "", "top", "absolute", nBtnTop); end
		if btn_no then btn_no.setAnchor("top", "", "top", "absolute", nBtnTop); end
		if btn_clear then btn_clear.setAnchor("top", "", "top", "absolute", nBtnTop); end

		if sizer then
			sizer.setAnchor("top", "", "top", "absolute", nBtnTop + 28);
		end
	end);
end

local function updateSelectionButtons(sMyVote)
	local sMine = trimStr(sMyVote):lower();
	if btn_yes then
		pcall(function() btn_yes.setValue(sMine == "yes" and 1 or 0); end);
	end
	if btn_no then
		pcall(function() btn_no.setValue(sMine == "no" and 1 or 0); end);
	end
	if btn_clear then
		pcall(function() btn_clear.setValue((sMine == "" or sMine == "none") and 1 or 0); end);
	end
end

local function renderBallotIcons(nYes, nNo, nPending)
	clearBallotWidgets();
	if not tally_strip or not tally_strip.addBitmapWidget then
		return;
	end
	local aIcons = {};
	for _ = 1, math.min(nYes, 20) do
		table.insert(aIcons, "poll_check");
	end
	for _ = 1, math.min(nNo, 20) do
		table.insert(aIcons, "poll_negative");
	end
	for _ = 1, math.min(nPending, 20) do
		table.insert(aIcons, "poll_empty");
	end
	local nIdx = 0;
	for _, sIcon in ipairs(aIcons) do
		nIdx = nIdx + 1;
		local nX = (nIdx - 1) * 22 + 10;
		pcall(function()
			local w = tally_strip.addBitmapWidget({
				name = "decc_vote_ico_" .. tostring(nIdx),
				icon = sIcon,
				w = 18,
				h = 18,
			});
			if w and w.setPosition then
				w.setPosition("topleft", nX, 11);
			end
			if w then
				table.insert(_aBallotWidgets, w);
			end
		end);
	end
end

function setData(t)
	_tData = t or {};
	_sVoteId = trimStr(_tData.sVoteId);
	local sSender = trimStr(_tData.sSender);
	if sSender == "" then sSender = "GM"; end
	local sPrompt = trimStr(_tData.sPrompt);
	if sPrompt == "" then sPrompt = "Vote"; end
	local sTime = trimStr(_tData.sTime);

	local nYes = math.max(0, tonumber(_tData.nYes) or 0);
	local nNo = math.max(0, tonumber(_tData.nNo) or 0);
	local nExpected = math.max(1, tonumber(_tData.nExpected) or (nYes + nNo));
	local nPending = math.max(0, nExpected - (nYes + nNo));
	local sMyVote = trimStr(_tData.sMyVote);

	pcall(function() setFrame("chatframe_story"); end);

	clearAvatar();
	local sAssetType = trimStr(_tData.sAssetType);
	local sAssetName = trimStr(_tData.sAssetName);
	if sAssetName == "" then
		sAssetType = "icon";
		sAssetName = "portrait_gm_token";
	end
	if sAssetType == "token" and avatar_token then
		pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setVisible(true);
			avatar_token.setPrototype(sAssetName);
		end);
	elseif avatar_icon then
		pcall(function()
			if avatar_token then avatar_token.setVisible(false); end
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_vote_avatar",
				icon = sAssetName,
				w = 36,
				h = 36,
			});
		end);
	end

	if sender then
		sender.setValue(sSender .. " — Anonymous Vote");
	end
	if timestamp then
		timestamp.setValue(sTime);
	end
	if prompt_text then
		prompt_text.setValue(sPrompt);
	end

	renderBallotIcons(nYes, nNo, nPending);

	local bDark = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	if tally_label then
		local sTally = string.format("Yes: %d   |   No: %d   |   Waiting: %d", nYes, nNo, nPending);
		tally_label.setValue(sTally);
		pcall(function()
			tally_label.setColor(bDark and "FFC9D1D9" or "FF333333");
		end);
	end

	updateSelectionButtons(sMyVote);

	_sPlainText = string.format("[Vote] %s: %s\nYes: %d | No: %d | Waiting: %d",
		sSender, sPrompt, nYes, nNo, nPending);

	onCardLayout();
end


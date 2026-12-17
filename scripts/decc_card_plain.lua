--
-- Windowclass script for decc_card_plain.
-- Renders spoken DM/player/NPC/Dee Emma messages in the unified chatframe_story
-- card motif (portrait/badge, sender, timestamp, message body, links), while keeping
-- senderless notices, spell banners, and combat outcome lines compact.
--

local _tData = nil;
local _sPlainText = "";
local _wAvatarWidget = nil;
local _wAvatarTextWidget = nil;
local _wBadgeWidget = nil;
local _bCardMotif = false;
local _bHideBody = false;
local _nHeaderTop = 10;
local _nBaseBodyTop = 52;
local _nBaseLinkTop = 50;

local RECORD_PREFIXES = {
	["item"] = true,
	["spell"] = true,
	["story"] = true,
	["npc"] = true,
	["feat"] = true,
	["class"] = true,
	["race"] = true,
	["species"] = true,
	["background"] = true,
	["skill"] = true,
	["image"] = true,
	["map"] = true,
	["table"] = true,
	["quest"] = true,
	["parcel"] = true,
	["treasure parcel"] = true,
	["note"] = true,
	["notes"] = true,
	["encounter"] = true,
	["battle"] = true,
	["random encounter"] = true,
	["effect"] = true,
	["location"] = true,
	["reference"] = true,
	["power"] = true,
	["vehicle"] = true,
	["magic item"] = true,
	["story template"] = true,
	["character"] = true,
	["link"] = true,
	["url"] = true,
};

local function trimStr(s)
	local sOut = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
	return sOut;
end

local function stripRecordPrefix(sLow)
	local sPfx, sRest = sLow:match("^([a-z][a-z%s]+):%s*(.+)$");
	if sPfx and RECORD_PREFIXES[trimStr(sPfx)] then
		return trimStr(sRest);
	end
	return sLow;
end

local function collectShortcutLabels(aShortcuts)
	local tLabels = {};
	local aDisplay = {};
	for _, tShortcut in ipairs(aShortcuts or {}) do
		local sDesc = trimStr(tShortcut.sDesc or tShortcut.description);
		local sRecord = trimStr(tShortcut.sRecord or tShortcut.recordname);
		local sClass = trimStr(tShortcut.sClass or tShortcut.class);
		if sDesc == "" and sRecord ~= "" and DB and DB.findNode and DB.getValue then
			pcall(function()
				local node = DB.findNode(sRecord);
				if node then
					sDesc = trimStr(DB.getValue(node, "name", ""));
					if sDesc == "" then
						sDesc = trimStr(DB.getValue(node, "nonid_name", ""));
					end
				end
			end);
		end
		if sDesc ~= "" then
			table.insert(aDisplay, sDesc);
			local sLow = sDesc:lower();
			tLabels[sLow] = true;
			tLabels[stripRecordPrefix(sLow)] = true;
		elseif sClass ~= "" then
			tLabels[sClass:lower()] = true;
		end
	end
	return tLabels, aDisplay;
end

local function isBodyRedundantWithShortcuts(sBody, aShortcuts)
	if type(aShortcuts) ~= "table" or #aShortcuts == 0 then
		return false;
	end
	local sTrimBody = trimStr(sBody):gsub("^%(GM only%)%s*", "");
	if sTrimBody == "" then
		return true;
	end
	local tLabels = collectShortcutLabels(aShortcuts);
	if next(tLabels) == nil then
		return false;
	end
	local nLines = 0;
	for sLine in sTrimBody:gmatch("[^\r\n]+") do
		local sClean = trimStr(sLine);
		if sClean ~= "" then
			nLines = nLines + 1;
			local sLow = sClean:lower();
			local sStripped = stripRecordPrefix(sLow);
			if (not tLabels[sLow]) and (not tLabels[sStripped]) then
				return false;
			end
		end
	end
	return nLines > 0;
end

local MODE_LAYOUT = {
	chat = { sFrame = "chatframe_chat", nPadX = 16, nPadTop = 6, nPadBot = 8 },
	story = { sFrame = "chatframe_story", nPadX = 16, nPadTop = 10, nPadBot = 12 },
	boxed = { sFrame = "chatframe_story", nPadX = 16, nPadTop = 10, nPadBot = 12 },
	whisper = { sFrame = "chatframe_whisper", nPadX = 16, nPadTop = 6, nPadBot = 8 },
	record_share = { sFrame = "chatframe_record_share", nPadX = 12, nPadTop = 10, nPadBot = 10 },
};

function onInit()
	local sCopy = (Interface and Interface.getString and Interface.getString("decc_menu_copy")) or "";
	if registerMenuItem then
		registerMenuItem(sCopy ~= "" and sCopy or "Copy Text", "chatclipboard", 2);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 2 and DeeEmmaChatCards and DeeEmmaChatCards.copyToClipboard then
		DeeEmmaChatCards.copyToClipboard(getPlainText());
	end
end

function onClose()
	if DeeEmmaChatCards then
		DeeEmmaChatCards.forgetCard(self);
	end
end

function getPlainText()
	return _sPlainText;
end

local function clearAvatarWidgets()
	if _wAvatarWidget then
		pcall(function() _wAvatarWidget.destroy(); end);
		_wAvatarWidget = nil;
	end
	if _wAvatarTextWidget then
		pcall(function() _wAvatarTextWidget.destroy(); end);
		_wAvatarTextWidget = nil;
	end
	if _wBadgeWidget then
		pcall(function() _wBadgeWidget.destroy(); end);
		_wBadgeWidget = nil;
	end
	pcall(function() avatar_icon.setFrame(nil); end);
end

local function applyAvatar(sAssetType, sAssetName, sBadgeIcon, sFallbackBadge, nAvatarLeft, nAvatarTop)
	clearAvatarWidgets();
	local bHasAsset = (sAssetName or "") ~= "";
	local bHasBadge = (not bHasAsset) and ((sFallbackBadge or "") ~= "");

	if bHasAsset and sAssetType == "token" then
		local bTokOk = pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setAnchor("left", "", "left", "absolute", nAvatarLeft);
			avatar_token.setAnchor("top", "", "top", "absolute", nAvatarTop);
			avatar_token.setVisible(true);
			avatar_token.setPrototype(sAssetName);
		end);
		if not bTokOk then
			pcall(function()
				avatar_token.setVisible(false);
				avatar_icon.setAnchor("left", "", "left", "absolute", nAvatarLeft);
				avatar_icon.setAnchor("top", "", "top", "absolute", nAvatarTop);
				avatar_icon.setAnchoredWidth(36);
				avatar_icon.setAnchoredHeight(36);
				avatar_icon.setVisible(true);
				_wAvatarWidget = avatar_icon.addBitmapWidget({
					name = "decc_avatar_bmp",
					asset = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end
	elseif bHasAsset then
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchor("left", "", "left", "absolute", nAvatarLeft);
			avatar_icon.setAnchor("top", "", "top", "absolute", nAvatarTop);
			avatar_icon.setAnchoredWidth(36);
			avatar_icon.setAnchoredHeight(36);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_avatar_bmp",
				icon = sAssetName,
				w = 36,
				h = 36,
			});
		end);
	elseif bHasBadge then
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchor("left", "", "left", "absolute", nAvatarLeft);
			avatar_icon.setAnchor("top", "", "top", "absolute", nAvatarTop);
			avatar_icon.setAnchoredWidth(28);
			avatar_icon.setAnchoredHeight(22);
			avatar_icon.setFrame("buttonup");
			avatar_icon.setVisible(true);
			_wAvatarTextWidget = avatar_icon.addTextWidget({
				name = "decc_avatar_txt",
				font = "button-white",
				text = sFallbackBadge,
			});
		end);
	else
		pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setVisible(false);
		end);
	end

	if (sBadgeIcon or "") ~= "" then
		pcall(function()
			badge_icon.setAnchor("left", "", "left", "absolute", nAvatarLeft + 20);
			badge_icon.setAnchor("top", "", "top", "absolute", nAvatarTop + 20);
			badge_icon.setVisible(true);
			_wBadgeWidget = badge_icon.addBitmapWidget({
				name = "decc_badge_bmp",
				icon = sBadgeIcon,
				w = 18,
				h = 18,
			});
		end);
	else
		pcall(function() badge_icon.setVisible(false); end);
	end

	return bHasAsset, bHasBadge;
end

function onHeaderLayout()
	if not _bCardMotif or not sender then
		return;
	end
	pcall(function()
		local _, nSenderH = sender.getSize();
		local nNeedTop = _nHeaderTop + (nSenderH or 16) + 6;
		if _bHideBody then
			local nTargetTop = math.max(_nBaseLinkTop, nNeedTop);
			links.setAnchor("top", "", "top", "absolute", nTargetTop);
		else
			local nTargetTop = math.max(_nBaseBodyTop, nNeedTop);
			body_text.setAnchor("top", "", "top", "absolute", nTargetTop);
		end
	end);
end

function setData(t)
	_tData = t or {};
	local sSender = trimStr(_tData.sSender);
	local sBody = tostring(_tData.sRawText or _tData.sText or "");
	local bCardMotif = (sSender ~= "");
	_bCardMotif = bCardMotif;

	local aValidShortcuts = {};
	if type(_tData.aShortcuts) == "table" then
		for _, tShortcut in ipairs(_tData.aShortcuts) do
			if type(tShortcut) == "table" and ((tShortcut.class or tShortcut.sClass or "") ~= "" or (tShortcut.recordname or tShortcut.sRecord or "") ~= "") then
				table.insert(aValidShortcuts, tShortcut);
			end
		end
	end
	local bHideBody = (#aValidShortcuts > 0) and isBodyRedundantWithShortcuts(sBody, aValidShortcuts);
	_bHideBody = bHideBody;
	local _, aShortcutLabels = collectShortcutLabels(aValidShortcuts);
	local sFallbackLinks = table.concat(aShortcutLabels, ", ");

	local sFont = tostring(_tData.sFont or "");
	if sFont == "" then
		sFont = "chatfont";
	end
	local bWhisper = (tostring(_tData.sMode or ""):lower() == "whisper") or (sFont:lower() == "whisperfont");
	if bWhisper and sFont == "chatfont" then
		sFont = "whisperfont";
	end
	local bFontOk = pcall(function() body_text.setFont(sFont); end);
	if not bFontOk then
		pcall(function() body_text.setFont("chatfont"); end);
	end

	local nLinkLeft, nLinkRight, nPadBot = 8, 8, 6;

	if bCardMotif then
		pcall(function()
			if setFrame then
				setFrame(bWhisper and "chatframe_whisper" or "chatframe_story");
			end
		end);

		local sAssetType = tostring(_tData.sAssetType or "");
		local sAssetName = tostring(_tData.sAssetName or "");
		local sBadgeIcon = tostring(_tData.sBadgeIcon or "");
		if bWhisper and sBadgeIcon == "" then
			sBadgeIcon = "indicator_whisper";
		end
		local bWantPortrait = (sAssetName ~= "");
		local nAvatarLeft = bWantPortrait and 14 or 16;
		local nAvatarTop = bWantPortrait and 10 or 12;
		local sInitials = "";
		if not bWantPortrait then
			sInitials = (DeeEmmaChatCards and DeeEmmaChatCards.deriveBadge and DeeEmmaChatCards.deriveBadge(sSender)) or sSender:sub(1, 2):upper();
		end

		local bHasAsset = applyAvatar(sAssetType, sAssetName, sBadgeIcon, sInitials, nAvatarLeft, nAvatarTop);
		local nSenderLeft = bHasAsset and 58 or 52;
		local nHeaderTop = bHasAsset and 10 or 12;
		local nBodyTop = bHasAsset and 52 or 40;
		local nLinkTop = bHasAsset and 50 or 38;
		_nHeaderTop = nHeaderTop;
		_nBaseBodyTop = nBodyTop;
		_nBaseLinkTop = nLinkTop;

		local sHeaderSender = sSender;
		if bWhisper and sHeaderSender:sub(1, 9):lower() ~= "[whisper]" then
			sHeaderSender = "[Whisper] " .. sHeaderSender;
		end
		if _tData.bSecret and Session and Session.IsHost then
			sHeaderSender = "(GM only) " .. sHeaderSender;
		end

		pcall(function()
			sender.setAnchor("top", "", "top", "absolute", nHeaderTop);
			sender.setAnchor("left", "", "left", "absolute", nSenderLeft);
			sender.setAnchor("right", "", "right", "absolute", -78);
			sender.setValue(sHeaderSender);
			sender.setVisible(true);

			timestamp.setAnchor("top", "", "top", "absolute", nHeaderTop);
			timestamp.setAnchor("right", "", "right", "absolute", -16);
			timestamp.setValue(tostring(_tData.sTime or ""));
			timestamp.setVisible(true);
		end);

		if bHideBody then
			pcall(function()
				body_text.setValue("");
				body_text.setVisible(false);
				links.setAnchor("top", "", "top", "absolute", nLinkTop);
			end);
			local sPlainBody = (trimStr(sBody) ~= "") and trimStr(sBody) or sFallbackLinks;
			_sPlainText = (sPlainBody ~= "") and (sHeaderSender .. ": " .. sPlainBody) or sHeaderSender;
			nPadBot = 10;
		else
			pcall(function()
				body_text.setAnchor("top", "", "top", "absolute", nBodyTop);
				body_text.setAnchor("left", "", "left", "absolute", 16);
				body_text.setAnchor("right", "", "right", "absolute", -16);
				body_text.setVisible(true);
				links.setAnchor("top", "body_text", "bottom", "absolute", 2);
			end);
			body_text.setValue(sBody);
			_sPlainText = (sBody ~= "") and (sHeaderSender .. ": " .. sBody) or sHeaderSender;
			nPadBot = 14;
		end

		nLinkLeft, nLinkRight = 16, 16;
		pcall(function() min_pad.setAnchoredHeight(1); end);
	else
		local sMode = tostring(_tData.sMode or "");
		local tMode = MODE_LAYOUT[sMode];
		local sFrame = tMode and tMode.sFrame or nil;
		local nPadX = tMode and tMode.nPadX or 8;
		local nPadTop = tMode and tMode.nPadTop or 4;
		nPadBot = tMode and tMode.nPadBot or 6;

		pcall(function()
			if setFrame then
				setFrame(sFrame);
			end
			sender.setVisible(false);
			timestamp.setVisible(false);
		end);

		local bHasAsset = applyAvatar(
			tostring(_tData.sAssetType or ""),
			tostring(_tData.sAssetName or ""),
			tostring(_tData.sBadgeIcon or ""),
			"",
			nPadX,
			nPadTop
		);
		local nTextLeft = bHasAsset and (nPadX + 42) or nPadX;

		local sDisplay = tostring(_tData.sDisplayText or "");
		if sDisplay == "" then
			sDisplay = sBody;
			if _tData.bSecret and Session and Session.IsHost then
				sDisplay = "(GM only) " .. sDisplay;
			end
		end

		if bHideBody then
			pcall(function()
				body_text.setValue("");
				body_text.setVisible(false);
				links.setAnchor("top", "", "top", "absolute", nPadTop);
			end);
			_sPlainText = (trimStr(sDisplay) ~= "") and sDisplay or sFallbackLinks;
		else
			pcall(function()
				body_text.setAnchor("top", "", "top", "absolute", nPadTop);
				body_text.setAnchor("left", "", "left", "absolute", nTextLeft);
				body_text.setAnchor("right", "", "right", "absolute", -nPadX);
				body_text.setVisible(true);
				links.setAnchor("top", "body_text", "bottom", "absolute", 2);
			end);
			_sPlainText = sDisplay;
			body_text.setValue(sDisplay);
		end

		nLinkLeft, nLinkRight = nTextLeft, nPadX;
		pcall(function() min_pad.setAnchoredHeight(bHasAsset and (nPadTop + 36 + nPadBot) or 1); end);
	end

	if links then
		pcall(function()
			links.closeAll();
			links.setAnchor("left", "", "left", "absolute", nLinkLeft);
			links.setAnchor("right", "", "right", "absolute", -nLinkRight);
		end);
		for _, tShortcut in ipairs(aValidShortcuts) do
			local wLink = links.createWindowWithClass("decc_card_link");
			if wLink and wLink.setData then
				wLink.setData(tShortcut);
			end
		end
	end

	onHeaderLayout();
	pcall(function()
		sizer.setAnchoredHeight(nPadBot);
	end);
end

function onCardDrag(draginfo)
	if DeeEmmaChatCards and DeeEmmaChatCards.onPlainCardDrag then
		return DeeEmmaChatCards.onPlainCardDrag(self, draginfo);
	end
	return nil;
end

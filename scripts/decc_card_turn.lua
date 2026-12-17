--
-- Windowclass script for decc_card_turn.
-- Manages the collapsed summary header and the zero-height expandable drawer
-- containing bulleted turn steps, the full narrative description, and optional record links.
--

local DETAILS_INSET = 32;
local FALLBACK_WIDTH = 300;
local LINE_HEIGHT = 18;
local TOP_PAD = 4;
local BULLET_INDENT = 12;
local PARAGRAPH_GAP = 8;

local _tData = nil;
local _bExpanded = false;
local _bHasDetails = false;
local _bStoryBox = false;
local _nRenderedWidth = nil;
local _aSteps = {};
local _sDescription = "";
local _aLinks = {};
local _wBadgeWidget = nil;
local _wBadgeBmp = nil;

function onInit()
	if registerMenuItem then
		local sToggle = (Interface and Interface.getString and Interface.getString("decc_menu_toggle")) or "";
		local sCopy = (Interface and Interface.getString and Interface.getString("decc_menu_copy")) or "";
		registerMenuItem(sToggle ~= "" and sToggle or "Expand / Collapse", "expand_down", 1);
		registerMenuItem(sCopy ~= "" and sCopy or "Copy Text", "chatclipboard", 2);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 1 then
		toggleExpanded();
	elseif nSelection == 2 and DeeEmmaChatCards and DeeEmmaChatCards.copyToClipboard then
		DeeEmmaChatCards.copyToClipboard(getPlainText());
	end
end

function onClose()
	if DeeEmmaChatCards then
		DeeEmmaChatCards.releaseControlState(details);
		DeeEmmaChatCards.forgetCard(self);
	end
end

local function extractSteps(t)
	local aSteps = {};
	if type(t.aSteps) == "table" then
		for _, v in ipairs(t.aSteps) do
			local s = tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "");
			if s ~= "" then
				table.insert(aSteps, s);
			end
		end
		return aSteps;
	end
	local nCount = tonumber(t.sStepCount) or 0;
	local i = 1;
	while (nCount > 0 and i <= nCount) or ((nCount == 0) and (t["sStep" .. i] ~= nil)) do
		local s = tostring(t["sStep" .. i] or ""):gsub("^%s+", ""):gsub("%s+$", "");
		if s ~= "" then
			table.insert(aSteps, s);
		end
		i = i + 1;
	end
	return aSteps;
end

local function extractLinks(t)
	local aLinks = {};
	if type(t.aLinks) == "table" then
		for _, l in ipairs(t.aLinks) do
			if type(l) == "table" and ((l.class or l.sClass or "") ~= "" or (l.recordname or l.sRecord or "") ~= "") then
				table.insert(aLinks, l);
			end
		end
		return aLinks;
	end
	local nCount = tonumber(t.sLinkCount) or 0;
	local i = 1;
	while (nCount > 0 and i <= nCount) or ((nCount == 0) and (t["sLink" .. i .. "Record"] ~= nil or t["sLink" .. i .. "Class"] ~= nil)) do
		local sClass = tostring(t["sLink" .. i .. "Class"] or "");
		local sRecord = tostring(t["sLink" .. i .. "Record"] or "");
		local sDesc = tostring(t["sLink" .. i .. "Desc"] or "");
		if sClass ~= "" or sRecord ~= "" then
			table.insert(aLinks, { sClass = sClass, sRecord = sRecord, sDesc = sDesc });
		end
		i = i + 1;
	end
	return aLinks;
end

local function clearBadgeWidgets()
	if _wBadgeWidget then
		pcall(function() _wBadgeWidget.destroy(); end);
		_wBadgeWidget = nil;
	end
	if _wBadgeBmp then
		pcall(function() _wBadgeBmp.destroy(); end);
		_wBadgeBmp = nil;
	end
end

local function setBadgeDisplay(sBadge, sIcon)
	sBadge = tostring(sBadge or ""):gsub("^%s+", ""):gsub("%s+$", "");
	sIcon = tostring(sIcon or ""):gsub("^%s+", ""):gsub("%s+$", "");

	if sIcon ~= "" then
		clearBadgeWidgets();
		pcall(function() badge.setFrame(nil); end);
		pcall(function() badge.setAnchoredWidth(36); end);
		pcall(function() badge.setAnchoredHeight(36); end);
		pcall(function()
			_wBadgeBmp = badge.addBitmapWidget({
				name = "badge_icon_bmp",
				icon = sIcon,
				w = 36,
				h = 36,
			});
		end);
		return;
	end

	if _wBadgeBmp then
		pcall(function() _wBadgeBmp.destroy(); end);
		_wBadgeBmp = nil;
	end

	if sBadge == "" then
		clearBadgeWidgets();
		pcall(function() badge.setFrame(nil); end);
		pcall(function() badge.setAnchoredWidth(1); end);
		pcall(function() badge.setAnchoredHeight(20); end);
		return;
	end

	pcall(function() badge.setFrame("buttonup"); end);
	pcall(function() badge.setAnchoredWidth(28); end);
	pcall(function() badge.setAnchoredHeight(22); end);
	if not _wBadgeWidget then
		pcall(function()
			_wBadgeWidget = badge.addTextWidget({
				name = "badge_text",
				font = "button-white",
				text = sBadge,
				position = "center",
			});
		end);
	else
		pcall(function() _wBadgeWidget.setText(sBadge); end);
	end
end

function hasDetails()
	return _bHasDetails;
end

function isExpanded()
	return _bExpanded;
end

function getPlainText()
	if not _tData then
		return "";
	end
	if tostring(_tData.sCopyText or "") ~= "" then
		return tostring(_tData.sCopyText);
	end
	if DeeEmmaChatCards and DeeEmmaChatCards.composePlainFallback then
		return DeeEmmaChatCards.composePlainFallback({
			summary = _tData.sSummary,
			steps = _aSteps,
			description = _sDescription,
		});
	end
	return tostring(_tData.sSummary or "");
end

function setData(t)
	_tData = t or {};
	_bStoryBox = (_tData.bStoryBox == true);
	local sSender = tostring(_tData.sSender or "");
	if (_tData.sSecret == "1" or _tData.bSecret) and Session and Session.IsHost then
		sSender = "(GM only) " .. sSender;
	elseif _tData.sWhisper == "1" then
		sSender = "[Whisper] " .. sSender;
	end
	local sBadge = tostring(_tData.sBadge or "");
	local sIcon = tostring(_tData.sIcon or "");
	local sTime = tostring(_tData.sTime or "");
	local sSummary = tostring(_tData.sSummary or "");

	_aSteps = extractSteps(_tData);
	_aLinks = extractLinks(_tData);
	_sDescription = tostring(_tData.sDescription or ""):gsub("^%s+", ""):gsub("%s+$", "");
	_bHasDetails = (#_aSteps > 0) or (_sDescription ~= "");
	_nRenderedWidth = nil;

	if _bStoryBox then
		pcall(function() if setFrame then setFrame("decc_frame_story"); end end);
		pcall(function() sender.setColor("FF5E3B16"); end);
		pcall(function() timestamp.setColor("FF7D6346"); end);
		pcall(function() summary.setColor("FF26190D"); end);
	else
		pcall(function() if setFrame then setFrame("chatframe_story"); end end);
	end

	setBadgeDisplay(sBadge, sIcon);
	sender.setValue(sSender);
	timestamp.setValue(sTime);
	summary.setValue(sSummary);

	if links then
		pcall(function() links.closeAll(); end);
		for _, tLink in ipairs(_aLinks) do
			local wLink = links.createWindowWithClass("decc_card_link");
			if wLink and wLink.setData then
				wLink.setData(tLink);
			end
		end
	end

	if _bHasDetails then
		pcall(function() expand_btn.setVisible(true); end);
		local bDefaultExp = (DeeEmmaChatCards and DeeEmmaChatCards.isDefaultExpanded and DeeEmmaChatCards.isDefaultExpanded()) == true;
		_bExpanded = (_tData.bExpanded == true) or (_tData.sExpanded == "1") or bDefaultExp;
		pcall(function() expand_btn.setValue(_bExpanded and 1 or 0); end);
		pcall(function()
			summary.setTooltipText(_bExpanded and "Click to collapse details" or "Click to expand details");
		end);
	else
		pcall(function() expand_btn.setVisible(false); end);
		_bExpanded = false;
		pcall(function() expand_btn.setValue(0); end);
		pcall(function() summary.setTooltipText(""); end);
	end

	applyDrawerState(true);
end

function setExpanded(bOpen)
	if not _bHasDetails then
		return false;
	end
	local bNext = (bOpen and true or false);
	_bExpanded = bNext;
	pcall(function() expand_btn.setValue(_bExpanded and 1 or 0); end);
	pcall(function()
		summary.setTooltipText(_bExpanded and "Click to collapse details" or "Click to expand details");
	end);
	applyDrawerState(true);
	if _bExpanded and DeeEmmaChatCards and DeeEmmaChatCards.onCardExpanded then
		DeeEmmaChatCards.onCardExpanded(self);
	end
	return true;
end

function toggleExpanded()
	return setExpanded(not _bExpanded);
end

function getDetailsWidth()
	local nWidth = details.getSize();
	if (nWidth or 0) > 0 then
		return nWidth;
	end
	local nCardWidth = getSize();
	if (nCardWidth or 0) > DETAILS_INSET then
		return nCardWidth - DETAILS_INSET;
	end
	return FALLBACK_WIDTH;
end

local function buildSegments()
	local aSegments = {};
	for _, sStep in ipairs(_aSteps) do
		local sKey, sVal = sStep:match("^([^:]+):%s*(.+)$");
		if sKey and sVal then
			local tKeySeg = {
				sText = "- " .. sKey .. ":",
				sFont = "sheetlabel",
				bNewLine = true,
				nIndent = BULLET_INDENT,
			};
			local tValSeg = {
				sText = sVal,
				sFont = "sheettext",
				nIndent = BULLET_INDENT,
			};
			if _bStoryBox then
				tKeySeg.sColor = "FF5E3B16";
				tValSeg.sColor = "FF26190D";
			end
			table.insert(aSegments, tKeySeg);
			table.insert(aSegments, tValSeg);
		else
			local tDashSeg = {
				sText = "-",
				sFont = "sheetlabel",
				bNewLine = true,
				nIndent = BULLET_INDENT,
			};
			local tStepSeg = {
				sText = sStep,
				sFont = "sheettext",
				nIndent = BULLET_INDENT,
			};
			if _bStoryBox then
				tDashSeg.sColor = "FF5E3B16";
				tStepSeg.sColor = "FF26190D";
			end
			table.insert(aSegments, tDashSeg);
			table.insert(aSegments, tStepSeg);
		end
	end

	if _sDescription ~= "" then
		local sNormDesc = _sDescription:gsub("\r\n", "\n"):gsub("\r", "\n");
		local nPara = 0;
		for sPara in (sNormDesc .. "\n\n"):gmatch("(.-)\n%s*\n") do
			local sCleanPara = sPara:gsub("^%s+", ""):gsub("%s+$", "");
			if sCleanPara ~= "" then
				nPara = nPara + 1;
				local tDescSeg = {
					sText = sCleanPara,
					sFont = "chatfont",
					bNewLine = true,
					nTopGap = (nPara > 1 or #_aSteps > 0) and PARAGRAPH_GAP or 0,
					nIndent = 0,
				};
				if _bStoryBox then
					tDescSeg.sColor = "FF26190D";
				end
				table.insert(aSegments, tDescSeg);
			end
		end
	end
	return aSegments;
end

function applyDrawerState(bForce)
	if (not _bExpanded) or (not _bHasDetails) then
		if DeeEmmaChatCards then
			DeeEmmaChatCards.clearRichText(details);
		end
		pcall(function() divider.setFrame(nil); end);
		pcall(function() divider.setAnchoredHeight(0); end);
		pcall(function() details.setAnchoredHeight(0); end);
		_nRenderedWidth = nil;
		return;
	end

	local nWidth = getDetailsWidth();
	if (not bForce) and (nWidth == _nRenderedWidth) then
		return;
	end
	_nRenderedWidth = nWidth;

	pcall(function() divider.setFrame("separatorline"); end);
	pcall(function() divider.setAnchoredHeight(8); end);

	local aSegments = buildSegments();
	local nHeight = 0;
	if DeeEmmaChatCards then
		nHeight = DeeEmmaChatCards.setRichText(details, aSegments, nWidth, LINE_HEIGHT, TOP_PAD);
	end
	pcall(function() details.setAnchoredHeight(nHeight); end);
end

function onBodyLayout()
	if _bExpanded and _bHasDetails then
		applyDrawerState(false);
	end
end

function onCardDrag(draginfo)
	if not (_tData and draginfo) then
		return nil;
	end
	local sFull = getPlainText();
	pcall(function()
		draginfo.setType("string");
		draginfo.setDescription(tostring(_tData.sSummary or ""));
		draginfo.setStringData(sFull);
	end);
	return true;
end

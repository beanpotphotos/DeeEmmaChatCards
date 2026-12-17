--
-- Windowclass script for decc_card_attack.
-- Collapsed view shows attacker portrait, prominent hit/miss/crit/fumble icon,
-- clean 1-line summary ("Rook attacks Orc and HITS"), and a large color-coded d20
-- badge with the modified attack total inside.
-- Expanding reveals Weapon, Target, Modifiers/Tags, Raw Roll, and the vanilla diebox.
--

local DETAILS_INSET = 32;
local FALLBACK_WIDTH = 300;
local LINE_HEIGHT = 18;
local TOP_PAD = 4;
local BULLET_INDENT = 12;

local _tData = nil;
local _aDice = {};
local _bExpanded = false;
local _nOrigTotal = 0;
local _nActiveTotal = 0;
local _sModifierTag = "";
local _sSummaryText = "";
local _sD20Icon = "d20icon";
local _sOutcomeLabel = "";
local _sOutcomeColor = "FF3D2E20";
local DARK_OUTCOME_COLORS = {
	["FF3D2E20"] = "FFE6DCCB",
	["FF555555"] = "FFC0C4CC",
	["FF006600"] = "FF5FE396",
	["FF990000"] = "FFFF7676",
	["FF8B1A1A"] = "FFFF8585",
	["FF1F4E79"] = "FF7EC0FF",
	["FF5B2C6F"] = "FFD49BFF",
	["FF146B5C"] = "FF6FE5CE",
	["FF84145C"] = "FFFF7EC8",
	["FF7A5200"] = "FFF5C76B",
};

local function resolveOutcomeColor(sColor)
	if DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme() then
		return DARK_OUTCOME_COLORS[sColor] or sColor;
	end
	return sColor;
end
local _nRenderedWidth = nil;
local _nSummaryWidth = nil;
local _nSummaryTop = 48;
local _nBoxWidth = 104;
local _nBoxHeight = 52;
local _aDieBoxWidgets = {};
local _aD20Widgets = {};
local _wAvatarWidget = nil;
local _wAvatarTextWidget = nil;
local _wBadgeWidget = nil;
local _wOutcomeWidget = nil;

local function strRes(sKey, sFallback)
	if Interface and Interface.getString then
		local s = Interface.getString(sKey);
		if s and s ~= "" then
			return s;
		end
	end
	return sFallback;
end

function onInit()
	if registerMenuItem then
		registerMenuItem(strRes("decc_menu_toggle", "Expand / Collapse"), "expand_down", 1);
		registerMenuItem(strRes("decc_menu_copy", "Copy Text"), "chatclipboard", 2);
		registerMenuItem(strRes("decc_menu_half", "Half Total"), "halve", 3);
		registerMenuItem(strRes("decc_menu_double", "Double Total"), "double", 4);
		registerMenuItem(strRes("decc_menu_negate", "Negate Total"), "negate", 5);
		registerMenuItem(strRes("decc_menu_reset", "Reset Total"), "reset", 6);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 1 then
		toggleExpanded();
	elseif nSelection == 2 then
		if DeeEmmaChatCards and DeeEmmaChatCards.copyToClipboard then
			DeeEmmaChatCards.copyToClipboard(getPlainText());
		end
	elseif nSelection == 3 then
		applyTotalTransform("half");
	elseif nSelection == 4 then
		applyTotalTransform("double");
	elseif nSelection == 5 then
		applyTotalTransform("negate");
	elseif nSelection == 6 then
		applyTotalTransform("reset");
	end
end

local function clearWidgets(aList)
	for _, wgt in ipairs(aList) do
		pcall(function() wgt.destroy(); end);
	end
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
	if _wOutcomeWidget then
		pcall(function() _wOutcomeWidget.destroy(); end);
		_wOutcomeWidget = nil;
	end
	pcall(function() avatar_icon.setFrame(nil); end);
end

function onClose()
	clearWidgets(_aDieBoxWidgets);
	_aDieBoxWidgets = {};
	clearWidgets(_aD20Widgets);
	_aD20Widgets = {};
	clearAvatarWidgets();
	if DeeEmmaChatCards then
		DeeEmmaChatCards.clearRichText(summary);
		DeeEmmaChatCards.releaseControlState(summary, details);
		DeeEmmaChatCards.forgetCard(self);
	end
end

function hasDetails()
	return true;
end

function isExpanded()
	return _bExpanded;
end

function getActiveTotal()
	return _nActiveTotal;
end

function getSummaryText()
	return _sSummaryText;
end

function getPlainText()
	if not _tData then
		return "";
	end
	local sCat = tostring(_tData.sCategory or "attack"):lower();
	if sCat == "effect" then
		local aLines = { _sSummaryText };
		if tostring(_tData.sLabel or "") ~= "" then
			table.insert(aLines, "- Effect: " .. tostring(_tData.sLabel));
		end
		if tostring(_tData.sTags or "") ~= "" then
			table.insert(aLines, "- Modifiers: " .. tostring(_tData.sTags));
		end
		if tostring(_tData.sTarget or "") ~= "" then
			table.insert(aLines, "- Target: " .. tostring(_tData.sTarget));
		end
		if tostring(_tData.sSaveOrigin or "") ~= "" then
			table.insert(aLines, "- Applied By: " .. tostring(_tData.sSaveOrigin));
		end
		if tostring(_tData.sRawDesc or "") ~= "" then
			table.insert(aLines, "- Raw: " .. tostring(_tData.sRawDesc));
		end
		return table.concat(aLines, "\n");
	elseif sCat == "xp" then
		local aLines = { _sSummaryText };
		if _tData.nXPTotal ~= nil then
			table.insert(aLines, "- Total XP: " .. tostring(_tData.nXPTotal));
		end
		if type(_tData.aXPRecipients) == "table" then
			for _, r in ipairs(_tData.aXPRecipients) do
				local sSign = ((tonumber(r.nXP) or 0) >= 0) and "+" or "";
				table.insert(aLines, "- " .. tostring(r.sName or "PC") .. ": " .. sSign .. tostring(r.sXPText or r.nXP or 0) .. " XP");
			end
		end
		if tostring(_tData.sRawDesc or "") ~= "" then
			table.insert(aLines, "- Raw: " .. tostring(_tData.sRawDesc));
		end
		return table.concat(aLines, "\n");
	elseif sCat == "table" then
		local aLines = { _sSummaryText .. " (" .. tostring(_nActiveTotal) .. ")" };
		if tostring(_tData.sLabel or "") ~= "" then
			table.insert(aLines, "- Table: " .. tostring(_tData.sLabel));
		end
		if tostring(_tData.sTableResult or "") ~= "" then
			table.insert(aLines, "- Result: " .. tostring(_tData.sTableResult));
		end
		if type(_tData.aTableSteps) == "table" then
			for i, st in ipairs(_tData.aTableSteps) do
				local sStep = tostring(st.sTable or "Table") .. " (" .. tostring(st.sExpr or "dice") .. " = " .. tostring(st.nTotal or 0) .. ")";
				if tostring(st.sText or "") ~= "" then
					sStep = sStep .. " -> " .. tostring(st.sText);
				end
				table.insert(aLines, "- Roll " .. tostring(i) .. ": " .. sStep);
			end
		end
		if tostring(_tData.sRawDesc or "") ~= "" then
			table.insert(aLines, "- Raw Roll: " .. tostring(_tData.sRawDesc));
		end
		return table.concat(aLines, "\n");
	end
	local aLines = { _sSummaryText .. " (" .. tostring(_nActiveTotal) .. ")" };
	local sWeapon = tostring(_tData.sWeapon or "");
	if sWeapon ~= "" then
		table.insert(aLines, "- Weapon: " .. sWeapon);
	elseif tostring(_tData.sLabel or "") ~= "" then
		table.insert(aLines, "- Action: " .. tostring(_tData.sLabel));
	end
	if (_tData.sDamageTypes or "") ~= "" then
		table.insert(aLines, "- Damage Types: " .. tostring(_tData.sDamageTypes));
	end
	if (_tData.sAppliedLine or "") ~= "" then
		table.insert(aLines, "- Applied: " .. tostring(_tData.sAppliedLine));
	end
	local sTags = tostring(_tData.sTags or "");
	if sTags ~= "" then
		table.insert(aLines, "- Modifiers: " .. sTags);
	end
	local sExpr = tostring(_tData.sExpr or "d20");
	table.insert(aLines, "- Roll: " .. sExpr .. " = " .. tostring(_nActiveTotal));
	if (_tData.sRawDesc or "") ~= "" then
		table.insert(aLines, "- Raw Roll: " .. tostring(_tData.sRawDesc));
	end
	return table.concat(aLines, "\n");
end

local function applyAvatarAndIcons(t, sOutcomeIcon)
	clearAvatarWidgets();
	local sAssetType = tostring(t.sAssetType or "");
	local sAssetName = tostring(t.sAssetName or "");
	local sBadgeIcon = tostring(t.sBadgeIcon or "");
	local sSender = tostring(t.sSender or "");
	local bHasAsset = (sAssetName ~= "");

	if bHasAsset and sAssetType == "token" then
		local bTokOk = pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setVisible(true);
			avatar_token.setPrototype(sAssetName);
		end);
		if not bTokOk then
			pcall(function()
				avatar_token.setVisible(false);
				avatar_icon.setAnchoredWidth(36);
				avatar_icon.setAnchoredHeight(36);
				avatar_icon.setVisible(true);
				_wAvatarWidget = avatar_icon.addBitmapWidget({
					name = "decc_atk_avatar",
					asset = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end
	elseif bHasAsset then
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchoredWidth(36);
			avatar_icon.setAnchoredHeight(36);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_atk_avatar",
				icon = sAssetName,
				w = 36,
				h = 36,
			});
		end);
	elseif sSender ~= "" then
		local sInitials = (DeeEmmaChatCards and DeeEmmaChatCards.deriveBadge and DeeEmmaChatCards.deriveBadge(sSender)) or sSender:sub(1, 2):upper();
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchoredWidth(28);
			avatar_icon.setAnchoredHeight(22);
			avatar_icon.setFrame("buttonup");
			avatar_icon.setVisible(true);
			_wAvatarTextWidget = avatar_icon.addTextWidget({
				name = "decc_atk_badge_txt",
				font = "button-white",
				text = sInitials,
			});
		end);
	else
		pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setVisible(false);
		end);
	end

	if sBadgeIcon ~= "" then
		pcall(function()
			badge_icon.setVisible(true);
			_wBadgeWidget = badge_icon.addBitmapWidget({
				name = "decc_atk_badge",
				icon = sBadgeIcon,
				w = 18,
				h = 18,
			});
		end);
	else
		pcall(function() badge_icon.setVisible(false); end);
	end

	if (sOutcomeIcon or "") ~= "" then
		pcall(function()
			outcome_icon.setVisible(true);
			_wOutcomeWidget = outcome_icon.addBitmapWidget({
				name = "decc_atk_outcome",
				icon = sOutcomeIcon,
				w = 26,
				h = 26,
			});
		end);
	else
		pcall(function() outcome_icon.setVisible(false); end);
	end
end

local _sOutcomeIcon = "action_attack";

local tDiceBases = { d4 = true, d6 = true, d8 = true, d10 = true, d12 = true, d20 = true };

local function pickDieIcon(aDice, sColorCode, sFallbackBase)
	local sBase = nil;
	for _, d in ipairs(aDice or {}) do
		local sRaw = tostring((type(d) == "table" and d.sType) or ""):lower();
		local sCand = sRaw:match("(d%d+)");
		if not sCand then
			local sDigits = sRaw:match("^[rgbp](%d+)$");
			if sDigits then
				sCand = "d" .. sDigits;
			end
		end
		if sCand and tDiceBases[sCand] then
			sBase = sCand;
			break;
		end
	end
	if not sBase then
		sBase = sFallbackBase or "d20";
	end
	return sBase .. (sColorCode or "") .. "icon";
end

local function getBadgeWidth()
	local nLen = #(_sOutcomeLabel or "");
	if nLen > 9 then
		return 88;
	elseif nLen > 6 then
		return 72;
	end
	return 56;
end

local function renderTotalD20()
	clearWidgets(_aD20Widgets);
	_aD20Widgets = {};
	if not total_d20 then
		return;
	end

	local sCat = _tData and tostring(_tData.sCategory or ""):lower() or "";
	local bNoDie = (sCat == "effect" or sCat == "xp");
	pcall(function()
		local nBadgeW = getBadgeWidth();
		total_d20.setAnchoredWidth(nBadgeW);
		if summary then
			summary.setAnchor("right", "", "right", "absolute", -(nBadgeW + 14));
		end

		if bNoDie then
			total_d20.setAnchor("top", "", "top", "absolute", _nSummaryTop);
			total_d20.setAnchoredHeight(22);
			if summary_pad then
				summary_pad.setAnchoredHeight(_nSummaryTop + 26);
			end
			if (_sOutcomeLabel or "") ~= "" then
				local wOutcome = total_d20.addTextWidget({
					name = "decc_atk_outcome_lbl",
					font = "sheetlabel",
					text = _sOutcomeLabel,
					position = "top",
					x = 0,
					y = 10,
				});
				if wOutcome then
					pcall(function() wOutcome.setColor(resolveOutcomeColor(_sOutcomeColor)); end);
					table.insert(_aD20Widgets, wOutcome);
				end
			end
			total_d20.setTooltipText(_sSummaryText .. " (click to expand details)");
			return;
		end

		total_d20.setAnchor("top", "", "top", "absolute", math.max(36, _nSummaryTop - 12));
		total_d20.setAnchoredHeight(52);
		if summary_pad then
			summary_pad.setAnchoredHeight(math.max(96, _nSummaryTop + 48));
		end

		local wIcon = total_d20.addBitmapWidget({
			name = "decc_atk_d20_icon",
			icon = _sD20Icon,
			position = "top",
			x = 0,
			y = 17,
			w = 34,
			h = 34,
		});
		if wIcon then
			table.insert(_aD20Widgets, wIcon);
		end
		local wVal = total_d20.addTextWidget({
			name = "decc_atk_d20_val",
			font = "dieresult",
			text = tostring(_nActiveTotal),
			position = "top",
			x = 0,
			y = 17,
		});
		if wVal then
			table.insert(_aD20Widgets, wVal);
		end
		if (_sOutcomeLabel or "") ~= "" then
			local wOutcome = total_d20.addTextWidget({
				name = "decc_atk_outcome_lbl",
				font = "sheetlabel",
				text = _sOutcomeLabel,
				position = "top",
				x = 0,
				y = 43,
			});
			if wOutcome then
				pcall(function() wOutcome.setColor(resolveOutcomeColor(_sOutcomeColor)); end);
				table.insert(_aD20Widgets, wOutcome);
			end
		end
		local sExpr = tostring((_tData and _tData.sExpr) or "dice");
		local sSuffix = (_sModifierTag ~= "") and (" (" .. _sModifierTag .. ")") or "";
		local sOutNote = ((_sOutcomeLabel or "") ~= "") and (" [" .. _sOutcomeLabel .. "]") or "";
		if _tData and _tData.bResultGMOnly and Session and Session.IsHost then
			sOutNote = sOutNote .. " [GM only outcome]";
		end
		total_d20.setTooltipText(sExpr .. sSuffix .. " = " .. tostring(_nActiveTotal) .. sOutNote .. " (click to expand; drag to apply)");
	end);
end

function renderDieBox()
	clearWidgets(_aDieBoxWidgets);
	_aDieBoxWidgets = {};
	if not diebox then
		return;
	end

	local sExpr = tostring((_tData and _tData.sExpr) or "d20");
	if _sModifierTag ~= "" then
		sExpr = sExpr .. " (" .. _sModifierTag .. ")";
	end

	local nWIdx = 0;
	local wExpr = diebox.addTextWidget({
		name = "decc_db_expr",
		font = "diceexpr",
		text = sExpr,
		position = "topleft",
		x = 0,
		y = 0,
	});
	if wExpr then
		table.insert(_aDieBoxWidgets, wExpr);
	end
	local nExprW = (wExpr and wExpr.getSize()) or (#sExpr * 7);

	local nCount = #_aDice;
	local nCols = math.min(math.max(nCount, 1), 6);
	local nRows = math.max(1, math.ceil(nCount / 6));
	local nLeftColW = math.max(nExprW, nCols * 26);

	local sTotalText = tostring(_nActiveTotal);
	local wTotal = diebox.addTextWidget({
		name = "decc_db_total",
		font = "diemod",
		text = sTotalText,
		position = "topleft",
		x = 0,
		y = 0,
	});
	if wTotal then
		table.insert(_aDieBoxWidgets, wTotal);
	end
	local nTotalW = math.max(20, (wTotal and wTotal.getSize()) or (#sTotalText * 12));

	_nBoxWidth = math.max(92, 12 + nLeftColW + 12 + nTotalW + 12);
	_nBoxHeight = math.max(52, 22 + nRows * 26 + 6);

	if wExpr then
		wExpr.setPosition("topleft", 12 + math.floor(nExprW / 2), 11);
	end

	for i, d in ipairs(_aDice) do
		local nRow = math.floor((i - 1) / 6);
		local nCol = (i - 1) % 6;
		local nCx = 12 + nCol * 26 + 12;
		local nCy = 22 + nRow * 26 + 12;

		local sIcon = DeeEmmaChatCards and DeeEmmaChatCards.resolveDieIcon(d.sType, d.sIcon) or "d20icon";
		nWIdx = nWIdx + 1;
		local wBmp = diebox.addBitmapWidget({
			name = "decc_db_icon_" .. nWIdx,
			icon = sIcon,
			w = 24,
			h = 24,
			position = "topleft",
			x = nCx,
			y = nCy,
		});
		if wBmp then
			table.insert(_aDieBoxWidgets, wBmp);
			if (d.sColor or "") ~= "" then
				pcall(function() wBmp.setColor(d.sColor); end);
			elseif d.bDropped then
				pcall(function() wBmp.setColor("80FFFFFF"); end);
			end
		end

		local wNum = diebox.addTextWidget({
			name = "decc_db_val_" .. nWIdx,
			font = "dieresult",
			text = tostring(d.nVal or 0),
			position = "topleft",
			x = nCx,
			y = nCy,
		});
		if wNum then
			table.insert(_aDieBoxWidgets, wNum);
			if d.bDropped then
				pcall(function() wNum.setColor("B0DDDDDD"); end);
			end
		end
	end

	if wTotal then
		wTotal.setPosition("topleft",
			12 + nLeftColW + 10 + math.floor(nTotalW / 2),
			math.floor(_nBoxHeight / 2));
	end

	pcall(function()
		diebox.setAnchoredWidth(_nBoxWidth);
		diebox.setAnchoredHeight(_nBoxHeight);
		diebox.setTooltipText(sExpr .. " = " .. sTotalText .. " (drag to apply; right-click for Half/Double/Negate)");
	end);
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

local function addBullet(aSegments, sHeader, sValue, sValFont)
	if tostring(sValue or "") == "" then
		return;
	end
	table.insert(aSegments, {
		sText = sHeader,
		sFont = "sheetlabel",
		bNewLine = true,
		nIndent = BULLET_INDENT,
	});
	table.insert(aSegments, {
		sText = tostring(sValue),
		sFont = sValFont or "sheettext",
		nIndent = BULLET_INDENT,
	});
end

local function getSaveCategoryDisplay(t, sCat)
	local sLbl = tostring(t.sLabel or "");
	if sLbl ~= "" then
		return sLbl;
	end
	if sCat == "death" then
		return "Death Saving Throw";
	elseif sCat == "concentration" then
		return "Concentration";
	elseif sCat == "systemshock" then
		return "System Shock";
	end
	return "Saving Throw";
end

local EFFECT_STATUS_DISPLAY = {
	applied = "Applied",
	expired = "Expired",
	removed = "Removed",
	disabled = "Disabled",
	deactivated = "Deactivated",
	exists = "Already Exists",
	stronger = "Stronger Effect Exists",
	immune = "Target Immune",
	partial_immune = "Partially Immune",
	updated = "Updated",
	used = "Single Mod Used",
	allowsave = "Allows Save",
	transition = "Effect Updated",
	untargeted = "Ready to Apply",
};

local function buildSegments()
	local aSegments = {};
	local t = _tData or {};
	local sCat = tostring(t.sCategory or "attack"):lower();
	local bCanSeeOutcome = (t.bShowResult == true) or (Session and Session.IsHost);

	if sCat == "effect" then
		local sEffStatus = tostring(t.sResult or "applied"):lower();
		addBullet(aSegments, "- Effect:", t.sLabel);
		addBullet(aSegments, "- Modifiers:", t.sTags);
		addBullet(aSegments, "- Target:", t.sTarget);
		addBullet(aSegments, "- Applied By:", t.sSaveOrigin);
		if sEffStatus == "partial_immune" then
			addBullet(aSegments, "- Immune To:", t.sAppliedLine);
		elseif sEffStatus == "transition" then
			addBullet(aSegments, "- Next Effect:", t.sAppliedLine);
		end
		addBullet(aSegments, "- Status:", EFFECT_STATUS_DISPLAY[sEffStatus] or "Effect");
		addBullet(aSegments, "- Raw:", t.sRawDesc, "systemfont");
		return aSegments;
	elseif sCat == "xp" then
		if t.nXPTotal ~= nil then
			addBullet(aSegments, "- Total XP:", tostring(t.nXPTotal));
		end
		if type(t.aXPRecipients) == "table" then
			for _, r in ipairs(t.aXPRecipients) do
				local sSign = ((tonumber(r.nXP) or 0) >= 0) and "+" or "";
				addBullet(aSegments, "- " .. tostring(r.sName or "PC") .. ":", sSign .. tostring(r.sXPText or r.nXP or 0) .. " XP");
			end
		end
		addBullet(aSegments, "- Raw:", t.sRawDesc, "systemfont");
		return aSegments;
	elseif sCat == "table" then
		addBullet(aSegments, "- Table:", t.sLabel);
		addBullet(aSegments, "- Result:", t.sTableResult);
		if type(t.aTableSteps) == "table" then
			for i, st in ipairs(t.aTableSteps) do
				local sStepVal = tostring(st.sTable or "Table") .. " (" .. tostring(st.sExpr or "dice") .. " = " .. tostring(st.nTotal or 0) .. ")";
				if tostring(st.sText or "") ~= "" then
					sStepVal = sStepVal .. " -> " .. tostring(st.sText);
				end
				addBullet(aSegments, "- Roll " .. tostring(i) .. ":", sStepVal);
			end
		end
		if tostring(t.sTableOutput or "") ~= "" and tostring(t.sTableOutput) ~= "chat" then
			addBullet(aSegments, "- Output:", tostring(t.sTableOutput));
		end
		addBullet(aSegments, "- Raw Roll:", t.sRawDesc, "systemfont");
		return aSegments;
	elseif sCat == "attack" then
		addBullet(aSegments, "- Weapon:", (t.sWeapon ~= "" and t.sWeapon) or t.sLabel);
		if (t.sTarget or "") ~= "" then
			local sTargetVal = t.sTarget;
			if (t.sTargetAC or "") ~= "" and Session and Session.IsHost then
				sTargetVal = sTargetVal .. " (AC " .. t.sTargetAC .. ")";
			end
			addBullet(aSegments, "- Target:", sTargetVal);
		end
	elseif sCat == "save" or sCat == "death" or sCat == "concentration" or sCat == "systemshock" then
		addBullet(aSegments, "- Save:", getSaveCategoryDisplay(t, sCat));
		addBullet(aSegments, "- Source:", t.sSaveSource);
		if sCat == "save" then
			addBullet(aSegments, "- Forced By:", t.sSaveOrigin);
		end
		if bCanSeeOutcome then
			addBullet(aSegments, "- Target DC:", t.sTargetDC);
			addBullet(aSegments, "- Applied:", t.sAppliedLine);
		end
	elseif sCat == "check" then
		addBullet(aSegments, "- Check:", (t.sLabel ~= "" and t.sLabel) or "Ability Check");
		if bCanSeeOutcome then
			addBullet(aSegments, "- Target DC:", t.sTargetDC);
		end
	elseif sCat == "skill" then
		addBullet(aSegments, "- Skill:", (t.sLabel ~= "" and t.sLabel) or "Skill Check");
		if bCanSeeOutcome then
			addBullet(aSegments, "- Target DC:", t.sTargetDC);
		end
	elseif sCat == "init" then
		addBullet(aSegments, "- Action:", "Initiative");
	elseif sCat == "damage" then
		addBullet(aSegments, "- Source:", (t.sWeapon ~= "" and t.sWeapon) or t.sLabel);
		addBullet(aSegments, "- Target:", t.sTarget);
		addBullet(aSegments, "- Damage Types:", t.sDamageTypes);
		if bCanSeeOutcome then
			addBullet(aSegments, "- Applied:", t.sAppliedLine);
		end
	elseif sCat == "heal" or sCat == "temphp" or sCat == "recovery" then
		addBullet(aSegments, "- Source:", (t.sLabel ~= "" and t.sLabel) or ((sCat == "recovery") and "Hit Die" or ""));
		addBullet(aSegments, "- Target:", t.sTarget);
		if bCanSeeOutcome then
			addBullet(aSegments, "- Applied:", t.sAppliedLine);
		end
	elseif sCat == "recharge" then
		addBullet(aSegments, "- Ability:", (t.sLabel ~= "" and t.sLabel) or "Recharge");
		if bCanSeeOutcome and (t.sTargetDC or "") ~= "" then
			addBullet(aSegments, "- Threshold:", tostring(t.sTargetDC) .. "+");
		end
	else
		addBullet(aSegments, "- Roll:", (t.sLabel ~= "" and t.sLabel) or t.sExpr);
	end

	addBullet(aSegments, "- Modifiers:", t.sTags);
	addBullet(aSegments, "- Raw Roll:", t.sRawDesc, "systemfont");

	return aSegments;
end

function applyDrawerState(bForce)
	if not _bExpanded then
		if DeeEmmaChatCards then
			DeeEmmaChatCards.clearRichText(details);
		end
		pcall(function() divider.setFrame(nil); end);
		pcall(function() divider.setAnchoredHeight(0); end);
		pcall(function() divider.setAnchor("top", "summary", "bottom", "absolute", 4); end);
		pcall(function() details.setAnchoredHeight(0); end);
		pcall(function() diebox_holder.setAnchoredHeight(0); end);
		pcall(function() diebox.setVisible(false); end);
		_nRenderedWidth = nil;
		return;
	end

	local nWidth = getDetailsWidth();
	if (not bForce) and (nWidth == _nRenderedWidth) then
		return;
	end
	_nRenderedWidth = nWidth;

	local sCat = _tData and tostring(_tData.sCategory or ""):lower() or "";
	local bNoDie = (sCat == "effect" or sCat == "xp");
	local nMinDividerY = bNoDie and (_nSummaryTop + 22) or math.max(90, _nSummaryTop + 42);
	local nDividerOffset = 8;
	pcall(function()
		local _, nSumH = summary.getSize();
		if (_nSummaryTop + (nSumH or 18)) < nMinDividerY then
			nDividerOffset = (nMinDividerY - (_nSummaryTop + (nSumH or 18))) + 4;
		end
		divider.setAnchor("top", "summary", "bottom", "absolute", nDividerOffset);
		divider.setFrame("separatorline");
		divider.setAnchoredHeight(8);
	end);

	local aSegments = buildSegments();
	local nHeight = 0;
	if DeeEmmaChatCards then
		nHeight = DeeEmmaChatCards.setRichText(details, aSegments, nWidth, LINE_HEIGHT, TOP_PAD);
	end
	pcall(function() details.setAnchoredHeight(nHeight); end);

	if bNoDie or (#_aDice == 0) then
		pcall(function()
			diebox_holder.setAnchoredHeight(0);
			diebox.setVisible(false);
		end);
	else
		renderDieBox();
		pcall(function()
			diebox_holder.setAnchoredHeight(_nBoxHeight + 8);
			diebox.setVisible(true);
		end);
	end
end

local function getSummaryWidth()
	local nWidth = summary and summary.getSize();
	if (nWidth or 0) > 40 then
		return nWidth;
	end
	local nBadgeW = getBadgeWidth();
	local nCardWidth = getSize();
	if (nCardWidth or 0) > (14 + nBadgeW + 14 + 40) then
		return nCardWidth - (14 + nBadgeW + 14);
	end
	return FALLBACK_WIDTH - nBadgeW;
end

local function buildSummarySegments()
	local t = _tData or {};
	local sCat = tostring(t.sCategory or "attack"):lower();
	local sSender = tostring(t.sSender or "Actor");
	local sTarget = tostring(t.sTarget or "");
	if t.bFriendlyFire == true then
		if sCat == "save" then
			local sSavePart = (tostring(t.sLabel or "") ~= "") and (tostring(t.sLabel) .. " Save") or "Saving Throw";
			local sSaveSource = tostring(t.sSaveSource or "");
			local sTail = (sSaveSource ~= "") and ("makes a " .. sSavePart .. " vs " .. sSaveSource) or ("makes a " .. sSavePart);
			return {
				{ sText = sSender, sFont = "sheetlabel", sColor = "FF1E140A", sBgColor = "FFFAE15B" },
				{ sText = sTail, sFont = "sheettext" },
			};
		elseif sTarget ~= "" then
			if sCat == "attack" then
				return {
					{ sText = sSender .. " attacks", sFont = "sheettext" },
					{ sText = sTarget, sFont = "sheetlabel", sColor = "FF1E140A", sBgColor = "FFFAE15B" },
				};
			elseif sCat == "damage" then
				return {
					{ sText = sSender .. " deals damage to", sFont = "sheettext" },
					{ sText = sTarget, sFont = "sheetlabel", sColor = "FF1E140A", sBgColor = "FFFAE15B" },
				};
			end
		end
	end
	return {
		{ sText = _sSummaryText, sFont = "sheettext" },
	};
end

local function renderSummary(bForce)
	if not summary then
		return;
	end
	local nWidth = getSummaryWidth();
	if (not bForce) and (nWidth == _nSummaryWidth) then
		return;
	end
	_nSummaryWidth = nWidth;

	local nHeight = 0;
	if DeeEmmaChatCards and DeeEmmaChatCards.setRichText then
		nHeight = DeeEmmaChatCards.setRichText(summary, buildSummarySegments(), nWidth, LINE_HEIGHT, 0);
	end
	pcall(function() summary.setAnchoredHeight(math.max(LINE_HEIGHT, nHeight)); end);
end

function onSummaryLayout()
	renderSummary(false);
	if _bExpanded then
		applyDrawerState(true);
	end
end

local function computeVisualState()
	local t = _tData or {};
	local sCat = tostring(t.sCategory or "attack"):lower();
	local sSender = tostring(t.sSender or "Actor");
	local sTarget = tostring(t.sTarget or "");
	local sLabel = tostring(t.sLabel or "");
	local sSaveSource = tostring(t.sSaveSource or "");
	local sResult = tostring(t.sResult or ""):lower();
	local bOutOfRange = (t.bOutOfRange == true);
	local bShowOutcome = (t.bShowResult == true) or (Session and Session.IsHost);

	_sOutcomeIcon = "action_roll";
	_sD20Icon = "d20icon";
	_sOutcomeLabel = "";
	_sOutcomeColor = "FF3D2E20";

	if sCat == "attack" then
		_sOutcomeIcon = "action_attack";
		if bOutOfRange and bShowOutcome then
			_sOutcomeIcon = "action_error";
			_sD20Icon = "d20ricon";
			_sOutcomeLabel = "RANGE";
			_sOutcomeColor = "FF990000";
		elseif bShowOutcome and sResult == "crit" then
			_sOutcomeIcon = "action_attack_crit";
			_sD20Icon = "d20gicon";
			_sOutcomeLabel = "CRITICAL HIT";
			_sOutcomeColor = "FF006600";
		elseif bShowOutcome and sResult == "fumble" then
			_sOutcomeIcon = "action_attack_fumble";
			_sD20Icon = "d20ricon";
			_sOutcomeLabel = "FUMBLE";
			_sOutcomeColor = "FF990000";
		elseif bShowOutcome and sResult == "hit" and sTarget ~= "" then
			_sOutcomeIcon = "action_attack_hit";
			_sD20Icon = "d20gicon";
			_sOutcomeLabel = "HIT";
			_sOutcomeColor = "FF006600";
		elseif bShowOutcome and sResult == "miss" and sTarget ~= "" then
			_sOutcomeIcon = "action_attack_miss";
			_sD20Icon = "d20ricon";
			_sOutcomeLabel = "MISS";
			_sOutcomeColor = "FF990000";
		elseif sTarget == "" then
			-- No target selected: FGU cannot resolve hit/miss, so say so plainly instead of leaving the badge blank.
			_sOutcomeLabel = "NO TARGET";
			_sOutcomeColor = "FF9A6A00";
		end
		if sTarget ~= "" then
			_sSummaryText = sSender .. " attacks " .. sTarget;
		elseif sLabel ~= "" then
			_sSummaryText = sSender .. " attacks with " .. sLabel;
		else
			_sSummaryText = sSender .. " attacks";
		end
	elseif sCat == "save" then
		local sSavePart = (sLabel ~= "") and (sLabel .. " Save") or "Saving Throw";
		if sSaveSource ~= "" then
			_sSummaryText = sSender .. ": " .. sSavePart .. " vs " .. sSaveSource;
		else
			_sSummaryText = sSender .. ": " .. sSavePart;
		end
		if bShowOutcome and (sResult == "success" or sResult == "half_success" or sResult == "none") then
			_sOutcomeIcon = "decc_action_save_success";
			_sD20Icon = pickDieIcon(_aDice, "sg", "d20");
			_sOutcomeLabel = "SUCCESS";
			_sOutcomeColor = "FF146B5C";
		elseif bShowOutcome and (sResult == "failure" or sResult == "half_failure") then
			_sOutcomeIcon = "decc_action_save_failure";
			_sD20Icon = pickDieIcon(_aDice, "sr", "d20");
			_sOutcomeLabel = "FAIL";
			_sOutcomeColor = "FF84145C";
		else
			_sOutcomeIcon = "action_save";
			_sD20Icon = pickDieIcon(_aDice, "p", "d20");
			_sOutcomeLabel = "SAVE";
			_sOutcomeColor = "FF5B2C6F";
		end
	elseif sCat == "death" then
		_sSummaryText = sSender .. ": Death Save";
		if bShowOutcome and sResult == "critsuccess" then
			_sOutcomeIcon = "decc_action_save_success_crit";
			_sD20Icon = "d20sgicon";
			_sOutcomeLabel = "CRIT SAVE";
			_sOutcomeColor = "FF146B5C";
		elseif bShowOutcome and sResult == "success" then
			_sOutcomeIcon = "decc_action_save_success";
			_sD20Icon = "d20sgicon";
			_sOutcomeLabel = "SUCCESS";
			_sOutcomeColor = "FF146B5C";
		elseif bShowOutcome and sResult == "critfailure" then
			_sOutcomeIcon = "decc_action_save_failure_crit";
			_sD20Icon = "d20sricon";
			_sOutcomeLabel = "2 FAILS";
			_sOutcomeColor = "FF84145C";
		elseif bShowOutcome and sResult == "failure" then
			_sOutcomeIcon = "decc_action_save_failure";
			_sD20Icon = "d20sricon";
			_sOutcomeLabel = "FAIL";
			_sOutcomeColor = "FF84145C";
		else
			_sOutcomeIcon = "action_save";
			_sD20Icon = "d20picon";
			_sOutcomeLabel = "DEATH";
			_sOutcomeColor = "FF5B2C6F";
		end
	elseif sCat == "concentration" or sCat == "systemshock" then
		_sSummaryText = sSender .. ((sCat == "concentration") and ": Concentration Save" or ": System Shock Save");
		if bShowOutcome and sResult == "success" then
			_sOutcomeIcon = "decc_action_save_success";
			_sD20Icon = "d20sgicon";
			_sOutcomeLabel = "SUCCESS";
			_sOutcomeColor = "FF146B5C";
		elseif bShowOutcome and sResult == "failure" then
			_sOutcomeIcon = "decc_action_save_failure";
			_sD20Icon = "d20sricon";
			_sOutcomeLabel = "FAIL";
			_sOutcomeColor = "FF84145C";
		else
			_sOutcomeIcon = "action_save";
			_sD20Icon = "d20picon";
			_sOutcomeLabel = (sCat == "concentration") and "CONC" or "SHOCK";
			_sOutcomeColor = "FF5B2C6F";
		end
	elseif sCat == "check" then
		_sSummaryText = sSender .. ": " .. ((sLabel ~= "") and (sLabel .. " Check") or "Ability Check");
		if bShowOutcome and sResult == "success" then
			_sOutcomeIcon = "action_save_success";
			_sD20Icon = pickDieIcon(_aDice, "g", "d20");
			_sOutcomeLabel = "SUCCESS";
			_sOutcomeColor = "FF006600";
		elseif bShowOutcome and sResult == "failure" then
			_sOutcomeIcon = "action_save_failure";
			_sD20Icon = pickDieIcon(_aDice, "r", "d20");
			_sOutcomeLabel = "FAIL";
			_sOutcomeColor = "FF990000";
		else
			_sOutcomeIcon = "action_check";
			_sD20Icon = pickDieIcon(_aDice, "b", "d20");
			_sOutcomeLabel = "CHECK";
			_sOutcomeColor = "FF1F4E79";
		end
	elseif sCat == "skill" then
		_sSummaryText = sSender .. ": " .. ((sLabel ~= "") and sLabel or "Skill Check");
		if bShowOutcome and sResult == "success" then
			_sOutcomeIcon = "action_save_success";
			_sD20Icon = pickDieIcon(_aDice, "g", "d20");
			_sOutcomeLabel = "SUCCESS";
			_sOutcomeColor = "FF006600";
		elseif bShowOutcome and sResult == "failure" then
			_sOutcomeIcon = "action_save_failure";
			_sD20Icon = pickDieIcon(_aDice, "r", "d20");
			_sOutcomeLabel = "FAIL";
			_sOutcomeColor = "FF990000";
		else
			_sOutcomeIcon = "action_skill";
			_sD20Icon = pickDieIcon(_aDice, "b", "d20");
			_sOutcomeLabel = "SKILL";
			_sOutcomeColor = "FF1F4E79";
		end
	elseif sCat == "init" then
		_sSummaryText = sSender .. " rolls Initiative";
		_sOutcomeIcon = "action_roll";
		_sD20Icon = "d20picon";
		_sOutcomeLabel = "INIT";
		_sOutcomeColor = "FF5B2C6F";
	elseif sCat == "damage" then
		if sTarget ~= "" then
			_sSummaryText = sSender .. " deals damage to " .. sTarget;
		elseif sLabel ~= "" then
			_sSummaryText = sSender .. " rolls " .. sLabel .. " damage";
		else
			_sSummaryText = sSender .. " rolls damage";
		end
		_sOutcomeIcon = "action_damage";
		_sD20Icon = pickDieIcon(_aDice, "r", "d6");
		_sOutcomeLabel = (sResult == "crit") and "CRIT DMG" or "DAMAGE";
		_sOutcomeColor = "FF990000";
		if bShowOutcome then
			local sNotes = tostring(t.sAppliedNotes or "");
			local nApplied = tonumber(t.nApplied);
			if sNotes:find("%[IMMUNE%]") then
				_sD20Icon = pickDieIcon(_aDice, "", "d6");
				_sOutcomeLabel = "IMMUNE";
				_sOutcomeColor = "FF555555";
			elseif (nApplied == 0) and sNotes:find("%[TEMP ABSORBED") then
				_sD20Icon = pickDieIcon(_aDice, "b", "d6");
				_sOutcomeLabel = "ABSORBED";
				_sOutcomeColor = "FF1F4E79";
			elseif (nApplied ~= nil) and (nApplied ~= _nOrigTotal) then
				_sD20Icon = pickDieIcon(_aDice, "r", "d6");
				_sOutcomeLabel = tostring(nApplied) .. " DMG";
				_sOutcomeColor = "FF990000";
			end
		end
	elseif sCat == "heal" then
		if sTarget ~= "" then
			_sSummaryText = sSender .. " heals " .. sTarget;
		elseif sLabel ~= "" then
			_sSummaryText = sSender .. " rolls " .. sLabel .. " healing";
		else
			_sSummaryText = sSender .. " rolls healing";
		end
		_sOutcomeIcon = "action_heal";
		_sD20Icon = pickDieIcon(_aDice, "g", "d8");
		_sOutcomeLabel = "HEAL";
		_sOutcomeColor = "FF006600";
		if bShowOutcome and t.nApplied ~= nil then
			local nApplied = tonumber(t.nApplied) or 0;
			if nApplied == 0 and (_nOrigTotal > 0 or tostring(t.sAppliedNotes or "") ~= "") then
				_sD20Icon = pickDieIcon(_aDice, "b", "d8");
				_sOutcomeLabel = "FULL HP";
				_sOutcomeColor = "FF1F4E79";
			elseif nApplied > 0 and nApplied ~= _nOrigTotal then
				_sOutcomeLabel = tostring(nApplied) .. " HEAL";
			end
		end
	elseif sCat == "temphp" then
		if sTarget ~= "" then
			_sSummaryText = sSender .. " grants Temp HP to " .. sTarget;
		else
			_sSummaryText = sSender .. " rolls Temp HP";
		end
		_sOutcomeIcon = "action_heal";
		_sD20Icon = pickDieIcon(_aDice, "b", "d8");
		_sOutcomeLabel = "TEMP HP";
		_sOutcomeColor = "FF1F4E79";
	elseif sCat == "recovery" then
		_sSummaryText = sSender .. " spends a Hit Die";
		_sOutcomeIcon = "action_heal";
		_sD20Icon = pickDieIcon(_aDice, "g", "d8");
		_sOutcomeLabel = "RECOVERY";
		_sOutcomeColor = "FF006600";
	elseif sCat == "recharge" then
		_sSummaryText = sSender .. ": " .. ((sLabel ~= "") and (sLabel .. " Recharge") or "Ability Recharge");
		if bShowOutcome and sResult == "recharged" then
			_sOutcomeIcon = "action_save_success";
			_sD20Icon = pickDieIcon(_aDice, "g", "d6");
			_sOutcomeLabel = "RECHARGED";
			_sOutcomeColor = "FF006600";
		elseif bShowOutcome and sResult == "norecharge" then
			_sOutcomeIcon = "action_save_failure";
			_sD20Icon = pickDieIcon(_aDice, "r", "d6");
			_sOutcomeLabel = "NO RECHARGE";
			_sOutcomeColor = "FF990000";
		else
			_sOutcomeIcon = "action_roll";
			_sD20Icon = pickDieIcon(_aDice, "p", "d6");
			_sOutcomeLabel = "RECHARGE";
			_sOutcomeColor = "FF5B2C6F";
		end
	elseif sCat == "effect" then
		_sOutcomeIcon = "action_effect";
		_sD20Icon = "";
		local sShort = (sLabel ~= "") and sLabel or "Effect";
		local sOrigin = tostring(t.sSaveOrigin or "");
		if sResult == "applied" then
			if (sOrigin ~= "") and (sTarget ~= "") and (sOrigin ~= sTarget) then
				_sSummaryText = sOrigin .. " applies " .. sShort .. " to " .. sTarget;
			elseif sTarget ~= "" then
				_sSummaryText = sTarget .. " gains " .. sShort;
			else
				_sSummaryText = "Effect: " .. sShort;
			end
			_sOutcomeLabel = "APPLIED";
			_sOutcomeColor = "FF5B2C6F";
		elseif sResult == "expired" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " expired on " .. sTarget) or (sShort .. " expired");
			_sOutcomeLabel = "EXPIRED";
			_sOutcomeColor = "FF555555";
		elseif sResult == "removed" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " removed from " .. sTarget) or (sShort .. " removed");
			_sOutcomeLabel = "REMOVED";
			_sOutcomeColor = "FF555555";
		elseif sResult == "disabled" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " disabled on " .. sTarget) or (sShort .. " disabled");
			_sOutcomeLabel = "DISABLED";
			_sOutcomeColor = "FF555555";
		elseif sResult == "deactivated" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " deactivated on " .. sTarget) or (sShort .. " deactivated");
			_sOutcomeLabel = "INACTIVE";
			_sOutcomeColor = "FF555555";
		elseif sResult == "immune" then
			_sSummaryText = (sTarget ~= "") and (sTarget .. " is immune to " .. sShort) or ("Immune to " .. sShort);
			_sOutcomeLabel = "IMMUNE";
			_sOutcomeColor = "FF990000";
		elseif sResult == "partial_immune" then
			_sSummaryText = (sTarget ~= "") and (sTarget .. " is partially immune to " .. sShort) or ("Partially immune to " .. sShort);
			_sOutcomeLabel = "PARTIAL";
			_sOutcomeColor = "FF7A5200";
		elseif sResult == "exists" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " already active on " .. sTarget) or (sShort .. " already exists");
			_sOutcomeLabel = "EXISTS";
			_sOutcomeColor = "FF7A5200";
		elseif sResult == "stronger" then
			_sSummaryText = (sTarget ~= "") and ("Stronger effect blocks " .. sShort .. " on " .. sTarget) or ("Stronger effect blocks " .. sShort);
			_sOutcomeLabel = "BLOCKED";
			_sOutcomeColor = "FF7A5200";
		elseif sResult == "updated" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " updated on " .. sTarget) or (sShort .. " updated");
			_sOutcomeLabel = "UPDATED";
			_sOutcomeColor = "FF1F4E79";
		elseif sResult == "used" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " used on " .. sTarget) or (sShort .. " used");
			_sOutcomeLabel = "USED";
			_sOutcomeColor = "FF1F4E79";
		elseif sResult == "allowsave" then
			_sSummaryText = (sTarget ~= "") and (sShort .. " allows a save for " .. sTarget) or (sShort .. " allows a save");
			_sOutcomeLabel = "SAVE";
			_sOutcomeColor = "FF1F4E79";
		elseif sResult == "transition" then
			_sSummaryText = ((sTarget ~= "") and (sTarget .. ": ") or "") .. sShort .. " -> " .. tostring(t.sAppliedLine or "");
			_sOutcomeLabel = "EFFECT";
			_sOutcomeColor = "FF5B2C6F";
		else
			_sSummaryText = (sSender ~= "" and sSender ~= "Effect") and (sSender .. ": " .. sShort) or ("Effect: " .. sShort);
			_sOutcomeLabel = "EFFECT";
			_sOutcomeColor = "FF5B2C6F";
		end
	elseif sCat == "xp" then
		_sOutcomeIcon = "xp";
		_sD20Icon = "";
		_sOutcomeLabel = "XP";
		_sOutcomeColor = "FF8B1A1A";
		local sXPSum = tostring(t.sXPSummary or "");
		if sXPSum ~= "" then
			_sSummaryText = sXPSum;
		elseif type(t.aXPRecipients) == "table" and #t.aXPRecipients == 1 then
			local r1 = t.aXPRecipients[1];
			_sSummaryText = tostring(r1.sRaw or ("Awarded " .. tostring(r1.nXP or 0) .. " XP to " .. tostring(r1.sName or "")));
		else
			_sSummaryText = "Awarded XP to the Party. (" .. tostring(t.nXPTotal or 0) .. ")";
		end
	elseif sCat == "table" then
		_sOutcomeIcon = "action_table";
		_sD20Icon = pickDieIcon(_aDice, "b", "d20");
		_sOutcomeLabel = "TABLE";
		_sOutcomeColor = "FF1F4E79";
		local sTableRes = tostring(t.sTableResult or "");
		if sTableRes ~= "" then
			_sSummaryText = sTableRes;
		elseif type(t.aLinks) == "table" and #t.aLinks > 0 and tostring(t.aLinks[1].sDesc or "") ~= "" then
			_sSummaryText = tostring(t.aLinks[1].sDesc);
		elseif sLabel ~= "" then
			_sSummaryText = sSender .. " rolls " .. sLabel;
		else
			_sSummaryText = sSender .. " rolls on table";
		end
	else
		_sSummaryText = sSender .. " rolls " .. ((sLabel ~= "") and sLabel or tostring(t.sExpr or "dice"));
		_sOutcomeIcon = "action_roll";
		_sD20Icon = pickDieIcon(_aDice, "", "d20");
		_sOutcomeLabel = "ROLL";
		_sOutcomeColor = "FF3D2E20";
	end
end

local function collapsedTooltip()
	local t = _tData or {};
	local sCat = tostring(t.sCategory or "");
	if sCat == "effect" then
		return "Click to expand effect details";
	elseif sCat == "xp" then
		return "Click to expand XP breakdown";
	elseif sCat == "table" then
		return "Click to expand table roll details";
	elseif t.bFriendlyFire == true then
		if sCat == "save" then
			return "Friendly fire save! Click to expand details";
		end
		return "Friendly fire target! Click to expand details";
	end
	return "Click to expand roll details";
end

local function renderLinks()
	if not links then
		return;
	end
	local aLinks = (_tData and type(_tData.aLinks) == "table") and _tData.aLinks or {};
	pcall(function()
		links.closeAll();
		links.setAnchor("top", "diebox_holder", "bottom", "absolute", (#aLinks > 0) and 4 or 0);
	end);
	for _, tLink in ipairs(aLinks) do
		if type(tLink) == "table" and ((tLink.class or tLink.sClass or "") ~= "" or (tLink.recordname or tLink.sRecord or "") ~= "") then
			local wLink = links.createWindowWithClass("decc_card_link");
			if wLink and wLink.setData then
				wLink.setData(tLink);
			end
		end
	end
end

function onHeaderLayout()
	if not sender then
		return;
	end
	pcall(function()
		local _, nSenderH = sender.getSize();
		local nNextTop = math.max(48, 10 + (nSenderH or 16) + 4);
		if nNextTop ~= _nSummaryTop then
			_nSummaryTop = nNextTop;
			if summary then
				summary.setAnchor("top", "", "top", "absolute", _nSummaryTop);
			end
			renderTotalD20();
			if _bExpanded then
				applyDrawerState(true);
			end
		end
	end);
end

function setExpanded(bOpen)
	local bNext = (bOpen and true or false);
	_bExpanded = bNext;
	pcall(function() expand_btn.setValue(_bExpanded and 1 or 0); end);
	pcall(function()
		summary.setTooltipText(_bExpanded and "Click to collapse details" or collapsedTooltip());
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

function onBodyLayout()
	if _bExpanded then
		applyDrawerState(false);
	end
end

function setData(t)
	_tData = t or {};
	_aDice = (type(_tData.aDice) == "table") and _tData.aDice or {};
	_nOrigTotal = tonumber(_tData.nTotal) or 0;
	_nActiveTotal = _nOrigTotal;
	_sModifierTag = "";
	_nRenderedWidth = nil;
	_nSummaryWidth = nil;
	_nSummaryTop = 48;
	local bDefaultExp = (DeeEmmaChatCards and DeeEmmaChatCards.isDefaultExpanded and DeeEmmaChatCards.isDefaultExpanded()) == true;
	_bExpanded = (_tData.bExpanded == true) or bDefaultExp;

	computeVisualState();

	local sHeaderSender = tostring(_tData.sSender or "Actor");
	if _tData.bSecret and Session and Session.IsHost then
		sHeaderSender = "(GM only) " .. sHeaderSender;
	end

	applyAvatarAndIcons(_tData, _sOutcomeIcon);
	pcall(function()
		if summary then
			summary.setAnchor("top", "", "top", "absolute", _nSummaryTop);
		end
	end);
	sender.setValue(sHeaderSender);
	timestamp.setValue(tostring(_tData.sTime or ""));

	pcall(function() expand_btn.setValue(_bExpanded and 1 or 0); end);
	pcall(function() summary.setTooltipText(_bExpanded and "Click to collapse details" or collapsedTooltip()); end);

	renderTotalD20();
	renderSummary(true);
	renderLinks();
	applyDrawerState(true);
	onHeaderLayout();
end

function applyOutcomeUpdate(tUpdate)
	if type(tUpdate) ~= "table" or not _tData then
		return;
	end
	for k, v in pairs(tUpdate) do
		if k == "bGMOnly" then
			if v == true and Session and Session.IsHost and tostring(_tData.sBadgeIcon or "") == "" then
				_tData.sBadgeIcon = "gmdieicon";
				_tData.bResultGMOnly = true;
			end
		elseif v ~= nil and v ~= "" then
			_tData[k] = v;
		end
	end
	computeVisualState();
	applyAvatarAndIcons(_tData, _sOutcomeIcon);
	renderTotalD20();
	_nSummaryWidth = nil;
	renderSummary(true);
	renderLinks();
	if _bExpanded then
		applyDrawerState(true);
	end
end

local function mergeTableLinks(aDst, aSrc)
	local tSeen = {};
	for _, l in ipairs(aDst) do
		tSeen[tostring(l.sClass or l.class or "") .. "|" .. tostring(l.sRecord or l.recordname or "") .. "|" .. tostring(l.sDesc or l.description or "")] = true;
	end
	for _, l in ipairs(aSrc or {}) do
		local sKey = tostring(l.sClass or l.class or "") .. "|" .. tostring(l.sRecord or l.recordname or "") .. "|" .. tostring(l.sDesc or l.description or "");
		if not tSeen[sKey] then
			tSeen[sKey] = true;
			table.insert(aDst, l);
		end
	end
end

local function refreshTableSummaryAndBadge()
	if not _tData or tostring(_tData.sCategory or ""):lower() ~= "table" then
		return;
	end
	if DeeEmmaChatCards and DeeEmmaChatCards.computeTableFinalSummary then
		local sFinal, nBadgeTotal, sBadgeExpr, aBadgeDice = DeeEmmaChatCards.computeTableFinalSummary(
			_tData.aTableSteps or {},
			_tData.sLabel or "",
			_tData.sTableOutput or "",
			_tData.aLinks or {}
		);
		if (sFinal or "") ~= "" then
			_tData.sTableResult = sFinal;
		end
		if type(aBadgeDice) == "table" and #aBadgeDice > 0 then
			_aDice = aBadgeDice;
			_tData.aDice = aBadgeDice;
			_nOrigTotal = tonumber(nBadgeTotal) or _nOrigTotal;
			_nActiveTotal = _nOrigTotal;
			_tData.nTotal = _nOrigTotal;
			if (sBadgeExpr or "") ~= "" then
				_tData.sExpr = sBadgeExpr;
			end
		end
	end
end

function absorbTableResult(nStepIdx, sResultText, aShortcuts)
	if not _tData or tostring(_tData.sCategory or ""):lower() ~= "table" then
		return false;
	end
	local aSteps = _tData.aTableSteps or {};
	local nIdx = tonumber(nStepIdx) or #aSteps;
	if nIdx < 1 or nIdx > #aSteps then
		nIdx = #aSteps;
	end
	local sClean = tostring(sResultText or ""):gsub("^%(GM only%)%s*", ""):gsub("^%s+", ""):gsub("%s+$", "");
	if nIdx >= 1 and aSteps[nIdx] and sClean ~= "" then
		local sPrev = tostring(aSteps[nIdx].sText or "");
		aSteps[nIdx].sText = (sPrev ~= "") and (sPrev .. "; " .. sClean) or sClean;
	end
	_tData.aTableSteps = aSteps;
	_tData.aLinks = _tData.aLinks or {};
	mergeTableLinks(_tData.aLinks, aShortcuts);
	refreshTableSummaryAndBadge();

	computeVisualState();
	applyAvatarAndIcons(_tData, _sOutcomeIcon);
	renderTotalD20();
	_nSummaryWidth = nil;
	renderSummary(true);
	renderLinks();
	if _bExpanded then
		applyDrawerState(true);
	end
	return true;
end

function appendTableSteps(aNewSteps, aNewShortcuts)
	if not _tData or tostring(_tData.sCategory or ""):lower() ~= "table" then
		return false;
	end
	_tData.aTableSteps = _tData.aTableSteps or {};
	for _, st in ipairs(aNewSteps or {}) do
		table.insert(_tData.aTableSteps, st);
	end
	_tData.aLinks = _tData.aLinks or {};
	mergeTableLinks(_tData.aLinks, aNewShortcuts);
	refreshTableSummaryAndBadge();

	computeVisualState();
	applyAvatarAndIcons(_tData, _sOutcomeIcon);
	renderTotalD20();
	_nSummaryWidth = nil;
	renderSummary(true);
	renderLinks();
	if _bExpanded then
		applyDrawerState(true);
	end
	return true;
end

function absorbXPEntry(tEntry)
	if not _tData or tostring(_tData.sCategory or ""):lower() ~= "xp" or type(tEntry) ~= "table" then
		return false;
	end
	_tData.aXPRecipients = _tData.aXPRecipients or {};
	local sNewName = tostring(tEntry.sName or "");
	local nNewXP = tonumber(tEntry.nXP);
	for _, r in ipairs(_tData.aXPRecipients) do
		if tostring(r.sName or "") == sNewName and tonumber(r.nXP) == nNewXP then
			return true;
		end
	end
	table.insert(_tData.aXPRecipients, tEntry);
	local nSum = 0;
	for _, r in ipairs(_tData.aXPRecipients) do
		nSum = nSum + (tonumber(r.nXP) or 0);
	end
	_tData.nXPTotal = nSum;
	computeVisualState();
	renderTotalD20();
	_nSummaryWidth = nil;
	renderSummary(true);
	if _bExpanded then
		applyDrawerState(true);
	end
	return true;
end

function finalizePartyXP(sSummary, nTotal, sAssetType, sAssetName)
	if not _tData or tostring(_tData.sCategory or ""):lower() ~= "xp" then
		return false;
	end
	_tData.sXPSummary = tostring(sSummary or "");
	if nTotal ~= nil then
		_tData.nXPTotal = tonumber(nTotal) or _tData.nXPTotal;
	end
	if tostring(sSummary or "") ~= "" then
		_tData.sRawDesc = tostring(sSummary);
	end
	if tostring(sAssetName or "") ~= "" then
		_tData.sAssetType = tostring(sAssetType or "icon");
		_tData.sAssetName = tostring(sAssetName);
	end
	computeVisualState();
	applyAvatarAndIcons(_tData, _sOutcomeIcon);
	renderTotalD20();
	_nSummaryWidth = nil;
	renderSummary(true);
	if _bExpanded then
		applyDrawerState(true);
	end
	return true;
end

function applyTotalTransform(sMode)
	local sCat = _tData and tostring(_tData.sCategory or ""):lower() or "";
	if sCat == "effect" or sCat == "xp" or #_aDice == 0 then
		return;
	end
	if sMode == "half" then
		if _nOrigTotal >= 0 then
			_nActiveTotal = math.floor(_nOrigTotal / 2);
		else
			_nActiveTotal = math.ceil(_nOrigTotal / 2);
		end
		_sModifierTag = "1/2";
	elseif sMode == "double" then
		_nActiveTotal = _nOrigTotal * 2;
		_sModifierTag = "x2";
	elseif sMode == "negate" then
		_nActiveTotal = -_nOrigTotal;
		_sModifierTag = "neg";
	else
		_nActiveTotal = _nOrigTotal;
		_sModifierTag = "";
	end
	renderTotalD20();
	if _bExpanded then
		renderDieBox();
		pcall(function() diebox_holder.setAnchoredHeight(_nBoxHeight + 8); end);
	end
end

function onCardDrag(draginfo)
	if not (_tData and draginfo) then
		return nil;
	end
	local sCat = tostring(_tData.sCategory or "attack"):lower();
	if sCat == "effect" or sCat == "xp" or sCat == "table" then
		pcall(function()
			draginfo.setType("string");
			draginfo.setDescription(_sSummaryText);
			draginfo.setStringData(getPlainText());
		end);
		return true;
	end
	local sDesc = tostring((_tData.sRawDesc ~= "" and _tData.sRawDesc) or _tData.sExpr or _sSummaryText);
	if _sModifierTag ~= "" then
		sDesc = sDesc .. " [" .. _sModifierTag .. "]";
	end
	local sDragType = tostring(_tData.sRollType or _tData.sCategory or "attack");
	if sDragType == "" then
		sDragType = "number";
	end
	local bOk = pcall(function()
		draginfo.setType(sDragType);
		draginfo.setDescription(sDesc);
		draginfo.setNumberData(_nActiveTotal);
	end);
	if not bOk then
		return nil;
	end
	if ActionsManager and ActionsManager.onChatDragStart then
		pcall(ActionsManager.onChatDragStart, draginfo);
	end
	return true;
end


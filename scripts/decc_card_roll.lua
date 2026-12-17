--
-- Windowclass script for decc_card_roll.
-- Renders native-fidelity dice roll cards: PC portrait or NPC token, systemfont text,
-- CoreRPG diebox frame with expression, polygon die icons, dropped-die dimming,
-- bold total, side-by-side vs stacked responsive layout, drag-out, and radial modifiers.
--

local _tData = nil;
local _aDice = {};
local _nOrigTotal = 0;
local _nActiveTotal = 0;
local _sModifierTag = "";
local _sDescText = "";
local _sPlainText = "";
local _nBoxWidth = 104;
local _nBoxHeight = 52;
local _nLastWidth = nil;
local _bHasAvatar = false;
local _aDieBoxWidgets = {};
local _wAvatarWidget = nil;
local _wBadgeWidget = nil;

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
		registerMenuItem(strRes("decc_menu_reset", "Original Total"), "equals", 1);
		registerMenuItem(strRes("decc_menu_copy", "Copy Text"), "chatclipboard", 2);
		registerMenuItem(strRes("decc_menu_half", "Half Total"), "halve", 3);
		registerMenuItem(strRes("decc_menu_double", "Double Total"), "double", 4);
		registerMenuItem(strRes("decc_menu_negate", "Negate Total"), "negate", 5);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 1 then
		applyTotalTransform("reset");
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
	end
end

local function clearDieBoxWidgets()
	for _, wgt in ipairs(_aDieBoxWidgets) do
		pcall(function() wgt.destroy(); end);
	end
	_aDieBoxWidgets = {};
end

local function clearAvatarWidgets()
	if _wAvatarWidget then
		pcall(function() _wAvatarWidget.destroy(); end);
		_wAvatarWidget = nil;
	end
	if _wBadgeWidget then
		pcall(function() _wBadgeWidget.destroy(); end);
		_wBadgeWidget = nil;
	end
end

function onClose()
	clearDieBoxWidgets();
	clearAvatarWidgets();
	if DeeEmmaChatCards then
		DeeEmmaChatCards.forgetCard(self);
	end
end

function getPlainText()
	local sExpr = tostring((_tData and _tData.sExpr) or "dice");
	local sSuffix = (_sModifierTag ~= "") and (" [" .. _sModifierTag .. "]") or "";
	return _sPlainText .. "\n" .. sExpr .. sSuffix .. " = " .. tostring(_nActiveTotal);
end

local function applyAvatar(sAssetType, sAssetName, sBadgeIcon)
	clearAvatarWidgets();
	local bHas = (sAssetName or "") ~= "";
	if bHas and sAssetType == "token" then
		local bTokOk = pcall(function()
			avatar_icon.setVisible(false);
			avatar_token.setVisible(true);
			avatar_token.setPrototype(sAssetName);
		end);
		if not bTokOk then
			pcall(function()
				avatar_token.setVisible(false);
				avatar_icon.setVisible(true);
				_wAvatarWidget = avatar_icon.addBitmapWidget({
					name = "decc_roll_avatar",
					asset = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end
	elseif bHas then
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_roll_avatar",
				icon = sAssetName,
				w = 36,
				h = 36,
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
			badge_icon.setVisible(true);
			_wBadgeWidget = badge_icon.addBitmapWidget({
				name = "decc_roll_badge",
				icon = sBadgeIcon,
				w = 18,
				h = 18,
			});
		end);
	else
		pcall(function() badge_icon.setVisible(false); end);
	end
	return bHas;
end

function renderDieBox()
	clearDieBoxWidgets();
	if not diebox then
		return;
	end

	local sExpr = tostring((_tData and _tData.sExpr) or "dice");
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

function getCardWidth()
	if layout_probe and layout_probe.getSize then
		local nW = layout_probe.getSize();
		if (nW or 0) > 0 then
			return nW;
		end
	end
	if getSize then
		local nW = getSize();
		if (nW or 0) > 0 then
			return nW;
		end
	end
	return 340;
end

function layoutCard(bForce)
	local nCardW = getCardWidth();
	if (not bForce) and (_nLastWidth == nCardW) then
		return;
	end
	_nLastWidth = nCardW;

	local nTextLeft = _bHasAvatar and 50 or 8;
	local bShort = (not _sDescText:find("\n", 1, true)) and (#_sDescText <= 24);
	local bSideBySide = bShort and (#_aDice <= 4) and (_nBoxWidth <= (nCardW - nTextLeft - 110));

	if bSideBySide then
		pcall(function()
			body_text.setAnchor("left", "", "left", "absolute", nTextLeft);
			body_text.setAnchor("right", "", "right", "absolute", -(_nBoxWidth + 14));
			diebox.setAnchor("top", "", "top", "absolute", 4);
			diebox.setAnchor("right", "", "right", "absolute", -6);
			min_pad.setAnchoredHeight(math.max(_bHasAvatar and 44 or 1, 4 + _nBoxHeight + 4));
			sizer.setAnchor("top", "body_text", "bottom", "absolute", 6);
		end);
	else
		pcall(function()
			body_text.setAnchor("left", "", "left", "absolute", nTextLeft);
			body_text.setAnchor("right", "", "right", "absolute", -8);
			diebox.setAnchor("top", "body_text", "bottom", "absolute", 4);
			diebox.setAnchor("right", "", "right", "absolute", -6);
			min_pad.setAnchoredHeight(_bHasAvatar and 44 or 1);
			sizer.setAnchor("top", "diebox", "bottom", "absolute", 4);
		end);
	end
end

function onCardLayout()
	layoutCard(false);
end

function setData(t)
	_tData = t or {};
	_aDice = (type(_tData.aDice) == "table") and _tData.aDice or {};
	_nOrigTotal = tonumber(_tData.nTotal) or 0;
	_nActiveTotal = _nOrigTotal;
	_sModifierTag = "";
	_nLastWidth = nil;

	_bHasAvatar = applyAvatar(
		tostring(_tData.sAssetType or ""),
		tostring(_tData.sAssetName or ""),
		tostring(_tData.sBadgeIcon or "")
	);

	local sSender = tostring(_tData.sSender or "");
	local sDesc = tostring(_tData.sDescBody or _tData.sDesc or "");
	if (_tData.sTargetLine or "") ~= "" then
		sDesc = (sDesc ~= "") and (sDesc .. "\n" .. _tData.sTargetLine) or _tData.sTargetLine;
	end
	_sDescText = sDesc;
	local sDisplay = "";
	if sSender ~= "" and sDesc ~= "" then
		sDisplay = sSender .. ":\n" .. sDesc;
	elseif sSender ~= "" then
		sDisplay = sSender .. ":";
	else
		sDisplay = sDesc;
	end
	if _tData.bSecret and Session and Session.IsHost then
		sDisplay = "(GM only) " .. sDisplay;
	end
	_sPlainText = sDisplay;

	local sFont = tostring(_tData.sFont or "systemfont");
	local bOk = pcall(function() body_text.setFont(sFont); end);
	if not bOk then
		pcall(function() body_text.setFont("systemfont"); end);
	end
	body_text.setValue(sDisplay);

	renderDieBox();
	layoutCard(true);
end

function applyTotalTransform(sMode)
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
	renderDieBox();
	layoutCard(true);
end

function getActiveTotal()
	return _nActiveTotal;
end

function onCardDrag(draginfo)
	if not (_tData and draginfo) then
		return nil;
	end
	local sDesc = tostring((_tData.sRawDesc ~= "" and _tData.sRawDesc) or _tData.sExpr or "Roll");
	if _sModifierTag ~= "" then
		sDesc = sDesc .. " [" .. _sModifierTag .. "]";
	end
	local bOk = pcall(function()
		draginfo.setType(tostring(_tData.sRollType or "number"));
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

--
-- Windowclass script for decc_card_combat_turn.
-- Renders a combatant turn announcement card with a double-thickness faction border
-- (friend=green, neutral=gray, foe=red) and optional Active Character Color background shading.
--

local _tData = nil;
local _sPlainText = "";
local _wAvatarWidget = nil;
local _wAvatarTextWidget = nil;
local _wBadgeWidget = nil;

local FACTION_TAG_COLORS = {
	friend = "FF247332",
	foe = "FF9E212B",
	neutral = "FF5E6266",
};

local TINT_ALPHA_MAP = {
	["25"] = { hex = "40", weight = 0.25 },
	["50"] = { hex = "80", weight = 0.50 },
	["75"] = { hex = "BF", weight = 0.75 },
};

local function strRes(sKey, sFallback)
	if Interface and Interface.getString then
		local s = Interface.getString(sKey);
		if s and s ~= "" then
			return s;
		end
	end
	return sFallback;
end

local function trimStr(s)
	local sOut = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
	return sOut;
end

local function isDarkShadedRGB(sRGB, nWeight)
	local sHex = tostring(sRGB or "");
	if #sHex ~= 6 then
		return false;
	end
	local r = tonumber(sHex:sub(1, 2), 16) or 236;
	local g = tonumber(sHex:sub(3, 4), 16) or 229;
	local b = tonumber(sHex:sub(5, 6), 16) or 214;
	local w = tonumber(nWeight) or 0.50;
	local inv = 1 - w;
	local bDarkTheme = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	local baseR = bDarkTheme and 38 or 239;
	local baseG = bDarkTheme and 36 or 234;
	local baseB = bDarkTheme and 34 or 216;
	local br = w * r + inv * baseR;
	local bg = w * g + inv * baseG;
	local bb = w * b + inv * baseB;
	local nLum = 0.299 * br + 0.587 * bg + 0.114 * bb;
	return nLum < 145;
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

function onInit()
	if registerMenuItem then
		registerMenuItem(strRes("decc_menu_copy", "Copy Text"), "chatclipboard", 2);
	end
end

function onMenuSelection(nSelection)
	if nSelection == 2 and DeeEmmaChatCards and DeeEmmaChatCards.copyToClipboard then
		DeeEmmaChatCards.copyToClipboard(getPlainText());
	end
end

function onClose()
	clearAvatarWidgets();
	if DeeEmmaChatCards then
		DeeEmmaChatCards.forgetCard(self);
	end
end

function getPlainText()
	return _sPlainText;
end

local function applyAvatar(t)
	clearAvatarWidgets();
	local sAssetType = tostring(t.sAssetType or "");
	local sAssetName = tostring(t.sAssetName or "");
	local sBadgeIcon = tostring(t.sBadgeIcon or "");
	local sName = tostring(t.sActorName or "");

	if sAssetName ~= "" and sAssetType == "token" then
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
					name = "decc_cturn_avatar",
					asset = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end
	elseif sAssetName ~= "" then
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchoredWidth(36);
			avatar_icon.setAnchoredHeight(36);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_cturn_avatar",
				icon = sAssetName,
				w = 36,
				h = 36,
			});
		end);
	elseif sName ~= "" then
		local sInitials = (DeeEmmaChatCards and DeeEmmaChatCards.deriveBadge and DeeEmmaChatCards.deriveBadge(sName)) or sName:sub(1, 2):upper();
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchoredWidth(28);
			avatar_icon.setAnchoredHeight(22);
			avatar_icon.setFrame("buttonup");
			avatar_icon.setVisible(true);
			_wAvatarTextWidget = avatar_icon.addTextWidget({
				name = "decc_cturn_badge_txt",
				font = "button-white",
				text = sInitials,
			});
		end);
	else
		pcall(function()
			avatar_token.setVisible(false);
			avatar_icon.setAnchoredWidth(36);
			avatar_icon.setAnchoredHeight(36);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_cturn_avatar",
				icon = "turn_flag",
				w = 36,
				h = 36,
			});
		end);
	end

	if sBadgeIcon ~= "" then
		pcall(function()
			badge_icon.setVisible(true);
			_wBadgeWidget = badge_icon.addBitmapWidget({
				name = "decc_cturn_badge",
				icon = sBadgeIcon,
				w = 18,
				h = 18,
			});
		end);
	else
		pcall(function() badge_icon.setVisible(false); end);
	end
end

function onCardLayout()
	pcall(function()
		local _, nNameH = actor_name.getSize();
		local bHasEffects = (effects_text and effects_text.isVisible()) == true;
		local nEffTop = math.max(36, 13 + (nNameH or 22) + 4);
		local nContentBottom = math.max(50, 13 + (nNameH or 22));
		if bHasEffects then
			effects_text.setAnchor("top", "", "top", "absolute", nEffTop);
			local _, nEffH = effects_text.getSize();
			nContentBottom = math.max(50, nEffTop + (nEffH or 16));
		end
		local nTotalH = math.max(62, nContentBottom + 12);
		sizer.setAnchor("top", "", "top", "absolute", nContentBottom);
		min_pad.setAnchoredHeight(nTotalH);
		if bg_tint then
			bg_tint.setAnchoredHeight(math.max(20, nTotalH - 16));
		end
	end);
end

local function applyCardVisuals()
	if not _tData then
		return;
	end
	local sFaction = tostring(_tData.sFaction or ""):lower();
	if sFaction ~= "friend" and sFaction ~= "foe" then
		sFaction = "neutral";
	end

	local sPlayerColor = trimStr(_tData.sPlayerColor):upper();
	if #sPlayerColor ~= 6 or not sPlayerColor:match("^%x%x%x%x%x%x$") then
		sPlayerColor = "";
	end

	local sTintMode = (DeeEmmaChatCards and DeeEmmaChatCards.getTurnTintOpacity and DeeEmmaChatCards.getTurnTintOpacity()) or "50";
	local sFrame = "decc_frame_turn_" .. sFaction;
	if sPlayerColor ~= "" and sTintMode ~= "off" then
		local tAlpha = TINT_ALPHA_MAP[sTintMode] or TINT_ALPHA_MAP["50"];
		sFrame = sFrame .. "_open";
		pcall(function() setFrame(sFrame); end);
		pcall(function()
			bg_tint.setVisible(true);
			bg_tint.setBackColor(tAlpha.hex .. sPlayerColor);
		end);
		if isDarkShadedRGB(sPlayerColor, tAlpha.weight) then
			pcall(function() actor_name.setColor("FFFFFFFF"); end);
			pcall(function() turn_tag.setColor("FFF7E6B5"); end);
			pcall(function() effects_text.setColor("FFEFE8DA"); end);
			pcall(function() timestamp.setColor("FFDCD3C2"); end);
		else
			pcall(function() actor_name.setColor("FF1A120B"); end);
			pcall(function() turn_tag.setColor("FF1F4E29"); end);
			pcall(function() effects_text.setColor("FF2A1F16"); end);
			pcall(function() timestamp.setColor("FF4A3B2D"); end);
		end
	else
		pcall(function() setFrame(sFrame); end);
		pcall(function() bg_tint.setVisible(false); end);
		pcall(function() actor_name.setColor("FF1E140A"); end);
		pcall(function() turn_tag.setColor(FACTION_TAG_COLORS[sFaction] or FACTION_TAG_COLORS.neutral); end);
		pcall(function() effects_text.setColor("FF3D2E20"); end);
		pcall(function() timestamp.setColor("FF6B5C4E"); end);
	end
end

function refreshTint()
	if _tData then
		applyCardVisuals();
	end
end

function setData(t)
	_tData = t or {};
	local sFaction = tostring(_tData.sFaction or ""):lower();
	if sFaction ~= "friend" and sFaction ~= "foe" then
		sFaction = "neutral";
	end
	applyCardVisuals();

	local sActorName = trimStr(_tData.sActorName);
	if sActorName == "" then
		sActorName = "Combatant";
	end
	local sHeaderName = sActorName;
	if _tData.bSecret and Session and Session.IsHost then
		sHeaderName = "(GM only) " .. sHeaderName;
	end

	applyAvatar(_tData);

	pcall(function() turn_tag.setValue("TURN"); end);
	pcall(function() timestamp.setValue(tostring(_tData.sTime or "")); end);
	pcall(function() actor_name.setValue(sHeaderName); end);

	local aEffLines = {};
	for _, sEff in ipairs(_tData.aEffects or {}) do
		local sLine = trimStr(sEff);
		if sLine ~= "" then
			table.insert(aEffLines, sLine);
		end
	end
	local sEffectsBody = table.concat(aEffLines, "\n");
	pcall(function()
		if sEffectsBody ~= "" then
			effects_text.setVisible(true);
			effects_text.setValue(sEffectsBody);
		else
			effects_text.setVisible(false);
			effects_text.setValue("");
		end
	end);

	local sPlain = tostring(_tData.sRawText or "");
	if sPlain == "" then
		sPlain = "[TURN] " .. sHeaderName;
		if sEffectsBody ~= "" then
			sPlain = sPlain .. "\n" .. sEffectsBody;
		end
	end
	_sPlainText = sPlain;

	onCardLayout();
end

function onCardDrag(draginfo)
	if not draginfo then
		return nil;
	end
	local bOk = pcall(function()
		draginfo.setType("string");
		draginfo.setDescription(_sPlainText);
		draginfo.setStringData(_sPlainText);
	end);
	return bOk and true or nil;
end

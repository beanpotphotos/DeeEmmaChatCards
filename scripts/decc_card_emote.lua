--
-- Windowclass script for decc_card_emote.
-- Renders /emote messages with the character's portrait/token and a 25%-opacity
-- fill of the character's color.
--

local _tData = nil;
local _sPlainText = "";
local _wAvatarWidget = nil;
local _wAvatarTextWidget = nil;
local _wBadgeWidget = nil;

local function trimStr(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
end

local function isDarkShadedRGB(sRGB, nWeight)
	local sHex = tostring(sRGB or "");
	if #sHex ~= 6 then
		return false;
	end
	local r = tonumber(sHex:sub(1, 2), 16) or 236;
	local g = tonumber(sHex:sub(3, 4), 16) or 229;
	local b = tonumber(sHex:sub(5, 6), 16) or 214;
	local w = tonumber(nWeight) or 0.25;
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
	clearAvatarWidgets();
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

function onCardLayout()
	pcall(function()
		local nTextH = 18;
		if emote_text then
			local _, h = emote_text.getSize();
			nTextH = math.max(18, h or 18);
		end
		local nContentBottom = math.max(48, 12 + nTextH + 4);
		local nTotalH = math.max(58, nContentBottom + 8);
		if sizer then
			sizer.setAnchor("top", "", "top", "absolute", nContentBottom);
		end
		if min_pad then
			min_pad.setAnchoredHeight(nTotalH);
		end
		if bg_tint then
			bg_tint.setAnchoredHeight(math.max(20, nTotalH - 16));
		end
	end);
end

local function applyAvatar(t)
	clearAvatarWidgets();
	local sAssetType = trimStr(t.sAssetType);
	local sAssetName = trimStr(t.sAssetName);
	local sBadgeIcon = trimStr(t.sBadgeIcon);
	local sName = trimStr(t.sActorName);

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
					name = "decc_emote_avatar",
					asset = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end
	elseif sAssetName ~= "" then
		pcall(function()
			if avatar_token then avatar_token.setVisible(false); end
			avatar_icon.setAnchoredWidth(36);
			avatar_icon.setAnchoredHeight(36);
			avatar_icon.setVisible(true);
			_wAvatarWidget = avatar_icon.addBitmapWidget({
				name = "decc_emote_avatar",
				icon = sAssetName,
				w = 36,
				h = 36,
			});
		end);
	elseif sName ~= "" then
		local sInitials = (DeeEmmaChatCards and DeeEmmaChatCards.deriveBadge and DeeEmmaChatCards.deriveBadge(sName)) or sName:sub(1, 2):upper();
		pcall(function()
			if avatar_token then avatar_token.setVisible(false); end
			avatar_icon.setAnchoredWidth(28);
			avatar_icon.setAnchoredHeight(22);
			avatar_icon.setFrame("buttonup");
			avatar_icon.setVisible(true);
			_wAvatarTextWidget = avatar_icon.addTextWidget({
				name = "decc_emote_badge_txt",
				font = "button-white",
				text = sInitials,
			});
		end);
	else
		pcall(function()
			if avatar_token then avatar_token.setVisible(false); end
			avatar_icon.setVisible(false);
		end);
	end

	if sBadgeIcon ~= "" and badge_icon then
		pcall(function()
			badge_icon.setVisible(true);
			_wBadgeWidget = badge_icon.addBitmapWidget({
				name = "decc_emote_badge",
				icon = sBadgeIcon,
				w = 18,
				h = 18,
			});
		end);
	elseif badge_icon then
		pcall(function() badge_icon.setVisible(false); end);
	end
end

function setData(t)
	_tData = t or {};
	local sText = trimStr(_tData.sText);
	local sTime = trimStr(_tData.sTime);
	local sPlayerColor = trimStr(_tData.sPlayerColor):upper();
	if #sPlayerColor ~= 6 or not sPlayerColor:match("^%x%x%x%x%x%x$") then
		sPlayerColor = "";
	end

	local bDarkTheme = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	if sPlayerColor ~= "" then
		pcall(function() setFrame("decc_frame_turn_neutral_open"); end);
		pcall(function()
			bg_tint.setVisible(true);
			bg_tint.setBackColor("40" .. sPlayerColor);
		end);
		if isDarkShadedRGB(sPlayerColor, 0.25) then
			pcall(function() emote_text.setColor("FFF5EFE2"); end);
			pcall(function() timestamp.setColor("FFDCD3C2"); end);
		else
			pcall(function() emote_text.setColor("FF23180E"); end);
			pcall(function() timestamp.setColor("FF5A4B3C"); end);
		end
	else
		pcall(function() setFrame("chatframe_chat"); end);
		pcall(function() bg_tint.setVisible(false); end);
		pcall(function()
			emote_text.setColor(bDarkTheme and "FFE2D9C8" or "FF33271D");
			timestamp.setColor(bDarkTheme and "FF8B949E" or "FF6B5C4E");
		end);
	end

	applyAvatar(_tData);

	if emote_text then
		emote_text.setValue(sText);
	end
	if timestamp then
		timestamp.setValue(sTime);
	end

	_sPlainText = sText;
	onCardLayout();
end


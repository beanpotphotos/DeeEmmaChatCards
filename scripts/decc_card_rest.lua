--
-- Windowclass script for decc_card_rest.
-- Renders distinct Long Rest and Short Rest cards/dividers:
--   * Party rests carry the double-thickness green friend-faction border.
--   * Individual rests omit the faction border and use a calm 25%-opacity background.
--   * Multi-line rest subtitles word-wrap and expand banner/card height dynamically.
--

local _tData = nil;
local _sPlainText = "";
local _wLeftWidget = nil;
local _wRightWidget = nil;
local _bLong = true;
local _bParty = false;
local _nBannerTop = 10;
local _nBaseBannerH = 96;
local _nSubTop = 66;
local _bHasSub = false;
local _bSinglePC = false;
local _sAssetType = "";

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

local function clearWidgets()
	if _wLeftWidget then
		pcall(function() _wLeftWidget.destroy(); end);
		_wLeftWidget = nil;
	end
	if _wRightWidget then
		pcall(function() _wRightWidget.destroy(); end);
		_wRightWidget = nil;
	end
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
	clearWidgets();
	if DeeEmmaChatCards then
		DeeEmmaChatCards.forgetCard(self);
	end
end

function getPlainText()
	return _sPlainText;
end

function onCardLayout()
	pcall(function()
		local nSubH = 0;
		if _bHasSub and rest_subtitle then
			local _, h = rest_subtitle.getSize();
			nSubH = h or 18;
		end
		local nNeedBottom = _nBannerTop + _nBaseBannerH;
		if _bHasSub then
			if _bLong then
				nNeedBottom = math.max(nNeedBottom, _nSubTop + nSubH + (_bParty and 22 or 14));
			elseif nSubH > 20 then
				nNeedBottom = math.max(nNeedBottom, _nSubTop + nSubH + (_bParty and 16 or 8));
			end
		end
		local nBannerH = math.max(_nBaseBannerH, nNeedBottom - _nBannerTop);
		if banner then
			banner.setAnchoredHeight(nBannerH);
		end

		local nLeftTop = _nBannerTop + math.floor((nBannerH - 36) / 2);
		if _bSinglePC and _sAssetType == "token" then
			if left_token then
				left_token.setAnchor("top", "", "top", "absolute", nLeftTop);
			end
		elseif left_icon then
			left_icon.setAnchor("top", "", "top", "absolute", nLeftTop);
		end

		if _bSinglePC and right_icon then
			local nRightTop = _bLong and (_nBannerTop + math.floor((nBannerH - 28) / 2) + 8) or (_nBannerTop + math.max(20, math.floor((nBannerH - 28) / 2) + 6));
			right_icon.setAnchor("top", "", "top", "absolute", nRightTop);
		end

		if sizer then
			local nBotGap = _bParty and (_bLong and 12 or 8) or (_bLong and 8 or 4);
			sizer.setAnchor("top", "", "top", "absolute", _nBannerTop + nBannerH + nBotGap);
		end
	end);
end

function setData(t)
	_tData = t or {};
	clearWidgets();

	local sRestType = tostring(_tData.sRestType or "long"):lower();
	local bLong = (sRestType ~= "short");
	local bParty = (_tData.bParty == true);

	_bLong = bLong;
	_bParty = bParty;
	_nBannerTop = bLong and (bParty and 12 or 10) or (bParty and 8 or 6);
	_nBaseBannerH = bLong and (bParty and 124 or 96) or (bParty and 74 or 54);
	_nSubTop = bLong and (bParty and 84 or 66) or (bParty and 50 or 37);

	local sFrame;
	if bParty then
		sFrame = bLong and "decc_frame_rest_long_party" or "decc_frame_rest_short_party";
	else
		sFrame = bLong and "decc_frame_rest_long_indiv" or "decc_frame_rest_short_indiv";
	end

	local sCrestIcon;
	local sTitleColor, sSubColor, sTimeColor;
	local bDarkTheme = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	if bLong and bParty then
		sCrestIcon = "decc_icon_rest_long";
		sTitleColor, sSubColor, sTimeColor = "FFEDF2FA", "FFB5C4DE", "FF8E9FBF";
	elseif bLong then
		sCrestIcon = bDarkTheme and "decc_icon_rest_long" or "decc_icon_rest_long_dark";
		if bDarkTheme then
			sTitleColor, sSubColor, sTimeColor = "FFDCE7FA", "FFB0C2E0", "FF8A9EBF";
		else
			sTitleColor, sSubColor, sTimeColor = "FF1B2644", "FF2E3D5E", "FF546380";
		end
	else
		sCrestIcon = "decc_icon_rest_short";
		if (not bParty) and bDarkTheme then
			sTitleColor, sSubColor, sTimeColor = "FFF5D7B8", "FFD9B693", "FFB89572";
		else
			sTitleColor, sSubColor, sTimeColor = "FF5C2F12", "FF6E4A2A", "FF7D6044";
		end
	end

	pcall(function()
		banner.setAnchor("top", "", "top", "absolute", _nBannerTop);
		banner.setAnchoredHeight(_nBaseBannerH);
		banner.setFrame(sFrame);
	end);

	local sTitle = trimStr(_tData.sTitle);
	if sTitle == "" then
		sTitle = bLong and "LONG REST" or "SHORT REST";
	end
	local sSubtitle = trimStr(_tData.sSubtitle);
	_bHasSub = (sSubtitle ~= "");
	local sTime = tostring(_tData.sTime or "");

	pcall(function()
		rest_title.setFont(bLong and "recordsheet_header" or "reference-b-large");
		rest_title.setAnchor("top", "", "top", "absolute", bLong and (bParty and 46 or 32) or (bParty and 24 or 14));
		rest_title.setAnchoredHeight(bLong and 30 or 22);
		rest_title.setColor(sTitleColor);
		rest_title.setValue(sTitle);
	end);

	pcall(function()
		rest_subtitle.setAnchor("top", "", "top", "absolute", _nSubTop);
		rest_subtitle.setColor(sSubColor);
		rest_subtitle.setVisible(_bHasSub);
		rest_subtitle.setValue(sSubtitle);
	end);

	pcall(function()
		timestamp.setAnchor("top", "", "top", "absolute", bLong and (bParty and 23 or 16) or (bParty and 19 or 11));
		timestamp.setAnchor("right", "", "right", "absolute", bParty and -18 or -14);
		timestamp.setColor(sTimeColor);
		timestamp.setValue(sTime);
	end);

	local nLeftTop = _nBannerTop + math.floor((_nBaseBannerH - 36) / 2);
	local sAssetType = tostring(_tData.sAssetType or "");
	local sAssetName = trimStr(_tData.sAssetName);
	local bSinglePC = (not bParty) and (sAssetName ~= "");
	_bSinglePC = bSinglePC;
	_sAssetType = sAssetType;

	if bSinglePC then
		if sAssetType == "token" then
			local bTokOk = pcall(function()
				left_icon.setVisible(false);
				left_token.setAnchor("top", "", "top", "absolute", nLeftTop);
				left_token.setVisible(true);
				left_token.setPrototype(sAssetName);
			end);
			if not bTokOk then
				_sAssetType = "icon";
				pcall(function()
					left_token.setVisible(false);
					left_icon.setAnchor("left", "", "left", "absolute", bParty and 20 or 16);
					left_icon.setAnchor("top", "", "top", "absolute", nLeftTop);
					left_icon.setVisible(true);
					_wLeftWidget = left_icon.addBitmapWidget({
						name = "decc_rest_left",
						asset = sAssetName,
						w = 36,
						h = 36,
					});
				end);
			end
		else
			pcall(function()
				left_token.setVisible(false);
				left_icon.setAnchor("left", "", "left", "absolute", bParty and 20 or 16);
				left_icon.setAnchor("top", "", "top", "absolute", nLeftTop);
				left_icon.setVisible(true);
				_wLeftWidget = left_icon.addBitmapWidget({
					name = "decc_rest_left",
					icon = sAssetName,
					w = 36,
					h = 36,
				});
			end);
		end

		local nRightTop = bLong and (_nBannerTop + math.floor((_nBaseBannerH - 28) / 2) + 8) or (_nBannerTop + 20);
		pcall(function()
			right_icon.setAnchor("top", "", "top", "absolute", nRightTop);
			right_icon.setVisible(true);
			_wRightWidget = right_icon.addBitmapWidget({
				name = "decc_rest_right",
				icon = sCrestIcon,
				w = 28,
				h = 28,
			});
		end);
	else
		pcall(function()
			left_token.setVisible(false);
			left_icon.setAnchor("left", "", "left", "absolute", bParty and 20 or 16);
			left_icon.setAnchor("top", "", "top", "absolute", nLeftTop);
			left_icon.setVisible(true);
			_wLeftWidget = left_icon.addBitmapWidget({
				name = "decc_rest_left",
				icon = sCrestIcon,
				w = 36,
				h = 36,
			});
		end);
		pcall(function() right_icon.setVisible(false); end);
	end

	local sRaw = trimStr(_tData.sRawText);
	if sRaw ~= "" then
		_sPlainText = sRaw;
	elseif sSubtitle ~= "" then
		_sPlainText = sTitle .. " - " .. sSubtitle;
	else
		_sPlainText = sTitle;
	end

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

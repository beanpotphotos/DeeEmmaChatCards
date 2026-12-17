--
-- Windowclass script for decc_card_round.
-- Renders a centered dark-espresso & antique-gold round marker plaque flanked by double hairline rails.
--

local _tData = nil;
local _sPlainText = "";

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
		registerMenuItem(strRes("decc_menu_copy", "Copy Text"), "chatclipboard", 2);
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

function setData(t)
	_tData = t or {};
	local nRound = tonumber(_tData.nRound);
	local sDisplay = (nRound ~= nil) and ("ROUND " .. tostring(nRound)) or tostring(_tData.sLabel or "ROUND"):upper();
	_sPlainText = tostring(_tData.sRawText or ("[" .. sDisplay .. "]"));

	pcall(function() rail_l_top.setBackColor("FFB89448"); end);
	pcall(function() rail_r_top.setBackColor("FFB89448"); end);
	pcall(function() rail_l_bot.setBackColor("FF7D6232"); end);
	pcall(function() rail_r_bot.setBackColor("FF7D6232"); end);

	pcall(function()
		round_label.setValue(sDisplay);
		round_label.setColor("FFF6E5BA");
	end);

	local sTip = (nRound ~= nil) and ("Round " .. tostring(nRound)) or sDisplay;
	local sTime = tostring(_tData.sTime or "");
	if sTime ~= "" then
		sTip = sTip .. " (" .. sTime .. ")";
	end
	pcall(function() round_label.setTooltipText(sTip); end);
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


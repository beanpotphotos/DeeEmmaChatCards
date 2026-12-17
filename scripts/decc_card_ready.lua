--
-- Windowclass script for decc_card_ready.
-- Renders a non-anonymous Ready Check card with a vertical checklist of player names
-- and checkboxes so everyone at the table can see who is ready.
--

local _tData = nil;
local _sCheckId = "";
local _sPlainText = "";
local _wIconWidget = nil;

local function trimStr(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
end

local function clearIconWidget()
	if _wIconWidget then
		pcall(function() _wIconWidget.destroy(); end);
		_wIconWidget = nil;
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
	clearIconWidget();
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
		local nTop = 10;
		local _, nTitleH = title.getSize();
		nTitleH = math.max(20, nTitleH or 20);
		local nPromptTop = math.max(34, nTop + nTitleH + 4);

		if prompt_text then
			prompt_text.setAnchor("top", "", "top", "absolute", nPromptTop);
		end
		local _, nPromptH = prompt_text.getSize();
		nPromptH = math.max(18, nPromptH or 18);

		local nListTop = nPromptTop + nPromptH + 6;
		if player_list then
			player_list.setAnchor("top", "", "top", "absolute", nListTop);
		end
	end);
end

function setData(t)
	_tData = t or {};
	_sCheckId = trimStr(_tData.sCheckId);
	local sSender = trimStr(_tData.sSender);
	local bLinked = (_tData.bLinked == true);
	if sSender == "" and not bLinked then sSender = "GM"; end
	local sPrompt = trimStr(_tData.sPrompt);
	if sPrompt == "" then sPrompt = "Are you ready?"; end
	local sTime = trimStr(_tData.sTime);
	local aPlayers = (type(_tData.aPlayers) == "table") and _tData.aPlayers or {};

	local nReady, nTotal = 0, #aPlayers;
	for _, r in ipairs(aPlayers) do
		if r.bReady == true then
			nReady = nReady + 1;
		end
	end
	local bAllReady = (nTotal > 0 and nReady == nTotal);

	pcall(function() setFrame("chatframe_story"); end);

	clearIconWidget();
	if avatar_icon and avatar_icon.addBitmapWidget then
		pcall(function()
			_wIconWidget = avatar_icon.addBitmapWidget({
				name = "decc_ready_header_ico",
				icon = bAllReady and "button_checkon" or "poll_empty",
				w = 28,
				h = 28,
			});
		end);
	end

	local bDark = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	if title then
		title.setValue("READY CHECK");
	end
	if timestamp then
		timestamp.setValue(sTime);
	end
	if status_badge then
		local sBadge = bAllReady
			and string.format("ALL READY (%d/%d)", nReady, nTotal)
			or string.format("%d / %d Ready", nReady, nTotal);
		status_badge.setValue(sBadge);
		pcall(function()
			if bAllReady then
				status_badge.setColor(bDark and "FF7EE787" or "FF1B6E2D");
			else
				status_badge.setColor(bDark and "FFD29922" or "FF7A5200");
			end
		end);
	end
	if prompt_text then
		prompt_text.setValue((sSender ~= "") and (sSender .. ": " .. sPrompt) or sPrompt);
	end

	if player_list then
		pcall(function() player_list.closeAll(); end);
		local sHead = (sSender ~= "") and (sSender .. ": " .. sPrompt) or sPrompt;
		local aLines = { string.format("[Ready Check] %s (%d/%d)", sHead, nReady, nTotal) };
		for _, r in ipairs(aPlayers) do
			local wRow = player_list.createWindowWithClass("decc_ready_row");
			if wRow and wRow.setData then
				wRow.setData({
					sCheckId = _sCheckId,
					sKey = r.sKey,
					sName = r.sName,
					bReady = (r.bReady == true),
				});
			end
			table.insert(aLines, string.format("  [%s] %s", (r.bReady == true) and "x" or " ", tostring(r.sName or r.sKey or "")));
		end
		_sPlainText = table.concat(aLines, "\n");
	end

	onCardLayout();
end


--
-- Windowclass script for decc_card_presence.
-- Renders a simple, compact card when a player joins or leaves the server.
--

local _tData = nil;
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
		local nMsgH = 18;
		if message_text then
			local _, h = message_text.getSize();
			nMsgH = math.max(18, h or 18);
		end
		if sizer then
			sizer.setAnchor("top", "", "top", "absolute", math.max(30, 8 + nMsgH + 6));
		end
	end);
end

function setData(t)
	_tData = t or {};
	local sUser = trimStr(_tData.sUser);
	if sUser == "" then
		sUser = "Player";
	end
	local bJoined = (_tData.bJoined == true);
	local sTime = trimStr(_tData.sTime);

	pcall(function() setFrame("chatframe_chat"); end);

	clearIconWidget();
	if status_icon and status_icon.addBitmapWidget then
		pcall(function()
			_wIconWidget = status_icon.addBitmapWidget({
				name = "decc_presence_ico",
				icon = bJoined and "poll_check" or "poll_negative",
				w = 18,
				h = 18,
			});
		end);
	end

	local bDark = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	local sText = bJoined
		and (sUser .. " joined the server")
		or (sUser .. " left the server");

	if message_text then
		message_text.setValue(sText);
		pcall(function()
			if bJoined then
				message_text.setColor(bDark and "FF7EE787" or "FF1B6E2D");
			else
				message_text.setColor(bDark and "FFF0883E" or "FF8A3B12");
			end
		end);
	end
	if timestamp then
		timestamp.setValue(sTime);
	end

	_sPlainText = sText;
	onCardLayout();
end


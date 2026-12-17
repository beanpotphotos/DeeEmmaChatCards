--
-- Windowclass script for decc_ready_row.
-- Renders a single player row inside a Ready Check card:
-- clickable checkbox (button_checkon / button_checkoff) + player name + status tag.
--

local _sCheckId = "";
local _sPlayerKey = "";
local _bReady = false;
local _wCheckWidget = nil;

local function trimStr(s)
	return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "");
end

local function clearCheckWidget()
	if _wCheckWidget then
		pcall(function() _wCheckWidget.destroy(); end);
		_wCheckWidget = nil;
	end
end

function onClose()
	clearCheckWidget();
end

function toggleReady()
	if _sCheckId ~= "" and _sPlayerKey ~= "" and DeeEmmaChatCards and DeeEmmaChatCards.toggleReadyCheck then
		DeeEmmaChatCards.toggleReadyCheck(_sCheckId, _sPlayerKey);
	end
end

function setData(t)
	t = t or {};
	_sCheckId = trimStr(t.sCheckId);
	_sPlayerKey = trimStr(t.sKey);
	local sDisplayName = trimStr(t.sName);
	if sDisplayName == "" then
		sDisplayName = _sPlayerKey;
	end
	_bReady = (t.bReady == true);

	clearCheckWidget();
	local sIcon = _bReady and "button_checkon" or "button_checkoff";
	if check_btn and check_btn.addBitmapWidget then
		pcall(function()
			_wCheckWidget = check_btn.addBitmapWidget({
				name = "decc_ready_chk",
				icon = sIcon,
				w = 18,
				h = 18,
			});
		end);
	end

	local bDark = (DeeEmmaChatCards and DeeEmmaChatCards.isDarkTheme and DeeEmmaChatCards.isDarkTheme()) == true;
	local sReadyColor = bDark and "FF7EE787" or "FF1B6E2D";
	local sWaitColor = bDark and "FFB0B8C4" or "FF4A4A4A";
	local sWaitTagColor = bDark and "FF8B949E" or "FF777777";

	if player_name then
		player_name.setValue(sDisplayName);
		pcall(function()
			player_name.setColor(_bReady and sReadyColor or sWaitColor);
		end);
	end
	if status_tag then
		status_tag.setValue(_bReady and "Ready" or "Waiting");
		pcall(function()
			status_tag.setColor(_bReady and sReadyColor or sWaitTagColor);
		end);
	end
end


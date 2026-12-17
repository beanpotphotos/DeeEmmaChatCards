--
-- Windowclass script for decc_card_link.
-- Renders a clickable and draggable CoreRPG <linkcontrol> entry inside a chat card
-- (shared spells, items, NPCs, story entries, or external URLs).
--

local _sClass = "";
local _sRecord = "";
local _sDesc = "";

function setData(t)
	t = t or {};
	_sClass = tostring(t.sClass or t.class or "");
	_sRecord = tostring(t.sRecord or t.recordname or "");
	_sDesc = tostring(t.sDesc or t.description or "");

	if _sDesc == "" and _sRecord ~= "" and DB and DB.findNode and DB.getValue then
		pcall(function()
			local node = DB.findNode(_sRecord);
			if node then
				_sDesc = tostring(DB.getValue(node, "name", ""));
			end
		end);
	end
	if _sDesc == "" then
		_sDesc = (_sClass ~= "") and _sClass or "Link";
	end

	pcall(function() link.setValue(_sClass, _sRecord); end);
	pcall(function() link.setTooltipText("Open: " .. _sDesc); end);
	label.setValue(_sDesc);
	pcall(function() label.setTooltipText("Open: " .. _sDesc); end);
end

function openLink()
	if _sClass == "url" and _sRecord ~= "" and Interface and Interface.openURL then
		local bOk = pcall(Interface.openURL, _sRecord);
		if bOk then
			return true;
		end
	end
	local bOk = false;
	if link and link.activate then
		bOk = pcall(function() link.activate(); end);
	end
	if (not bOk) and (_sClass ~= "") and Interface and Interface.openWindow then
		pcall(Interface.openWindow, _sClass, _sRecord);
	end
	return true;
end

function onLinkDrag(draginfo)
	if not draginfo then
		return nil;
	end
	pcall(function()
		draginfo.setType("shortcut");
		draginfo.setShortcutData(_sClass, _sRecord);
		draginfo.setDescription(_sDesc);
		if Interface and Interface.getLinkIcon then
			local sIcon = Interface.getLinkIcon(_sClass);
			if (sIcon or "") ~= "" then
				draginfo.setIcon(sIcon);
			end
		end
	end);
	return true;
end


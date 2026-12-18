"""Offline XML + Lua 5.1 verification harness for v0.6.0 DeeEmmaChatCards."""
import json
import os
import sys
import xml.etree.ElementTree as ET

import lupa

EXT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures = []


def check(cond, label):
    print(("  ok    " if cond else "  FAIL  ") + label)
    if not cond:
        failures.append(label)


def test_xml():
    print("1. XML syntax and manifest asset verification")
    manifest = ET.parse(os.path.join(EXT_ROOT, "extension.xml")).getroot()
    check(manifest.tag == "root", "extension.xml root valid")
    ver = manifest.find("./properties/version")
    check(ver is not None and ver.text == "1.1.4", "extension version is 1.1.4")
    ann = manifest.find("./announcement")
    check(ann is not None and ann.attrib.get("icon") == "aladars_assets_logo", "announcement uses aladars_assets_logo icon")
    rulesets = [r.text for r in manifest.findall("./properties/ruleset/name")]
    check("5E" in rulesets and len(rulesets) == 1, "extension scoped strictly to 5E ruleset")
    check(os.path.isfile(os.path.join(EXT_ROOT, "LICENSE")), "MIT LICENSE file present at extension root")
    check(os.path.isfile(os.path.join(EXT_ROOT, "README.md")), "README.md present at extension root")
    check(os.path.isfile(os.path.join(EXT_ROOT, "AGENTS.md")), "AGENTS.md present at extension root")
    check(os.path.isfile(os.path.join(EXT_ROOT, "AUTHORING_READ_ALOUD.md")), "AUTHORING_READ_ALOUD.md guide present at extension root")
    for elem in manifest.findall(".//icon[@file]"):
        rel = elem.attrib["file"]
        full = os.path.join(EXT_ROOT, rel.replace("/", os.sep))
        check(os.path.isfile(full), f"manifest icon file exists: {rel}")
    for tag in ("includefile", "script"):
        attr = "source" if tag == "includefile" else "file"
        for elem in manifest.findall(f".//{tag}"):
            rel = elem.attrib[attr]
            full = os.path.join(EXT_ROOT, rel.replace("/", os.sep))
            check(os.path.isfile(full), f"{tag} target exists: {rel}")
            if rel.endswith(".xml"):
                ET.parse(full)
                check(True, f"XML parses cleanly: {rel}")
    # Also verify every icon and frame bitmap file referenced in graphics_decc.xml exists
    gfx_root = ET.parse(os.path.join(EXT_ROOT, "graphics", "graphics_decc.xml")).getroot()
    for elem in gfx_root.findall(".//icon[@file]"):
        rel = elem.attrib["file"]
        full = os.path.join(EXT_ROOT, rel.replace("/", os.sep))
        check(os.path.isfile(full), f"icon file exists: {rel}")
    for elem in gfx_root.findall(".//framedef/bitmap[@file]"):
        rel = elem.attrib["file"]
        full = os.path.join(EXT_ROOT, rel.replace("/", os.sep))
        check(os.path.isfile(full), f"frame file exists: {rel}")
    # Also verify every script referenced inside windowclasses exists
    wc_root = ET.parse(os.path.join(EXT_ROOT, "xml", "windowclass_decc_cards.xml")).getroot()
    for elem in wc_root.findall(".//script[@file]"):
        rel = elem.attrib["file"]
        full = os.path.join(EXT_ROOT, rel.replace("/", os.sep))
        check(os.path.isfile(full), f"windowclass script exists: {rel}")

    for wc_name in ("decc_card_plain", "decc_card_attack", "decc_card_turn", "decc_card_vote"):
        wc = wc_root.find(f"./windowclass[@name='{wc_name}']")
        snd = wc.find("./sheetdata/stringcontrol[@name='sender']") if wc is not None else None
        anc = snd.find("./anchored") if snd is not None else None
        mls = snd.find("./multilinespacing") if snd is not None else None
        check(snd is not None and anc is not None and "height" not in anc.attrib and mls is not None,
              f"{wc_name} sender has <multilinespacing> and no fixed height on <anchored>")

    vote_wc = wc_root.find("./windowclass[@name='decc_card_vote']")
    ready_wc = wc_root.find("./windowclass[@name='decc_card_ready']")
    ready_row_wc = wc_root.find("./windowclass[@name='decc_ready_row']")
    pres_wc = wc_root.find("./windowclass[@name='decc_card_presence']")
    man_wc = wc_root.find("./windowclass[@name='decc_manual']")
    emote_wc = wc_root.find("./windowclass[@name='decc_card_emote']")
    check(vote_wc is not None and ready_wc is not None and ready_row_wc is not None
          and pres_wc is not None and man_wc is not None and emote_wc is not None,
          "decc_card_vote, decc_card_ready, decc_ready_row, decc_card_presence, decc_manual, and decc_card_emote windowclasses exist")

    atk_wc = wc_root.find("./windowclass[@name='decc_card_attack']")
    atk_links = atk_wc.find("./sheetdata/windowlist[@name='links']") if atk_wc is not None else None
    atk_sizer = atk_wc.find("./sheetdata/genericcontrol[@name='sizer']/anchored") if atk_wc is not None else None
    check(atk_links is not None and atk_sizer is not None and atk_sizer.attrib.get("to") == "links",
          "decc_card_attack has <windowlist name='links'> with sizer anchored to 'links'")

    rest_wc = wc_root.find("./windowclass[@name='decc_card_rest']")
    rest_sub = rest_wc.find("./sheetdata/stringcontrol[@name='rest_subtitle']") if rest_wc is not None else None
    rest_sub_anc = rest_sub.find("./anchored") if rest_sub is not None else None
    rest_sub_mls = rest_sub.find("./multilinespacing") if rest_sub is not None else None
    check(rest_sub is not None and rest_sub_anc is not None and "height" not in rest_sub_anc.attrib and rest_sub_mls is not None,
          "decc_card_rest rest_subtitle has <multilinespacing> and no fixed height on <anchored>")


STUBS = r"""
OPTIONS = { REVL = "on", SHRR = "on" }
OPTION_META = {}
OPTION_CALLBACKS = {}
OptionsManager = {
  registerOption2 = function(k, bLocal, grp, lbl, typ, extra)
    OPTIONS[k] = extra.default or "on"
    OPTION_META[k] = { bLocal = bLocal, grp = grp, lbl = lbl, typ = typ, extra = extra }
  end,
  registerCallback = function(k, fn)
    OPTION_CALLBACKS[k] = OPTION_CALLBACKS[k] or {}
    table.insert(OPTION_CALLBACKS[k], fn)
  end,
  getOption = function(k) return OPTIONS[k] end,
  setOption = function(k, v)
    OPTIONS[k] = v
    if OPTION_CALLBACKS[k] then
      for _, fn in ipairs(OPTION_CALLBACKS[k]) do
        fn(k)
      end
    end
  end,
  isOption = function(k, v) return OPTIONS[k] == v end,
}

OOB_HANDLERS = {}
OOB_SENT = {}
OOBManager = {
  registerOOBMsgHandler = function(t, fn) OOB_HANDLERS[t] = fn end,
}

RECEIVE_CBS = {}
RECEIVE_RESULTS = {}
DROPPED = {}
ChatManager = {
  OOB_MSGTYPE_CHAT = "chat",
  registerReceiveMessageCallback = function(fn) table.insert(RECEIVE_CBS, fn) end,
  handleChat = function(msg)
    msg.type = ""
    Comm.addChatMessage(msg)
  end,
  onDrop = function(d) table.insert(DROPPED, d); return d.kind == "chat" end,
  createBaseMessage = function(rActor, sUser)
    if rActor then
      return {
        font = "systemfont",
        text = "",
        sender = rActor.sName or "Actor",
        assets = { rActor.asset or { type = "icon", name = "portrait_pc_charlist", w = 40, h = 40 } },
      }
    end
    return {
      font = "systemfont",
      text = "",
      sender = "",
      assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
    }
  end,
}
OOBManager.registerOOBMsgHandler(ChatManager.OOB_MSGTYPE_CHAT, ChatManager.handleChat)

ChatIdentityManager = {
  getSenderDisplayName = function(rSource, sUser) return rSource and rSource.sName or "" end,
  getActorAsset = function(rSource)
    if rSource and rSource.token then
      return { name = rSource.token, w = 40, h = 40 }
    end
    if rSource and rSource.asset then
      return rSource.asset
    end
    return { type = "icon", name = "portrait_id_pc1_charlist", w = 40, h = 40 }
  end,
  getDefaultAsset = function() return { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } end,
  getGMIdentity = function() return "GM" end,
  _currentActor = { sName = "Rook (Aladar)", asset = { type = "icon", name = "portrait_id_pc1_charlist", w = 40, h = 40 } },
  getCurrentActor = function() return ChatIdentityManager._currentActor end,
}

ACTORS_BY_NODE = {}
ActorManager = {
  getDisplayName = function(rActor) return rActor and rActor.sName or "" end,
  _activeActor = nil,
  getActiveActor = function() return ActorManager._activeActor end,
  getFaction = function(rActor) return rActor and (rActor.sFaction or "") or "" end,
  isFaction = function(rActor, sFac) return rActor and (rActor.sFaction == sFac) end,
  isPC = function(rActor) return rActor and (rActor.bPC == true) end,
  getCTNodeName = function(rActor) return rActor and (rActor.sCTNode or "") or "" end,
  getCreatureNodeName = function(rActor) return rActor and (rActor.sCreatureNode or "") or "" end,
  resolveActor = function(sNode) return sNode and ACTORS_BY_NODE[sNode] or nil end,
  isVisible = function(rActor) return not (rActor and rActor.bVisible == false) end,
}

ACTIVE_USERS = { "Player1" }
IDENTITY_COLORS = {}
USER_HANDLERS = {}
User = {
  getActiveUsers = function() return ACTIVE_USERS end,
  getUsername = function() return "GM" end,
  getCurrentIdentity = function() return nil end,
  getIdentityColor = function(sId) return sId and IDENTITY_COLORS[sId] or nil end,
  addEventHandler = function(sEvt, fn)
    USER_HANDLERS[sEvt] = USER_HANDLERS[sEvt] or {}
    table.insert(USER_HANDLERS[sEvt], fn)
  end,
}

CT_NODES = {}
CombatManager = {
  getCombatantNodes = function() return CT_NODES end,
}

ColorManager = {
  _ui = { usage_full = "000000" },
  getUIColor = function(k) return ColorManager._ui[k] end,
}

TABLE_DB = {}
DB = {
  findNode = function(path)
    if path and TABLE_DB[path] then return TABLE_DB[path] end
    if path == "reference.equipmentdata.potionofspeed@5E" then
      return { _path = path, name = "Potion of Speed" }
    end
    return { _path = path, name = "Fireball (DB)" }
  end,
  getPath = function(node) return node and (node._path or "") or "" end,
  getValue = function(node, field, default) return (node and node[field]) or default end,
}

TableManager = {
  findTable = function(sName)
    for _, t in pairs(TABLE_DB) do
      if t.name == sName then return t end
    end
    return nil
  end,
  getResults = function(nodeTable, nTotal, nColumn)
    if nodeTable and nodeTable.getResults then
      return nodeTable.getResults(nTotal, nColumn)
    end
    return nil
  end,
}

ACTIONS_DRAG_HOOKED = {}
PERFORMED_ACTIONS = {}
ActionsManager = {
  resolveAction = function(src, tgt, roll)
    if roll and roll._onTableSimulate then
      roll._onTableSimulate(src, roll)
    end
    if roll and roll._syncEcho ~= false and roll.sDesc and roll.sDesc ~= "" then
      local sText = roll.sDesc
      if tgt and tgt.sName then
        sText = sText .. "\n[at " .. tgt.sName .. "]"
      end
      Comm.deliverChatMessage({
        sender = (src and src.sName) or "GM",
        text = sText,
        dice = {},
      })
    end
    if roll and roll._duringResolve then
      roll._duringResolve(src, tgt, roll)
    end
    return "resolved", roll and roll.nMod or 0
  end,
  getShowResult = function(rSource, rTarget)
    if Session and Session.IsHost then return true end
    return ActionsManager.getShowResultToPlayer(rSource, rTarget)
  end,
  getShowResultToPlayer = function(rSource, rTarget)
    local bAnyFriend = (not rSource or ActorManager.isFaction(rSource, "friend"))
      or (not rTarget or ActorManager.isFaction(rTarget, "friend"))
    local bOnlyFriend = (not rSource or ActorManager.isFaction(rSource, "friend"))
      and (not rTarget or ActorManager.isFaction(rTarget, "friend"))
    local sOpt = OPTIONS["SHRR"] or "on"
    local bShow = true
    if sOpt == "off" then
      bShow = false
    elseif sOpt == "pc" then
      bShow = bAnyFriend
    elseif sOpt == "pconly" then
      bShow = bOnlyFriend
    end
    if bShow and rTarget and not ActorManager.isVisible(rTarget) then
      bShow = false
    end
    return bShow
  end,
  performAction = function(draginfo, src, roll) table.insert(PERFORMED_ACTIONS, roll) end,
  onChatDragStart = function(d) table.insert(ACTIONS_DRAG_HOOKED, d) end,
  actionDrop = function(d) return d.kind == "action" end,
}

CLIPBOARD = ""
OPENED_WINDOWS = {}
OPENED_URLS = {}
Interface = {
  getString = function(k)
    if k == "decc_tab_cards" then return "Dee Emma" end
    if k == "decc_tab_chat" then return "Chat" end
    return ""
  end,
  clipboardSetText = function(s) CLIPBOARD = s end,
  openWindow = function(cls, rec) table.insert(OPENED_WINDOWS, { cls = cls, rec = rec }) end,
  openURL = function(url) table.insert(OPENED_URLS, url) end,
  getLinkIcon = function(cls) return "button_link_" .. tostring(cls or "spell") end,
}

SLASH = {}
CHAT_DELIVERED = {}
CHAT_ADDED = {}
OOB_DEFER = false
Comm = {
  registerSlashHandler = function(s, fn) SLASH[s] = fn end,
  deliverOOBMessage = function(msg, target)
    table.insert(OOB_SENT, { msg = msg, target = target })
    local bToSelf = (target == nil) or (target == "")
    if type(target) == "table" then
      for _, u in ipairs(target) do
        if u == "" then bToSelf = true end
      end
    end
    if bToSelf and not OOB_DEFER and OOB_HANDLERS[msg.type] then
      OOB_HANDLERS[msg.type](msg)
    end
  end,
  deliverChatMessage = function(msg, target)
    table.insert(CHAT_DELIVERED, { msg = msg, target = target })
    for _, fn in ipairs(RECEIVE_CBS) do
      table.insert(RECEIVE_RESULTS, fn(msg) == nil)
    end
  end,
  addChatMessage = function(msg)
    table.insert(CHAT_ADDED, msg)
    for _, fn in ipairs(RECEIVE_CBS) do
      table.insert(RECEIVE_RESULTS, fn(msg) == nil)
    end
  end,
}

Session = { IsHost = true }
Debug = { console = function(...) print("[LUA_DEBUG]", ...) end }

function newControl(name, initW, initH)
  local c = {
    _name = name,
    _w = initW or 300,
    _h = initH or 20,
    _visible = true,
    _value = "",
    _classVal = "",
    _recordVal = "",
    _prototype = "",
    _frame = nil,
    _font = nil,
    _color = nil,
    _backColor = nil,
    _tip = "",
    _underline = false,
    _anchors = {},
    _widgets = {},
    _stateText = {},
  }
  c.setVisible = function(b) c._visible = b end
  c.isVisible = function() return c._visible end
  c.setValue = function(v, r)
    if r ~= nil then
      c._classVal = v
      c._recordVal = r
    else
      c._value = v
    end
  end
  c.getValue = function() return c._value end
  c.setStateText = function(idx, normal, pressed) c._stateText[idx] = normal end
  c.setFont = function(f) c._font = f end
  c.setColor = function(col) c._color = col end
  c.setBackColor = function(col) c._backColor = col end
  c.setFrame = function(f) c._frame = f end
  c.setPrototype = function(p) c._prototype = p end
  c.setUnderline = function(b) c._underline = b end
  c.activate = function() table.insert(OPENED_WINDOWS, { cls = c._classVal, rec = c._recordVal, via = "activate" }) end
  c.setAnchor = function(target, parent, parentanchor, relation, offset)
    c._anchors[target] = { parent = parent, edge = parentanchor, rel = relation, offset = offset }
  end
  c.setTooltipText = function(t) c._tip = t end
  c.setAnchoredWidth = function(w) c._w = w end
  c.setAnchoredHeight = function(h) c._h = h end
  c.getSize = function() return c._w, c._h end
  local function addWidgetCommon(kind, spec)
    if kind == "bitmap" then
      assert(spec.bitmap == nil, "FGU addBitmapWidget requires icon/asset, not bitmap")
    end
    local wgt = {
      _kind = kind,
      _spec = spec,
      _text = spec.text or "",
      _icon = spec.icon or "",
      _asset = spec.asset or "",
      _x = spec.x or 0,
      _y = spec.y or 0,
      _w = nil,
      _h = nil,
      _color = nil,
      setText = function(s) spec.text = s end,
      setBitmap = function(b) spec.icon = b end,
      setColor = function(col) spec.color = col end,
      setSize = function(w, h) spec.w = w; spec.h = h end,
      setPosition = function(pos, x, y) spec.pos = pos; spec.x = x; spec.y = y end,
      getSize = function()
        if kind == "text" then return (#(spec.text or "")) * 7, 14 end
        return spec.w or 24, spec.h or 24
      end,
      destroy = function()
        for idx, item in ipairs(c._widgets) do
          if item == spec._wrapper then
            table.remove(c._widgets, idx)
            break
          end
        end
      end,
    }
    spec._wrapper = wgt
    table.insert(c._widgets, wgt)
    return wgt
  end
  c.addTextWidget = function(spec) return addWidgetCommon("text", spec) end
  c.addBitmapWidget = function(spec) return addWidgetCommon("bitmap", spec) end
  c.findWidget = function(wname)
    for _, item in ipairs(c._widgets) do
      if item._spec.name == wname then return item end
    end
    return nil
  end
  return c
end

function newLinkRowEnv()
  local env = setmetatable({}, { __index = _G })
  env.link = newControl("link", 20, 20)
  env.label = newControl("label", 250, 20)
  env.sizer = newControl("sizer", 1, 2)
  env.close = function() env._closed = true end
  assert(load(LINK_CARD_LUA, "decc_card_link.lua", "t", env))()
  env.self = env
  return env
end

function newLinksList()
  local ll = newControl("links", 280, 0)
  ll._wins = {}
  ll.createWindowWithClass = function(cls)
    assert(cls == "decc_card_link", "links windowlist must pass decc_card_link to createWindowWithClass")
    local row = newLinkRowEnv()
    table.insert(ll._wins, row)
    return row
  end
  ll.createWindow = function()
    error("databaseless links windowlist must call createWindowWithClass('decc_card_link'), not createWindow()")
  end
  ll.closeAll = function()
    for _, r in ipairs(ll._wins) do r.close() end
    ll._wins = {}
  end
  return ll
end

function attachMenu(env)
  env._menu = {}
  env.registerMenuItem = function(label, icon, slot)
    env._menu[slot] = { label = label, icon = icon }
  end
end

function newTurnCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env._frame = "chatframe_story"
  env.setFrame = function(f) env._frame = f end
  env.badge = newControl("badge", 28, 22)
  env.expand_btn = newControl("expand_btn", 20, 20)
  env.expand_btn._value = 0
  env.timestamp = newControl("timestamp", 64, 20)
  env.sender = newControl("sender", 180, 20)
  env.summary = newControl("summary", 300, 36)
  env.divider = newControl("divider", 300, 0)
  env.details = newControl("details", 300, 0)
  env.links = newLinksList()
  env.sizer = newControl("sizer", 1, 14)
  env.getSize = function() return 336, 94 end
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(TURN_CARD_LUA, "decc_card_turn.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newPlainCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.badge_icon = newControl("badge_icon", 18, 18)
  env.timestamp = newControl("timestamp", 64, 20)
  env.sender = newControl("sender", 180, 20)
  env.body_text = newControl("body_text", 300, 20)
  env.links = newLinksList()
  env.min_pad = newControl("min_pad", 1, 1)
  env.sizer = newControl("sizer", 1, 6)
  env.setFrame = function(f) env._frame = f end
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(PLAIN_CARD_LUA, "decc_card_plain.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newRollCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.badge_icon = newControl("badge_icon", 18, 18)
  env.layout_probe = newControl("layout_probe", 340, 1)
  env.body_text = newControl("body_text", 200, 36)
  env.diebox = newControl("diebox", 104, 54)
  env.min_pad = newControl("min_pad", 1, 46)
  env.sizer = newControl("sizer", 1, 4)
  env.getSize = function() return 340, 64 end
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(ROLL_CARD_LUA, "decc_card_roll.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newAttackCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.badge_icon = newControl("badge_icon", 18, 18)
  env.outcome_icon = newControl("outcome_icon", 26, 26)
  env.expand_btn = newControl("expand_btn", 20, 20)
  env.expand_btn._value = 0
  env.timestamp = newControl("timestamp", 64, 20)
  env.sender = newControl("sender", 150, 20)
  env.total_d20 = newControl("total_d20", 38, 38)
  env.summary = newControl("summary", 250, 18)
  env.summary_pad = newControl("summary_pad", 1, 86)
  env.divider = newControl("divider", 300, 0)
  env.details = newControl("details", 300, 0)
  env.diebox_holder = newControl("diebox_holder", 300, 0)
  env.diebox = newControl("diebox", 104, 54)
  env.links = newLinksList()
  env.sizer = newControl("sizer", 1, 14)
  env.getSize = function() return 336, 100 end
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(ATTACK_CARD_LUA, "decc_card_attack.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newRoundCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.plaque = newControl("plaque", 176, 36)
  env.rail_l_top = newControl("rail_l_top", 60, 2)
  env.rail_l_bot = newControl("rail_l_bot", 52, 1)
  env.rail_r_top = newControl("rail_r_top", 60, 2)
  env.rail_r_bot = newControl("rail_r_bot", 52, 1)
  env.round_label = newControl("round_label", 164, 30)
  env.sizer = newControl("sizer", 1, 2)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(ROUND_CARD_LUA, "decc_card_round.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newCombatTurnCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env._frame = "decc_frame_turn_neutral"
  env.setFrame = function(f) env._frame = f end
  env.bg_tint = newControl("bg_tint", 320, 46)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.badge_icon = newControl("badge_icon", 18, 18)
  env.turn_tag = newControl("turn_tag", 64, 18)
  env.timestamp = newControl("timestamp", 64, 16)
  env.actor_name = newControl("actor_name", 200, 24)
  env.effects_text = newControl("effects_text", 260, 18)
  env.min_pad = newControl("min_pad", 1, 62)
  env.sizer = newControl("sizer", 1, 12)
  env.getSize = function() return 336, 62 end
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(COMBAT_TURN_CARD_LUA, "decc_card_combat_turn.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newRestCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.banner = newControl("banner", 328, 54)
  env.left_icon = newControl("left_icon", 36, 36)
  env.left_token = newControl("left_token", 36, 36)
  env.right_icon = newControl("right_icon", 28, 28)
  env.timestamp = newControl("timestamp", 56, 16)
  env.rest_title = newControl("rest_title", 216, 28)
  env.rest_subtitle = newControl("rest_subtitle", 216, 18)
  env.sizer = newControl("sizer", 1, 2)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(REST_CARD_LUA, "decc_card_rest.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newVoteCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.timestamp = newControl("timestamp", 56, 20)
  env.sender = newControl("sender", 200, 20)
  env.prompt_text = newControl("prompt_text", 300, 20)
  env.tally_strip = newControl("tally_strip", 300, 22)
  env.tally_label = newControl("tally_label", 300, 16)
  env.btn_yes = newControl("btn_yes", 72, 22)
  env.btn_no = newControl("btn_no", 72, 22)
  env.btn_clear = newControl("btn_clear", 72, 22)
  env.sizer = newControl("sizer", 1, 8)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(VOTE_CARD_LUA, "decc_card_vote.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newReadyRowEnv()
  local env = setmetatable({}, { __index = _G })
  env.check_btn = newControl("check_btn", 20, 20)
  env.player_name = newControl("player_name", 200, 20)
  env.status_tag = newControl("status_tag", 62, 20)
  env.sizer = newControl("sizer", 1, 2)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(READY_ROW_LUA, "decc_ready_row.lua", "t", env))()
  env.self = env
  return env
end

function newReadyCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.avatar_icon = newControl("avatar_icon", 28, 28)
  env.timestamp = newControl("timestamp", 56, 20)
  env.status_badge = newControl("status_badge", 96, 20)
  env.title = newControl("title", 120, 20)
  env.prompt_text = newControl("prompt_text", 300, 20)
  local pl = newControl("player_list", 300, 48)
  pl._wins = {}
  pl.createWindowWithClass = function(cls)
    local rw = newReadyRowEnv()
    rw._class = cls
    table.insert(pl._wins, rw)
    return rw
  end
  pl.closeAll = function()
    for _, rw in ipairs(pl._wins) do
      if rw.close then rw.close() end
    end
    pl._wins = {}
  end
  env.player_list = pl
  env.sizer = newControl("sizer", 1, 8)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(READY_CARD_LUA, "decc_card_ready.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newPresenceCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.status_icon = newControl("status_icon", 20, 20)
  env.timestamp = newControl("timestamp", 56, 20)
  env.message_text = newControl("message_text", 260, 18)
  env.sizer = newControl("sizer", 1, 4)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(PRESENCE_CARD_LUA, "decc_card_presence.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newEmoteCardEnv()
  local env = setmetatable({}, { __index = _G })
  attachMenu(env)
  env.setFrame = function(f) env._frame = f end
  env.bg_tint = newControl("bg_tint", 324, 42)
  env.avatar_icon = newControl("avatar_icon", 36, 36)
  env.avatar_token = newControl("avatar_token", 36, 36)
  env.badge_icon = newControl("badge_icon", 18, 18)
  env.timestamp = newControl("timestamp", 56, 18)
  env.emote_text = newControl("emote_text", 206, 18)
  env.min_pad = newControl("min_pad", 1, 58)
  env.sizer = newControl("sizer", 1, 8)
  env.close = function()
    env._closed = true
    if env.onClose then env.onClose() end
  end
  assert(load(EMOTE_CARD_LUA, "decc_card_emote.lua", "t", env))()
  env.self = env
  if env.onInit then env.onInit() end
  return env
end

function newChatWindow()
  local wChat = {
    decc_tab_bar = newControl("decc_tab_bar", 340, 24),
    chat = newControl("chat", 360, 500),
    chatscroll = newControl("chatscroll", 15, 500),
    decc_scroll = newControl("decc_scroll", 20, 500),
    tab_chat = newControl("tab_chat", 170, 22),
    tab_cards = newControl("tab_cards", 170, 22),
  }
  local wl = newControl("decc_cards", 340, 500)
  wl._wins = {}
  wl._scrolled = nil
  wl._top = 460
  wl.createWindowWithClass = function(cls)
    local cw
    if cls == "decc_card_turn" then
      cw = newTurnCardEnv()
    elseif cls == "decc_card_attack" then
      cw = newAttackCardEnv()
    elseif cls == "decc_card_roll" then
      cw = newRollCardEnv()
    elseif cls == "decc_card_round" then
      cw = newRoundCardEnv()
    elseif cls == "decc_card_combat_turn" then
      cw = newCombatTurnCardEnv()
    elseif cls == "decc_card_rest" then
      cw = newRestCardEnv()
    elseif cls == "decc_card_vote" then
      cw = newVoteCardEnv()
    elseif cls == "decc_card_ready" then
      cw = newReadyCardEnv()
    elseif cls == "decc_card_presence" then
      cw = newPresenceCardEnv()
    elseif cls == "decc_card_emote" then
      cw = newEmoteCardEnv()
    else
      cw = newPlainCardEnv()
    end
    cw._class = cls
    local origClose = cw.close
    cw.close = function()
      for idx = #wl._wins, 1, -1 do
        if wl._wins[idx] == cw then
          table.remove(wl._wins, idx)
          break
        end
      end
      origClose()
    end
    table.insert(wl._wins, cw)
    return cw
  end
  wl.applySort = function() end
  wl.closeAll = function()
    for i = #wl._wins, 1, -1 do
      wl._wins[i].close()
    end
    wl._wins = {}
  end
  wl.scrollToWindow = function(cw) wl._scrolled = cw end
  wl.getScrollState = function() return 0, 0, 0, 500, wl._top, 40 end
  wChat.decc_cards = wl
  return wChat
end

function newDrag(kind)
  local d = { kind = kind }
  d.getType = function() return d.type or d.kind end
  d.setType = function(s) d.type = s end
  d.getDescription = function() return d.desc or "" end
  d.setDescription = function(s) d.desc = s end
  d.getNumberData = function() return d.number or 0 end
  d.setNumberData = function(n) d.number = n end
  d.getStringData = function() return d.string or "" end
  d.setStringData = function(s) d.string = s end
  d.setIcon = function(s) d.icon = s end
  d.getShortcutData = function() return d.sClass or "", d.sRecord or "" end
  d.setShortcutData = function(c, r) d.sClass = c; d.sRecord = r end
  d.getDieList = function() return d.dice end
  return d
end
"""


def test_lua():
    print("2. File-scope safety & v0.5.0 Lua 5.1 verification")
    scripts = {
        "manager_decc.lua": open(os.path.join(EXT_ROOT, "scripts", "manager_decc.lua"), encoding="utf-8").read(),
        "decc_card_turn.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_turn.lua"), encoding="utf-8").read(),
        "decc_card_attack.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_attack.lua"), encoding="utf-8").read(),
        "decc_card_roll.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_roll.lua"), encoding="utf-8").read(),
        "decc_card_plain.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_plain.lua"), encoding="utf-8").read(),
        "decc_card_link.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_link.lua"), encoding="utf-8").read(),
        "decc_card_round.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_round.lua"), encoding="utf-8").read(),
        "decc_card_combat_turn.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_combat_turn.lua"), encoding="utf-8").read(),
        "decc_card_rest.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_rest.lua"), encoding="utf-8").read(),
        "decc_card_vote.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_vote.lua"), encoding="utf-8").read(),
        "decc_ready_row.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_ready_row.lua"), encoding="utf-8").read(),
        "decc_card_ready.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_ready.lua"), encoding="utf-8").read(),
        "decc_card_presence.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_presence.lua"), encoding="utf-8").read(),
        "decc_manual.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_manual.lua"), encoding="utf-8").read(),
        "decc_card_emote.lua": open(os.path.join(EXT_ROOT, "scripts", "decc_card_emote.lua"), encoding="utf-8").read(),
    }

    L_clean = lupa.LuaRuntime(unpack_returned_tuples=True)
    for fname, src in scripts.items():
        L_clean.globals().CUR_SRC = src
        L_clean.execute(f'local env = setmetatable({{}}, {{ __index = _G }}); assert(load(CUR_SRC, "{fname}", "t", env))()')
    check(True, "all 15 Lua scripts load with zero engine globals at file scope")

    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    g = L.globals()
    g.TURN_CARD_LUA = scripts["decc_card_turn.lua"]
    g.ATTACK_CARD_LUA = scripts["decc_card_attack.lua"]
    g.ROLL_CARD_LUA = scripts["decc_card_roll.lua"]
    g.PLAIN_CARD_LUA = scripts["decc_card_plain.lua"]
    g.LINK_CARD_LUA = scripts["decc_card_link.lua"]
    g.ROUND_CARD_LUA = scripts["decc_card_round.lua"]
    g.COMBAT_TURN_CARD_LUA = scripts["decc_card_combat_turn.lua"]
    g.REST_CARD_LUA = scripts["decc_card_rest.lua"]
    g.VOTE_CARD_LUA = scripts["decc_card_vote.lua"]
    g.READY_ROW_LUA = scripts["decc_ready_row.lua"]
    g.READY_CARD_LUA = scripts["decc_card_ready.lua"]
    g.PRESENCE_CARD_LUA = scripts["decc_card_presence.lua"]
    g.EMOTE_CARD_LUA = scripts["decc_card_emote.lua"]
    L.execute("unpack = table.unpack; table.unpack = nil")
    L.execute(STUBS)
    L.execute("DeeEmmaChatCards = setmetatable({}, { __index = _G })")
    g.MGR_SRC = scripts["manager_decc.lua"]
    L.execute('assert(load(MGR_SRC, "manager_decc.lua", "t", DeeEmmaChatCards))()')
    L.execute("DeeEmmaChatCards.onInit()")

    # 1. Die icon resolution
    icons_ok = (
        g.DeeEmmaChatCards.resolveDieIcon("d20") == "d20icon"
        and g.DeeEmmaChatCards.resolveDieIcon("d100") == "d10icon"
        and g.DeeEmmaChatCards.resolveDieIcon("g8") == "d8gicon"
        and g.DeeEmmaChatCards.resolveDieIcon("r6") == "d6ricon"
        and g.DeeEmmaChatCards.resolveDieIcon("-d4") == "d4icon"
        and g.DeeEmmaChatCards.resolveDieIcon("dF") == "die_general_icon"
    )
    check(icons_ok, "1. resolveDieIcon maps standard, colored, percentile, negative & custom dice")

    # 2. Register chat window -> defaults to Dee Emma tab
    L.execute("WCHAT = newChatWindow(); DeeEmmaChatCards.registerChatWindow(WCHAT)")
    wins = g.WCHAT.decc_cards._wins
    check(g.DeeEmmaChatCards.getActiveTab() == "cards", "2. defaults to Dee Emma tab")

    # 3. Player speech with portrait icon + mode frame, and NPC token avatar
    L.execute("""
      Comm.deliverChatMessage({
        sender = "Marda",
        mode = "chat",
        font = "chatfont",
        text = "Watch the amber seams!",
        assets = { { type = "icon", name = "portrait_id_marda_charlist", w = 40, h = 40 } },
      })
    """)
    w1 = wins[1]
    check(w1._class == "decc_card_plain" and w1._frame == "chatframe_story"
          and w1.avatar_icon._visible is True and w1.avatar_token._visible is False
          and w1.avatar_icon._widgets[1]._spec.icon == "portrait_id_marda_charlist"
          and w1.sender._visible is True and w1.sender._value == "Marda"
          and w1.timestamp._visible is True and w1.timestamp._value != ""
          and w1.body_text._anchors["top"].offset == 52
          and w1.body_text._value == "Watch the amber seams!",
          "3a. player speech renders chatframe_story + 36x36 portrait + sender/timestamp header + clean body")

    L.execute("""
      Comm.deliverChatMessage({
        sender = "Goblin Boss",
        font = "chatnpcfont",
        text = "For the Cragmaw!",
        assets = { { name = "tokens/Medium/goblin.png", w = 40, h = 40 } },
      })
    """)
    w2 = wins[2]
    check(w2._frame == "chatframe_story"
          and w2.avatar_token._visible is True and w2.avatar_icon._visible is False
          and w2.avatar_token._prototype == "tokens/Medium/goblin.png"
          and w2.sender._visible is True and w2.sender._value == "Goblin Boss"
          and w2.body_text._font == "chatnpcfont"
          and w2.body_text._value == "For the Cragmaw!",
          "3b. NPC speech renders chatframe_story + tokencontrol prototype + sender + preserved chatnpcfont")

    # 3c. Spell cast notice (msg.icon = "action_cast", empty sender) stays compact with hidden header
    L.execute("""
      Comm.deliverChatMessage({
        font = "systemfont",
        icon = "action_cast",
        text = "Spell: Wall of Force, 5 CHG, Action",
      })
    """)
    w3 = wins[3]
    check(w3.sender._visible is False and w3.timestamp._visible is False
          and w3.avatar_icon._visible is True and w3.avatar_icon._widgets[1]._spec.icon == "action_cast"
          and w3.body_text._font == "systemfont" and w3.min_pad._h == 46,
          "3c. senderless spell banner stays compact with wizard-hat icon, systemfont, and hidden header")

    # 3d. Speaker without portrait renders buttonup initials badge in the unified card motif
    L.execute("""
      Comm.deliverChatMessage({
        sender = "Marda",
        font = "chatfont",
        text = "No portrait attached here.",
      })
    """)
    w3d = wins[4]
    check(w3d._frame == "chatframe_story"
          and w3d.avatar_icon._visible is True and w3d.avatar_icon._frame == "buttonup"
          and w3d.avatar_icon._w == 28 and w3d.avatar_icon._h == 22
          and w3d.avatar_icon._widgets[1]._spec.text == "MA"
          and w3d.sender._value == "Marda" and w3d.body_text._anchors["top"].offset == 40,
          "3d. speaker without portrait renders buttonup 'MA' initials badge inside chatframe_story")

    # 5. Drag-and-drop shortcut (Spell link) -> clickable link card in BOTH tabs
    L.execute("""
      D_SPELL = newDrag("shortcut")
      D_SPELL.sClass = "reference_spell"
      D_SPELL.sRecord = "reference.spelldata.fireball@5E"
      D_SPELL.desc = "Fireball"
      OK_SPELL = DeeEmmaChatCards.onDrop(D_SPELL)
    """)
    w4 = wins[5]
    check(g.OK_SPELL is True and len(w4.links._wins) == 1
          and w4.links._wins[1].label._value == "Fireball"
          and w4.body_text._visible is False
          and w4.links._anchors["top"].parent == "",
          "4a. dropping spell shortcut onto Dee Emma delivers compact link card with hidden redundant body_text")
    w4.links._wins[1].openLink()
    L.execute("D_LOUT = newDrag(); OK_LOUT = WCHAT.decc_cards._wins[5].links._wins[1].onLinkDrag(D_LOUT)")
    check(len(g.OPENED_WINDOWS) == 1 and g.OPENED_WINDOWS[1].cls == "reference_spell"
          and g.OK_LOUT is True and g.D_LOUT.type == "shortcut" and g.D_LOUT.icon == "button_link_reference_spell",
          "4b. shared spell link activates window and drags out cleanly")

    # 5a. Targeted Attack Roll (HIT with Advantage + 5E ATK effect + stripped [MOD:] echo + apply banner dedup)
    r1, r2 = L.eval("""
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)", asset = { type = "icon", name = "portrait_rook_charlist" } },
        { sName = "Orc" },
        {
          sType = "attack",
          sLabel = "Longsword",
          sRange = "M",
          sDesc = "[ATTACK (M)] Longsword [MOD:CHA] [ADV]",
          nMod = 5,
          nAtkEffectsBonus = 2,
          nTotal = 25,
          nDefenseVal = 15,
          sResult = "hit",
          aMessages = { "[EFFECTS +2]" },
          _syncEcho = false,
          aDice = { { type = "d20", result = 18 }, { type = "d20", result = 6, dropped = true, iconcolor = "80FFFFFF" } },
        }
      )
    """)
    # Simulate 5E stripped [MOD:CHA] echo AND follow-up [Attack (M)] apply banner arriving in native chat
    L.execute('Comm.deliverChatMessage({ sender = "Rook (Aladar)", text = "[ATTACK (M)] Longsword [ADV]", dice = {} })')
    L.execute('Comm.deliverChatMessage({ icon = "action_attack_hit", text = "[Attack (M)] Longsword [25] -> [Orc] [HIT]" })')
    w_atk = wins[6]
    d20_icon = w_atk.total_d20._widgets[1]._spec.icon
    d20_val = w_atk.total_d20._widgets[2]._spec.text
    d20_lbl = w_atk.total_d20._widgets[3]._spec.text
    d20_lbl_font = w_atk.total_d20._widgets[3]._spec.font
    last_oob_5a = g.OOB_SENT[len(g.OOB_SENT)]
    check(r1 == "resolved" and r2 == 5 and len(wins) == 6
          and w_atk._class == "decc_card_attack"
          and w_atk.outcome_icon._widgets[1]._spec.icon == "action_attack_hit"
          and d20_icon == "d20gicon" and d20_val == "25" and d20_lbl == "HIT" and d20_lbl_font == "sheetlabel"
          and w_atk.total_d20._w == 56 and w_atk.summary._anchors["right"].offset == -70
          and w_atk.getSummaryText() == "Rook (Aladar) attacks Orc"
          and not any(w._spec.icon == "decc_highlight" for w in w_atk.summary._widgets.values() if hasattr(w, "_spec"))
          and last_oob_5a.msg.sTargetAC == "" and last_oob_5a.msg.sResult == "hit"
          and w_atk.divider._h == 0 and w_atk.details._h == 0
          and w_atk.diebox_holder._h == 0 and w_atk.diebox._visible is False,
          "5a. targeted attack shows 'HIT' (sheetlabel) below green d20 '25', clean summary, strips player AC & suppresses banner")

    # 5b. Expand attack card -> bullet details + vanilla diebox + dropped die + transforms + collapse
    w_atk.expand_btn._value = 1
    w_atk.setExpanded(True)
    found_atk_dim = any((w._spec.color == "80FFFFFF") for w in w_atk.diebox._widgets.values() if hasattr(w, "_spec"))
    detail_words = " ".join(w._spec.text for w in w_atk.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    L.execute("D_ATK = newDrag(); OK_DATK = WCHAT.decc_cards._wins[6].onCardDrag(D_ATK)")
    w_atk.onMenuSelection(3)  # Half -> 12 on both d20 icon and diebox
    half_d20 = w_atk.total_d20._widgets[2]._spec.text
    w_atk.setExpanded(False)
    check(w_atk.isExpanded() is False and w_atk.divider._frame is None and w_atk.diebox._visible is False
          and found_atk_dim and "Longsword" in detail_words and "[MOD:CHA]" in detail_words
          and "[EFFECTS +2]" in detail_words
          and g.OK_DATK is True and g.D_ATK.type == "attack" and g.D_ATK.number == 25
          and half_d20 == "12",
          "5b. expanding attack card reveals Weapon/Modifiers/Raw + dimmed diebox; drag & Half work cleanly")

    # 5c. MISS, CRITICAL HIT, FUMBLE, and Untargeted attack variants
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Orc" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 12, sResult = "miss",
          _syncEcho = false, aDice = { { type = "d20", result = 7 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Orc" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 25, sResult = "crit",
          _syncEcho = false, aDice = { { type = "d20", result = 20 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Orc" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 6, sResult = "fumble",
          _syncEcho = false, aDice = { { type = "d20", result = 1 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, nil,
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 19, sResult = "",
          _syncEcho = false, aDice = { { type = "d20", result = 14 } } }
      )
    """)
    check(wins[7].outcome_icon._widgets[1]._spec.icon == "action_attack_miss"
          and wins[7].total_d20._widgets[1]._spec.icon == "d20ricon"
          and wins[7].total_d20._widgets[3]._spec.text == "MISS"
          and wins[7].getSummaryText() == "Rook (Aladar) attacks Orc"
          and wins[8].outcome_icon._widgets[1]._spec.icon == "action_attack_crit"
          and wins[8].total_d20._widgets[1]._spec.icon == "d20gicon"
          and wins[8].total_d20._widgets[3]._spec.text == "CRITICAL HIT"
          and wins[8].total_d20._w == 88 and wins[8].summary._anchors["right"].offset == -102
          and wins[8].getSummaryText() == "Rook (Aladar) attacks Orc"
          and wins[9].outcome_icon._widgets[1]._spec.icon == "action_attack_fumble"
          and wins[9].total_d20._widgets[1]._spec.icon == "d20ricon"
          and wins[9].total_d20._widgets[3]._spec.text == "FUMBLE"
          and wins[9].getSummaryText() == "Rook (Aladar) attacks Orc"
          and wins[10].outcome_icon._widgets[1]._spec.icon == "action_attack"
          and wins[10].total_d20._widgets[1]._spec.icon == "d20icon"
          and wins[10].total_d20._widgets[3]._spec.text == "NO TARGET"
          and wins[10].getSummaryText() == "Rook (Aladar) attacks with Longsword",
          "5c. MISS (red), CRIT (green), FUMBLE (red), and untargeted (NO TARGET) render exact icons, labels & summaries")

    # 5d. Saving throw routes to unified expandable action card with purple SAVE badge
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, nil,
        { sType = "save", sDesc = "[SAVE] Strength", nMod = -1, aDice = { { type = "d20", result = 19 } } }
      )
    """)
    w_save = wins[11]
    check(w_save._class == "decc_card_attack"
          and w_save.outcome_icon._widgets[1]._spec.icon == "action_save"
          and w_save.total_d20._widgets[1]._spec.icon == "d20picon"
          and w_save.total_d20._widgets[3]._spec.text == "SAVE"
          and w_save.total_d20._widgets[3]._spec.color == "FF5B2C6F"
          and w_save.getSummaryText() == "Rook (Aladar): Strength Save"
          and w_save.getActiveTotal() == 18,
          "5d. [SAVE] Strength renders expandable card with purple d20 '18' / SAVE label")

    # 5e. 8d6 Fireball damage -> expandable card with red d6 badge, DAMAGE label & multi-row dicebox when expanded
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, nil,
        { sType = "damage", sDesc = "[DAMAGE] Fireball [TYPE: fire]", nMod = 0,
          aDice = {
            { type="d6", result=4 }, { type="d6", result=6 }, { type="d6", result=3 }, { type="d6", result=5 },
            { type="d6", result=2 }, { type="d6", result=5 }, { type="d6", result=1 }, { type="d6", result=4 },
          } }
      )
    """)
    w_fb = wins[12]
    w_fb.setExpanded(True)
    fb_details = " ".join(w._spec.text for w in w_fb.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    check(w_fb._class == "decc_card_attack"
          and w_fb.outcome_icon._widgets[1]._spec.icon == "action_damage"
          and w_fb.total_d20._widgets[1]._spec.icon == "d6ricon"
          and w_fb.total_d20._widgets[3]._spec.text == "DAMAGE"
          and w_fb.getSummaryText() == "Rook (Aladar) rolls Fireball damage"
          and "fire" in fb_details
          and w_fb.getActiveTotal() == 30 and w_fb.diebox._h > 70,
          f"5e. 8d6 Fireball damage card renders red d6 '30' / DAMAGE & grows 2-row diebox (height={w_fb.diebox._h}px)")
    w_fb.onMenuSelection(3)  # Half
    h_tot = w_fb.getActiveTotal()
    L.execute("D_FB = newDrag(); WCHAT.decc_cards._wins[12].onCardDrag(D_FB)")
    w_fb.onMenuSelection(4)  # Double
    d_tot = w_fb.getActiveTotal()
    w_fb.onMenuSelection(5)  # Negate
    n_tot = w_fb.getActiveTotal()
    w_fb.onMenuSelection(6)  # Reset
    r_tot = w_fb.getActiveTotal()
    w_fb.onMenuSelection(2)  # Copy text
    check(h_tot == 15 and g.D_FB.type == "damage" and g.D_FB.number == 15
          and d_tot == 60 and n_tot == -30 and r_tot == 30 and "8d6 = 30" in g.CLIPBOARD,
          "5f. Half (15, dragged as damage), Double (60), Negate (-30), Reset (30) & Copy Text all work")

    # 6. Raw desktop dice fallback in onDrop + non-nil check
    L.execute("""
      D_DICE = newDrag("dice")
      D_DICE.dice = { "d100" }
      D_DICE.number = 0
      OK_DICE = DeeEmmaChatCards.onDrop(D_DICE)
    """)
    check(g.OK_DICE is True and len(g.PERFORMED_ACTIONS) == 1
          and g.PERFORMED_ACTIONS[1].sType == "dice",
          "6. raw dice drop on Dee Emma routes cleanly through ActionsManager.performAction")

    # 7. Dee Emma expandable turn card with embedded portrait + links + chatfont narrative + copy
    n_chat_before = len(g.CHAT_DELIVERED)
    L.execute("""
      DeeEmmaChatCards.deliverTurnCard({
        badge = "DE",
        sender = "Dee Emma",
        timestamp = "09:25 PM",
        summary = "Marda waits quietly in the damp amber cathedral as the crystalline hum fills the vault.",
        steps = { "Location: The Subterranean Amber-Crypt", "Marda waits near the quicklime seams" },
        description = "The subterranean cavern is thick with the scent of ozone and warm resin.",
        links = { { class = "location", recordname = "location.amber_crypt", description = "The Subterranean Amber-Crypt" } },
      })
    """)
    w_turn = wins[13]
    w_turn.onMenuSelection(1)  # expand via radial menu
    w_turn.onMenuSelection(2)  # copy via radial menu
    last_chat = g.CHAT_DELIVERED[len(g.CHAT_DELIVERED)].msg
    check(w_turn._class == "decc_card_turn" and w_turn.isExpanded() is True
          and w_turn.badge._w == 36 and w_turn.badge._h == 36
          and w_turn.badge._widgets[1]._spec.icon == "portrait_dee_emma"
          and last_chat.assets[1].name == "portrait_dee_emma"
          and len(w_turn.links._wins) == 1
          and w_turn.links._wins[1].label._value == "The Subterranean Amber-Crypt"
          and "amber cathedral" in g.CLIPBOARD,
          "7a. turn card renders embedded 36x36 portrait_dee_emma, chatframe_story, attached link, expand toggle & copy")

    # External OOB decc_turn_card without sIcon still attaches portrait_dee_emma automatically
    L.execute("""
      OOB_HANDLERS["decc_turn_card"]({
        type = "decc_turn_card",
        sCardId = "ext_oob_1",
        sBadge = "DE",
        sSender = "Dee Emma",
        sSummary = "External OOB summary.",
      })
    """)
    w_ext_turn = wins[14]
    check(w_ext_turn.badge._widgets[1]._spec.icon == "portrait_dee_emma",
          "7b. external OOB turn card from Dee Emma auto-attaches portrait_dee_emma")

    # 8. Typed-in chat line via CoreRPG OOB chat handler appears ONCE in Dee Emma in the unified card motif
    n_added_before = len(g.CHAT_ADDED)
    L.execute("""
      Comm.deliverOOBMessage({
        type = "chat",
        mode = "chat",
        font = "chatgmfont",
        sender = "GM",
        text = "Typed in chat!",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
      })
    """)
    w_typed = wins[15]
    check(len(wins) == 15 and len(g.CHAT_ADDED) == n_added_before + 1
          and w_typed._class == "decc_card_plain"
          and w_typed._frame == "chatframe_story"
          and w_typed.sender._value == "GM"
          and w_typed.body_text._font == "chatgmfont"
          and w_typed.body_text._value == "Typed in chat!"
          and w_typed.avatar_icon._widgets[1]._spec.icon == "portrait_gm_token",
          "8a. typed-in chat line mirrors once in chatframe_story card motif with font, sender & portrait")

    # Plain chat message from Dee Emma without assets auto-attaches portrait_dee_emma
    L.execute("""
      Comm.deliverOOBMessage({
        type = "chat",
        mode = "chat",
        font = "narratorfont",
        sender = "Dee Emma",
        text = "The lantern light flickers against the amber wall.",
      })
    """)
    w_de_plain = wins[16]
    check(len(wins) == 16
          and w_de_plain._frame == "chatframe_story"
          and w_de_plain.sender._value == "Dee Emma"
          and w_de_plain.avatar_icon._visible is True
          and w_de_plain.avatar_icon._widgets[1]._spec.icon == "portrait_dee_emma",
          "8b. plain chat message from Dee Emma uses chatframe_story motif and portrait_dee_emma")

    # 8c. Backward apply-attack banner dedup ((GM only) [Attack (M)] ... [CRITICAL HIT] arrived first)
    n_wins_8c = len(wins)
    L.execute("""
      Comm.deliverChatMessage({
        secret = true,
        text = "[Attack (M)] Z-Fang Of The Bound Chimera (Shortsword) [31]\\n[Rook (Aladar)]\\n-> [Adult Copper Dragon]\\n[CRITICAL HIT]",
      })
      OOB_HANDLERS["decc_attack_card"]({
        type = "decc_attack_card",
        sSender = "Rook (Aladar)",
        sTarget = "Adult Copper Dragon",
        sLabel = "Z-Fang Of The Bound Chimera (Shortsword)",
        sRange = "M",
        sResult = "crit",
        sShowResult = "1",
        sResultGMOnly = "1",
        sTargetAC = "21",
        sRawDesc = "[ATTACK (M)] Z-Fang Of The Bound Chimera (Shortsword) [MOD:DEX]",
        sExpr = "d20+11",
        sTotal = "31",
        sMod = "11",
        sBadgeIcon = "gmdieicon",
        sDieCount = "1",
        sDie1Type = "d20",
        sDie1Val = "20",
      })
    """)
    w_retro = wins[len(wins)]
    check(len(wins) == n_wins_8c + 1
          and w_retro._class == "decc_card_attack"
          and w_retro.total_d20._widgets[2]._spec.text == "31"
          and w_retro.total_d20._widgets[3]._spec.text == "CRITICAL HIT"
          and w_retro.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and w_retro.getSummaryText() == "Rook (Aladar) attacks Adult Copper Dragon",
          "8c. backward GM-only [Attack] banner closes cleanly when decc_attack_card arrives with gmdieicon outcome")

    # 8d. Friendly PC vs Enemy NPC under SHRR="pconly": Host sees full CRIT+AC+gmdieicon, Player gets neutral no-outcome card, player msgShort suppressed
    L.execute("""
      OPTIONS.SHRR = "pconly"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)", sFaction = "friend" },
        { sName = "Adult Copper Dragon", sFaction = "foe" },
        {
          sType = "attack",
          sLabel = "Z-Fang Of The Bound Chimera (Shortsword)",
          sRange = "M",
          sDesc = "[ATTACK (M)] Z-Fang Of The Bound Chimera (Shortsword) [MOD:DEX]",
          nMod = 11,
          nTotal = 31,
          nDefenseVal = 21,
          sResult = "crit",
          aMessages = { "[DEF EFFECTS +2]", "[CONVERTED TO CRIT]", "[CRITICAL HIT]" },
          _syncEcho = false,
          aDice = { { type = "d20", result = 20 } },
        }
      )
    """)
    w_host_pconly = wins[len(wins)]
    w_host_pconly.setExpanded(True)
    host_details_8d = " ".join(w._spec.text for w in w_host_pconly.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    player_oob_8d = g.OOB_SENT[1].msg if len(g.OOB_SENT) == 1 else None
    check(len(g.OOB_SENT) == 1
          and w_host_pconly.total_d20._widgets[3]._spec.text == "CRITICAL HIT"
          and w_host_pconly.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and "(AC 21)" in host_details_8d
          and player_oob_8d is not None
          and player_oob_8d.sResult == "" and player_oob_8d.sShowResult == "0"
          and player_oob_8d.sTargetAC == "" and player_oob_8d.sBadgeIcon == ""
          and "[DEF EFFECTS +2]" not in player_oob_8d.sTags
          and "[CONVERTED TO CRIT]" not in player_oob_8d.sTags
          and "[MOD:DEX]" in player_oob_8d.sTags,
          "8d. PC vs NPC with SHRR='pconly': Host gets full CRIT+AC+gmdieicon; player OOB strips outcome/AC/def-tags")

    # 8e. Simulate player client rendering player_oob_8d + suppressing msgShort (no [31] total in banner!)
    n_wins_8e = len(wins)
    L.execute("""
      Session.IsHost = false
      CLIENT_PLAYER_OOB = OOB_SENT[1].msg
      OOB_HANDLERS["decc_attack_card"](CLIENT_PLAYER_OOB)
      Comm.deliverChatMessage({
        font = "msgfont",
        text = "[Attack (M)] Z-Fang Of The Bound Chimera (Shortsword)\\n[Rook (Aladar)]\\n-> [Adult Copper Dragon]",
      })
    """)
    w_client_view = wins[len(wins)]
    w_client_view.setExpanded(True)
    client_details_8e = " ".join(w._spec.text for w in w_client_view.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    L.execute("Session.IsHost = true")
    check(len(wins) == n_wins_8e + 1
          and w_client_view._class == "decc_card_attack"
          and w_client_view.outcome_icon._widgets[1]._spec.icon == "action_attack"
          and w_client_view.total_d20._widgets[1]._spec.icon == "d20icon"
          and w_client_view.total_d20._widgets[2]._spec.text == "31"
          and len(w_client_view.total_d20._widgets) == 2
          and w_client_view.getSummaryText() == "Rook (Aladar) attacks Adult Copper Dragon"
          and "(AC" not in client_details_8e,
          "8e. client view renders neutral charcoal '31' without HIT/MISS/AC and suppresses msgShort banner")

    # 8f. Enemy vs Enemy with SHRR='pconly' -> Host gets card, players receive NOTHING
    n_wins_8f = len(wins)
    L.execute("""
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Goblin", sFaction = "foe" },
        { sName = "Orc", sFaction = "foe" },
        { sType = "attack", sLabel = "Scimitar", sDesc = "[ATTACK (M)] Scimitar", nMod = 4, nTotal = 16, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 12 } } }
      )
    """)
    check(len(wins) == n_wins_8f + 1
          and wins[len(wins)].total_d20._widgets[3]._spec.text == "HIT"
          and wins[len(wins)].badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and len(g.OOB_SENT) == 0,
          "8f. Enemy vs Enemy under SHRR='pconly': Host gets HIT card; zero OOB sent to players")

    # 8g. REVL='off' & Dice Tower (attack + save) -> Host gets card; zero OOB sent to players
    n_wins_8g = len(wins)
    L.execute("""
      OPTIONS.REVL = "off"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Orc", sFaction = "foe" },
        { sName = "Rook (Aladar)", sFaction = "friend" },
        { sType = "attack", sLabel = "Greataxe", sDesc = "[ATTACK (M)] Greataxe", nMod = 5, nTotal = 19, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 14 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)", sFaction = "friend" },
        nil,
        { sType = "save", sDesc = "[SAVE] Dexterity", nMod = 3, bTower = true,
          _syncEcho = false, aDice = { { type = "d20", result = 11 } } }
      )
      OPTIONS.REVL = "on"
      OPTIONS.SHRR = "on"
    """)
    check(len(wins) == n_wins_8g + 2
          and wins[len(wins) - 1].sender._value == "(GM only) Orc"
          and wins[len(wins)]._class == "decc_card_attack"
          and wins[len(wins)].sender._value == "(GM only) Rook (Aladar)"
          and wins[len(wins)].badge_icon._widgets[1]._spec.icon == "dicetower_icon"
          and len(g.OOB_SENT) == 0,
          "8g. REVL='off' & Dice Tower keep both attack & save rolls Host-only (zero player OOB)")

    # 8h. Friendly fire highlighting: self-attacks, friend->friend, foe->foe highlight target with bold yellow bg strip; friend->foe stays unhighlighted
    L.execute("""
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sType = "attack", sLabel = "Shortsword", sRange = "M", sDesc = "[ATTACK (M)] Shortsword", nMod = 8, nTotal = 25, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 17 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Marda", sCTNode = "ct.2", sFaction = "friend" },
        { sType = "attack", sLabel = "Shortsword", sRange = "M", sDesc = "[ATTACK (M)] Shortsword", nMod = 8, nTotal = 22, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 14 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Goblin", sCTNode = "ct.3", sFaction = "foe" },
        { sName = "Orc", sCTNode = "ct.4", sFaction = "foe" },
        { sType = "attack", sLabel = "Scimitar", sRange = "M", sDesc = "[ATTACK (M)] Scimitar", nMod = 4, nTotal = 16, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 12 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Adult Copper Dragon", sCTNode = "ct.5", sFaction = "foe" },
        { sType = "attack", sLabel = "Shortsword", sRange = "M", sDesc = "[ATTACK (M)] Shortsword", nMod = 8, nTotal = 21, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 13 } } }
      )
    """)
    w_self = wins[len(wins) - 3]
    w_ally = wins[len(wins) - 2]
    w_foeff = wins[len(wins) - 1]
    w_enemy = wins[len(wins)]

    def inspect_ff(w_card, target_word):
        widgets = [w_card.summary._widgets[i] for i in sorted(w_card.summary._widgets.keys())]
        bg_items = [(idx, w) for idx, w in enumerate(widgets) if w._spec.icon == "decc_highlight" and w._spec.color == "FFFAE15B"]
        tgt_indices = [idx for idx, w in enumerate(widgets) if w._spec.text == target_word and w._spec.font == "sheetlabel" and w._spec.color == "FF1E140A"]
        tiles_ok = all(w._spec.w == 17 and w._spec.h == 17 for _, w in bg_items)
        return (len(bg_items) >= 2 and len(tgt_indices) >= 1 and tiles_ok
                and max(idx for idx, _ in bg_items) < min(tgt_indices))

    no_enemy_bg = not any(w._spec.icon == "decc_highlight" for w in w_enemy.summary._widgets.values() if hasattr(w, "_spec"))
    check(inspect_ff(w_self, "Rook")
          and inspect_ff(w_ally, "Marda")
          and inspect_ff(w_foeff, "Orc")
          and no_enemy_bg
          and "Friendly fire" in w_self.summary._tip,
          "8h. self, friend->friend, and foe->foe attacks render yellow decc_highlight strip behind bold dark target; friend->foe does not")

    # 8i. Saves with spell source, [Save] banner absorption (EVASION/SUCCESS), and SHRR='pconly' DC/outcome hiding
    n_wins_8i = len(wins)
    L.execute("""
      ACTORS_BY_NODE["ct.mage"] = { sName = "Goblin Mage", sFaction = "foe" }
      OPTIONS.SHRR = "on"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)", sFaction = "friend" }, nil,
        { sType = "save", sDesc = "[SAVE] Dexterity", sSaveDesc = "[SAVEVS] Fireball [HALF ON SAVE]",
          sSource = "ct.mage", nMod = 4, nTotal = 19, _syncEcho = false, aDice = { { type = "d20", result = 15 } } }
      )
      -- 5E applySave delivers [Save] banner after resolveAction
      Comm.deliverChatMessage({
        font = "msgfont",
        icon = "action_cast",
        text = "[Save] [19] [vs DC 15]\\n[Rook (Aladar)]\\n-> [Goblin Mage]\\n[EVASION]\\n[SUCCESS]",
      })
      OPTIONS.SHRR = "pconly"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)", sFaction = "friend" }, nil,
        { sType = "save", sDesc = "[SAVE] Wisdom", sSaveDesc = "[SAVEVS] Hold Person",
          sSource = "ct.mage", nMod = 1, nTarget = 16, nTotal = 12, _syncEcho = false, aDice = { { type = "d20", result = 11 } } }
      )
      OPTIONS.SHRR = "on"
    """)
    w_sv_ok = wins[n_wins_8i + 1]
    w_sv_ok.setExpanded(True)
    sv_ok_details = " ".join(w._spec.text for w in w_sv_ok.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    w_sv_fail = wins[n_wins_8i + 2]
    save_player_oob = g.OOB_SENT[1].msg if len(g.OOB_SENT) == 1 else None
    L.execute("""
      Session.IsHost = false
      OOB_HANDLERS["decc_action_card"](OOB_SENT[1].msg)
      Session.IsHost = true
    """)
    w_sv_cli = wins[len(wins)]
    w_sv_cli.setExpanded(True)
    sv_cli_details = " ".join(w._spec.text for w in w_sv_cli.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    check(len(wins) == n_wins_8i + 3
          and w_sv_ok.getSummaryText() == "Rook (Aladar): Dexterity Save vs Fireball"
          and w_sv_ok.outcome_icon._widgets[1]._spec.icon == "decc_action_save_success"
          and w_sv_ok.total_d20._widgets[1]._spec.icon == "d20sgicon"
          and w_sv_ok.total_d20._widgets[3]._spec.text == "SUCCESS"
          and w_sv_ok.total_d20._widgets[3]._spec.color == "FF146B5C"
          and "15" in sv_ok_details and "[EVASION]" in sv_ok_details
          and w_sv_fail.outcome_icon._widgets[1]._spec.icon == "decc_action_save_failure"
          and w_sv_fail.total_d20._widgets[1]._spec.icon == "d20sricon"
          and w_sv_fail.total_d20._widgets[3]._spec.text == "FAIL"
          and w_sv_fail.total_d20._widgets[3]._spec.color == "FF84145C"
          and w_sv_fail.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and save_player_oob is not None and save_player_oob.sResult == "" and save_player_oob.sTargetDC == ""
          and w_sv_cli.total_d20._widgets[1]._spec.icon == "d20picon"
          and w_sv_cli.total_d20._widgets[3]._spec.text == "SAVE"
          and w_sv_cli.total_d20._widgets[3]._spec.color == "FF5B2C6F"
          and "DC:" not in sv_cli_details,
          "8i. saves use purple-shifted success/fail/no-DC palette, absorb [Save] [EVASION]/[SUCCESS], and hide DC/FAIL under SHRR='pconly'")

    # 8j. Death Saves (CRIT SAVE / 2 FAILS) & Concentration Save (banner absorbed, PC public rule)
    n_wins_8j = len(wins)
    L.execute("""
      OPTIONS.REVL = "off"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Marda", sFaction = "friend", bPC = true }, nil,
        { sType = "death", sDesc = "[DEATH]", nMod = 0, sResult = "critsuccess", _syncEcho = false, aDice = { { type = "d20", result = 20 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Marda", sFaction = "friend", bPC = true }, nil,
        { sType = "save", sSaveType = "death", sDesc = "[DEATH]", nMod = 0, sResult = "critfailure", _syncEcho = false, aDice = { { type = "d20", result = 1 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Marda", sFaction = "friend", bPC = true }, nil,
        { sType = "concentration", sDesc = "[CONCENTRATION]", nMod = 3, nTarget = 10, _syncEcho = false, aDice = { { type = "d20", result = 10 } } }
      )
      Comm.deliverChatMessage({
        font = "msgfont",
        text = "[Concentration] [13] [vs DC 10]\\n[Marda]\\n[SUCCESS]",
      })
      OPTIONS.REVL = "on"
    """)
    w_d_crit = wins[n_wins_8j + 1]
    w_d_fail2 = wins[n_wins_8j + 2]
    w_conc = wins[n_wins_8j + 3]
    check(len(wins) == n_wins_8j + 3
          and w_d_crit.outcome_icon._widgets[1]._spec.icon == "decc_action_save_success_crit"
          and w_d_crit.total_d20._widgets[1]._spec.icon == "d20sgicon"
          and w_d_crit.total_d20._widgets[3]._spec.text == "CRIT SAVE"
          and w_d_crit.total_d20._widgets[3]._spec.color == "FF146B5C"
          and w_d_fail2.outcome_icon._widgets[1]._spec.icon == "decc_action_save_failure_crit"
          and w_d_fail2.total_d20._widgets[1]._spec.icon == "d20sricon"
          and w_d_fail2.total_d20._widgets[3]._spec.text == "2 FAILS"
          and w_d_fail2.total_d20._widgets[3]._spec.color == "FF84145C"
          and w_conc.getSummaryText() == "Marda: Concentration Save"
          and w_conc.outcome_icon._widgets[1]._spec.icon == "decc_action_save_success"
          and w_conc.total_d20._widgets[1]._spec.icon == "d20sgicon"
          and w_conc.total_d20._widgets[3]._spec.text == "SUCCESS"
          and w_conc.total_d20._widgets[3]._spec.color == "FF146B5C"
          and len(g.OOB_SENT) == 1,
          "8j. Death Saves (purple-shifted CRIT SAVE / 2 FAILS) and Concentration Save (absorbs banner & stays public for PC)")

    # 8k. Ability Check, Skill Check, Initiative & Recharge (Checks stay standard Green/Red/Blue, distinct from Saves)
    n_wins_8k = len(wins)
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook", sFaction = "friend" }, nil,
        { sType = "check", sDesc = "[CHECK] Persuasion", nMod = 2, nTarget = 15, _syncEcho = false, aDice = { { type = "d20", result = 15 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sFaction = "friend" }, nil,
        { sType = "check", sDesc = "[CHECK] Charisma", nMod = 0, nTarget = 15, _syncEcho = false, aDice = { { type = "d20", result = 8 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sFaction = "friend" }, nil,
        { sType = "skill", sDesc = "[SKILL] Stealth [MOD:DEX]", nMod = 7, _syncEcho = false, aDice = { { type = "d20", result = 11 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sFaction = "friend" }, nil,
        { sType = "init", sDesc = "[INIT]", nMod = 4, _syncEcho = false, aDice = { { type = "d20", result = 14 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Adult Copper Dragon", sFaction = "foe" }, nil,
        { sType = "recharge", sDesc = "[RECHARGE 5+] Acid Breath", nMod = 0, _syncEcho = false, aDice = { { type = "d6", result = 6 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Adult Copper Dragon", sFaction = "foe" }, nil,
        { sType = "recharge", sDesc = "[RECHARGE 5+] Acid Breath", nMod = 0, _syncEcho = false, aDice = { { type = "d6", result = 3 } } }
      )
    """)
    w_chk = wins[n_wins_8k + 1]
    w_chk_fail = wins[n_wins_8k + 2]
    w_skl = wins[n_wins_8k + 3]
    w_ini = wins[n_wins_8k + 4]
    w_rch_ok = wins[n_wins_8k + 5]
    w_rch_no = wins[n_wins_8k + 6]
    w_rch_no.setExpanded(True)
    rch_details = " ".join(w._spec.text for w in w_rch_no.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    check(len(wins) == n_wins_8k + 6
          and w_chk.total_d20._widgets[1]._spec.icon == "d20gicon"
          and w_chk.total_d20._widgets[3]._spec.text == "SUCCESS"
          and w_chk.total_d20._widgets[3]._spec.color == "FF006600"
          and w_chk.getSummaryText() == "Rook: Persuasion Check"
          and w_chk_fail.total_d20._widgets[1]._spec.icon == "d20ricon"
          and w_chk_fail.total_d20._widgets[3]._spec.text == "FAIL"
          and w_chk_fail.total_d20._widgets[3]._spec.color == "FF990000"
          and w_skl.outcome_icon._widgets[1]._spec.icon == "action_skill"
          and w_skl.total_d20._widgets[1]._spec.icon == "d20bicon"
          and w_skl.total_d20._widgets[3]._spec.text == "SKILL"
          and w_skl.total_d20._widgets[3]._spec.color == "FF1F4E79"
          and w_ini.total_d20._widgets[1]._spec.icon == "d20picon" and w_ini.total_d20._widgets[3]._spec.text == "INIT"
          and w_rch_ok.total_d20._widgets[1]._spec.icon == "d6gicon" and w_rch_ok.total_d20._widgets[3]._spec.text == "RECHARGED"
          and w_rch_no.total_d20._widgets[1]._spec.icon == "d6ricon" and w_rch_no.total_d20._widgets[3]._spec.text == "NO RECHARGE"
          and "5+" in rch_details,
          "8k. Ability Checks & Skills retain standard Green/Red/Blue palette distinct from Saves; Initiative & Recharge intact")

    # 8l. Self-damage highlights target + absorbs [TEMP ABSORBED: 12] banner -> ABSORBED blue badge + drags original 12 as 'damage'
    n_wins_8l = len(wins)
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sType = "damage", sLabel = "Z-Fang (Shortsword)", sRange = "M",
          sDesc = "[DAMAGE (M)] Z-Fang (Shortsword) [TYPE: piercing (1d6+5=9)] [TYPE: force (1d6+1=3)]",
          nMod = 6, _syncEcho = false, aDice = { { type = "d6", result = 4 }, { type = "d6", result = 2 } } }
      )
      Comm.deliverChatMessage({
        font = "msgfont",
        text = "[Damage (M)] Z-Fang (Shortsword) [0]\\n[Rook]\\n-> [Rook]\\n[TEMP ABSORBED: 12]",
      })
    """)
    w_sdmg = wins[n_wins_8l + 1]
    w_sdmg.setExpanded(True)
    sdmg_details = " ".join(w._spec.text for w in w_sdmg.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    L.execute("D_SDMG = newDrag(); WCHAT.decc_cards._wins[WCHAT.decc_cards._wins and #WCHAT.decc_cards._wins].onCardDrag(D_SDMG)")
    check(len(wins) == n_wins_8l + 1
          and inspect_ff(w_sdmg, "Rook")
          and w_sdmg.total_d20._widgets[1]._spec.icon == "d6bicon"
          and w_sdmg.total_d20._widgets[3]._spec.text == "ABSORBED"
          and "[TEMP ABSORBED: 12]" in sdmg_details
          and "piercing" in sdmg_details
          and g.D_SDMG.type == "damage" and g.D_SDMG.number == 12,
          "8l. self-damage highlights target, absorbs [TEMP ABSORBED: 12] into ABSORBED badge & drags rolled total 12")

    # 8m. Multi-target Fireball damage enriches each target separately ([RESISTED] -> 15 DMG, [IMMUNE] -> IMMUNE); client msgShort silently suppressed
    n_wins_8m = len(wins)
    L.execute("""
      OPTIONS.SHRR = "pconly"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        { sName = "Marda", sCTNode = "ct.2", sFaction = "friend" },
        { sName = "Goblin 1", sCTNode = "ct.g1", sFaction = "foe" },
        { sType = "damage", sLabel = "Fireball", sRange = "R", sDesc = "[DAMAGE (R)] Fireball [TYPE: fire (8d6=30)]",
          nMod = 0, nTotal = 30, _syncEcho = false, aDice = { { type = "d6", result = 5 }, { type = "d6", result = 5 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Marda", sCTNode = "ct.2", sFaction = "friend" },
        { sName = "Goblin 2", sCTNode = "ct.g2", sFaction = "foe" },
        { sType = "damage", sLabel = "Fireball", sRange = "R", sDesc = "[DAMAGE (R)] Fireball [TYPE: fire (8d6=30)]",
          nMod = 0, nTotal = 30, _syncEcho = false, aDice = { { type = "d6", result = 5 }, { type = "d6", result = 5 } } }
      )
      Comm.deliverChatMessage({ font = "msgfont", text = "[Damage (R)] Fireball [15]\\n[Marda]\\n-> [Goblin 1]\\n[RESISTED]" })
      Comm.deliverChatMessage({ font = "msgfont", text = "[Damage (R)] Fireball [0]\\n[Marda]\\n-> [Goblin 2]\\n[IMMUNE]" })
      OPTIONS.SHRR = "on"
    """)
    w_g1 = wins[n_wins_8m + 1]
    w_g2 = wins[n_wins_8m + 2]
    L.execute("""
      Session.IsHost = false
      OOB_HANDLERS["decc_action_card"](OOB_SENT[1].msg)
      Comm.deliverChatMessage({ font = "msgfont", text = "[Damage (R)] Fireball\\n[Marda]\\n-> [Goblin 1]" })
      Session.IsHost = true
    """)
    w_g1_cli = wins[len(wins)]
    check(len(wins) == n_wins_8m + 3
          and w_g1.total_d20._widgets[3]._spec.text == "15 DMG"
          and w_g2.total_d20._widgets[1]._spec.icon == "d6icon"
          and w_g2.total_d20._widgets[3]._spec.text == "IMMUNE"
          and w_g1_cli.total_d20._widgets[3]._spec.text == "DAMAGE",
          "8m. multi-target damage enriches each card (15 DMG / IMMUNE) and suppresses player msgShort without leaking")

    # 8n. Healing (no ally FF), 0-heal FULL HP, Temp HP, Recovery, Generic d100 roll & OOB_ROLL_CARD backward compat
    n_wins_8n = len(wins)
    L.execute("""
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Marda", sCTNode = "ct.2", sFaction = "friend" },
        { sType = "heal", sLabel = "Cure Wounds", sDesc = "[HEAL] Cure Wounds", nMod = 3, _syncEcho = false, aDice = { { type = "d8", result = 6 } } }
      )
      Comm.deliverChatMessage({ font = "msgfont", text = "[Heal] Cure Wounds [0]\\n[Rook]\\n-> [Marda]" })
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.1", sFaction = "friend" },
        { sName = "Marda", sCTNode = "ct.2", sFaction = "friend" },
        { sType = "heal", sLabel = "Aid", healtype = "temp", sDesc = "[HEAL] Aid [TEMP]", nMod = 0, _syncEcho = false, aDice = { { type = "d8", result = 5 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sFaction = "friend" }, nil,
        { sType = "recovery", sDesc = "[RECOVERY]", nMod = 2, _syncEcho = false, aDice = { { type = "d10", result = 7 } } }
      )
      ActionsManager.resolveAction(
        { sName = "GM" }, nil,
        { sType = "dice", sDesc = "Random Table", nMod = 0, _syncEcho = false, aDice = { { type = "d100", result = 63 } } }
      )
      OOB_HANDLERS["decc_roll_card"]({
        type = "decc_roll_card", sSender = "GM", sDesc = "Legacy OOB", sRawDesc = "Legacy OOB",
        sExpr = "d20", sTotal = "14", sMod = "0", sDieCount = "1", sDie1Type = "d20", sDie1Val = "14",
      })
    """)
    w_heal = wins[n_wins_8n + 1]
    w_temp = wins[n_wins_8n + 2]
    w_rec = wins[n_wins_8n + 3]
    w_d100 = wins[n_wins_8n + 4]
    w_legacy = wins[n_wins_8n + 5]
    heal_no_ff = not any(w._spec.icon == "decc_highlight" for w in w_heal.summary._widgets.values() if hasattr(w, "_spec"))
    check(len(wins) == n_wins_8n + 5
          and heal_no_ff
          and w_heal.total_d20._widgets[1]._spec.icon == "d8bicon"
          and w_heal.total_d20._widgets[3]._spec.text == "FULL HP"
          and w_temp.total_d20._widgets[1]._spec.icon == "d8bicon"
          and w_temp.total_d20._widgets[3]._spec.text == "TEMP HP"
          and w_rec.total_d20._widgets[1]._spec.icon == "d10gicon"
          and w_rec.total_d20._widgets[3]._spec.text == "RECOVERY"
          and w_d100.total_d20._widgets[1]._spec.icon == "d20icon"
          and w_d100.total_d20._widgets[3]._spec.text == "ROLL"
          and w_legacy._class == "decc_card_roll",
          "8n. Heal (no ally FF + FULL HP), Temp HP, Recovery, d100 generic ROLL, and decc_roll_card compat all pass")

    # 8o. Friendly-fire saving throws (ally-forced via rRoll.sSource or self-forced) highlight the allied saver in yellow
    n_wins_8o = len(wins)
    L.execute("""
      ACTORS_BY_NODE["ct.rook"] = { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend" }
      ACTORS_BY_NODE["ct.mage2"] = { sName = "Goblin Mage", sCTNode = "ct.mage2", sFaction = "foe" }
      ActionsManager.resolveAction(
        { sName = "Flick'er", sCTNode = "ct.flicker", sFaction = "friend" }, nil,
        { sType = "save", sDesc = "[SAVE] Constitution", sSaveDesc = "[SAVEVS] Ray Of Enfeeblement",
          sSource = "ct.rook", nMod = 2, nTarget = 16, _syncEcho = false, aDice = { { type = "d20", result = 12 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend" },
        { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend" },
        { sType = "save", sDesc = "[SAVE] Dexterity", sSaveDesc = "[SAVEVS] Fireball",
          nMod = 4, nTarget = 15, _syncEcho = false, aDice = { { type = "d20", result = 16 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend" }, nil,
        { sType = "save", sDesc = "[SAVE] Wisdom", sSaveDesc = "[SAVEVS] Hold Person",
          sSource = "ct.mage2", nMod = 1, nTarget = 15, _syncEcho = false, aDice = { { type = "d20", result = 14 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend" }, nil,
        { sType = "save", sDesc = "[SAVE] Strength", nMod = -1, _syncEcho = false, aDice = { { type = "d20", result = 11 } } }
      )
    """)
    w_sv_ally = wins[n_wins_8o + 1]
    w_sv_self = wins[n_wins_8o + 2]
    w_sv_foe = wins[n_wins_8o + 3]
    w_sv_manual = wins[n_wins_8o + 4]
    w_sv_ally.setExpanded(True)
    sv_ally_details = " ".join(w._spec.text for w in w_sv_ally.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    w_sv_ally.setExpanded(False)
    foe_sv_no_ff = not any(w._spec.icon == "decc_highlight" for w in w_sv_foe.summary._widgets.values() if hasattr(w, "_spec"))
    man_sv_no_ff = not any(w._spec.icon == "decc_highlight" for w in w_sv_manual.summary._widgets.values() if hasattr(w, "_spec"))
    check(len(wins) == n_wins_8o + 4
          and inspect_ff(w_sv_ally, "Flick'er")
          and "Forced By:" in sv_ally_details and "Rook" in sv_ally_details
          and "Friendly fire save" in w_sv_ally.summary._tip
          and inspect_ff(w_sv_self, "Rook")
          and foe_sv_no_ff and man_sv_no_ff,
          "8o. ally- and self-forced saves highlight saver + show Forced By; enemy-forced & manual saves do not")

    # 8p. Applied Effect cards (multi-clause, single-clause, self-applied, source-less) with CT portrait lookup & secret parity
    n_wins_8p = len(wins)
    L.execute("""
      CT_NODES = { "ct.rook", "ct.dragon", "ct.flicker" }
      ACTORS_BY_NODE["ct.rook"] = { sName = "Rook", sCTNode = "ct.rook", sFaction = "friend", asset = { type = "icon", name = "portrait_rook_charlist" } }
      ACTORS_BY_NODE["ct.dragon"] = { sName = "Adult Copper Dragon", sCTNode = "ct.dragon", sFaction = "foe", token = "tokens/dragon.png" }
      ACTORS_BY_NODE["ct.flicker"] = { sName = "Flick'er Tumble~Spark **", sCTNode = "ct.flicker", sFaction = "friend", asset = { type = "icon", name = "portrait_flicker_charlist" } }

      Comm.addChatMessage({
        font = "msgfont",
        icon = "action_effect",
        secret = true,
        text = "Effect ['Hold Monster; (C); Paralyzed; SAVEE: 23 WIS (R)']\\r-> [to Adult Copper Dragon]\\r[by Rook]",
      })
      Comm.addChatMessage({
        font = "msgfont",
        icon = "action_effect",
        secret = true,
        text = "Effect ['Incapacitated']\\r-> [to Flick'er Tumble~Spark **]\\r[by Adult Copper Dragon]",
      })
      Comm.deliverChatMessage({
        font = "msgfont",
        icon = "action_effect",
        text = "Effect ['Shield']\\r-> [to Rook]\\r[by Rook]",
      })
      Comm.deliverChatMessage({
        font = "msgfont",
        icon = "action_effect",
        text = "Effect ['Prone']\\r-> [to Unlisted Ogre]",
      })
    """)
    w_eff_hold = wins[n_wins_8p + 1]
    w_eff_incap = wins[n_wins_8p + 2]
    w_eff_self = wins[n_wins_8p + 3]
    w_eff_nolookup = wins[n_wins_8p + 4]
    w_eff_hold.setExpanded(True)
    hold_details = " ".join(w._spec.text for w in w_eff_hold.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    w_eff_hold.onMenuSelection(3)  # Half should safely no-op on effect cards
    L.execute("D_EFF = newDrag(); OK_DEFF = WCHAT.decc_cards._wins[" + str(n_wins_8p + 1) + "].onCardDrag(D_EFF)")
    check(len(wins) == n_wins_8p + 4
          and w_eff_hold._class == "decc_card_attack"
          and w_eff_hold.sender._value == "(GM only) Rook"
          and w_eff_hold.avatar_icon._widgets[1]._spec.icon == "portrait_rook_charlist"
          and w_eff_hold.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and w_eff_hold.outcome_icon._widgets[1]._spec.icon == "action_effect"
          and w_eff_hold.getSummaryText() == "Rook applies Hold Monster to Adult Copper Dragon"
          and len(w_eff_hold.total_d20._widgets) == 1
          and w_eff_hold.total_d20._widgets[1]._spec.text == "APPLIED"
          and w_eff_hold.total_d20._h == 22
          and w_eff_hold.diebox._visible is False and w_eff_hold.diebox_holder._h == 0
          and "(C);" in hold_details and "SAVEE:" in hold_details
          and "Target:" in hold_details and "Applied" in hold_details
          and g.OK_DEFF is True and g.D_EFF.type == "string" and "Hold Monster" in g.D_EFF.string
          and w_eff_incap.avatar_token._visible is True and w_eff_incap.avatar_token._prototype == "tokens/dragon.png"
          and w_eff_incap.getSummaryText() == "Adult Copper Dragon applies Incapacitated to Flick'er Tumble~Spark **"
          and w_eff_self.getSummaryText() == "Rook gains Shield"
          and w_eff_nolookup.avatar_icon._frame == "buttonup"
          and w_eff_nolookup.getSummaryText() == "Unlisted Ogre gains Prone",
          "8p. applied Effect cards resolve CT portraits/tokens, badge-only APPLIED, full expanded clauses, no diebox, & secret gmdieicon")

    # 8q. Effect lifecycle variants (EXPIRED, REMOVED, IMMUNE, PARTIAL IMMUNE, EXISTS, UPDATED, EFFSHORT, transition, untargeted)
    n_wins_8q = len(wins)
    L.execute("""
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Hold Monster*'] -> [EXPIRED] [on Adult Copper Dragon]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Bless'] -> [REMOVED] [on Rook]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Charmed'] -> [TARGET IMMUNE] [on Elf]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Charmed; Prone'] -> [TARGET PARTIALLY IMMUNE] [Charmed] [on Elf]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Haste'] -> [ALREADY EXISTS] [on Rook]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Hex'] -> [UPDATED] [on Orc]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect [Restrained] -> [Prone] [on Goblin]" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", sender = "Rook", text = "[EFFECT] Dodge; GRANTDISATK" })
      Comm.deliverChatMessage({ font = "msgfont", icon = "action_effect", text = "Effect ['Hold Monster*] -> [REPLACED SHORTER] [on Adult Copper Dragon]" })
    """)
    w_q1 = wins[n_wins_8q + 1]
    w_q2 = wins[n_wins_8q + 2]
    w_q3 = wins[n_wins_8q + 3]
    w_q4 = wins[n_wins_8q + 4]
    w_q5 = wins[n_wins_8q + 5]
    w_q6 = wins[n_wins_8q + 6]
    w_q7 = wins[n_wins_8q + 7]
    w_q8 = wins[n_wins_8q + 8]
    w_q9 = wins[n_wins_8q + 9]
    w_q4.setExpanded(True)
    q4_details = " ".join(w._spec.text for w in w_q4.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    check(len(wins) == n_wins_8q + 9
          and w_q1.getSummaryText() == "Hold Monster expired on Adult Copper Dragon" and w_q1.total_d20._widgets[1]._spec.text == "EXPIRED"
          and w_q2.getSummaryText() == "Bless removed from Rook" and w_q2.total_d20._widgets[1]._spec.text == "REMOVED"
          and w_q3.getSummaryText() == "Elf is immune to Charmed" and w_q3.total_d20._widgets[1]._spec.text == "IMMUNE"
          and w_q4.total_d20._widgets[1]._spec.text == "PARTIAL" and "Charmed" in q4_details
          and w_q5.total_d20._widgets[1]._spec.text == "EXISTS"
          and w_q6.total_d20._widgets[1]._spec.text == "UPDATED"
          and w_q7.total_d20._widgets[1]._spec.text == "EFFECT" and "Prone" in w_q7.getSummaryText()
          and w_q8.total_d20._widgets[1]._spec.text == "EFFECT" and "Rook: Dodge" == w_q8.getSummaryText()
          and w_q9.getSummaryText() == "Hold Monster updated on Adult Copper Dragon" and w_q9.total_d20._widgets[1]._spec.text == "UPDATED",
          "8q. Effect lifecycle variants (incl. truncated ['Hold Monster*] leading quote strip) render cleanly")

    # 8r. Compact shared-link cards suppress redundant text while preserving genuine prose accompanying links
    n_wins_8r = len(wins)
    L.execute("""
      Comm.deliverChatMessage({
        sender = "GM",
        text = "Item: Adamantine Arrow",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
        shortcuts = { { class = "item", recordname = "item.id-0001", description = "Adamantine Arrow" } },
      })
      Comm.deliverChatMessage({
        sender = "GM",
        text = "Spell: Aid",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
        shortcuts = { { class = "power", recordname = "spell.id-0002", description = "Spell: Aid" } },
      })
      Comm.deliverChatMessage({
        sender = "GM",
        text = "Story: Adventuring Gear Descriptions",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
        shortcuts = { { class = "encounter", recordname = "encounter.id-0003", description = "Story: Adventuring Gear Descriptions" } },
      })
      Comm.deliverChatMessage({
        sender = "GM",
        text = "Check out this item: Adamantine Arrow",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
        shortcuts = { { class = "item", recordname = "item.id-0001", description = "Adamantine Arrow" } },
      })
    """)
    w_r1 = wins[n_wins_8r + 1]
    w_r2 = wins[n_wins_8r + 2]
    w_r3 = wins[n_wins_8r + 3]
    w_r4 = wins[n_wins_8r + 4]
    w_r1.onMenuSelection(2)
    check(len(wins) == n_wins_8r + 4
          and w_r1.body_text._visible is False and w_r1.links._anchors["top"].parent == ""
          and len(w_r1.links._wins) == 1 and w_r1.links._wins[1].label._value == "Adamantine Arrow"
          and "Adamantine Arrow" in g.CLIPBOARD
          and w_r2.body_text._visible is False and w_r2.links._anchors["top"].parent == ""
          and w_r3.body_text._visible is False and w_r3.links._anchors["top"].parent == ""
          and w_r4.body_text._visible is True and w_r4.links._anchors["top"].parent == "body_text"
          and w_r4.body_text._value == "Check out this item: Adamantine Arrow",
          "8r. Item/Spell/Story shared links hide redundant body_text and shrink cleanly; genuine prose stays visible")

    # 8s. Multiline sender overflow (e.g. 3 wrapped lines = 48px) shifts summary / body / links down dynamically
    w_eff_hold.sender._h = 48
    w_eff_hold.onHeaderLayout()
    w_r1.sender._h = 48
    w_r1.onHeaderLayout()
    w_r4.sender._h = 48
    w_r4.onHeaderLayout()
    check(w_eff_hold.summary._anchors["top"].offset == 62
          and w_r1.links._anchors["top"].offset == 64
          and w_r4.body_text._anchors["top"].offset == 64,
          "8s. 3-line sender wrapping dynamically shifts summary, compact links, and body_text below sender")

    # 8t. Simple public table roll: collapses to final result + rolled number; clickable item link; expands for full roll details; client suppresses duplicate line
    n_wins_8t = len(wins)
    L.execute("""
      TABLE_DB["tables.id-potion"] = {
        _path = "tables.id-potion",
        name = "05-10: Potion",
        getResults = function(nTotal)
          if nTotal == 4 then
            return { { sText = "Potion of Speed", sClass = "item", sRecord = "reference.equipmentdata.potionofspeed@5E" } }
          end
          return {}
        end,
      }
      OPTIONS.REVL = "on"
      OPTIONS.SHRR = "on"
      OOB_SENT = {}
      ActionsManager.resolveAction(
        nil, nil,
        {
          sType = "table",
          sNodeTable = "tables.id-potion",
          sDesc = "[TABLE] 05-10: Potion",
          nMod = 0,
          aDice = { { type = "d11", result = 4 } },
          _syncEcho = false,
          _onTableSimulate = function(src, r)
            Comm.deliverChatMessage({ sender = "GM", text = r.sDesc .. " = ", dice = r.aDice })
            Comm.deliverChatMessage({
              font = "systemfont",
              text = "Potion of Speed",
              shortcuts = { { class = "item", recordname = "reference.equipmentdata.potionofspeed@5E" } },
            })
          end,
        }
      )
    """)
    w_tbl_pub = wins[n_wins_8t + 1]
    w_tbl_pub.setExpanded(True)
    tbl_pub_details = " ".join(w._spec.text for w in w_tbl_pub.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    tbl_oob_client = g.OOB_SENT[1].msg if len(g.OOB_SENT) == 1 else None
    n_wins_8t_cli = len(wins)
    L.execute("""
      Session.IsHost = false
      OOB_HANDLERS["decc_action_card"](OOB_SENT[1].msg)
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "Potion of Speed",
        shortcuts = { { class = "item", recordname = "reference.equipmentdata.potionofspeed@5E" } },
      })
      Session.IsHost = true
    """)
    w_tbl_cli = wins[len(wins)]
    check(len(wins) == n_wins_8t + 2
          and w_tbl_pub._class == "decc_card_attack"
          and w_tbl_pub.outcome_icon._widgets[1]._spec.icon == "action_table"
          and w_tbl_pub.getSummaryText() == "Potion of Speed"
          and w_tbl_pub.getActiveTotal() == 4
          and w_tbl_pub.total_d20._widgets[1]._spec.icon == "d20bicon"
          and w_tbl_pub.total_d20._widgets[3]._spec.text == "TABLE"
          and len(w_tbl_pub.links._wins) == 1
          and w_tbl_pub.links._wins[1].label._value == "Potion of Speed"
          and "05-10: Potion" in tbl_pub_details and "d11 = 4" in tbl_pub_details
          and tbl_oob_client is not None and tbl_oob_client.sClientSuppressTable == "1"
          and w_tbl_cli.getSummaryText() == "Potion of Speed",
          "8t. simple public table collapses to Potion of Speed + 4/TABLE with link, expands details, & suppresses client duplicate text")

    # 8u. Secret (GM only) table roll where Comm.addChatMessage arrives ASYNC after resolveAction finishes -> absorbed live, zero plain leak, zero player OOB
    n_wins_8u = len(wins)
    L.execute("""
      TABLE_DB["tables.id-tk-leaf"] = {
        _path = "tables.id-tk-leaf",
        name = "00: Tavern Keeper Dialogue List",
        getResults = function(nTotal)
          return { { sText = "\\"Looking for something specific? Just ask.\\"" } }
        end,
      }
      OOB_SENT = {}
      ActionsManager.resolveAction(
        nil, nil,
        {
          sType = "table",
          sNodeTable = "tables.id-tk-leaf",
          sDesc = "[TABLE] 00: Tavern Keeper Dialogue List",
          nMod = 0,
          bSecret = true,
          aDice = { { type = "d6", result = 5 } },
          _syncEcho = false,
          _onTableSimulate = function(src, r)
            Comm.addChatMessage({ sender = "GM", secret = true, text = r.sDesc .. " = ", dice = r.aDice })
          end,
        }
      )
      -- Simulate FGU async Comm.addChatMessage arriving after onResolveAction unwinds:
      Comm.addChatMessage({
        font = "systemfont",
        secret = true,
        text = "\\"Looking for something specific? Just ask.\\"",
      })
    """)
    w_tbl_sec = wins[n_wins_8u + 1]
    check(len(wins) == n_wins_8u + 1
          and len(g.OOB_SENT) == 0
          and w_tbl_sec.sender._value == "(GM only) GM"
          and w_tbl_sec.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and w_tbl_sec.total_d20._widgets[1]._spec.icon == "d6bicon"
          and w_tbl_sec.getActiveTotal() == 5
          and "Looking for something specific" in w_tbl_sec.getSummaryText(),
          "8u. secret table roll absorbs async Comm.addChatMessage result live with zero plain text leak & zero player OOB")

    # 8v. Complex 3-level cascading sub-table roll (both sync recursion & async secret FIFO) -> ONE card showing ONLY final result & final rolled die
    n_wins_8v = len(wins)
    L.execute("""
      TABLE_DB["tables.id-05"] = {
        _path = "tables.id-05",
        name = "05: Tavern Keeper Dialogue List",
        getResults = function(nTotal)
          return { { sText = "06: Barmaid Dialogue List", sClass = "table", sRecord = "tables.id-06" } }
        end,
      }
      TABLE_DB["tables.id-06"] = {
        _path = "tables.id-06",
        name = "06: Barmaid Dialogue List",
        getResults = function(nTotal)
          return { { sText = "", sClass = "table", sRecord = "tables.id-00" } }
        end,
      }
      TABLE_DB["tables.id-00"] = {
        _path = "tables.id-00",
        name = "00: Barmaid Dialogue List",
        getResults = function(nTotal)
          return { { sText = "\\"You're new around here, aren't you?\\"" } }
        end,
      }

      -- Case A: synchronous 3-level cascade (like CoreRPG disableDiceRolling=true on public tables)
      ActionsManager.resolveAction(
        nil, nil,
        {
          sType = "table",
          sNodeTable = "tables.id-05",
          sDesc = "[TABLE] 05: Tavern Keeper Dialogue List",
          nMod = 0,
          aDice = { { type = "d6", result = 3 } },
          _syncEcho = false,
          _onTableSimulate = function(src, r)
            Comm.deliverChatMessage({ font = "systemfont", text = "06: Barmaid Dialogue List" })
            ActionsManager.resolveAction(nil, nil, {
              sType = "table", sNodeTable = "tables.id-06", sDesc = "[TABLE] 06: Barmaid Dialogue List",
              nMod = 0, aDice = { { type = "d6", result = 2 } }, _syncEcho = false,
              _onTableSimulate = function()
                ActionsManager.resolveAction(nil, nil, {
                  sType = "table", sNodeTable = "tables.id-00", sDesc = "[TABLE] 00: Barmaid Dialogue List",
                  nMod = 0, aDice = { { type = "d6", result = 6 } }, _syncEcho = false,
                  _onTableSimulate = function()
                    Comm.deliverChatMessage({ font = "systemfont", text = "\\"You're new around here, aren't you?\\"" })
                  end,
                })
              end,
            })
          end,
        }
      )

      -- Case B: async FIFO Comm.addChatMessage for secret 3-level cascade
      ActionsManager.resolveAction(
        nil, nil,
        {
          sType = "table",
          sNodeTable = "tables.id-05",
          sDesc = "[TABLE] 05: Tavern Keeper Dialogue List",
          nMod = 0,
          bSecret = true,
          aDice = { { type = "d6", result = 3 } },
          _syncEcho = false,
          _onTableSimulate = function()
            ActionsManager.resolveAction(nil, nil, {
              sType = "table", sNodeTable = "tables.id-06", sDesc = "[TABLE] 06: Barmaid Dialogue List",
              nMod = 0, bSecret = true, aDice = { { type = "d6", result = 2 } }, _syncEcho = false,
              _onTableSimulate = function()
                ActionsManager.resolveAction(nil, nil, {
                  sType = "table", sNodeTable = "tables.id-00", sDesc = "[TABLE] 00: Barmaid Dialogue List",
                  nMod = 0, bSecret = true, aDice = { { type = "d6", result = 6 } }, _syncEcho = false,
                })
              end,
            })
          end,
        }
      )
      -- Async messages queued FIFO after unwind: Step 1 text first (non-empty), Step 2 empty (none sent), Step 3 leaf text second
      Comm.addChatMessage({ font = "systemfont", secret = true, text = "06: Barmaid Dialogue List" })
      Comm.addChatMessage({ font = "systemfont", secret = true, text = "\\"You're new around here, aren't you?\\"" })
    """)
    w_cas_sync = wins[n_wins_8v + 1]
    w_cas_async = wins[n_wins_8v + 2]
    w_cas_sync.setExpanded(True)
    sync_details = " ".join(w._spec.text for w in w_cas_sync.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    w_cas_async.setExpanded(True)
    async_details = " ".join(w._spec.text for w in w_cas_async.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    check(len(wins) == n_wins_8v + 2
          and w_cas_sync.getSummaryText() == "\"You're new around here, aren't you?\""
          and w_cas_sync.getActiveTotal() == 6
          and "Roll 1:" in sync_details and "Roll 2:" in sync_details and "Roll 3:" in sync_details
          and "05: Tavern Keeper" in sync_details and "06: Barmaid" in sync_details and "00: Barmaid" in sync_details
          and w_cas_async.getSummaryText() == "\"You're new around here, aren't you?\""
          and w_cas_async.getActiveTotal() == 6
          and "Roll 1:" in async_details and "Roll 3:" in async_details,
          "8v. 3-level sync & async cascading sub-tables collapse to 1 card with leaf result & final roll 6; expanded view shows all 3 rolls")

    # 8w. XP award batching ([1000 XP] -> PC + Awarded XP to the Party. (2000)), GM-owner dedup, back-to-back isolation & standalone edge cases
    n_wins_8w = len(wins)
    L.execute("""
      Comm.deliverChatMessage({ icon = "xp", font = "msgfont", text = "[1000 XP] -> Rook" })
      Comm.deliverChatMessage({ icon = "xp", font = "msgfont", text = "[1000 XP] -> Flick'er Tumble~Spark **" })
      Comm.deliverChatMessage({ icon = "xp", font = "msgfont", text = "[1000 XP] -> Flick'er Tumble~Spark **" })
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "Awarded XP to the Party. (2000)",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
      })

      -- Second back-to-back award must create a separate card (not merge into finalized card 1)
      Comm.deliverChatMessage({ icon = "xp", font = "msgfont", text = "[500 XP] -> Rook" })
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "Awarded XP to the Party. (500)",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
      })

      -- Standalone party banner with negative XP & standalone single-PC award
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "Awarded XP to the Party. (-500)",
        assets = { { type = "icon", name = "portrait_gm_token", w = 40, h = 40 } },
      })
      Comm.deliverChatMessage({ icon = "xp", font = "msgfont", text = "[250 XP] -> Rook" })
    """)
    w_xp1 = wins[n_wins_8w + 1]
    w_xp2 = wins[n_wins_8w + 2]
    w_xp_neg = wins[n_wins_8w + 3]
    w_xp_solo = wins[n_wins_8w + 4]
    w_xp1.setExpanded(True)
    xp1_details = " ".join(w._spec.text for w in w_xp1.details._widgets.values() if hasattr(w, "_spec") and hasattr(w._spec, "text"))
    w_xp1.onMenuSelection(2)  # Copy text
    w_xp1.onMenuSelection(3)  # Half should no-op safely
    check(len(wins) == n_wins_8w + 4
          and w_xp1._class == "decc_card_attack"
          and w_xp1.outcome_icon._widgets[1]._spec.icon == "xp"
          and w_xp1.avatar_icon._widgets[1]._spec.icon == "portrait_gm_token"
          and w_xp1.getSummaryText() == "Awarded XP to the Party. (2000)"
          and len(w_xp1.total_d20._widgets) == 1
          and w_xp1.total_d20._widgets[1]._spec.text == "XP"
          and w_xp1.total_d20._h == 22
          and w_xp1.diebox._visible is False and w_xp1.diebox_holder._h == 0
          and "Total" in xp1_details and "2000" in xp1_details
          and "Rook:" in xp1_details and "+1000" in xp1_details
          and "Flick'er" in xp1_details
          and "Awarded XP to the Party. (2000)" in g.CLIPBOARD
          and "Rook: +1000 XP" in g.CLIPBOARD
          and g.CLIPBOARD.count("Flick'er Tumble~Spark **") == 1
          and w_xp2.getSummaryText() == "Awarded XP to the Party. (500)"
          and w_xp_neg.getSummaryText() == "Awarded XP to the Party. (-500)"
          and w_xp_solo.outcome_icon._widgets[1]._spec.icon == "xp"
          and "[250 XP] -> Rook" in w_xp_solo.getSummaryText(),
          "8w. XP awards batch into single card with xp icon & Party summary; per-PC splits in expanded drawer; back-to-back & standalone cases isolate")

    # 8x. Option 2: Speaker-dropdown strict parity + charsheet.<id>.* PC-owner attribution on shortcut drop
    n_wins_8x = len(wins)
    L.execute("""
      local savedCur = ChatIdentityManager._currentActor
      local savedAct = ActorManager._activeActor
      local savedPc = ACTORS_BY_NODE["charsheet.id-00001"]
      ACTORS_BY_NODE["charsheet.id-00001"] = {
        sName = "Rook",
        sFaction = "friend",
        asset = { type = "icon", name = "portrait_rook_charlist", w = 40, h = 40 },
      }
      ActorManager._activeActor = { sName = "Adult Copper Dragon", sFaction = "foe" }

      -- 1) Library spell while GM selected & Dragon CT turn active -> posts as GM (not Dragon)
      ChatIdentityManager._currentActor = nil
      local d1 = newDrag("shortcut")
      d1.sClass = "reference_spell"
      d1.sRecord = "reference.spelldata.fireball@5E"
      d1.desc = "Fireball"
      OK_8X1 = DeeEmmaChatCards.onDrop(d1)

      -- 2) PC sheet spell while speaker dropdown is Adult Copper Dragon -> attributes to Rook
      ChatIdentityManager._currentActor = { sName = "Adult Copper Dragon", asset = { name = "tokens/dragon.png", w = 40, h = 40 } }
      local d2 = newDrag("shortcut")
      d2.sClass = "power"
      d2.sRecord = "charsheet.id-00001.powers.id-00012"
      d2.desc = "Hold Monster"
      OK_8X2 = DeeEmmaChatCards.onDrop(d2)

      -- 3) Top-level charsheet.<id> falls back to active speaker dropdown (Adult Copper Dragon)
      local d3 = newDrag("shortcut")
      d3.sClass = "charsheet"
      d3.sRecord = "charsheet.id-00001"
      d3.desc = "Rook"
      OK_8X3 = DeeEmmaChatCards.onDrop(d3)

      -- 4) NPC action falls back to active speaker dropdown (Adult Copper Dragon)
      local d4 = newDrag("shortcut")
      d4.sClass = "power"
      d4.sRecord = "combattracker.list.id-00002.actions.id-00001"
      d4.desc = "Acid Breath"
      OK_8X4 = DeeEmmaChatCards.onDrop(d4)

      -- 5) Missing/deleted PC path falls back cleanly to GM when GM speaker selected
      ChatIdentityManager._currentActor = nil
      local d5 = newDrag("shortcut")
      d5.sClass = "power"
      d5.sRecord = "charsheet.id-99999.powers.id-00001"
      d5.desc = "Magic Missile"
      OK_8X5 = DeeEmmaChatCards.onDrop(d5)

      ChatIdentityManager._currentActor = savedCur
      ActorManager._activeActor = savedAct
      ACTORS_BY_NODE["charsheet.id-00001"] = savedPc
    """)
    w_8x1 = wins[n_wins_8x + 1]
    w_8x2 = wins[n_wins_8x + 2]
    w_8x3 = wins[n_wins_8x + 3]
    w_8x4 = wins[n_wins_8x + 4]
    w_8x5 = wins[n_wins_8x + 5]
    check(len(wins) == n_wins_8x + 5
          and g.OK_8X1 is True and w_8x1.sender._value == "GM"
          and g.OK_8X2 is True and w_8x2.sender._value == "Rook"
          and w_8x2.avatar_icon._widgets[1]._spec.icon == "portrait_rook_charlist"
          and g.OK_8X3 is True and w_8x3.sender._value == "Adult Copper Dragon"
          and g.OK_8X4 is True and w_8x4.sender._value == "Adult Copper Dragon"
          and g.OK_8X5 is True and w_8x5.sender._value == "GM",
          "8x. Option 2: speaker dropdown respected on GM/NPC/top-level/missing drops; charsheet.<id>.* attributes to PC owner")

    # 8y. Round Marker Divider card ([ROUND 3])
    n_wins_8y = len(wins)
    L.execute("""
      Comm.deliverChatMessage({
        font = "narratorfont",
        icon = "turn_flag",
        text = "[ROUND 3]",
      })
    """)
    w_rnd = wins[n_wins_8y + 1]
    w_rnd.onMenuSelection(2)
    check(len(wins) == n_wins_8y + 1
          and w_rnd._class == "decc_card_round"
          and w_rnd.round_label._value == "ROUND 3"
          and w_rnd.rail_l_top._backColor == "FFB89448"
          and w_rnd.rail_l_bot._backColor == "FF7D6232"
          and g.CLIPBOARD == "[ROUND 3]",
          "8y. [ROUND 3] renders centered plaque divider with double gold rails & no outer card box")

    # 8z. Combat Turn Cards: faction double-thickness borders + Active Character Color shading + contrast text
    n_wins_8z = len(wins)
    L.execute("""
      local savedCT = CT_NODES
      local savedColors = IDENTITY_COLORS
      CT_NODES = { "ct.rook", "ct.flicker", "ct.marda", "ct.dragon", "ct.guard" }
      ACTORS_BY_NODE["ct.rook"] = {
        sName = "Rook",
        sCTNode = "ct.rook",
        sCreatureNode = "charsheet.id-00001",
        sFaction = "friend",
        asset = { type = "icon", name = "portrait_rook_charlist" },
      }
      ACTORS_BY_NODE["ct.flicker"] = {
        sName = "Flick'er Tumble~Spark **",
        sCTNode = "ct.flicker",
        sCreatureNode = "charsheet.id-00002",
        sFaction = "friend",
        asset = { type = "icon", name = "portrait_flicker_charlist" },
      }
      ACTORS_BY_NODE["ct.marda"] = {
        sName = "Marda",
        sCTNode = "ct.marda",
        sCreatureNode = "charsheet.id-00003",
        sFaction = "friend",
        asset = { type = "icon", name = "portrait_marda_charlist" },
      }
      ACTORS_BY_NODE["ct.dragon"] = {
        sName = "Adult Copper Dragon",
        sCTNode = "ct.dragon",
        sFaction = "foe",
        token = "tokens/dragon.png",
      }
      ACTORS_BY_NODE["ct.guard"] = {
        sName = "Town Guard",
        sCTNode = "ct.guard",
        sFaction = "neutral",
      }
      IDENTITY_COLORS = {
        ["id-00001"] = "FF1A1040", -- very dark indigo -> 50% opacity blend still dark, white text
        ["id-00002"] = "F5D836",   -- bright gold-yellow -> dark ink text
        ["id-00003"] = "FF000000", -- CoreRPG unset default -> plain parchment, no tint
      }

      -- 1) Friend PC with dark custom color + active effect
      Comm.deliverChatMessage({ font = "narratorfont", icon = "turn_flag", text = "[TURN] Rook\\r    Bless; ATK: 1d4" })
      -- 2) Friend PC with bright custom color
      Comm.deliverChatMessage({ font = "narratorfont", icon = "turn_flag", text = "[TURN] Flick'er Tumble~Spark **" })
      -- 3) Friend PC with unset default color
      Comm.deliverChatMessage({ font = "narratorfont", icon = "turn_flag", text = "[TURN] Marda" })
      -- 4) Secret Foe NPC with condition
      Comm.addChatMessage({ font = "narratorfont", icon = "turn_flag", secret = true, text = "[TURN] Adult Copper Dragon\\r    Paralyzed" })
      -- 5) Neutral NPC
      Comm.deliverChatMessage({ font = "narratorfont", icon = "turn_flag", text = "[TURN] Town Guard" })

      CT_NODES = savedCT
      IDENTITY_COLORS = savedColors
    """)
    w_t_rook = wins[n_wins_8z + 1]
    w_t_flick = wins[n_wins_8z + 2]
    w_t_marda = wins[n_wins_8z + 3]
    w_t_dragon = wins[n_wins_8z + 4]
    w_t_guard = wins[n_wins_8z + 5]
    check(len(wins) == n_wins_8z + 5
          and w_t_rook._class == "decc_card_combat_turn"
          and w_t_rook._frame == "decc_frame_turn_friend_open"
          and w_t_rook.bg_tint._visible is True and w_t_rook.bg_tint._backColor == "801A1040"
          and w_t_rook.actor_name._color == "FFFFFFFF"
          and w_t_rook.effects_text._visible is True and "Bless" in w_t_rook.effects_text._value
          and w_t_flick._frame == "decc_frame_turn_friend_open"
          and w_t_flick.bg_tint._backColor == "80F5D836"
          and w_t_flick.actor_name._color == "FF1A120B"
          and w_t_marda._frame == "decc_frame_turn_friend"
          and w_t_marda.bg_tint._visible is False
          and w_t_dragon._frame == "decc_frame_turn_foe"
          and w_t_dragon.bg_tint._visible is False
          and w_t_dragon.actor_name._value == "(GM only) Adult Copper Dragon"
          and w_t_dragon.badge_icon._widgets[1]._spec.icon == "gmdieicon"
          and w_t_dragon.avatar_token._visible is True and w_t_dragon.avatar_token._prototype == "tokens/dragon.png"
          and "Paralyzed" in w_t_dragon.effects_text._value
          and w_t_guard._frame == "decc_frame_turn_neutral"
          and w_t_guard.bg_tint._visible is False,
          "8z. Combat turn cards render green/gray/red double borders + Active Character shading with auto contrast & GM-only badge")

    # 8aa. Long Rest (tall starry night sky) and Short Rest (compact warm amber) dividers + RP speech non-interference
    n_wins_8aa = len(wins)
    L.execute("""
      local savedCT = CT_NODES
      CT_NODES = { "ct.rook" }
      ACTORS_BY_NODE["ct.rook"] = {
        sName = "Rook",
        sCTNode = "ct.rook",
        sFaction = "friend",
        asset = { type = "icon", name = "portrait_rook_charlist" },
      }

      -- 1) Party Long Rest
      Comm.deliverChatMessage({ font = "systemfont", text = "Party taking Long Rest." })
      -- 2) Party Short Rest
      Comm.deliverChatMessage({ font = "systemfont", text = "Party taking Short Rest." })
      -- 3) Single-PC Long Rest with message asset
      Comm.deliverChatMessage({
        sender = "Rook",
        font = "systemfont",
        assets = { { type = "icon", name = "portrait_rook_charlist" } },
        text = "Taking Long Rest.",
      })
      -- 4) Single-PC Short Rest resolving actor portrait via CT fallback
      Comm.deliverChatMessage({
        sender = "Rook",
        font = "systemfont",
        text = "Taking Short Rest.",
      })
      -- 5) Normal RP chatfont speech saying the exact same phrase must stay decc_card_plain
      Comm.deliverChatMessage({
        sender = "Rook",
        font = "chatfont",
        text = "Taking Long Rest.",
      })

      CT_NODES = savedCT
    """)
    w_rl_party = wins[n_wins_8aa + 1]
    w_rs_party = wins[n_wins_8aa + 2]
    w_rl_pc = wins[n_wins_8aa + 3]
    w_rs_pc = wins[n_wins_8aa + 4]
    w_rp_talk = wins[n_wins_8aa + 5]
    rl_pc_base_h = w_rl_pc.banner._h
    rl_pc_base_sizer = w_rl_pc.sizer._anchors["top"].offset
    rs_pc_base_h = w_rs_pc.banner._h
    rs_pc_base_sizer = w_rs_pc.sizer._anchors["top"].offset
    w_rl_party.onMenuSelection(2)
    w_rs_pc.rest_subtitle._h = 34
    w_rs_pc.onCardLayout()
    rs_pc_wrapped_h = w_rs_pc.banner._h
    rs_pc_wrapped_sizer = w_rs_pc.sizer._anchors["top"].offset
    w_rl_pc.rest_subtitle._h = 50
    w_rl_pc.onCardLayout()
    rl_pc_wrapped_h = w_rl_pc.banner._h
    rl_pc_wrapped_sizer = w_rl_pc.sizer._anchors["top"].offset
    check(len(wins) == n_wins_8aa + 5
          and w_rl_party._class == "decc_card_rest"
          and w_rl_party.banner._frame == "decc_frame_rest_long_party"
          and w_rl_party.banner._h == 124
          and w_rl_party.sizer._anchors["top"].offset == 148
          and w_rl_party.left_icon._anchors["left"].offset == 20
          and w_rl_party.timestamp._anchors["right"].offset == -18
          and w_rl_party.rest_title._value == "LONG REST"
          and w_rl_party.rest_title._color == "FFEDF2FA"
          and w_rl_party.left_icon._widgets[1]._spec.icon == "decc_icon_rest_long"
          and g.CLIPBOARD == "Party taking Long Rest."
          and w_rs_party._class == "decc_card_rest"
          and w_rs_party.banner._frame == "decc_frame_rest_short_party"
          and w_rs_party.banner._h == 74
          and w_rs_party.sizer._anchors["top"].offset == 90
          and w_rs_party.left_icon._anchors["left"].offset == 20
          and w_rs_party.timestamp._anchors["right"].offset == -18
          and w_rs_party.rest_title._value == "SHORT REST"
          and w_rs_party.rest_title._color == "FF5C2F12"
          and w_rs_party.left_icon._widgets[1]._spec.icon == "decc_icon_rest_short"
          and w_rl_pc._class == "decc_card_rest"
          and w_rl_pc.banner._frame == "decc_frame_rest_long_indiv"
          and rl_pc_base_h == 96 and rl_pc_base_sizer == 114
          and w_rl_pc.timestamp._anchors["right"].offset == -14
          and w_rl_pc.rest_title._color == "FF1B2644"
          and w_rl_pc.rest_subtitle._value == "Rook takes a Long Rest"
          and w_rl_pc.left_icon._widgets[1]._spec.icon == "portrait_rook_charlist"
          and w_rl_pc.right_icon._widgets[1]._spec.icon == "decc_icon_rest_long_dark"
          and w_rs_pc._class == "decc_card_rest"
          and w_rs_pc.banner._frame == "decc_frame_rest_short_indiv"
          and rs_pc_base_h == 54 and rs_pc_base_sizer == 64
          and w_rs_pc.timestamp._anchors["right"].offset == -14
          and w_rs_pc.rest_title._color == "FF5C2F12"
          and w_rs_pc.rest_subtitle._value == "Rook takes a Short Rest"
          and w_rs_pc.right_icon._widgets[1]._spec.icon == "decc_icon_rest_short"
          and rs_pc_wrapped_h == 73 and rs_pc_wrapped_sizer == 83
          and rl_pc_wrapped_h == 120 and rl_pc_wrapped_sizer == 138
          and w_rp_talk._class == "decc_card_plain",
          "8aa. Rest dividers: Party faction borders vs. 25%-opacity individual rests + multiline subtitle growth")

    # 8ab. Control Panel Options: master inert switch, turn tint opacity (live + new), default card state
    n_wins_8ab = len(wins)
    L.execute("""
      -- Live update check on existing combat turn card w_t_rook from 8z
      W_TINT_TARGET = WCHAT.decc_cards._wins[%d]
      OptionsManager.setOption("DECC_TURN_TINT", "off")
      TINT_OFF_FRAME = W_TINT_TARGET._frame
      TINT_OFF_VIS = W_TINT_TARGET.bg_tint._visible
      TINT_OFF_COLOR = W_TINT_TARGET.actor_name._color

      OptionsManager.setOption("DECC_TURN_TINT", "25")
      TINT_25_FRAME = W_TINT_TARGET._frame
      TINT_25_VIS = W_TINT_TARGET.bg_tint._visible
      TINT_25_BG = W_TINT_TARGET.bg_tint._backColor
      TINT_25_TEXT = W_TINT_TARGET.actor_name._color

      OptionsManager.setOption("DECC_TURN_TINT", "75")
      TINT_75_BG = W_TINT_TARGET.bg_tint._backColor
      TINT_75_TEXT = W_TINT_TARGET.actor_name._color

      local savedCT = CT_NODES
      local savedColors = IDENTITY_COLORS
      CT_NODES = { "ct.rook" }
      ACTORS_BY_NODE["ct.rook"] = {
        sName = "Rook", sCTNode = "ct.rook", sFaction = "friend",
        sCreatureNode = "charsheet.id-00001", bPC = true,
        asset = { type = "icon", name = "portrait_rook_charlist" },
      }
      IDENTITY_COLORS = { ["id-00001"] = "FF1A1040" }
      Comm.deliverChatMessage({ font = "narratorfont", icon = "turn_flag", text = "[TURN] Rook" })
      OptionsManager.setOption("DECC_TURN_TINT", "50")
      CT_NODES = savedCT
      IDENTITY_COLORS = savedColors
    """ % (n_wins_8z + 1))
    w_t_75 = wins[n_wins_8ab + 1]
    opts_meta_ok = (
        g.OPTION_META["DECC_ENABLED"].bLocal is False and g.OPTIONS["DECC_ENABLED"] == "on"
        and g.OPTION_META["DECC_DEFAULT_TAB"].bLocal is True and g.OPTIONS["DECC_DEFAULT_TAB"] == "cards"
        and g.OPTION_META["DECC_SUMMARY_CHAT"].bLocal is True and g.OPTIONS["DECC_SUMMARY_CHAT"] == "summary"
        and g.OPTION_META["DECC_TURN_TINT"].bLocal is True and g.OPTIONS["DECC_TURN_TINT"] == "50"
        and g.OPTION_META["DECC_DEFAULT_EXPANDED"].bLocal is True and g.OPTIONS["DECC_DEFAULT_EXPANDED"] == "collapsed"
        and g.OPTION_META["DECC_COLLAPSE_STORY"].bLocal is True and g.OPTIONS["DECC_COLLAPSE_STORY"] == "on"
    )
    check(opts_meta_ok
          and g.TINT_OFF_FRAME == "decc_frame_turn_friend" and g.TINT_OFF_VIS is False and g.TINT_OFF_COLOR == "FF1E140A"
          and g.TINT_25_FRAME == "decc_frame_turn_friend_open" and g.TINT_25_VIS is True
          and g.TINT_25_BG == "401A1040" and g.TINT_25_TEXT == "FF1A120B"
          and g.TINT_75_BG == "BF1A1040" and g.TINT_75_TEXT == "FFFFFFFF"
          and w_t_75._class == "decc_card_combat_turn" and w_t_75.bg_tint._backColor == "801A1040"
          and g.W_TINT_TARGET.bg_tint._backColor == "801A1040",
          "8ab-1. Control panel metadata + Active Character turn tint (Off / 25% / 75% / 50%) live & new")

    n_wins_exp = len(wins)
    L.execute("""
      OptionsManager.setOption("DECC_DEFAULT_EXPANDED", "expanded")
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Goblin" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 18, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 13 } } }
      )
      DeeEmmaChatCards.deliverTurnCard({
        sender = "Dee Emma",
        summary = "Dee Emma narrates the ambush.",
        steps = { "Ambush triggered near the bridge" },
        description = "Arrows rain from the battlements.",
      })
      DeeEmmaChatCards.deliverTurnCard({
        sender = "Dee Emma",
        summary = "Summary-only turn card with no details.",
      })
      OptionsManager.setOption("DECC_DEFAULT_EXPANDED", "collapsed")
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Goblin" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 16, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 11 } } }
      )
    """)
    w_exp_atk = wins[n_wins_exp + 1]
    w_exp_turn = wins[n_wins_exp + 2]
    w_exp_nodet = wins[n_wins_exp + 3]
    w_col_atk = wins[n_wins_exp + 4]
    check(w_exp_atk._class == "decc_card_attack" and w_exp_atk.isExpanded() is True
          and w_exp_atk.expand_btn._value == 1 and w_exp_atk.details._h > 0
          and w_exp_turn._class == "decc_card_turn" and w_exp_turn.isExpanded() is True
          and w_exp_turn.expand_btn._value == 1 and w_exp_turn.details._h > 0
          and w_exp_nodet._class == "decc_card_turn" and w_exp_nodet.isExpanded() is False
          and w_exp_nodet.expand_btn._visible is False
          and w_col_atk._class == "decc_card_attack" and w_col_atk.isExpanded() is False
          and w_col_atk.expand_btn._value == 0,
          "8ab-2. Default card state option starts attack & detailed Dee Emma cards expanded (no-details stays collapsed)")

    n_wins_inert = len(wins)
    n_oob_inert = len(g.OOB_SENT)
    L.execute("""
      OptionsManager.setOption("DECC_ENABLED", "off")
      INERT_BAR_VIS = WCHAT.decc_tab_bar._visible
      INERT_BAR_H = WCHAT.decc_tab_bar._h
      INERT_TCHAT_VIS = WCHAT.tab_chat._visible
      INERT_TCARDS_VIS = WCHAT.tab_cards._visible
      INERT_CARDS_VIS = WCHAT.decc_cards._visible
      INERT_ESCROLL_VIS = WCHAT.decc_scroll._visible
      INERT_VCHAT_VIS = WCHAT.chat._visible
      INERT_VSCROLL_VIS = WCHAT.chatscroll._visible
      INERT_TAB = DeeEmmaChatCards.getActiveTab()
      INERT_SWITCH_RES = DeeEmmaChatCards.setActiveTab("cards")
      INERT_AFTER_SWITCH_VCHAT = WCHAT.chat._visible

      OptionsManager.setOption("DECC_SUMMARY_CHAT", "off")
      Comm.deliverChatMessage({ sender = "Marda", font = "chatfont", text = "Vanilla fallback check" })
      INERT_ATK_RES, INERT_ATK_MOD = ActionsManager.resolveAction(
        { sName = "Rook" }, { sName = "Orc" },
        { sType = "attack", sLabel = "Dagger", sDesc = "[ATTACK] Dagger", nMod = 4, nTotal = 19, aDice = { { type = "d20", result = 15 } } }
      )
      OOB_HANDLERS["decc_action_card"]({ type = "decc_action_card", sCategory = "attack", sSender = "Rook", sTotal = "19" })
      OOB_HANDLERS["decc_turn_card"]({ type = "decc_turn_card", sSender = "Dee Emma", sSummary = "Should be ignored" })
      INERT_TURN_ID = DeeEmmaChatCards.deliverTurnCard({
        sender = "Dee Emma",
        summary = "Inert chat fallback",
        steps = { "Step A" },
        autoSwitch = true,
      })
      INERT_LAST_CHAT = CHAT_DELIVERED[#CHAT_DELIVERED].msg.text
      INERT_WINS_AFTER_OFF = #WCHAT.decc_cards._wins
      INERT_OOB_AFTER_OFF = #OOB_SENT

      OptionsManager.setOption("DECC_ENABLED", "on")
      REST_BAR_VIS = WCHAT.decc_tab_bar._visible
      REST_BAR_H = WCHAT.decc_tab_bar._h
      REST_TCHAT_VIS = WCHAT.tab_chat._visible
      REST_TCARDS_VIS = WCHAT.tab_cards._visible
      REST_CARDS_VIS = WCHAT.decc_cards._visible
      REST_ESCROLL_VIS = WCHAT.decc_scroll._visible
      REST_VCHAT_VIS = WCHAT.chat._visible
      Comm.deliverChatMessage({ sender = "Marda", font = "chatfont", text = "Cards re-enabled check" })

      OptionsManager.setOption("DECC_SUMMARY_CHAT", "summary")
      OptionsManager.setOption("DECC_TURN_TINT", "50")
      OptionsManager.setOption("DECC_DEFAULT_EXPANDED", "collapsed")
    """)
    check(g.INERT_BAR_VIS is False and g.INERT_BAR_H == 0
          and g.INERT_TCHAT_VIS is False and g.INERT_TCARDS_VIS is False
          and g.INERT_CARDS_VIS is False and g.INERT_ESCROLL_VIS is False
          and g.INERT_VCHAT_VIS is True and g.INERT_VSCROLL_VIS is True
          and g.INERT_TAB == "chat" and g.INERT_SWITCH_RES is False and g.INERT_AFTER_SWITCH_VCHAT is True
          and g.INERT_ATK_RES == "resolved" and g.INERT_ATK_MOD == 4
          and g.INERT_WINS_AFTER_OFF == n_wins_inert and g.INERT_OOB_AFTER_OFF == n_oob_inert
          and g.INERT_TURN_ID is not None
          and "Inert chat fallback" in g.INERT_LAST_CHAT and "Step A" in g.INERT_LAST_CHAT
          and g.REST_BAR_VIS is True and g.REST_BAR_H == 24
          and g.REST_TCHAT_VIS is True and g.REST_TCARDS_VIS is True
          and g.REST_CARDS_VIS is True and g.REST_ESCROLL_VIS is True and g.REST_VCHAT_VIS is False
          and len(wins) == n_wins_inert + 1 and wins[n_wins_inert + 1]._class == "decc_card_plain"
          and wins[n_wins_inert + 1].body_text._value == "Cards re-enabled check",
          "8ab-3. Master DECC_ENABLED='off' hides tab bar, enters inert pass-through mode, preserves Dee Emma chat fallback & restores cleanly")

    # 8ac. Whisper visual distinction & Dark theme outcome contrast
    n_wins_8ac = len(wins)
    L.execute("""
      Comm.addChatMessage({
        mode = "whisper",
        font = "whisperfont",
        sender = " -> Rook",
        text = "Meet behind the inn.",
        assets = {
          { type = "icon", name = "portrait_gm_token" },
          { type = "icon", name = "indicator_whisper" },
        },
      })
      Comm.addChatMessage({
        mode = "whisper",
        font = "whisperfont",
        sender = "Rook",
        text = "On my way.",
        assets = {
          { type = "icon", name = "portrait_rook_charlist" },
          { type = "icon", name = "indicator_whisper" },
        },
      })

      ColorManager._ui.usage_full = "FFFFFF"
      DARK_THEME_ON = DeeEmmaChatCards.isDarkTheme()
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, nil,
        { sType = "save", sDesc = "[SAVE] Wisdom", nMod = 2, aDice = { { type = "d20", result = 14 } } }
      )
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, { sName = "Orc" },
        { sType = "attack", sLabel = "Longsword", sDesc = "[ATTACK (M)] Longsword", nMod = 5, nTotal = 20, sResult = "hit",
          _syncEcho = false, aDice = { { type = "d20", result = 15 } } }
      )

      ColorManager._ui.usage_full = "000000"
      DARK_THEME_OFF = DeeEmmaChatCards.isDarkTheme()
      ActionsManager.resolveAction(
        { sName = "Rook (Aladar)" }, nil,
        { sType = "save", sDesc = "[SAVE] Wisdom", nMod = 2, aDice = { { type = "d20", result = 14 } } }
      )
    """)
    w_wh_out = wins[n_wins_8ac + 1]
    w_wh_in = wins[n_wins_8ac + 2]
    w_dk_save = wins[n_wins_8ac + 3]
    w_dk_hit = wins[n_wins_8ac + 4]
    w_lt_save = wins[n_wins_8ac + 5]
    check(len(wins) == n_wins_8ac + 5
          and w_wh_out._class == "decc_card_plain" and w_wh_out._frame == "chatframe_whisper"
          and w_wh_out.sender._value == "[Whisper] -> Rook"
          and w_wh_out.badge_icon._widgets[1]._spec.icon == "indicator_whisper"
          and w_wh_out.body_text._font == "whisperfont"
          and w_wh_in._class == "decc_card_plain" and w_wh_in._frame == "chatframe_whisper"
          and w_wh_in.sender._value == "[Whisper] Rook"
          and w_wh_in.badge_icon._widgets[1]._spec.icon == "indicator_whisper"
          and w_wh_in.avatar_icon._widgets[1]._spec.icon == "portrait_rook_charlist"
          and g.DARK_THEME_ON is True and g.DARK_THEME_OFF is False
          and w_dk_save.total_d20._widgets[3]._spec.color == "FFD49BFF"
          and w_dk_hit.total_d20._widgets[3]._spec.color == "FF5FE396"
          and w_lt_save.total_d20._widgets[3]._spec.color == "FF5B2C6F",
          "8ac. Whisper visual distinction (chatframe_whisper + badge + prefix) & Dark theme outcome colors")

    # 8ad. Specialized Read-Aloud Story cards: inline ||, multiline \n-, unmarked >140 auto-collapse & option toggle
    n_wins_8ad = len(wins)
    long_two_sent = ("The ancient door groans open as you step inside. "
                     "Beyond the threshold, dust motes drift through pale amber shafts of light across cracked flagstones covering the entire sunken hall.")
    long_one_sent = ("Beyond the moss-choked archway lies a cavernous sunken cathedral whose fractured obsidian pillars vanish upward into swirling "
                     "golden mist while cold water laps silently at the plinths below.")
    short_box = "A silver chime rings once from the gallery above."
    inline_3part = "You step into the sunken amber vault. || - Well-lit by golden veins - DC 14 Perception: faint scratching east || Cold air spills across your boots as you cross the threshold."
    inline_2part = "Cold air spills from the doorway. || Beyond the arch, rough steps descend into darkness."
    multiline_box = "You enter the flooded crypt.\n- Dim light from glowing moss\n- Knee-deep freezing water\n\nStalactites drip softly into the black pool ahead."
    L.execute("""
      -- 1) 3-part inline ||
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      -- 2) 2-part inline ||
      Comm.deliverChatMessage({ mode = "boxed", font = "narratorfont", text = %s })
      -- 3) Multiline bulleted story box
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      -- 4) Unmarked long (early sentence split)
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      -- 5) Unmarked long (single >140 char sentence -> word boundary cutoff)
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      -- 6) Unmarked short (<= 140 chars -> not collapsed)
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      -- 7) Option DECC_COLLAPSE_STORY = off -> long unmarked stays uncollapsed, inline || still folds
      OptionsManager.setOption("DECC_COLLAPSE_STORY", "off")
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      Comm.deliverChatMessage({ mode = "story", font = "narratorfont", text = %s })
      OptionsManager.setOption("DECC_COLLAPSE_STORY", "on")
      -- 8) <frameid> speaker box with || -> stays normal decc_card_plain NPC speech card
      Comm.deliverChatMessage({ mode = "story", sender = "Angry Goblin", font = "chatnpcfont", text = "Halt || - Not a story card" })
      -- 9) /decc format prints syntax guide
      SLASH["decc"]("decc", "format")
    """ % (json.dumps(inline_3part), json.dumps(inline_2part), json.dumps(multiline_box),
           json.dumps(long_two_sent), json.dumps(long_one_sent), json.dumps(short_box),
           json.dumps(long_two_sent), json.dumps(inline_3part)))

    w_ra_3p = wins[n_wins_8ad + 1]
    w_ra_2p = wins[n_wins_8ad + 2]
    w_ra_ml = wins[n_wins_8ad + 3]
    w_ra_2s = wins[n_wins_8ad + 4]
    w_ra_1s = wins[n_wins_8ad + 5]
    w_ra_sh = wins[n_wins_8ad + 6]
    w_ra_off_u = wins[n_wins_8ad + 7]
    w_ra_off_s = wins[n_wins_8ad + 8]
    w_ra_spk = wins[n_wins_8ad + 9]

    w_ra_3p.setExpanded(True)
    ra3_details = [x._text for x in w_ra_3p.details._widgets.values()]
    w_ra_2s.setExpanded(True)
    ra2s_details = " ".join(x._text for x in w_ra_2s.details._widgets.values())
    w_ra_1s.setExpanded(True)
    ra1s_details = " ".join(x._text for x in w_ra_1s.details._widgets.values())

    fmt_notice = g.CHAT_ADDED[len(g.CHAT_ADDED)].text
    check(len(wins) == n_wins_8ad + 10
          and wins[n_wins_8ad + 10]._class == "decc_card_plain"
          and w_ra_3p._class == "decc_card_turn" and w_ra_3p._frame == "decc_frame_story"
          and w_ra_3p.sender._value == "READ ALOUD" and w_ra_3p.sender._color == "FF5E3B16"
          and w_ra_3p.badge._widgets[1]._spec.icon == "decc_icon_story"
          and w_ra_3p.summary._value == "You step into the sunken amber vault."
          and w_ra_3p.summary._color == "FF26190D"
          and "Well-lit" in ra3_details and "Perception:" in ra3_details
          and "||" not in w_ra_3p.getPlainText()
          and w_ra_2p._class == "decc_card_turn" and w_ra_2p._frame == "decc_frame_story"
          and w_ra_2p.summary._value == "Cold air spills from the doorway."
          and w_ra_2p.hasDetails() is True
          and w_ra_ml._class == "decc_card_turn" and w_ra_ml._frame == "decc_frame_story"
          and w_ra_ml.summary._value == "You enter the flooded crypt."
          and w_ra_ml.hasDetails() is True
          and w_ra_2s.summary._value == "The ancient door groans open as you step inside."
          and not ra2s_details.startswith("The ancient door")
          and "Beyond" in ra2s_details
          and w_ra_2s.getPlainText() == long_two_sent
          and w_ra_1s.summary._value.endswith("...") and len(w_ra_1s.summary._value) <= 123
          and ra1s_details.startswith("...") and "obsidian" not in ra1s_details
          and w_ra_1s.getPlainText() == long_one_sent
          and w_ra_sh._class == "decc_card_turn" and w_ra_sh._frame == "decc_frame_story"
          and w_ra_sh.hasDetails() is False and w_ra_sh.summary._value == short_box
          and w_ra_off_u._class == "decc_card_turn" and w_ra_off_u.hasDetails() is False
          and w_ra_off_s._class == "decc_card_turn" and w_ra_off_s.hasDetails() is True
          and w_ra_spk._class == "decc_card_plain" and w_ra_spk._frame == "chatframe_story"
          and w_ra_spk.sender._value == "Angry Goblin"
          and "AUTHORING_READ_ALOUD.md" in fmt_notice and "||" in fmt_notice,
          "8ad. Read-Aloud Story cards: || inline, multiline, unmarked auto-collapse, option toggle, <frameid> exclusion & /decc format")

    # 8ae. Anonymous /vote & Non-Anonymous /ready / /readycheck cards
    n_wins_8ae = len(wins)
    L.execute("""
      ACTIVE_USERS = { "Player1", "Player2" }
      SLASH["vote"]("vote", "Should we rest here?")
    """)
    w_vote = wins[n_wins_8ae + 1]
    vote_id = w_vote.getPlainText()
    L.execute("""
      -- Cast GM yes, Player1 no via OOB, then GM clear
      local vId = nil
      for _, w in ipairs({ ... }) do end
      local wins_list = WCHAT.decc_cards._wins
      local wV = wins_list[#wins_list]
      wV.castVote("yes")
      -- Simulate Player1 casting "no"
      local lastVoteId = nil
      for k, _ in pairs(OOB_SENT) do end
      -- Extract voteId from last OOB_SENT or directly call handleVoteCastOOB
      for i = #OOB_SENT, 1, -1 do
        if OOB_SENT[i].msg and OOB_SENT[i].msg.sVoteId then
          lastVoteId = OOB_SENT[i].msg.sVoteId
          break
        end
      end
      TEST_LAST_VOTE_ID = lastVoteId
      DeeEmmaChatCards.handleVoteCastOOB({ sVoteId = lastVoteId, sVoterKey = "Player1", sChoice = "no" })
    """)
    vote_icons_after = [x._spec.icon for x in w_vote.tally_strip._widgets.values()]
    vote_tally_1 = w_vote.tally_label._value
    L.execute("""
      local wins_list = WCHAT.decc_cards._wins
      local wV = wins_list[#wins_list]
      wV.castVote("none")
    """)
    vote_tally_2 = w_vote.tally_label._value

    n_wins_rc = len(wins)
    L.execute("""
      ACTIVE_USERS = { "Player1", "Player2" }
      SLASH["readycheck"]("readycheck", "Ready for the boss?")
    """)
    w_rc = wins[n_wins_rc + 1]
    rc_rows = list(w_rc.player_list._wins.values())
    rc_badge_0 = w_rc.status_badge._value
    L.execute("""
      local wRc = WCHAT.decc_cards._wins[#WCHAT.decc_cards._wins]
      local lastRcId = nil
      for i = #OOB_SENT, 1, -1 do
        if OOB_SENT[i].msg and OOB_SENT[i].msg.sCheckId then
          lastRcId = OOB_SENT[i].msg.sCheckId
          break
        end
      end
      -- Non-host Player1 tries to toggle Player2 (must be blocked)
      Session.IsHost = false
      User.getUsername = function() return "Player1" end
      DeeEmmaChatCards.toggleReadyCheck(lastRcId, "Player2")
      -- Non-host Player1 toggles own row (must succeed via handleReadyToggleOOB)
      DeeEmmaChatCards.toggleReadyCheck(lastRcId, "Player1")
      -- Deliver the OOB to host
      local lastToggle = OOB_SENT[#OOB_SENT].msg
      Session.IsHost = true
      User.getUsername = function() return "GM" end
      DeeEmmaChatCards.handleReadyToggleOOB(lastToggle)
      RC_MID_BADGE = wRc.status_badge._value
      -- GM toggles Player2 -> ALL READY
      DeeEmmaChatCards.toggleReadyCheck(lastRcId, "Player2")
      -- Solo /ready with 0 active users -> GM row
      ACTIVE_USERS = {}
      SLASH["ready"]("ready", "")
      ACTIVE_USERS = { "Player1" }
    """)
    rc_badge_all = w_rc.status_badge._value
    w_rc_solo = wins[len(wins)]
    rc_solo_rows = list(w_rc_solo.player_list._wins.values())

    check(w_vote._class == "decc_card_vote"
          and "Should we rest here?" in w_vote.prompt_text._value
          and vote_icons_after == ["poll_check", "poll_negative", "poll_empty"]
          and "Yes: 1" in vote_tally_1 and "No: 1" in vote_tally_1 and "Waiting: 1" in vote_tally_1
          and "Yes: 0" in vote_tally_2 and "No: 1" in vote_tally_2 and "Waiting: 2" in vote_tally_2
          and w_rc._class == "decc_card_ready" and w_rc.title._value == "READY CHECK"
          and len(rc_rows) == 2
          and rc_rows[0].player_name._value == "Player1" and rc_rows[1].player_name._value == "Player2"
          and rc_badge_0 == "0 / 2 Ready" and g.RC_MID_BADGE == "1 / 2 Ready"
          and rc_badge_all == "ALL READY (2/2)"
          and w_rc_solo._class == "decc_card_ready" and len(rc_solo_rows) == 1
          and rc_solo_rows[0].player_name._value == "GM",
          "8ae. Anonymous /vote & Non-Anonymous /ready (/readycheck) vertical player checklist")

    # 8ae2. Optional ready-check link hooks (v1.1.2): inert unless used
    n_wins_lk = len(wins)
    L.execute("""
      ACTIVE_USERS = { "Player1", "Player2" }
      LK_EVENTS = {}
      LK_TAKE = false
      LK_FN = function(sAction, t)
        table.insert(LK_EVENTS, { a = sAction, id = t.id, key = t.key, user = t.user, linked = t.linked, prompt = t.prompt })
        return LK_TAKE
      end
      DeeEmmaChatCards.addReadyListener(LK_FN)
      -- not linked: local check as before, listener told (linked = false)
      SLASH["readycheck"]("readycheck", "")
      LK_N1 = #LK_EVENTS
      LK_E1 = LK_EVENTS[1]
      -- linked, listener takes it: no local card yet
      DeeEmmaChatCards.setReadyLinked(true)
      LK_TAKE = true
      SLASH["readycheck"]("readycheck", "Hold on")
      LK_E2 = LK_EVENTS[#LK_EVENTS]
    """)
    lk_after_start = len(wins)
    L.execute("""
      DeeEmmaChatCards.showLinkedReadyCheck({ id = "rc_1", prompt = "Marda has raised an issue. Check ready to move on",
        roster = { { key = "pc1", name = "Marda", owner = "Player1" }, { key = "pc2", name = "Rook", owner = "" } },
        ready = {}, status = "open" })
    """)
    w_lk = wins[len(wins)]
    lk_rows = list(w_lk.player_list._wins.values())
    lk_prompt = w_lk.prompt_text._value
    lk_badge0 = w_lk.status_badge._value
    L.execute("""
      local nBefore = #LK_EVENTS
      Session.IsHost = false
      User.getUsername = function() return "Player1" end
      DeeEmmaChatCards.toggleReadyCheck("rc_1", "pc1")
      local tMsg = OOB_SENT[#OOB_SENT].msg
      local nOob = #OOB_SENT
      DeeEmmaChatCards.toggleReadyCheck("rc_1", "pc2")
      LK_BLOCKED = (#OOB_SENT == nOob)
      Session.IsHost = true
      User.getUsername = function() return "GM" end
      DeeEmmaChatCards.handleReadyToggleOOB(tMsg)
      LK_TICK = LK_EVENTS[#LK_EVENTS]
      LK_TICKS = #LK_EVENTS - nBefore
      -- a forged toggle from Player2 for pc1 is refused on the host
      DeeEmmaChatCards.handleReadyToggleOOB({ sCheckId = "rc_1", sActorKey = "Player2", sTargetKey = "pc1" })
      LK_FORGED = #LK_EVENTS - nBefore
    """)
    lk_badge_mid = w_lk.status_badge._value
    L.execute("""
      DeeEmmaChatCards.showLinkedReadyCheck({ id = "rc_1", prompt = "", roster = {
        { key = "pc1", name = "Marda", owner = "Player1" }, { key = "pc2", name = "Rook", owner = "" } },
        ready = { pc1 = true }, status = "open" })
    """)
    lk_badge1 = w_lk.status_badge._value
    lk_prompt_kept = w_lk.prompt_text._value
    L.execute("""
      DeeEmmaChatCards.showLinkedReadyCheck({ id = "rc_1", roster = {}, ready = {}, status = "cleared" })
    """)
    lk_closed = getattr(w_lk, "_closed", False)
    n_before_fb = len(wins)
    L.execute("""
      SLASH["readycheck"]("readycheck", "")
      LK_FB_EARLY = DeeEmmaChatCards.pollReadyFallback()
      local realTime = os.time
      os.time = function() return realTime() + 6 end
      LK_FB_DUE = DeeEmmaChatCards.pollReadyFallback()
      os.time = realTime
      -- listener declines while linked: local check at once
      LK_TAKE = false
      SLASH["readycheck"]("readycheck", "")
      DeeEmmaChatCards.setReadyLinked(false)
      DeeEmmaChatCards.removeReadyListener(LK_FN)
      local nEv = #LK_EVENTS
      SLASH["readycheck"]("readycheck", "")
      LK_AFTER_REMOVE = #LK_EVENTS - nEv
    """)
    n_after_fb = len(wins)
    lk_fb_ready = [wins[i]._class for i in range(n_before_fb + 1, n_after_fb + 1)].count("decc_card_ready")
    check(g.LK_N1 == 1 and g.LK_E1.a == "start" and g.LK_E1.linked is False and str(g.LK_E1.id).startswith("ready_")
          and g.LK_E2.a == "start" and g.LK_E2.linked is True and g.LK_E2.prompt == "Hold on" and g.LK_E2.user == ""
          and lk_after_start == n_wins_lk + 1
          and w_lk._class == "decc_card_ready" and len(lk_rows) == 2
          and lk_rows[0].player_name._value == "Marda" and lk_prompt == "Marda has raised an issue. Check ready to move on"
          and lk_badge0 == "0 / 2 Ready" and g.LK_BLOCKED is True
          and g.LK_TICKS == 1 and g.LK_TICK.a == "tick" and g.LK_TICK.key == "pc1" and g.LK_TICK.user == "Player1"
          and g.LK_FORGED == 1 and lk_badge_mid == "0 / 2 Ready"
          and lk_badge1 == "1 / 2 Ready" and lk_prompt_kept == "Marda has raised an issue. Check ready to move on"
          and lk_closed
          and g.LK_FB_EARLY is False and g.LK_FB_DUE is True
          and lk_fb_ready == 3 and g.LK_AFTER_REMOVE == 0,
          "8ae2. Ready-check link hooks: listener events, linked card from data, owner-only ticks, close, 5 s fallback, inert when removed")

    # 8af. Simple player join / leave presence cards (User onLogin + chat dedup/fallback)
    n_wins_8af = len(wins)
    L.execute("""
      for _, fn in ipairs(USER_HANDLERS["onLogin"] or {}) do
        fn("Player2", true)
      end
      -- Duplicate native system chat line within 3s should be suppressed
      Comm.deliverChatMessage({ font = "systemfont", text = "'Player2' connected" })
      for _, fn in ipairs(USER_HANDLERS["onLogin"] or {}) do
        fn("Player2", false)
      end
      Comm.deliverChatMessage({ font = "systemfont", text = "'Player2' disconnected" })
      -- Fallback if only system chat message arrives
      Comm.deliverChatMessage({ font = "systemfont", text = "Player3 connected" })
    """)
    w_join = wins[n_wins_8af + 1]
    w_left = wins[n_wins_8af + 2]
    w_fb = wins[n_wins_8af + 3]
    check(len(wins) == n_wins_8af + 3
          and w_join._class == "decc_card_presence"
          and w_join.message_text._value == "Player2 joined the server"
          and w_join.message_text._color == "FF1B6E2D"
          and w_join.status_icon._widgets[1]._spec.icon == "poll_check"
          and w_left._class == "decc_card_presence"
          and w_left.message_text._value == "Player2 left the server"
          and w_left.message_text._color == "FF8A3B12"
          and w_left.status_icon._widgets[1]._spec.icon == "poll_negative"
          and w_fb._class == "decc_card_presence"
          and w_fb.message_text._value == "Player3 joined the server",
          "8af. Player join/leave presence cards (onLogin + chat dedup & fallback)")

    # 8ag. In-game User Manual XML validity & /decc manual command
    man_src = scripts["decc_manual.lua"]
    man_xml = man_src.split("[[", 1)[1].split("]]", 1)[0]
    ET.fromstring("<root>" + man_xml + "</root>")
    L.execute("""
      OPENED_WINDOWS = {}
      Interface.openWindow = function(cls, path)
        table.insert(OPENED_WINDOWS, { cls = cls, path = path })
      end
      SLASH["decc"]("decc", "manual")
    """)
    check(len(g.OPENED_WINDOWS) == 1 and g.OPENED_WINDOWS[1].cls == "decc_manual",
          "8ag. In-game User Manual formattedtext XML valid & /decc manual opens decc_manual")

    # 8ah. /emote card with character portrait and 25% opacity character color
    n_wins_8ah = len(wins)
    L.execute("""
      IDENTITY_COLORS["id-00001"] = "2E6FE8"
      Comm.deliverChatMessage({
        mode = "emote",
        sender = "",
        sActorNode = "charsheet.id-00001",
        text = "Rook raises his mug in a toast.",
      })
      Comm.deliverChatMessage({
        mode = "emote",
        sender = "GM",
        text = "The tavern falls silent.",
      })
    """)
    w_em_pc = wins[n_wins_8ah + 1]
    w_em_gm = wins[n_wins_8ah + 2]
    check(w_em_pc._class == "decc_card_emote"
          and w_em_pc._frame == "decc_frame_turn_neutral_open"
          and w_em_pc.bg_tint._visible is True
          and w_em_pc.bg_tint._backColor == "402E6FE8"
          and w_em_pc.avatar_icon._widgets[1]._spec.icon == "portrait_rook_charlist"
          and w_em_pc.emote_text._value == "Rook raises his mug in a toast."
          and w_em_gm._class == "decc_card_emote"
          and w_em_gm._frame == "chatframe_chat"
          and w_em_gm.bg_tint._visible is False
          and w_em_gm.avatar_icon._widgets[1]._spec.icon == "portrait_gm_token",
          "8ah. /emote card renders character portrait + 25% opacity character color tint")

    # 8ai. Automatic non-black character color assignment & /decc shuffle
    L.execute("""
      local curCol = "FF000000"
      local curId = "id-00001"
      UserManager = {
        getIdentityColor = function() return curCol end,
        setIdentityColor = function(sCol)
          curCol = sCol
          IDENTITY_COLORS[curId] = sCol
        end,
      }
      local origGetCurId = User.getCurrentIdentity
      User.getCurrentIdentity = function(sU)
        if sU == nil or sU == "Player1" then return curId end
        return nil
      end

      -- Client activates character with default black -> auto-assigns non-black color
      Session.IsHost = false
      Session.UserName = "Player1"
      for _, fn in ipairs(USER_HANDLERS["onIdentityStateChange"] or {}) do
        fn("id-00001", "Player1", "current", true)
      end
      AUTO_COL_1 = curCol

      -- Activating again when already non-black leaves color untouched
      for _, fn in ipairs(USER_HANDLERS["onIdentityStateChange"] or {}) do
        fn("id-00001", "Player1", "current", true)
      end
      AUTO_COL_KEEP = curCol

      -- Client /decc shuffle forces a different palette color
      SLASH["decc"]("decc", "shuffle")
      SHUFFLED_COL = curCol

      -- Host /decc shuffle broadcasts OOB_SHUFFLE_COLOR to active users AND shuffles GM color
      Session.IsHost = true
      curId = ""
      curCol = "FF000000"
      DeeEmmaChatCards.onTabletopInit()
      GM_AUTO_COL = curCol
      ACTIVE_USERS = { "Player1" }
      local prevOOB = #OOB_SENT
      SLASH["decc"]("decc", "shuffle")
      GM_SHUFFLED_COL = curCol
      HOST_SHUFFLE_OOB = OOB_SENT[#OOB_SENT]
      HAS_HOST_SHUFFLE_OOB = (#OOB_SENT > prevOOB) and (HOST_SHUFFLE_OOB.msg.type == "decc_shuffle_color") and (HOST_SHUFFLE_OOB.msg.sOnlyIfDefault == "0")

      User.getCurrentIdentity = origGetCurId
      UserManager = nil
    """)
    check(g.AUTO_COL_1 != "FF000000" and len(g.AUTO_COL_1) == 8
          and g.AUTO_COL_KEEP == g.AUTO_COL_1
          and g.SHUFFLED_COL != g.AUTO_COL_1 and g.SHUFFLED_COL != "FF000000"
          and g.GM_AUTO_COL != "FF000000" and len(g.GM_AUTO_COL) == 8
          and g.GM_SHUFFLED_COL != g.GM_AUTO_COL and g.GM_SHUFFLED_COL != "FF000000"
          and g.HAS_HOST_SHUFFLE_OOB is True,
          "8ai. Auto-assign non-black character & GM color on join + /decc shuffle")

    # 8aj. 0-dice fixed heal (e.g., Lay On Hands) + untargeted-then-dragged apply banner
    n_wins_8aj = len(wins)
    L.execute("""
      local rSource = { sName = "Auri", sCreatureNode = "charsheet.id-00001", sFaction = "friend" }
      local rRoll = {
        sType = "heal",
        sDesc = "[HEAL] Lay On Hands",
        aDice = {},
        nMod = 5,
      }
      ActionsManager.resolveAction(rSource, nil, rRoll)
      -- Simulate dragged apply banner onto Auri
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "[Heal] Lay On Hands [5]\\n[Auri]\\n-> [Auri]\\n[STATUS: Wounded]",
      })
    """)
    w_loh = wins[n_wins_8aj + 1]
    w_loh.setExpanded(True)
    loh_summary = " ".join(x._text for x in w_loh.summary._widgets.values())
    loh_details = " ".join(x._text for x in w_loh.details._widgets.values())
    check(len(wins) == n_wins_8aj + 1
          and w_loh._class == "decc_card_attack"
          and "Auri" in loh_summary and "heals" in loh_summary
          and "Lay On Hands" in loh_details
          and "Applied: 5" in loh_details
          and w_loh.total_d20._widgets[2]._spec.text == "5"
          and "HEAL" in w_loh.total_d20._widgets[3]._spec.text,
          "8aj. 0-dice fixed heal (Lay On Hands) renders heal card & absorbs dragged apply banner")

    # 8ak. Host auto-apply: FGU posts the [Damage] apply banner INSIDE resolveAction (before our card exists).
    #      Two back-to-back mixed-type rolls at the same target must yield exactly two cards, each with its
    #      own applied total -- no standalone "damage statement" card and no banner stolen by the older card.
    n_wins_8ak = len(wins)
    L.execute("""
      local rSrc = { sName = "Auri", sCTNode = "ct.1", sFaction = "friend" }
      local rTgt = { sName = "Goblin Boss", sCTNode = "ct.4", sFaction = "foe" }
      local function roll(sLabel, nA, nB, nApplied)
        ActionsManager.resolveAction(rSrc, rTgt, {
          sType = "damage", sLabel = sLabel, nMod = 0, _syncEcho = false,
          sDesc = "[DAMAGE] " .. sLabel .. "\\r[TYPE: fire (1d8=" .. nA .. ")]\\r[TYPE: cold (1d6=" .. nB .. ")]",
          aDice = { { type = "d8", result = nA }, { type = "d6", result = nB } },
          _duringResolve = function()
            Comm.deliverChatMessage({ font = "msgfont", text = "[DAMAGE] " .. sLabel .. "\\r[TYPE: fire (1d8=" .. nA .. ")]\\r[TYPE: cold (1d6=" .. nB .. ")]", sender = "Auri" })
            Comm.deliverChatMessage({ font = "msgfont", text = "[Damage] " .. sLabel .. " [" .. nApplied .. "]\\r[Auri]\\r-> [Goblin Boss]\\r[STATUS: Heavy]" })
          end,
        })
      end
      roll("Frostfire", 3, 6, 9)
      roll("Frostfire", 2, 1, 3)
    """)
    new_8ak = [wins[i] for i in range(n_wins_8ak + 1, len(wins) + 1)]
    def details_of(w):
        w.setExpanded(True)
        return " ".join(x._text for x in w.details._widgets.values())
    open_8ak = [w for w in new_8ak if not getattr(w, "_closed", False)]
    check(len(open_8ak) == 2
          and all(w._class == "decc_card_attack" for w in open_8ak)
          and "Applied: 9" in details_of(open_8ak[0])
          and "Applied: 3" in details_of(open_8ak[1]),
          "8ak. Host auto-apply banner during resolveAction absorbs into its own card (no duplicate, no theft)")

    # 8al. Player-client order: native roll line, then apply banner, then our card OOB from the host.
    n_wins_8al = len(wins)
    L.execute("""
      local origHost = Session.IsHost
      Session.IsHost = false
      Comm.deliverChatMessage({ font = "msgfont", sender = "Auri", text = "[DAMAGE] Frostfire\\r[TYPE: fire (1d8=4)]\\r[TYPE: cold (1d6=2)]" })
      Comm.deliverChatMessage({ font = "msgfont", text = "[Damage] Frostfire [6]\\r[Auri]\\r-> [Goblin Boss]" })
      OOB_HANDLERS["decc_action_card"]({
        type = "decc_action_card", sCategory = "damage", sRollType = "damage", sSender = "Auri",
        sTarget = "Goblin Boss", sLabel = "Frostfire", sRawDesc = "[DAMAGE] Frostfire\\r[TYPE: fire (1d8=4)]\\r[TYPE: cold (1d6=2)]",
        sExpr = "1d8+1d6", sTotal = "6", sMod = "0", sShowResult = "1", sDieCount = "2",
        sDie1Type = "d8", sDie1Val = "4", sDie2Type = "d6", sDie2Val = "2",
      })
      Session.IsHost = origHost
    """)
    open_8al = [wins[i] for i in range(n_wins_8al + 1, len(wins) + 1) if not getattr(wins[i], "_closed", False)]
    check(len(open_8al) == 1
          and open_8al[0]._class == "decc_card_attack"
          and "Applied: 6" in details_of(open_8al[0]),
          "8al. Client order (roll line -> banner -> card OOB) folds banner into its own card")

    # 8am. Client-side / 5E Reactions deferred attack HIT/MISS enrichment
    n_wins_8am = len(wins)
    L.execute("""
      local origHost = Session.IsHost
      Session.IsHost = false
      OOB_HANDLERS["decc_attack_card"]({
        type = "decc_attack_card", sCategory = "attack", sRollType = "attack",
        sSender = "Brumple Nightbloom", sTarget = "Aberrant Cultist", sLabel = "Dagger",
        sRange = "M", sRawDesc = "[ATTACK (M)] Dagger [MOD:DEX]",
        sExpr = "d20+5", sTotal = "10", sMod = "5", sResult = "", sShowResult = "1",
        sDieCount = "1", sDie1Type = "d20", sDie1Val = "5",
      })
      OOB_HANDLERS["decc_attack_card"]({
        type = "decc_attack_card", sCategory = "attack", sRollType = "attack",
        sSender = "Brumple Nightbloom", sTarget = "Aberrant Cultist", sLabel = "Dagger",
        sRange = "M", sRawDesc = "[ATTACK (M)] Dagger [MOD:DEX]",
        sExpr = "d20+5", sTotal = "21", sMod = "5", sResult = "", sShowResult = "1",
        sDieCount = "1", sDie1Type = "d20", sDie1Val = "16",
      })
      -- Host / 5E Reactions delivers the [Attack (M)] apply banners to chat
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "[Attack (M)] Dagger [10]\\n[Brumple Nightbloom]\\n-> [Aberrant Cultist]\\n[MISS]",
      })
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "[Attack (M)] Dagger [21]\\n[Brumple Nightbloom]\\n-> [Aberrant Cultist]\\n[HIT]",
      })
      -- Also verify [EFFECTS]-adjusted attack where card total (22) differs from banner [18]
      OOB_HANDLERS["decc_attack_card"]({
        type = "decc_attack_card", sCategory = "attack", sRollType = "attack",
        sSender = "Brumple Nightbloom", sTarget = "Aberrant Cultist", sLabel = "Dagger",
        sRange = "M", sRawDesc = "[ATTACK (M)] Dagger [MOD:DEX] [EFFECTS]",
        sExpr = "2d20+5", sTotal = "22", sMod = "5", sResult = "", sShowResult = "1",
        sDieCount = "2", sDie1Type = "d20", sDie1Val = "13", sDie2Type = "d20", sDie2Val = "4", sDie2Drop = "1",
      })
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "[Attack (M)] Dagger [18]\\n[Brumple Nightbloom]\\n-> [Aberrant Cultist]\\n[HIT]",
      })
      Session.IsHost = origHost
    """)
    w_atk_miss = wins[n_wins_8am + 1]
    w_atk_hit = wins[n_wins_8am + 2]
    w_atk_eff = wins[n_wins_8am + 3]
    check(len(wins) == n_wins_8am + 3
          and w_atk_miss._class == "decc_card_attack"
          and w_atk_miss.total_d20._widgets[3]._spec.text == "MISS"
          and w_atk_hit._class == "decc_card_attack"
          and w_atk_hit.total_d20._widgets[3]._spec.text == "HIT"
          and w_atk_eff._class == "decc_card_attack"
          and w_atk_eff.total_d20._widgets[3]._spec.text == "HIT",
          "8am. Client-side / 5E Reactions deferred attack banner enriches card with HIT & MISS (incl. [EFFECTS] total diff)")

    # 8an. Rapid MISS -> HIT with [EFFECTS] total mismatch must NOT overwrite stamped MISS card
    n_wins_8an = len(wins)
    L.execute("""
      local origHost = Session.IsHost
      Session.IsHost = false
      -- Attack 1: already stamped MISS (total 15)
      OOB_HANDLERS["decc_attack_card"]({
        type = "decc_attack_card", sCategory = "attack", sRollType = "attack",
        sSender = "Arya", sTarget = "Treant", sLabel = "Shortbow, +2",
        sRange = "R", sRawDesc = "[ATTACK (R)] Shortbow, +2 [MOD:DEX]",
        sExpr = "d20+9", sTotal = "15", sMod = "9", sResult = "miss", sShowResult = "1",
        sDieCount = "1", sDie1Type = "d20", sDie1Val = "6",
      })
      -- Attack 2 banner arrives with mismatched total [18] before/without card 2 resolved (must NOT retcon Attack 1!)
      Comm.deliverChatMessage({
        font = "systemfont",
        text = "[Attack (R)] Shortbow, +2 [18]\\n[Arya]\\n-> [Treant]\\n[HIT]",
      })
      Session.IsHost = origHost
    """)
    w_rapid_1 = wins[n_wins_8an + 1]
    check(w_rapid_1._class == "decc_card_attack"
          and w_rapid_1.total_d20._widgets[3]._spec.text == "MISS",
          "8an. Mismatched-total [HIT] banner does NOT overwrite already-stamped MISS card")

    # 9. Always nil return from onReceiveMessage
    all_nil = all(bool(x) for x in g.RECEIVE_RESULTS.values())
    check(all_nil, "9. onReceiveMessage returned nil on every message")


if __name__ == "__main__":
    test_xml()
    test_lua()
    print(f"\n{len(failures)} failure(s)")
    sys.exit(1 if failures else 0)

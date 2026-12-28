local MAG_STACK = 250
local MAG_IDS = { [5638] = true }
local BEDROCK = 8
local SONG_TYPE = 28
local CW_SKIP = { [0] = true, [6] = true, [8] = true }
local FIND_MAX = 60
local REC_MAX = 5000
local REC_SHOW = 40
local NEED_SHOW = 40
local FILE_MAX = 900000
local UI_FLUSH_MS = 150
local INV_CACHE_MS = 60
local DEFAULT_MOVE_DELAY_MS = 100
local ANTIMISS_TRIES = 10
local PNB_CHECK_MS = 3000

local CHEAT_PREFIX =
    "check_autofarm|1|\ncheck_bfg|1|\ncheck_autobuff|1|\ncheck_autoremote|1|\n" ..
    "check_autospam|0|\ncheck_autopull|0|\ncheck_autoplace|0|\ncheck_antibounce|0|\n" ..
    "check_modfly|0|\ncheck_speed|0|\ncheck_gravity|0|\ncheck_aimbot|0|\n" ..
    "check_lonely|"
local CHEAT_MID = "|\ncheck_fastdrop|0|\ncheck_fastwheel|0|\ncheck_gems|"
local CHEAT_SUFFIX = "|\ncheck_ignoreo|0|\ncheck_ignoref|0|"

local CHEAT_ALL_OFF =
    "check_autofarm|0|\ncheck_bfg|0|\ncheck_autobuff|0|\ncheck_autoremote|0|\n" ..
    "check_autospam|0|\ncheck_autopull|0|\ncheck_autoplace|0|\ncheck_antibounce|0|\n" ..
    "check_modfly|0|\ncheck_speed|0|\ncheck_gravity|0|\ncheck_aimbot|0|\n" ..
    "check_lonely|0|\ncheck_fastdrop|0|\ncheck_fastwheel|0|\ncheck_gems|0|\n" ..
    "check_ignoreo|0|\ncheck_ignoref|0|"

-- GLOBAL DIALOG BLOCK
local blockAllDialogRequests = false

local function Log(msg)
    if type(LogToConsole) == "function" then
        pcall(LogToConsole, tostring(msg))
    end
end

-- SHARED HELPERS

local function Trim(s)
    local t = tostring(s or ""):gsub("^%s+", "")
    return (t:gsub("%s+$", ""))
end

local function NowMs()
    if Script and type(Script.GetTime) == "function" then
        local ok, t = pcall(Script.GetTime)
        if ok and type(t) == "number" then return t end
    end
    return os.clock() * 1000
end

local cachedWorldName = ""

local function SafeWorld()
    if type(GetWorld) ~= "function" then return nil end
    local ok, w = pcall(GetWorld)
    if ok and type(w) == "table" and w.name and w.name ~= "" then
        cachedWorldName = tostring(w.name)
        return w
    end
    return nil
end

local function SafeTile(x, y)
    if type(GetTile) ~= "function" then return nil end
    local ok, t = pcall(GetTile, x, y)
    return ok and t or nil
end

local function MagExtraAmount(x, y)
    local t = SafeTile(x, y)
    local e = t and t.extra
    if type(e) ~= "table" then return nil end

    local mag = e.magplant
    if type(mag) == "table" then
        local amt = tonumber(mag.amount or mag.count)
        if amt ~= nil then return amt end
    end
    if type(e.count) == "number" or type(e.amount) == "number" then
        return tonumber(e.count or e.amount)
    end
    if type(e.sucking) == "boolean" and type(e.itemid) == "number" and e.itemid > 0 then
        return (tonumber(e.count) or 0) > 0 and tonumber(e.count) or 1
    end
    return nil
end

local invCache, invCacheAt = {}, -1e9

local function InventoryMap(force)
    local now = NowMs()
    if not force and (now - invCacheAt) < INV_CACHE_MS then
        return invCache
    end

    local map = {}
    if type(GetInventory) == "function" then
        local ok, inv = pcall(GetInventory)
        if ok and type(inv) == "table" then
            for i = 1, #inv do
                local it = inv[i]
                local id = tonumber(it.id or it.itemid or 0) or 0
                local amt = tonumber(it.amount or it.count or 0) or 0
                if id > 0 then
                    map[id] = (map[id] or 0) + amt
                end
            end
        end
    end

    invCache = map
    invCacheAt = now
    return map
end

local function Count(id)
    if not id or id <= 0 then return 0 end
    return InventoryMap()[id] or 0
end

local function SendDialog(name, fields)
    if type(SendPacket) == "function" then
        local body = "action|dialog_return\ndialog_name|" .. name
        if fields and fields ~= "" then
            body = body .. "\n" .. fields
        end
        pcall(SendPacket, 2, body)
    end
end

local function SafeLocal()
    if type(GetLocal) ~= "function" then return nil end
    local ok, me = pcall(GetLocal)
    if ok and type(me) == "table" and me.pos and me.netid ~= -1 then return me end
    return nil
end

local function GoPath(t, s, v, x, y)
    if not SafeWorld() then return end
    local wx, wy = x * 32, y * 32

    if type(SendPacketRaw) == "function" then
        pcall(SendPacketRaw, false, {
            type = t, state = s, value = v,
            px = x, py = y, x = wx, y = wy, extrasize = 0
        })
    end

    if t == nil and type(SendVariantList) == "function" then
        local me = SafeLocal()
        pcall(SendVariantList, { [0] = "OnSetPos", [1] = { x = wx, y = wy } }, me and me.netid or -1)
    end
end

local function WrenchMag(x, y)
    if type(SendPacketRaw) == "function" then
        pcall(SendPacketRaw, false, {
            type = 3, value = 32, px = x, py = y, x = x * 32, y = y * 32, extrasize = 0
        })
    end
end

local function WithdrawMag(x, y)
    SendDialog("magplant_edit", "x|" .. x .. "|\ny|" .. y .. "|\nbuttonClicked|withdraw")
end

local function GetMagRemote(x, y)
    SendDialog("magplant_edit", "x|" .. x .. "|\ny|" .. y .. "|\nbuttonClicked|getRemote")
end

local function WarpWorld(worldName, alive)
    local target = Trim(worldName)
    if target == "" or type(SendPacket) ~= "function" then return false end

    pcall(SendPacket, 3, "action|join_request\nname|" .. target .. "\ninvitedWorld|0")
    local deadline = NowMs() + 9000
    while (not alive or alive()) and NowMs() < deadline do
        local w = SafeWorld()
        if w and tostring(w.name):lower() == target:lower() then
            return true
        end
        Sleep(150)
    end
    local w = SafeWorld()
    return w and tostring(w.name):lower() == target:lower() or false
end

-- UI SAFE WRAPPERS

local function UISafe(fnName, ...)
    local fn = UI and UI[fnName]
    if type(fn) ~= "function" then return false, nil end
    return pcall(fn, ...)
end

-- CHEAT TOGGLES

local pnbCheatsActive = false

local function DisableAllCheats()
    pnbCheatsActive = false
    SendDialog("cheats", CHEAT_ALL_OFF)
end

local function SetCheatFlags(lonely, gems)
    local l = lonely and "1" or "0"
    local g = gems and "1" or "0"
    SendDialog("cheats", CHEAT_PREFIX .. l .. CHEAT_MID .. g .. CHEAT_SUFFIX)
    pnbCheatsActive = true
end

local function SetFastDropCheat(enabled)
    local v = enabled and "1" or "0"
    SendDialog(
        "cheats",
        "check_autofarm|0|\ncheck_bfg|0|\ncheck_autobuff|0|\ncheck_autoremote|0|\n" ..
        "check_autospam|0|\ncheck_autopull|0|\ncheck_autoplace|0|\ncheck_antibounce|0|\n" ..
        "check_modfly|0|\ncheck_speed|0|\ncheck_gravity|0|\ncheck_aimbot|0|\n" ..
        "check_lonely|0|\ncheck_fastdrop|" .. v ..
        "\ncheck_fastwheel|0|\ncheck_gems|0|\ncheck_ignoreo|0|\ncheck_ignoref|0|"
    )
end

local function DropItem(id)
    local itemId = tonumber(id) or 0
    if itemId <= 0 or type(SendPacket) ~= "function" then return end
    pcall(SendPacket, 2, "action|drop\n|itemID|" .. itemId .. "|")
end

local itemNames, itemTypes = {}, {}

local function ItemById(id)
    if type(GetItemInfo) ~= "function" then return nil end
    local ok, info = pcall(GetItemInfo, id)
    if ok and type(info) == "table" and info.id and info.id ~= 0 then return info end
    return nil
end

local function ItemName(id)
    local cached = itemNames[id]
    if cached then return cached end
    local n = "Item " .. tostring(id)
    local info = ItemById(id)
    if info and info.name and info.name ~= "" then n = info.name end
    itemNames[id] = n
    return n
end

local function ItemType(id)
    local cached = itemTypes[id]
    if cached ~= nil then return cached end
    local t = -1
    local info = ItemById(id)
    if info and info.type then t = info.type end
    itemTypes[id] = t
    return t
end

-- CHEATER BUFF TRACKER

local cheaterTracker = { expiresAtMs = 0 }

local function CleanGTText(s)
    local t = tostring(s or "")
    t = t:gsub("``", "")
    t = t:gsub("`.?", "")
    return t
end

local function ParseCheaterSeconds(text)
    local clean = CleanGTText(text)
    local block = clean:match("[Cc]heater%s*%b()")
    if not block then return nil end
    local h = tonumber(block:match("(%d+)%s*hours?")) or 0
    local m = tonumber(block:match("(%d+)%s*mins?")) or 0
    local s = tonumber(block:match("(%d+)%s*secs?")) or 0
    local total = h * 3600 + m * 60 + s
    return total > 0 and total or 0
end

local function UpdateCheaterTrackerFromDialog(dialogText)
    if type(dialogText) ~= "string" then return false end
    if not dialogText:find("add_label_with_icon|small|", 1, true) then return false end
    local sec = ParseCheaterSeconds(dialogText)
    if sec ~= nil then
        cheaterTracker.expiresAtMs = NowMs() + (sec * 1000)
        return true
    end
    if dialogText:find("Active effects:", 1, true) then
        cheaterTracker.expiresAtMs = 0
        return true
    end
    return false
end

local function HasCheaterBuff()
    return NowMs() < cheaterTracker.expiresAtMs
end

local function EnsureCheaterBuff(alive)
    if HasCheaterBuff() then return true end
    local me = SafeLocal()
    if not me or type(SendPacket) ~= "function" then return false end

    pcall(SendPacket, 2, "action|wrench\n|netid|" .. tostring(me.netid) .. "|")
    local deadline = NowMs() + 1800
    while (not alive or alive()) and NowMs() < deadline do
        if HasCheaterBuff() then return true end
        Sleep(100)
    end

    SendDialog("buycheat", "")
    deadline = NowMs() + 1800
    while (not alive or alive()) and NowMs() < deadline do
        if HasCheaterBuff() then return true end
        Sleep(100)
    end
    return HasCheaterBuff()
end

local function SafeAddHook(eventName, id, fn)
    if type(AddHook) == "function" then
        local ok, err = pcall(AddHook, eventName, id, fn)
        if not ok then Log("AddHook " .. eventName .. " failed: " .. tostring(err)) end
    end
end

-- UI STATE

local job = { name = nil, stop = false }
local cmdq = {}
local onClick = {}
local onChange = {}
local pendingUI = {}
local flushers = {}
local lastFlush = 0

local function UIQueue(id, props)
    local p = pendingUI[id]
    if not p then
        p = {}
        pendingUI[id] = p
    end
    for k, v in pairs(props) do p[k] = v end
end

local function SetText(id, text)
    UIQueue(id, { text = tostring(text) })
end

local function FlushUI(force)
    local now = NowMs()
    if not force and (now - lastFlush) < UI_FLUSH_MS then return end
    lastFlush = now

    for i = 1, #flushers do
        pcall(flushers[i])
    end

    for id, props in pairs(pendingUI) do
        UISafe("Set", id, props)
        pendingUI[id] = nil
    end
end

local function Nap(ms)
    if type(Sleep) == "function" then pcall(Sleep, ms) end
    FlushUI(false)
end

local function UIValue(id)
    local ok, c = UISafe("Get", id)
    return ok and type(c) == "table" and c.value or nil
end

local function UIBool(id)
    local v = UIValue(id)
    return v == true or v == 1
end

local function UIText(id)
    return Trim(UIValue(id))
end

local function UINum(id, default, min)
    local n = tonumber(UIValue(id)) or default
    if min and n < min then n = min end
    return math.floor(n)
end

local Refresh

local function JobAlive(name)
    return function() return job.name == name and not job.stop end
end

local function StartJob(name, fn)
    job.name, job.stop = name, false
    Refresh()

    local ok, err = pcall(fn, JobAlive(name))
    if not ok then
        Nap(0)
        Log(name .. " error: " .. tostring(err))
    end

    if name == "AutoPNB" then
        pcall(DisableAllCheats)
    end

    job.name, job.stop = nil, false
    Refresh()
end

local function StopJob()
    if job.name == "AutoPNB" then
        pcall(DisableAllCheats)
    end
    if job.name then job.stop = true end
end

local function Cmd(fn)
    return function()
        if job.name then
            Log("Busy: stop the running task first.")
            return
        end
        cmdq[#cmdq + 1] = fn
    end
end

-- MAGPLANT HELPER

local pendingVariant = nil
local probeResult = nil
local isProbingMag = false
local magQueue = {}

local function StripColors(s)
    return (tostring(s or ""):gsub("`.", ""))
end

local function IsMagDialogText(text)
    if type(text) ~= "string" then return false end
    return text:find("suckitall", 1, true) ~= nil or text:find("itemsucker_block", 1, true) ~= nil
end

local function ResolveItemId(name, icons)
    if name and name ~= "" then
        local lname = name:lower()
        for i = 1, #icons do
            local id = icons[i]
            local info = ItemById(id)
            if info and info.name and info.name:lower() == lname then return id end
        end
        local info = ItemById(name)
        if info then return info.id end
    end

    for i = #icons, 1, -1 do
        local id = icons[i]
        if not MAG_IDS[id] then return id end
    end
    return 0
end

local function ParseMagDialog(text)
    if not IsMagDialogText(text) then return nil end

    local clean = StripColors(text)
    local amount, name = clean:match("contains%s+(%d+)%s+(.-)%.|")
    amount = tonumber(amount) or tonumber(clean:match("Stock:%s*(%d+)")) or 0

    local icons = {}
    for id in text:gmatch("|left|(%d+)|") do
        icons[#icons + 1] = tonumber(id)
    end

    local x = text:match("embed_data|x|(%-?%d+)") or text:match("embed_data|tilex|(%-?%d+)") or text:match("tilex|(%-?%d+)")
    local y = text:match("embed_data|y|(%-?%d+)") or text:match("embed_data|tiley|(%-?%d+)") or text:match("tiley|(%-?%d+)")
    local tx, ty = tonumber(x), tonumber(y)
    if not tx or not ty then return nil end

    return {
        x = tx, y = ty, amount = amount,
        itemId = ResolveItemId(name, icons), name = name or ""
    }
end

local function OnMagVariant(v)
    if type(v) == "table" and v[0] == "OnDialogRequest" then
        local text = tostring(v[1] or "")
        UpdateCheaterTrackerFromDialog(text)

        if IsMagDialogText(text) then
            if isProbingMag then
                local ok, info = pcall(ParseMagDialog, text)
                if ok and info then probeResult = info end
            else
                pendingVariant = text
            end
        end
        if blockAllDialogRequests then return true end
    end
    return false
end

local function ProcessPendingVariant(allowEnqueue)
    if not pendingVariant then return nil end
    local text = pendingVariant
    pendingVariant = nil

    local ok, info = pcall(ParseMagDialog, text)
    if not ok then
        Log("MagInfoWrench error: " .. tostring(info))
        return nil
    end
    if not info then return nil end

    Log("Mag X = " .. info.x)
    Log("Mag Y = " .. info.y)
    Log("Mag Amount = " .. info.amount)
    Log("Mag ItemId = " .. info.itemId)

    if allowEnqueue and job.name == "AutoRetriveMag" and info.amount > 0 then
        magQueue[#magQueue + 1] = info
    end
    return info
end

local function CheckMagHasItems(mx, my, fallbackAmount, alive)
    probeResult = nil
    isProbingMag = true
    WrenchMag(mx, my)

    local deadline = NowMs() + 900
    while alive() and NowMs() < deadline do
        local res = probeResult
        if res and res.x == mx and res.y == my then break end
        Nap(35)
    end
    isProbingMag = false

    local res = probeResult
    probeResult = nil
    if res and res.x == mx and res.y == my then
        return res.amount > 0, res.amount, "wrench"
    end

    local tileAmt = MagExtraAmount(mx, my)
    if tileAmt ~= nil then return tileAmt > 0, tileAmt, "tile" end
    return fallbackAmount > 0, fallbackAmount, "est"
end

-- MOVEMENT

local function MoveToPos(x, y, alive, stepDelayMs)
    local me = SafeLocal()
    if not me or not SafeWorld() then return false end
    local iX = math.floor(me.pos.x / 32)
    local iY = math.floor(me.pos.y / 32)
    if iX == x and iY == y then return false end

    local d = stepDelayMs or DEFAULT_MOVE_DELAY_MS
    local function Step(px, py)
        GoPath(3, 1, 0, px, py)
        GoPath(nil, nil, nil, px, py)
        Nap(d)
    end

    local distY = y - iY
    if distY > 1 then
        for _ = 1, math.floor(distY) do
            if alive and not alive() then return true end
            iY = iY + 1
            Step(iX, iY)
        end
    elseif distY < -1 then
        for _ = 1, math.floor(-distY) do
            if alive and not alive() then return true end
            iY = iY - 1
            Step(iX, iY)
        end
    end

    local distX = x - iX
    if distX > 1 then
        for _ = 1, math.floor(distX) do
            if alive and not alive() then return true end
            iX = iX + 1
            Step(iX, iY)
        end
    elseif distX < -1 then
        for _ = 1, math.floor(-distX) do
            if alive and not alive() then return true end
            iX = iX - 1
            Step(iX, iY)
        end
    end

    Step(x, y)
    return true
end

-- TAB REGISTRY

local tabs = {}
local mainTools = {}

local function RegisterTab(def)
    tabs[#tabs + 1] = def
end

local function RegisterMainTool(def)
    mainTools[#mainTools + 1] = def
end

Refresh = function()
    for i = 1, #tabs do
        local r = tabs[i].refresh
        if r then
            local ok, err = pcall(r)
            if not ok then Log("Refresh error (" .. tostring(tabs[i].id) .. "): " .. tostring(err)) end
        end
    end
    FlushUI(true)
end

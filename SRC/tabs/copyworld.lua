-- COPY WORLD TAB

local cw = {
    done = 0, total = 0, step = "Idle", label = "",
    need = {}, missing = {}, delay = 100, moveDelay = DEFAULT_MOVE_DELAY_MS, keepBg = true,
    unconfirmed = {}, unconfLogged = 0
}

local function CwStep(text)
    cw.step = text
    SetText("cw_step", "Step: " .. text)
end

local function CwStatus(text) SetText("cw_status", text) end

local function CwProgress()
    local frac = (cw.total > 0) and math.min(1, cw.done / cw.total) or 0
    UIQueue("cw_prog", { value = frac, text = cw.done .. " / " .. cw.total })
end

local function WorldFileName(name)
    return "FinnaWorld_" .. tostring(name):gsub("[^%w_%-]", "_"):sub(1, 100)
end

local function BuildNeed(tiles)
    local fgc, bgc, list = {}, {}, {}
    for i = 1, #tiles do
        local t = tiles[i]
        if t.fg ~= 0 then fgc[t.fg] = (fgc[t.fg] or 0) + 1 end
        if t.bg ~= 0 then bgc[t.bg] = (bgc[t.bg] or 0) + 1 end
    end
    for id, n in pairs(fgc) do list[#list + 1] = { id = id, name = ItemName(id), kind = "FG", count = n } end
    for id, n in pairs(bgc) do list[#list + 1] = { id = id, name = ItemName(id), kind = "BG", count = n } end
    table.sort(list, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.name < b.name
    end)
    return list
end

local function NeedText(list)
    if #list == 0 then return "Copy a world or press Show required items" end
    local inv = InventoryMap(true)
    local out = {}
    for i = 1, #list do
        if i > NEED_SHOW then
            out[#out + 1] = "... and " .. (#list - NEED_SHOW) .. " more (see console)"
            break
        end
        local n = list[i]
        out[#out + 1] = "[" .. n.kind .. "] " .. n.name .. " (" .. n.id .. ")  need " .. n.count .. " / inv " .. (inv[n.id] or 0)
    end
    return table.concat(out, "\n")
end

local function LogNeed(list, title)
    Log(title)
    for i = 1, #list do
        local n = list[i]
        Log("[" .. n.kind .. "] " .. n.name .. " (" .. n.id .. ") x" .. n.count)
    end
    if #list == 0 then Log("(nothing to place)") end
end

local function ParseWorld(content)
    local tiles, first = {}, true
    for line in content:gmatch("[^\n]+") do
        if first then
            first = false
            if not line:find("^FINNAWORLD1|") then return nil, "Invalid world file." end
        else
            local y, rest = line:match("^(%d+)|(.*)$")
            if y then
                y = tonumber(y)
                for x1, x2, fg, bg in rest:gmatch("(%d+)%-?(%d*):(%-?%d+):(%-?%d+)") do
                    x1 = tonumber(x1)
                    x2 = (x2 ~= "") and tonumber(x2) or x1
                    fg, bg = tonumber(fg), tonumber(bg)
                    for x = x1, x2 do
                        tiles[#tiles + 1] = { x = x, y = y, fg = fg, bg = bg }
                    end
                end
            end
        end
    end
    return tiles
end

local function LoadWorldFile(name)
    if type(LoadTextFile) ~= "function" then return nil, "LoadTextFile not available." end
    local fname = WorldFileName(name)
    local ok, content, err = pcall(LoadTextFile, fname)
    if not ok or not content then
        return nil, "File not found: " .. fname .. " (" .. tostring(err or content) .. ")"
    end
    return ParseWorld(content)
end

local function CopyJob(song)
    return function(alive)
        cw.done, cw.total = 0, 0
        CwStatus("")
        local w = SafeWorld()
        if not w then
            CwStatus("World not found.")
            return
        end

        CwStep(song and "Scanning songs (zigzag)" or "Reading tiles (zigzag)")
        cw.total = w.height
        local lines = { "FINNAWORLD1|" .. w.name .. "|" .. w.width .. "|" .. w.height }
        local tiles = {}

        for y = 0, w.height - 1 do
            if not alive() then
                CwStep("Idle")
                CwStatus("Copy stopped.")
                return
            end

            local byX = {}
            if Client and type(Client.GetTiles) == "function" then
                local ok, row = pcall(Client.GetTiles, 0, y, w.width, 1)
                if ok and type(row) == "table" then
                    for i = 1, #row do
                        local t = row[i]
                        byX[t.x] = t
                    end
                end
            end

            local rowTiles = {}
            local leftToRight = (y % 2 == 0)
            local xStart = leftToRight and 0 or (w.width - 1)
            local xEnd = leftToRight and (w.width - 1) or 0
            local xStep = leftToRight and 1 or -1

            for x = xStart, xEnd, xStep do
                local t = byX[x]
                local fg, bg = 0, 0
                if t then fg, bg = t.fg or 0, t.bg or 0 end
                if fg == BEDROCK then
                    fg, bg = 0, 0
                elseif song then
                    fg = 0
                    if bg ~= 0 and ItemType(bg) ~= SONG_TYPE then bg = 0 end
                elseif CW_SKIP[fg] then
                    fg = 0
                end
                if fg ~= 0 or bg ~= 0 then
                    local tileEntry = { x = x, y = y, fg = fg, bg = bg }
                    tiles[#tiles + 1] = tileEntry
                    rowTiles[#rowTiles + 1] = tileEntry
                end
            end

            if #rowTiles > 0 then
                table.sort(rowTiles, function(a, b) return a.x < b.x end)
                local runs, cur = {}, nil
                for i = 1, #rowTiles do
                    local rt = rowTiles[i]
                    if cur and cur.fg == rt.fg and cur.bg == rt.bg and cur.x2 == rt.x - 1 then
                        cur.x2 = rt.x
                    else
                        cur = { x1 = rt.x, x2 = rt.x, fg = rt.fg, bg = rt.bg }
                        runs[#runs + 1] = cur
                    end
                end
                local parts = {}
                for i = 1, #runs do
                    local r = runs[i]
                    local span = (r.x1 == r.x2) and tostring(r.x1) or (r.x1 .. "-" .. r.x2)
                    parts[i] = span .. ":" .. r.fg .. ":" .. r.bg
                end
                lines[#lines + 1] = y .. "|" .. table.concat(parts, ",")
            end

            cw.done = y + 1
            CwProgress()
            if y % 5 == 0 then Nap(0) end
        end

        if song and #tiles == 0 then
            CwStatus("No song tiles (item type 28) found in this world.")
            CwStep("Idle")
            return
        end

        CwStep("Saving file")
        local content = table.concat(lines, "\n")
        if #content > FILE_MAX then
            CwStatus("World is too large to save (" .. #content .. " bytes).")
            CwStep("Idle")
            return
        end

        local fileName = song and (tostring(w.name) .. "_song") or tostring(w.name)
        local fname = WorldFileName(fileName)
        local ok, saved, err = pcall(SaveTextFile, fname, content)
        if not ok or not saved then
            CwStatus("Cannot save file: " .. tostring(err or saved))
        else
            local msg = "Saved " .. #tiles .. (song and " song tiles as " or " tiles as ") .. fname .. " (" .. #content .. " bytes)."
            UIQueue("cw_file", { value = fileName })
            CwStatus(msg)
            Log(msg)
            cw.need = BuildNeed(tiles)
            LogNeed(cw.need, "Required items to render " .. fileName .. ":")
            SetText("cw_need", NeedText(cw.need))
        end
        CwStep("Idle")
    end
end

local function EnsureItem(id, alive)
    if Count(id) > 0 then return true end
    if cw.missing[id] then return false end
    cw.missing[id] = true
    Log("Missing " .. ItemName(id) .. " (" .. id .. "): not in inventory, skipping its tiles.")
    return false
end

local function PlaceTile(x, y, id, kind, width, alive)
    local sx, sy = x, y - 1
    if y <= 0 then
        sx, sy = ((x + 1 <= width - 1) and (x + 1) or (x - 1)), y
    end
    local d = cw.delay
    if MoveToPos(sx, sy, alive, cw.moveDelay) then Nap(150) end
    if not alive() or type(SendPacketRaw) ~= "function" then return false, 0 end

    local sxPos, syPos = sx * 32, sy * 32
    pcall(SendPacketRaw, false, { state = 32, px = sx, py = sy, x = sxPos, y = syPos, extrasize = 0 })
    Nap(d)

    local tries = 0
    while alive() do
        tries = tries + 1
        pcall(SendPacketRaw, false, { type = 3, value = id, px = x, py = y, x = sxPos, y = syPos, extrasize = 0 })
        Nap(d)

        local cur = SafeTile(x, y)
        if cur and cur[kind] == id then return true, tries end
        if tries >= ANTIMISS_TRIES or Count(id) <= 0 then break end
    end
    return false, tries
end

local function RenderPass(tiles, kind, width, height, alive)
    local placed = 0
    for i = 1, #tiles do
        if not alive() then return placed end
        local t = tiles[i]
        local id = t[kind]
        if id ~= 0 and t.x < width and t.y < height then
            local cur = SafeTile(t.x, t.y)
            local blocked = kind == "bg" and cw.keepBg and cur and (cur.bg or 0) ~= 0
            if cur and not blocked and cur[kind] ~= id and EnsureItem(id, alive) then
                local ok, tries = PlaceTile(t.x, t.y, id, kind, width, alive)
                local key = t.x .. "," .. t.y .. "," .. kind
                if ok then
                    placed = placed + 1
                    cw.unconfirmed[key] = nil
                elseif alive() then
                    cw.unconfirmed[key] = true
                    if cw.unconfLogged < 20 then
                        cw.unconfLogged = cw.unconfLogged + 1
                        Log("Not confirmed after " .. tries .. " tries: " .. ItemName(id) .. " at " .. t.x .. "," .. t.y)
                    end
                end
            end
        end
        cw.done = i
        CwProgress()
    end
    return placed
end

local function RenderJob(alive)
    cw.done, cw.total = 0, 0
    cw.missing, cw.unconfirmed, cw.unconfLogged = {}, {}, 0
    CwStatus("")

    local name = UIText("cw_file")
    local tiles, err = LoadWorldFile(name)
    if not tiles then
        CwStatus(err)
        return
    end
    local world = SafeWorld()
    if not world then
        CwStatus("World not found.")
        return
    end

    cw.need = BuildNeed(tiles)
    LogNeed(cw.need, "Required items to render " .. name .. ":")
    SetText("cw_need", NeedText(cw.need))

    table.sort(tiles, function(a, b)
        if a.y ~= b.y then return a.y > b.y end
        if a.y % 2 == 0 then return a.x < b.x end
        return a.x > b.x
    end)

    cw.total = #tiles
    local placed = { bg = 0, fg = 0 }
    local passes = {
        { kind = "bg", label = "Placing background (zigzag)" },
        { kind = "fg", label = "Placing foreground (zigzag)" }
    }

    for i = 1, #passes do
        if not alive() then break end
        local p = passes[i]
        cw.label = p.label
        CwStep(cw.label)
        cw.done = 0
        placed[p.kind] = RenderPass(tiles, p.kind, world.width, world.height, alive)
    end

    if alive() then
        local unconfirmed = 0
        for _ in pairs(cw.unconfirmed) do unconfirmed = unconfirmed + 1 end
        local note = (unconfirmed > 0) and (" " .. unconfirmed .. " tile(s) not confirmed.") or ""
        local msg = "Done. Placed " .. placed.bg .. " background and " .. placed.fg .. " foreground." .. note
        CwStatus(msg)
        Log(msg)
    else
        CwStatus("Render stopped.")
    end
    CwStep("Idle")
end

local function ShowNeedJob()
    local name = UIText("cw_file")
    local tiles, err = LoadWorldFile(name)
    if tiles then
        cw.need = BuildNeed(tiles)
        LogNeed(cw.need, "Required items to render " .. name .. ":")
        SetText("cw_need", NeedText(cw.need))
        CwStatus(#cw.need .. " item type(s) needed.")
    else
        CwStatus(err)
    end
end

local function DeleteWorldJob()
    local name = UIText("cw_file")
    if type(DeleteTextFile) ~= "function" then
        CwStatus("DeleteTextFile not available.")
        return
    end
    local fname = WorldFileName(name)
    local ok, deleted, err = pcall(DeleteTextFile, fname)
    CwStatus((ok and deleted) and ("Deleted " .. fname) or ("Cannot delete: " .. tostring(err or deleted)))
end

RegisterTab({
    id = "t_copy",
    text = "Copy World",
    build = function()
        UISafe("Text", "cw_world", { text = "Current world: -" })
        UISafe("Input", "cw_file", { text = "World file name", value = "" })
        UISafe("Input", "cw_delay", { text = "Delay (ms)", value = "100" })
        UISafe("Input", "cw_move_delay", { text = "Delay move (ms)", value = "100" })
        UISafe("Checkbox", "cw_keepbg", { text = "Keep existing background", value = true })
        UISafe("Text", "cw_step", { text = "Step: Idle" })
        UISafe("Progress", "cw_prog", { value = 0, text = "0 / 0" })
        UISafe("Text", "cw_status", { text = "" })
        UISafe("Button", "cw_copy", { text = "Copy World", height = 40 })
        UISafe("SameLine", "cw_sl1", {})
        UISafe("Button", "cw_song", { text = "Copy Song", height = 40 })
        UISafe("Button", "cw_render", { text = "Render World", height = 40 })
        UISafe("SameLine", "cw_sl2", {})
        UISafe("Button", "cw_stop", { text = "Stop", height = 40 })
        UISafe("Button", "cw_need_btn", { text = "Show required items", height = 36 })
        UISafe("SameLine", "cw_sl3", {})
        UISafe("Button", "cw_delete", { text = "Delete file", height = 36 })
        UISafe("Separator", "cw_sep", {})
        UISafe("Text", "cw_need", { text = "Copy a world or press Show required items" })
    end,
    refresh = function()
        local busy = job.name ~= nil
        local copying = job.name == "CopyWorld" or job.name == "CopySong" or job.name == "RenderWorld"
        UIQueue("cw_delay", { enabled = not busy })
        UIQueue("cw_move_delay", { enabled = not busy })
        UIQueue("cw_copy", { enabled = not busy })
        UIQueue("cw_song", { enabled = not busy })
        UIQueue("cw_render", { enabled = not busy })
        UIQueue("cw_need_btn", { enabled = not busy })
        UIQueue("cw_delete", { enabled = not busy })
        UIQueue("cw_stop", { enabled = copying })
    end,
    hooks = function()
        SafeAddHook("OnWorldChanged", "finna_world_changed", function(current)
            cachedWorldName = tostring(current or "")
            SetText("cw_world", "Current world: " .. (cachedWorldName ~= "" and cachedWorldName or "-"))
            FlushUI(true)
        end)
    end,
    init = function()
        local initW = SafeWorld()
        if initW then
            SetText("cw_world", "Current world: " .. tostring(initW.name))
            FlushUI(true)
        end
    end,
})

onClick.cw_copy = Cmd(function()
    cw.delay = UINum("cw_delay", 100, 0)
    cw.moveDelay = UINum("cw_move_delay", DEFAULT_MOVE_DELAY_MS, 0)
    StartJob("CopyWorld", CopyJob(false))
end)

onClick.cw_song = Cmd(function()
    cw.delay = UINum("cw_delay", 100, 0)
    cw.moveDelay = UINum("cw_move_delay", DEFAULT_MOVE_DELAY_MS, 0)
    StartJob("CopySong", CopyJob(true))
end)

onClick.cw_render = Cmd(function()
    if UIText("cw_file") == "" then
        CwStatus("Enter a world file name first.")
        return
    end
    cw.delay = UINum("cw_delay", 100, 0)
    cw.moveDelay = UINum("cw_move_delay", DEFAULT_MOVE_DELAY_MS, 0)
    cw.keepBg = UIBool("cw_keepbg")
    StartJob("RenderWorld", RenderJob)
end)

onClick.cw_need_btn = Cmd(function()
    if UIText("cw_file") == "" then
        CwStatus("Enter a world file name first.")
        return
    end
    StartJob("ShowNeed", ShowNeedJob)
end)

onClick.cw_delete = Cmd(function()
    if UIText("cw_file") == "" then
        CwStatus("Enter a world file name first.")
        return
    end
    StartJob("DeleteWorld", DeleteWorldJob)
end)

onClick.cw_stop = StopJob

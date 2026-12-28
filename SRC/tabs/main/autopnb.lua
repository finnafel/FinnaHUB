-- MAIN SCRIPT / AUTO PNB

local function SetFaceDirection(isLeft)
    if Client and type(Client.SetLocalState) == "function" then
        pcall(Client.SetLocalState, { facesLeft = isLeft and true or false })
    end
    local me = SafeLocal()
    if me and type(SendPacketRaw) == "function" then
        pcall(SendPacketRaw, false, {
            type = 0,
            state = isLeft and 16 or 0,
            netid = me.netid,
            x = me.pos.x,
            y = me.pos.y,
            extrasize = 0
        })
    end
end

local function IsFacingExpected(isLeft)
    local me = SafeLocal()
    if type(me) ~= "table" then return true end
    if type(me.isLeft) == "boolean" then
        return me.isLeft == (isLeft and true or false)
    end
    if type(me.facingLeft) == "boolean" then
        return me.facingLeft == (isLeft and true or false)
    end
    return true
end

local function EnsureFaceDirection(isLeft, alive)
    local wantLeft = isLeft and true or false
    for _ = 1, 3 do
        if alive and not alive() then return false end
        SetFaceDirection(wantLeft)
        Nap(500)
        if IsFacingExpected(wantLeft) then
            return true
        end
    end
    return IsFacingExpected(wantLeft)
end

local function IsAtPnbSpot(cfg)
    local w = SafeWorld()
    if not w or tostring(w.name):lower() ~= cfg.world:lower() then
        return false
    end
    local me = SafeLocal()
    if not me or not me.pos then
        return false
    end
    local px = math.floor(tonumber(me.pos.x or 0) / 32)
    local py = math.floor(tonumber(me.pos.y or 0) / 32)
    return px == cfg.x and py == cfg.y
end

local function ScanMagplantsByBg(bgId, alive)
    local w = SafeWorld()
    local found = {}
    if not w or not Client or type(Client.GetTiles) ~= "function" then return found end

    for y = 0, w.height - 1 do
        if alive and not alive() then break end
        local ok, row = pcall(Client.GetTiles, 0, y, w.width, 1)
        if ok and type(row) == "table" then
            for i = 1, #row do
                local t = row[i]
                if (t.bg or 0) == bgId and MAG_IDS[t.fg or 0] then
                    found[#found + 1] = { x = t.x, y = t.y }
                end
            end
        end
    end
    return found
end

local function PnbSetup(cfg, alive)
    DisableAllCheats()
    Nap(100)

    local w = SafeWorld()
    if not w or tostring(w.name):lower() ~= cfg.world:lower() then
        SetText("pnb_status", "Status: Warping to " .. cfg.world .. "...")
        if not WarpWorld(cfg.world, alive) then
            SetText("pnb_status", "Status: Failed to warp to " .. cfg.world)
            return false
        end
        Nap(400)
    end

    SetText("pnb_status", "Status: Scanning magplants (BG " .. cfg.bgId .. ")...")
    local mags = ScanMagplantsByBg(cfg.bgId, alive)
    if #mags == 0 then
        SetText("pnb_status", "Status: No magplant with BG " .. cfg.bgId)
        return false
    end

    local gotRemote = false
    for i = 1, #mags do
        if not alive() then return false end
        local m = mags[i]
        SetText("pnb_status", "Status: Moving to mag #" .. i .. " (" .. m.x .. "," .. m.y .. ")")
        MoveToPos(m.x, m.y, alive, DEFAULT_MOVE_DELAY_MS)
        Nap(120)
        if not alive() then return false end

        SetText("pnb_status", "Status: Checking mag #" .. i .. " (" .. m.x .. "," .. m.y .. ")")
        local hasItems = CheckMagHasItems(m.x, m.y, 1, alive)
        if hasItems then
            GetMagRemote(m.x, m.y)
            Nap(250)
            gotRemote = true
            Log("PNB remote taken from mag (" .. m.x .. "," .. m.y .. ")")
            break
        end
    end

    if not gotRemote then
        SetText("pnb_status", "Status: All matching magplants empty.")
        return false
    end

    SetText("pnb_status", "Status: Moving to farm spot (" .. cfg.x .. "," .. cfg.y .. ")...")
    MoveToPos(cfg.x, cfg.y, alive, DEFAULT_MOVE_DELAY_MS)
    Nap(120)
    if not IsAtPnbSpot(cfg) then
        MoveToPos(cfg.x, cfg.y, alive, DEFAULT_MOVE_DELAY_MS)
        Nap(120)
    end

    if not IsAtPnbSpot(cfg) then
        DisableAllCheats()
        SetText("pnb_status", "Status: Failed to reach farm spot (" .. cfg.x .. "," .. cfg.y .. ")")
        return false
    end

    if not EnsureFaceDirection(cfg.isLeft, alive) then
        Log("PNB warning: facing state could not be verified, re-applied before cheats.")
    end

    SetText("pnb_status", "Status: Checking Cheater buff...")
    if not EnsureCheaterBuff(alive) then
        Log("PNB warning: Cheater buff not confirmed yet.")
    end

    if not IsAtPnbSpot(cfg) then
        DisableAllCheats()
        return false
    end

    EnsureFaceDirection(cfg.isLeft, alive)
    Nap(500) 
    SetCheatFlags(cfg.lonely, cfg.gems)
    Nap(120)
    SetText("pnb_status", "Status: Active PNB (" .. cfg.world .. ")")
    return true
end

local function AutoPnbJob(alive)
    local cfg = {
        world = UIText("pnb_world"),
        bgId = UINum("pnb_bg_id", 0, 0),
        x = UINum("pnb_x", 0, 0),
        y = UINum("pnb_y", 0, 0),
        isLeft = (UIValue("pnb_dir") ~= 2),
        gems = UIBool("pnb_gems"),
        lonely = UIBool("pnb_lonely")
    }

    if cfg.world == "" then
        DisableAllCheats()
        SetText("pnb_status", "Status: Enter world name.")
        return
    end
    if cfg.bgId <= 0 then
        DisableAllCheats()
        SetText("pnb_status", "Status: Enter valid Background ID.")
        return
    end

    blockAllDialogRequests = true
    local ok, err = pcall(function()
        local ready = false
        if not IsAtPnbSpot(cfg) then
            DisableAllCheats()
            ready = PnbSetup(cfg, alive)
        else
            if not EnsureCheaterBuff(alive) then
                Log("PNB warning: Cheater buff not confirmed yet.")
            end
            if not IsAtPnbSpot(cfg) then
                DisableAllCheats()
                ready = false
            else
                EnsureFaceDirection(cfg.isLeft, alive)
                Nap(500) 
                SetCheatFlags(cfg.lonely, cfg.gems)
                ready = true
                SetText("pnb_status", "Status: Active PNB (" .. cfg.world .. ")")
            end
        end

        local lastCheck = NowMs()

        while alive() do
            local now = NowMs()
            if (now - lastCheck) >= PNB_CHECK_MS then
                lastCheck = now
                local atSpot = IsAtPnbSpot(cfg)
                local hasCheater = HasCheaterBuff()

                if not atSpot or not ready then
                    DisableAllCheats()
                    ready = PnbSetup(cfg, alive)
                elseif not hasCheater then
                    DisableAllCheats()
                    SetText("pnb_status", "Status: Re-buying Cheater...")
                    EnsureCheaterBuff(alive)
                    if IsAtPnbSpot(cfg) then
                        EnsureFaceDirection(cfg.isLeft, alive)
                        SetCheatFlags(cfg.lonely, cfg.gems)
                        SetText("pnb_status", "Status: Active PNB (" .. cfg.world .. ")")
                    else
                        ready = false
                    end
                elseif not pnbCheatsActive then
                    EnsureFaceDirection(cfg.isLeft, alive)
                    Nap(500) 
                    if IsAtPnbSpot(cfg) then
                        SetCheatFlags(cfg.lonely, cfg.gems)
                    end
                end
            end
            Nap(150)
        end
    end)

    DisableAllCheats()
    Nap(100)
    blockAllDialogRequests = false
    SetText("pnb_status", "Status: Idle")
    if not ok then error(err) end
end

local function SyncPnbBgLabel()
    local id = UINum("pnb_bg_id", 0, 0)
    local label = (id > 0) and (ItemName(id) .. " [" .. id .. "]") or "Item: -"
    SetText("pnb_bg_name", "Background: " .. label)
end

flushers[#flushers + 1] = SyncPnbBgLabel

RegisterMainTool({
    id = "AutoPNB",
    nav = "nav_pnb",
    label = "AutoPNB",
    ids = {
        "pnb_world", "pnb_bg_id", "pnb_bg_name",
        "pnb_x", "pnb_y", "pnb_dir", "pnb_gems", "pnb_lonely",
        "pnb_start", "pnb_sl", "pnb_stop", "pnb_status"
    },
    build = function()
        UISafe("Input", "pnb_world", { text = "Nama World", value = "", width = 220 })
        UISafe("Input", "pnb_bg_id", { text = "Background ID", value = "0", width = 220 })
        UISafe("Text", "pnb_bg_name", { text = "Background: Item: -" })
        UISafe("Input", "pnb_x", { text = "Posisi X", value = "0", width = 105 })
        UISafe("Input", "pnb_y", { text = "Posisi Y", value = "0", width = 105 })
        UISafe("Combo", "pnb_dir", { text = "Arah", items = "Left|Right", value = 1, width = 150 })
        UISafe("Checkbox", "pnb_gems", { text = "Drop Gems (check_gems)", value = false })
        UISafe("Checkbox", "pnb_lonely", { text = "Lonely (check_lonely)", value = false })
        UISafe("Button", "pnb_start", { text = "Start", width = 100, height = 38 })
        UISafe("SameLine", "pnb_sl", {})
        UISafe("Button", "pnb_stop", { text = "Stop", width = 100, height = 38 })
        UISafe("Text", "pnb_status", { text = "Status: Idle" })
    end,
    refresh = function()
        local busy = job.name ~= nil
        UIQueue("pnb_world", { enabled = not busy })
        UIQueue("pnb_bg_id", { enabled = not busy })
        UIQueue("pnb_x", { enabled = not busy })
        UIQueue("pnb_y", { enabled = not busy })
        UIQueue("pnb_dir", { enabled = not busy })
        UIQueue("pnb_gems", { enabled = not busy })
        UIQueue("pnb_lonely", { enabled = not busy })
        UIQueue("pnb_start", { enabled = not busy })
        UIQueue("pnb_stop", { enabled = job.name == "AutoPNB" })
    end,
    init = SyncPnbBgLabel,
})

onClick.pnb_start = Cmd(function() StartJob("AutoPNB", AutoPnbJob) end)
onClick.pnb_stop = StopJob

onChange.pnb_bg_id = function()
    SyncPnbBgLabel()
    FlushUI(true)
end

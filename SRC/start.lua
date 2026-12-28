-- START

local function BuildUI()
    UISafe("Window", "hub", { title = "Finna HUB  [X: -, Y: -]", width = 540, height = 640 })
    UISafe("BeginTabBar", "tabs", { parent = "hub" })

    for i = 1, #tabs do
        local t = tabs[i]
        UISafe("BeginTabItem", t.id, { text = t.text })
        t.build()
        UISafe("EndTabItem", t.id)
    end

    UISafe("EndTabBar", "tabs")
end

local lastCoordTitle = ""

local function SyncPlayerCoordsLabel()
    local me = SafeLocal()
    local coordText = "[X: -, Y: -]"
    if me and me.pos then
        local px = math.floor(tonumber(me.pos.x or 0) / 32)
        local py = math.floor(tonumber(me.pos.y or 0) / 32)
        coordText = "[X: " .. px .. ", Y: " .. py .. "]"
    end
    local title = "Finna HUB  " .. coordText
    if title ~= lastCoordTitle then
        lastCoordTitle = title
        UIQueue("hub", { title = title })
    end
end

flushers[#flushers + 1] = SyncPlayerCoordsLabel

BuildUI()
SafeAddHook("OnVariant", "finna_mag_variant", OnMagVariant)

for i = 1, #tabs do
    local h = tabs[i].hooks
    if h then h() end
end

SafeAddHook("OnUI", "finna_ui", function(id, event)
    if event == "change" then
        local h = onChange[id]
        if h then h() end
        return
    end
    if event ~= "click" then return end
    local f = onClick[id]
    if f then f() end
end)

Refresh()
SyncPlayerCoordsLabel()

for i = 1, #tabs do
    local f = tabs[i].init
    if f then f() end
end

Log("Finna HUB loaded.")

while true do
    local c = table.remove(cmdq, 1)
    if c then
        local ok, err = pcall(c)
        if not ok then
            Nap(0)
            Log("Error: " .. tostring(err))
        end
    end

    if job.name ~= "AutoRetriveMag" and pendingVariant then
        ProcessPendingVariant(false)
    end

    if rec.full and rec.recording then
        Log("Record limit reached (" .. REC_MAX .. " packets).")
        StopRecord()
    end

    FlushUI(false)
    Nap(25)
end

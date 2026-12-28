-- RECORD TAB

local rec = {
    recording = false, entries = {}, lines = {}, last = 0,
    playIndex = 0, dirty = false, full = false, useText = true, useRaw = false
}

local function RecPush(entry, line)
    if #rec.entries >= REC_MAX then
        rec.full = true
        return
    end
    local t = NowMs()
    entry.dt = (rec.last > 0) and math.max(0, math.floor(t - rec.last)) or 0
    rec.last = t
    rec.entries[#rec.entries + 1] = entry
    rec.lines[#rec.lines + 1] = "[" .. #rec.entries .. "] +" .. entry.dt .. "ms  " .. line
    rec.dirty = true
end

local function OnRecText(kind, text)
    if rec.recording and rec.useText then
        local s = tostring(text)
        RecPush({ kind = "packet", ptype = kind, data = s },
            "SendPacket(" .. tostring(kind) .. "): " .. (s:gsub("\n", " | ")))
    end
    return false
end

local function OnRecRaw(pkt)
    if rec.recording and rec.useRaw and type(pkt) == "table" then
        local copy = {}
        for k, v in pairs(pkt) do
            if type(v) == "number" then copy[k] = v end
        end
        RecPush({ kind = "raw", pkt = copy },
            "Raw: type " .. tostring(copy.type) .. " value " .. tostring(copy.value) ..
            " tile " .. tostring(copy.px) .. "," .. tostring(copy.py) ..
            " pos " .. tostring(copy.x) .. "," .. tostring(copy.y))
    end
    return false
end

local function RecHooksOff()
    if Script and type(Script.Off) == "function" then
        pcall(Script.Off, "OnSendPacket", "finna_rec_text")
        pcall(Script.Off, "OnSendPacketRaw", "finna_rec_raw")
    end
end

local function RecStatusText()
    local status = "Idle"
    if rec.recording then status = "Recording..." end
    if job.name == "PlayRecord" then status = "Playing " .. rec.playIndex .. "/" .. #rec.entries end
    return "Status: " .. status .. "\nRecorded: " .. #rec.entries .. " packets"
end

local function RecPushUI()
    local total = #rec.lines
    local first = math.max(1, total - REC_SHOW + 1)
    local view = {}
    if first > 1 then view[1] = "Showing last " .. REC_SHOW .. " of " .. total end
    for i = first, total do view[#view + 1] = rec.lines[i] end
    UIQueue("rec_log", { text = (#view > 0) and table.concat(view, "\n") or "Nothing recorded yet." })
    UIQueue("rec_status", { text = RecStatusText() })
end

flushers[#flushers + 1] = function()
    if rec.dirty or job.name == "PlayRecord" then
        rec.dirty = false
        RecPushUI()
    end
end

local function StartRecord()
    rec.useText = UIBool("rec_text")
    rec.useRaw = UIBool("rec_raw")
    if not rec.useText and not rec.useRaw then
        Log("Select SendPacket and/or SendPacketRaw first.")
        return
    end
    rec.entries, rec.lines, rec.last, rec.full = {}, {}, 0, false
    if rec.useText then SafeAddHook("OnSendPacket", "finna_rec_text", OnRecText) end
    if rec.useRaw then SafeAddHook("OnSendPacketRaw", "finna_rec_raw", OnRecRaw) end
    rec.recording = true
    rec.dirty = true
    Log("Start record")
    Refresh()
end

local function StopRecord()
    if not rec.recording then return end
    RecHooksOff()
    rec.recording, rec.dirty = false, true
    Log("Stop record: " .. #rec.entries .. " packets")
    Refresh()
end

local function PlayRecordJob(alive)
    local loop = UIBool("rec_loop")
    local custom = UIBool("rec_custom")
    local delay = UINum("rec_delay", 100, 0)

    repeat
        for i = 1, #rec.entries do
            if not alive() then break end
            local e = rec.entries[i]
            rec.playIndex, rec.dirty = i, true
            local d = custom and delay or e.dt
            Nap(d > 0 and d or 0)
            if not alive() then break end

            if e.kind == "packet" then
                if type(SendPacket) == "function" then pcall(SendPacket, e.ptype, e.data) end
            else
                local copy = {}
                for k, v in pairs(e.pkt) do copy[k] = v end
                if type(SendPacketRaw) == "function" then pcall(SendPacketRaw, false, copy) end
            end
        end
    until not alive() or not loop

    rec.playIndex, rec.dirty = 0, true
    Log("Play record finished")
end

RegisterTab({
    id = "t_rec",
    text = "Record",
    build = function()
        UISafe("Checkbox", "rec_text", { text = "Record SendPacket", value = true })
        UISafe("Checkbox", "rec_raw", { text = "Record SendPacketRaw", value = false })
        UISafe("Checkbox", "rec_loop", { text = "Loop playback", value = false })
        UISafe("Checkbox", "rec_custom", { text = "Custom delay", value = false })
        UISafe("Input", "rec_delay", { text = "Delay (ms)", value = "100" })
        UISafe("Text", "rec_status", { text = "Status: Idle\nRecorded: 0 packets" })
        UISafe("Button", "rec_start", { text = "Start Record", height = 40 })
        UISafe("SameLine", "rec_sl1", {})
        UISafe("Button", "rec_stop", { text = "Stop Record", height = 40 })
        UISafe("Button", "rec_play", { text = "Play Record", height = 40 })
        UISafe("SameLine", "rec_sl2", {})
        UISafe("Button", "rec_stopplay", { text = "Stop Play", height = 40 })
        UISafe("Button", "rec_clear", { text = "Clear Record", height = 36 })
        UISafe("Separator", "rec_sep", {})
        UISafe("Text", "rec_log", { text = "Nothing recorded yet." })
    end,
    refresh = function()
        local busy = job.name ~= nil
        local locked = busy or rec.recording
        local hasRec = #rec.entries > 0
        UIQueue("rec_text", { enabled = not locked })
        UIQueue("rec_raw", { enabled = not locked })
        UIQueue("rec_start", { enabled = not locked })
        UIQueue("rec_stop", { enabled = rec.recording })
        UIQueue("rec_play", { enabled = not locked and hasRec })
        UIQueue("rec_stopplay", { enabled = job.name == "PlayRecord" })
        UIQueue("rec_clear", { enabled = not locked and hasRec })
        rec.dirty = true
    end,
})

onClick.rec_start = Cmd(StartRecord)
onClick.rec_stop = function() cmdq[#cmdq + 1] = StopRecord end
onClick.rec_play = Cmd(function()
    if #rec.entries == 0 then return end
    StartJob("PlayRecord", PlayRecordJob)
end)
onClick.rec_stopplay = StopJob
onClick.rec_clear = Cmd(function()
    rec.entries, rec.lines, rec.last, rec.full = {}, {}, 0, false
    rec.dirty = true
    Refresh()
end)

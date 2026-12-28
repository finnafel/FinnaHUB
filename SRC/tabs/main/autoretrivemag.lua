-- MAIN SCRIPT / AUTO RETRIVE MAG

local magDelayMs = 100

local function MagJob(alive)
    blockAllDialogRequests = true
    magDelayMs = UINum("mag_delay", 100, 0)
    magQueue, pendingVariant, probeResult, isProbingMag = {}, nil, nil, false
    SetText("mag_status", "Status: Waiting wrench...")

    local ok, err = pcall(function()
        SetFastDropCheat(true)
        Nap(100)

        while alive() do
            ProcessPendingVariant(true)

            if #magQueue == 0 then
                Nap(50)
            else
                local target = table.remove(magQueue, 1)
                local mx, my, itemId, remaining = target.x, target.y, target.itemId, target.amount
                local cycle, missStreak = 0, 0

                while alive() do
                    if cycle > 0 then
                        local hasItem, checkedAmt, src = CheckMagHasItems(mx, my, remaining, alive)
                        remaining = checkedAmt
                        if not hasItem then
                            Log("Magplant at (" .. mx .. "," .. my .. ") is empty (" .. src .. ").")
                            break
                        end
                    elseif remaining <= 0 then
                        Log("Magplant at (" .. mx .. "," .. my .. ") is empty.")
                        break
                    end

                    cycle = cycle + 1
                    local take = math.min(MAG_STACK, remaining)
                    SetText("mag_status", "Status: Retrieve #" .. cycle .. " (" .. take .. "/" .. remaining .. ")")
                    WithdrawMag(mx, my)
                    Nap(magDelayMs)

                    if itemId > 0 then
                        SetText("mag_status", "Status: Drop #" .. cycle .. " (ID " .. itemId .. ")")
                        DropItem(itemId)
                        Nap(magDelayMs)
                        remaining = math.max(0, remaining - take)
                        missStreak = 0
                    else
                        missStreak = missStreak + 1
                        if missStreak >= 3 then
                            Log("Mag itemId unresolved at (" .. mx .. "," .. my .. "), stopping.")
                            break
                        end
                        Nap(magDelayMs)
                    end
                end

                SetText("mag_status", "Status: Waiting wrench...")
            end
        end
    end)

    magQueue, isProbingMag, probeResult, pendingVariant = {}, false, nil, nil
    pcall(SetFastDropCheat, false)
    Nap(100)
    blockAllDialogRequests = false
    SetText("mag_status", "Status: Idle")

    if not ok then error(err) end
end

RegisterMainTool({
    id = "AutoRetriveMag",
    nav = "nav_mag",
    label = "AutoRetriveMag",
    ids = { "mag_desc", "mag_delay", "mag_start", "mag_sl", "mag_stop", "mag_status" },
    build = function()
        UISafe("Text", "mag_desc", { text = "Retrieve from Magplant ID 5638 when you wrench it." })
        UISafe("Input", "mag_delay", { text = "Delay (ms)", value = "100", width = 200 })
        UISafe("Button", "mag_start", { text = "Start", width = 100, height = 38 })
        UISafe("SameLine", "mag_sl", {})
        UISafe("Button", "mag_stop", { text = "Stop", width = 100, height = 38 })
        UISafe("Text", "mag_status", { text = "Status: Idle" })
    end,
    refresh = function()
        local busy = job.name ~= nil
        UIQueue("mag_delay", { enabled = not busy })
        UIQueue("mag_start", { enabled = not busy })
        UIQueue("mag_stop", { enabled = job.name == "AutoRetriveMag" })
    end,
})

onClick.mag_start = Cmd(function() StartJob("AutoRetriveMag", MagJob) end)
onClick.mag_stop = StopJob

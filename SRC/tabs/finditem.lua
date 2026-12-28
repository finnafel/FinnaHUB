-- FIND ITEM ID TAB

local itemCache

local function AllItems()
    if itemCache then return itemCache end
    itemCache = {}
    if type(GetItemInfoList) ~= "function" then return itemCache end
    local ok, list = pcall(GetItemInfoList)
    if ok and type(list) == "table" then
        for i = 1, #list do
            local it = list[i]
            if it.id and it.id > 0 and it.name and it.name ~= "" then
                itemCache[#itemCache + 1] = { id = it.id, name = it.name, lower = it.name:lower() }
            end
        end
    end
    return itemCache
end

local function FindJob()
    local q = UIText("find_q"):lower()
    if q == "" then
        SetText("find_status", "Enter an item name.")
        return
    end
    SetText("find_status", "Searching...")

    local all, out, total = AllItems(), {}, 0
    for i = 1, #all do
        local it = all[i]
        if it.lower:find(q, 1, true) then
            total = total + 1
            if #out < FIND_MAX then out[#out + 1] = it end
        end
    end

    table.sort(out, function(a, b) return a.id < b.id end)
    local lines = {}
    for i = 1, #out do lines[i] = out[i].name .. "  [" .. out[i].id .. "]" end

    SetText("find_results", (#lines > 0) and table.concat(lines, "\n") or "")
    if total == 0 then
        SetText("find_status", "No items found.")
    elseif total > #out then
        SetText("find_status", total .. " found, showing the first " .. #out .. ".")
    else
        SetText("find_status", total .. " found.")
    end
end

RegisterTab({
    id = "t_find",
    text = "Find Item ID",
    build = function()
        UISafe("Input", "find_q", { text = "Item name", value = "" })
        UISafe("Button", "find_go", { text = "Search", height = 40 })
        UISafe("Text", "find_status", { text = "" })
        UISafe("Separator", "find_sep", {})
        UISafe("Text", "find_results", { text = "" })
    end,
    refresh = function()
        UIQueue("find_go", { enabled = job.name == nil })
    end,
})

onClick.find_go = Cmd(function() StartJob("FindItem", FindJob) end)

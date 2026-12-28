-- MAIN SCRIPT TAB (TOOL LIST LEFT + DETAIL RIGHT)

local selectedMainTool = "AutoPNB"

local function ApplyMainFolderVisibility()
    local selected
    for i = 1, #mainTools do
        local t = mainTools[i]
        local isSel = (t.id == selectedMainTool)
        UIQueue(t.nav, { text = (isSel and "> " or "  ") .. t.label })
        for j = 1, #t.ids do UIQueue(t.ids[j], { visible = isSel }) end
        if isSel then selected = t end
    end
    UIQueue("main_panel_title", { text = selected and selected.label or "" })
end

RegisterTab({
    id = "t_main",
    text = "Main Script",
    build = function()
        for i = 1, #mainTools do
            local t = mainTools[i]
            UISafe("Button", t.nav, { text = ((t.id == selectedMainTool) and "> " or "  ") .. t.label, width = 255, height = 40 })
        end

        UISafe("SameLine", "main_col_split", {})
        UISafe("Text", "main_panel_title", { text = selectedMainTool })
        UISafe("Separator", "main_sep", {})

        for i = 1, #mainTools do mainTools[i].build() end
    end,
    refresh = function()
        for i = 1, #mainTools do
            local r = mainTools[i].refresh
            if r then r() end
        end
        ApplyMainFolderVisibility()
    end,
    init = function()
        for i = 1, #mainTools do
            local f = mainTools[i].init
            if f then f() end
        end
    end,
})

for i = 1, #mainTools do
    local t = mainTools[i]
    onClick[t.nav] = function()
        selectedMainTool = t.id
        ApplyMainFolderVisibility()
        FlushUI(true)
    end
end

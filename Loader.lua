local function Fetch(url)
    for i = 1, 3 do
        local ok, res = pcall(
            MakeRequest,
            url,
            "GET",
            {},
            "",
            15000
        )

        if ok and type(res) == "table" then
            if res.status == 200
                and type(res.content) == "string"
                and res.content ~= "" then
                return res.content
            end

            if res.status == 404 then
                return nil, 404
            end
        end

        if i < 3 then
            Sleep(500)
        end
    end

    return nil, 0
end

local stamp = tostring(os.time())
local branch
local manifest

for _, b in ipairs({ "main", "master" }) do
    local content = Fetch(
        "https://raw.githubusercontent.com/finnafel/FinnaHUB/"
        .. b .. "/parts.txt?t=" .. stamp
    )

    if content then
        branch = b
        manifest = content
        break
    end
end

if not branch then
    LogToConsole("[FinnaHUB Loader] Cannot download parts.txt. Check repository and manifest.")
    return
end

local list = {}

for line in manifest:gmatch("[^\r\n]+") do
    local entry = line:match("^%s*(.-)%s*$")

    if entry ~= "" and entry:sub(1, 1) ~= "#" then
        list[#list + 1] = entry
    end
end

if #list == 0 then
    LogToConsole("[FinnaHUB Loader] parts.txt is empty.")
    return
end

local chunks = {}

for _, entry in ipairs(list) do
    local path = "SRC/" .. entry

    local content, code = Fetch(
        "https://raw.githubusercontent.com/finnafel/FinnaHUB/"
        .. branch .. "/" .. path .. "?t=" .. stamp
    )

    if not content then
        if code == 404 then
            LogToConsole("[FinnaHUB Loader] Not found: " .. path .. " (GitHub paths are case sensitive)")
        else
            LogToConsole("[FinnaHUB Loader] Failed to download: " .. path)
        end

        return
    end

    if content:sub(-1) ~= "\n" then
        content = content .. "\n"
    end

    chunks[#chunks + 1] = "-- >>> " .. path .. "\n" .. content
end

local source = table.concat(chunks, "\n")

LogToConsole("[FinnaHUB Loader] Loaded " .. #list .. " parts from branch " .. branch .. ".")

if type(load) == "function" then
    local fn, err = load(source, "=FinnaHUB")

    if not fn then
        LogToConsole("[FinnaHUB Loader] Syntax error: " .. tostring(err))
        return
    end

    local ok, runErr = pcall(fn)

    if not ok then
        LogToConsole("[FinnaHUB Loader] Error: " .. tostring(runErr))
    end

elseif type(RunThread) == "function" then
    local queued, err = RunThread(source, "FinnaHUB")

    if not queued then
        LogToConsole("[FinnaHUB Loader] Cannot start the hub: " .. tostring(err))
    end
else
    LogToConsole("[FinnaHUB Loader] This build cannot run downloaded source (no load and no RunThread).")
end

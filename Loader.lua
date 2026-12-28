local OWNER = "finnafel"
local REPO = "FinnaHUB"
local BRANCHES = { "main", "master" }
local SRC_DIR = "SRC"
local MANIFEST = "parts.txt"
local TRIES = 3
local TIMEOUT = 15000

local function Log(msg)
    if type(LogToConsole) == "function" then
        pcall(LogToConsole, "[FinnaHUB Loader] " .. tostring(msg))
    end
end

local function Fetch(url)
    for i = 1, TRIES do
        local ok, res = pcall(MakeRequest, url, "GET", {}, "", TIMEOUT)

        if ok and type(res) == "table" then
            if res.status == 200 and type(res.content) == "string" and res.content ~= "" then
                return res.content
            end

            if res.status == 404 then return nil, 404 end
        end

        if i < TRIES then Sleep(500) end
    end

    return nil, 0
end

local stamp = tostring(os.time())

local function Url(branch, path)
    return "https://raw.githubusercontent.com/" .. OWNER .. "/" .. REPO .. "/" .. branch .. "/" .. path .. "?t=" .. stamp
end

local branch, manifest

for _, b in ipairs(BRANCHES) do
    local content = Fetch(Url(b, MANIFEST))

    if content then
        branch, manifest = b, content
        break
    end
end

if not branch then
    Log("Cannot download " .. MANIFEST .. ". Check the repo name and that " .. MANIFEST .. " is in the repo root.")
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
    Log(MANIFEST .. " is empty.")
    return
end

local chunks = {}

for _, entry in ipairs(list) do
    local path = SRC_DIR .. "/" .. entry
    local content, code = Fetch(Url(branch, path))

    if not content then
        if code == 404 then
            Log("Not found: " .. path .. " (GitHub paths are case sensitive)")
        else
            Log("Failed to download: " .. path)
        end

        return
    end

    if content:sub(-1) ~= "\n" then content = content .. "\n" end

    chunks[#chunks + 1] = "-- >>> " .. path .. "\n" .. content
end

local source = table.concat(chunks, "\n")

Log("Loaded " .. #list .. " parts from branch " .. branch .. ".")

if type(load) == "function" then
    local fn, err = load(source, "=FinnaHUB")

    if not fn then
        Log("Syntax error: " .. tostring(err))
        return
    end

    local ok, runErr = pcall(fn)

    if not ok then Log("Error: " .. tostring(runErr)) end
elseif type(RunThread) == "function" then
    local queued, err = RunThread(source, "FinnaHUB")

    if not queued then Log("Cannot start the hub: " .. tostring(err)) end
else
    Log("This build cannot run downloaded source (no load and no RunThread).")
end

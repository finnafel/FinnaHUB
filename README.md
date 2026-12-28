# FinnaHUB

Script hub for Creative Growtopia (CGT Lua API).

## Tabs

| Tab | What it does |
|---|---|
| Main Script | AutoRetriveMag and AutoPNB, picked from the list on the left |
| Copy World | Copy a world or its songs to a file and render it back |
| Record | Record and replay SendPacket / SendPacketRaw |
| Find Item ID | Search an item name and show its ID |

## Run

Run `Loader.lua` in the executor. It downloads `parts.txt`, downloads every part in order, joins them into one script and starts it.

## Layout

```
Loader.lua
parts.txt          load order (paths are relative to SRC)
SRC/
  core.lua         helpers, cheats, UI state, magplant helper, movement, tab registry
  start.lua        window, hooks, main loop
  tabs/
    main/          tab.lua + one file per Main Script tool
    copyworld.lua
    record.lua
    finditem.lua
```

GitHub paths are case sensitive: the folder must be named exactly as `SRC_DIR` in `Loader.lua`.

## Add a tab

Create `SRC/tabs/mytab.lua` and register it:

```lua
RegisterTab({
    id = "t_my",
    text = "My Tab",
    build = function()
        UISafe("Text", "my_text", { text = "Hello" })
    end,
    refresh = function() end,
})
```

Then add `tabs/mytab.lua` to `parts.txt` before `start.lua`.

## Add a Main Script tool

Create `SRC/tabs/main/mytool.lua` and call `RegisterMainTool({ id, nav, label, ids, build, refresh })`, then list it in `parts.txt` before `tabs/main/tab.lua`.

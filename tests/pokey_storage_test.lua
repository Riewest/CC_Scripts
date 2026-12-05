-- Run from the repo root: lua tests/pokey_storage_test.lua
package.path = "./?.lua;./squid/turtle/?.lua;" .. package.path

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, entry in pairs(value) do result[key] = copy(entry) end
    return result
end

local function item(name, count, capacity, contents)
    return {name = name, count = count or 1, capacity = capacity or 0,
        contents = contents or {}, tags = {}}
end

local function total(items)
    local count = 0
    for _, entry in pairs(items) do count = count + entry.count end
    return count
end

local function world()
    local w = {slots = {}, blocks = {}, selected = 1, heading = 0,
        home = false, output = 0, sleeps = 0, placements = {}, digs = 0,
        fuel = "unlimited", refueled = {}, home_unloads = 0}
    local nav = {direction = 0, current_coord = {x = 0, y = 10, z = 0},
        home_coord = {x = 0, y = 10, z = 0}, home_direction = 0}
    w.nav = nav
    function nav:turnDir(heading) self.direction = heading end
    local function side(suffix)
        if suffix == "Up" or suffix == "Down" then return suffix end
        return tostring(nav.direction)
    end
    local function block(suffix) return w.blocks[side(suffix)] end
    local function put(slot, entry, count)
        if not w.slots[slot] then
            w.slots[slot] = copy(entry)
            w.slots[slot].count = count
        else
            assert(w.slots[slot].name == entry.name, "pickup slot was overwritten")
            w.slots[slot].count = w.slots[slot].count + count
        end
    end
    local function remove(slot, count)
        w.slots[slot].count = w.slots[slot].count - count
        if w.slots[slot].count == 0 then w.slots[slot] = nil end
    end
    local function homeOutput(suffix)
        return suffix == "" and nav.direction == 2 and w.home
    end
    turtle = {
        select = function(slot) w.selected = slot; return true end,
        getSelectedSlot = function() return w.selected end,
        getItemDetail = function(slot) return copy(w.slots[slot or w.selected]) end,
        getItemCount = function(slot) local entry = w.slots[slot or w.selected]; return entry and entry.count or 0 end,
        getItemSpace = function(slot) return 64 - turtle.getItemCount(slot) end,
        getFuelLevel = function() return w.fuel end,
        getFuelLimit = function() return 100000 end,
        refuel = function()
            local entry = w.slots[w.selected]
            if not entry then return false end
            w.refueled[entry.name] = true
            if entry.name ~= "minecraft:coal" then return false end
            remove(w.selected, 1)
            w.fuel = w.fuel + 80
            return true
        end,
        transferTo = function(target)
            if w.slots[w.selected] and not w.slots[target] then
                w.slots[target], w.slots[w.selected] = w.slots[w.selected], nil
                return true
            end
            return false
        end
    }
    for _, suffix in ipairs({"", "Up", "Down"}) do
        turtle["detect" .. suffix] = function()
            return block(suffix) ~= nil or homeOutput(suffix)
        end
        turtle["inspect" .. suffix] = function()
            if homeOutput(suffix) then return true, {name = "minecraft:chest", tags = {["c:chests"] = true}} end
            local b = block(suffix)
            if b then return true, {name = b.name, tags = {}} end
            return false
        end
        turtle["place" .. suffix] = function()
            if turtle["detect" .. suffix]() or w.fail_place then return false end
            local entry = w.slots[w.selected]
            if not entry then return false end
            w.blocks[side(suffix)] = copy(entry)
            w.blocks[side(suffix)].count = 1
            table.insert(w.placements, {name = entry.name, side = side(suffix),
                x = nav.current_coord.x, y = nav.current_coord.y})
            remove(w.selected, 1)
            return true
        end
        turtle["drop" .. suffix] = function()
            local entry = w.slots[w.selected]
            if not entry then return false end
            if w.drop_error then error("transfer failed") end
            if homeOutput(suffix) then
                if w.full_home then return false end
                w.output = w.output + entry.count
                remove(w.selected, entry.count)
                return true
            end
            local b = block(suffix)
            if not b then
                -- Only purgeInventory may intentionally discard unwanted items.
                assert(suffix == "Down", "items dropped into the world")
                w.discarded = (w.discarded or 0) + entry.count
                remove(w.selected, entry.count)
                return true
            end
            local moved = math.min(entry.count, b.capacity - total(b.contents))
            if moved <= 0 then return false end
            local deposited = copy(entry)
            deposited.count = moved
            table.insert(b.contents, deposited)
            remove(w.selected, moved)
            return true
        end
        turtle["suck" .. suffix] = function(limit)
            local b = block(suffix)
            if not b or #b.contents == 0 then return false end
            local entry = b.contents[1]
            local moved = math.min(entry.count, limit or 64)
            put(w.selected, entry, moved)
            entry.count = entry.count - moved
            if entry.count == 0 then table.remove(b.contents, 1) end
            return true
        end
        turtle["dig" .. suffix] = function()
            if w.fail_dig then return false end
            local b = block(suffix)
            assert(b, "attempt to dig unrelated surroundings")
            w.digs = w.digs + 1
            put(w.selected, b, 1)
            w.blocks[side(suffix)] = nil
            return true
        end
    end
    peripheral = {hasType = function(side_name, kind)
        return side_name == "front" and kind == "inventory" and w.home and nav.direction == 2
    end}
    sleep = function()
        w.sleeps = w.sleeps + 1
        assert(w.sleeps < 5, "unexpected endless wait")
        if w.on_sleep then w.on_sleep() end
    end
    return w
end

local STORAGE = require("squid/turtle/storage")
local passed = 0
local function test(name, fn)
    local ok, err = pcall(fn)
    assert(ok, name .. ": " .. tostring(err))
    passed = passed + 1
    print("PASS " .. name)
end

local function fill(w, count)
    for slot = 1, count do w.slots[slot] = item("minecraft:diamond", 64) end
end

test("recognizes linked chests and all vanilla shulker colors", function()
    for _, name in ipairs({"enderstorage:ender_chest", "dimstorage:dimensional_chest"}) do
        assert(STORAGE.kind(item(name)) == "linked")
    end
    for _, color in ipairs({"", "white_", "orange_", "magenta_", "light_blue_", "yellow_",
        "lime_", "pink_", "gray_", "light_gray_", "cyan_", "purple_", "blue_", "brown_", "green_", "red_", "black_"}) do
        assert(STORAGE.kind(item("minecraft:" .. color .. "shulker_box")) == "portable")
    end
    assert(not STORAGE.isStorage(item("minecraft:ender_chest")))
    assert(not STORAGE.isStorage(item("sophisticatedbackpacks:backpack")))
end)

test("storage in slot 16 does not imply a full inventory", function()
    local w = world()
    w.slots[16] = item("minecraft:shulker_box")
    assert(STORAGE.hasSpace() and STORAGE.hasStorage())
end)

test("linked storage accepts all, part, or none without losing items", function()
    for _, capacity in ipairs({10000, 10, 0}) do
        local w = world()
        fill(w, 15)
        w.slots[16] = item("enderstorage:ender_chest", 1, capacity)
        local success, transferred = STORAGE.new(w.nav).unload()
        assert(success == (capacity == 10000))
        assert(transferred == math.min(capacity, 960))
        assert(total(w.slots) + total(w.slots[16].contents) == 961)
        assert(w.nav.direction == 0 and w.selected == 1)
        assert(w.digs == 1 and next(w.blocks) == nil)
        assert(not w.discarded)
    end
end)

test("tries linked storage first and fills multiple shulkers", function()
    local w = world()
    fill(w, 13)
    w.slots[14] = item("minecraft:red_shulker_box", 1, 64)
    w.slots[15] = item("minecraft:blue_shulker_box", 1, 64)
    w.slots[16] = item("dimstorage:dimensional_chest", 1, 0)
    assert(STORAGE.new(w.nav).unload())
    assert(w.placements[1].name == "dimstorage:dimensional_chest")
    assert(total(w.slots[14].contents) == 64 and total(w.slots[15].contents) == 64)
    assert(total(w.slots) + 128 == 835)
end)

test("all full containers request a home trip", function()
    local w = world()
    fill(w, 14)
    w.slots[15] = item("minecraft:shulker_box", 1, 1, {item("minecraft:diamond", 1)})
    w.slots[16] = item("minecraft:red_shulker_box", 1, 1, {item("minecraft:diamond", 1)})
    assert(not STORAGE.new(w.nav).unload())
    assert(total(w.slots) == 898 and w.digs == 2)
end)

test("home empties and reuses shulkers while retaining linked chests", function()
    local w = world()
    w.home = true
    w.slots[1] = item("minecraft:diamond", 23)
    w.slots[14] = item("minecraft:shulker_box", 1, 200, {item("minecraft:diamond", 130)})
    w.slots[15] = item("minecraft:red_shulker_box", 1, 200, {item("minecraft:diamond", 70)})
    w.slots[16] = item("enderstorage:ender_chest", 1, 200, {item("minecraft:diamond", 50)})
    local helper = STORAGE.new(w.nav)
    helper.emptyHome(2)
    assert(w.output == 223 and total(w.slots) == 3)
    assert(total(w.slots[14].contents) == 0 and total(w.slots[15].contents) == 0)
    assert(total(w.slots[16].contents) == 50)
    fill(w, 13)
    assert(helper.unload())
end)

test("home waits for output space without discarding items", function()
    local w = world()
    w.home, w.full_home = true, true
    w.slots[16] = item("minecraft:shulker_box", 1, 200, {item("minecraft:diamond", 100)})
    w.on_sleep = function() w.full_home = false end
    STORAGE.new(w.nav).emptyHome(2)
    assert(w.sleeps == 1 and w.output == 100 and not w.discarded)
    assert(w.slots[16] and #w.slots[16].contents == 0)
end)

test("blocked placement falls back without digging surroundings", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("minecraft:shulker_box", 1, 10000)
    for _, side in ipairs({"Up", "Down", "0", "1", "2", "3"}) do
        w.blocks[side] = item("minecraft:stone")
    end
    assert(not STORAGE.new(w.nav).unload())
    assert(w.digs == 0 and w.nav.direction == 0 and w.selected == 1)
end)

test("failed placement falls back without transferring anything", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("minecraft:shulker_box", 1, 10000)
    w.fail_place = true
    local success, transferred = STORAGE.new(w.nav).unload()
    assert(not success and transferred == 0 and total(w.slots) == 961)
    assert(w.digs == 0 and w.nav.direction == 0)
end)

test("home can empty a horizontally placed shulker", function()
    local w = world()
    w.home = true
    w.blocks.Up = item("minecraft:stone")
    w.slots[16] = item("minecraft:shulker_box", 1, 200, {item("minecraft:diamond", 100)})
    STORAGE.new(w.nav).emptyHome(2)
    assert(w.output == 100 and #w.slots[16].contents == 0)
    assert(w.placements[1].side ~= "2" and w.nav.direction == 2)
end)

test("missing home output does not discard loose items", function()
    local w = world()
    w.slots[1] = item("minecraft:diamond", 64)
    local ok, err = pcall(STORAGE.new(w.nav).emptyHome, 2)
    assert(not ok and tostring(err):find("Home output inventory", 1, true))
    assert(total(w.slots) == 64 and not w.discarded)
end)

test("horizontal and downward placement restore heading", function()
    for _, available in ipairs({"1", "Down"}) do
        local w = world()
        fill(w, 15)
        w.slots[16] = item("minecraft:shulker_box", 1, 10000)
        for _, side in ipairs({"Up", "Down", "0", "1", "2", "3"}) do
            if side ~= available then w.blocks[side] = item("minecraft:stone") end
        end
        assert(STORAGE.new(w.nav).unload())
        assert(w.placements[1].side == available and w.nav.direction == 0)
    end
end)

test("failed pickup stops before mining can resume", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("minecraft:shulker_box", 1, 10000)
    w.fail_dig = true
    local ok, err = pcall(STORAGE.new(w.nav).unload)
    assert(not ok and tostring(err):find("Storage recovery failed", 1, true))
    assert(w.blocks.Up and w.nav.direction == 0)
end)

test("transfer errors still recover the container", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("minecraft:shulker_box", 1, 10000)
    w.drop_error = true
    local ok = pcall(STORAGE.new(w.nav).unload)
    assert(not ok and w.slots[16] and next(w.blocks) == nil)
end)

test("initial purge and whitelist preserve storage", function()
    local w = world()
    w.slots[1] = item("enderstorage:ender_chest")
    w.slots[1].tags = {["c:chests"] = true}
    w.slots[2] = item("dimstorage:dimensional_chest")
    w.slots[3] = item("minecraft:shulker_box")
    w.slots[4] = item("minecraft:dirt", 64)
    w.slots[4].tags = {["minecraft:dirt"] = true}
    local mining = dofile("squid/turtle/mining.lua")
    mining.setFilter("vanilla_ores")
    mining.purgeInventory()
    assert(total(w.slots) == 3 and w.discarded == 64)
    for slot = 1, 3 do assert(STORAGE.isStorage(w.slots[slot])) end
end)

-- Run the actual Pokey entrypoint with navigation and filesystem stand-ins.
local function runPokey(w, args)
    local function vec(x, y, z)
        return setmetatable({x = x, y = y, z = z}, {__index = {
            equals = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end,
            sub = function(a, b) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end
        }})
    end
    vector = {new = vec}
    local nav = w.nav
    nav.current_coord, nav.home_coord = vec(0, 10, 0), vec(0, 10, 0)
    function nav:goTo(dest, heading, callback)
        assert(not callback, "mining must not use movement callbacks")
        self.current_coord = vec(dest.x, dest.y, dest.z)
        if heading ~= nil then self:turnDir(heading) end
        w.home = self.current_coord:equals(self.home_coord)
        if w.fuel ~= "unlimited" then w.fuel = w.fuel - 1 end
        if w.on_move then w.on_move() end
    end
    function nav:up(distance, callback)
        assert(not callback)
        self.current_coord.y = self.current_coord.y + (distance or 1)
        w.home = self.current_coord:equals(self.home_coord)
        if w.on_move then w.on_move() end
    end
    function nav:down(distance, callback)
        assert(not callback)
        self.current_coord.y = self.current_coord.y - (distance or 1)
        w.home = self.current_coord:equals(self.home_coord)
        if w.on_move then w.on_move() end
    end
    function nav:turnRight(amount, callback)
        assert(not callback)
        self:turnDir((self.direction + (amount or 1)) % 4)
    end
    function nav:getDisplayDir() return "north" end
    function nav:clean() w.cleaned = true end
    function nav:pingLoc() end
    local ins = {Directions = {NORTH = 0, EAST = 1, SOUTH = 2, WEST = 3},
        reverseDirection = function(dir) return (dir + 2) % 4 end,
        INS = {new = function() return nav end}}
    package.loaded.INS = ins
    package.loaded.mining = dofile("squid/turtle/mining.lua")
    local wrapped = {}
    for key, value in pairs(STORAGE) do wrapped[key] = value end
    wrapped.new = function(navigation)
        local helper = STORAGE.new(navigation)
        local empty = helper.emptyHome
        helper.emptyHome = function(heading)
            w.home_unloads = w.home_unloads + 1
            return empty(heading)
        end
        return helper
    end
    package.loaded["squid/turtle/storage"] = wrapped
    fs = {
        exists = function() return true end,
        delete = function() end,
        open = function() return {write = function() end, close = function() end, readAll = function() return "map" end} end
    }
    textutils = {
        serializeJSON = function() return "map" end,
        unserializeJSON = function()
            return {{x = 1, y = 10, z = 0}, {x = 2, y = 10, z = 0},
                {x = 3, y = 10, z = 0}, {x = 4, y = 10, z = 0}}
        end
    }
    shell = {getRunningProgram = function() return "mining/pokey.lua" end}
    parallel = {waitForAny = function(main) main() end}
    term = {clear = function() end, setCursorPos = function() end}
    local ok, err = pcall(assert(loadfile("mining/pokey.lua")), table.unpack(args or {"4", "10", "9", "0"}))
    package.loaded["squid/turtle/storage"] = STORAGE
    assert(ok, err)
end

test("Pokey retains scheduled returns without storage", function()
    local w = world()
    runPokey(w)
    assert(w.home_unloads == 3 and w.cleaned)
end)

test("Pokey skips scheduled trips with either storage kind", function()
    for _, name in ipairs({"enderstorage:ender_chest", "dimstorage:dimensional_chest", "minecraft:shulker_box"}) do
        local w = world()
        w.slots[16] = item(name, 1, 10000)
        runPokey(w)
        assert(w.home_unloads == 1 and w.cleaned and w.slots[16])
    end
end)

test("Pokey periodically sends sparse ore stacks through DimStorage", function()
    for _, interval in ipairs({1, 2}) do
        local w = world()
        w.slots[16] = item("dimstorage:dimensional_chest", 1, 10000)
        local mined = {}
        w.on_move = function()
            local here = w.nav.current_coord
            local bottom = here.x % 2 == 1
            if here.x >= 1 and here.x <= 4 and here.y == (bottom and 9 or 10) and not mined[here.x] then
                mined[here.x] = true
                if not w.slots[1] then w.slots[1] = item("minecraft:raw_iron", 1)
                else w.slots[1].count = w.slots[1].count + 1 end
            end
        end
        runPokey(w, {"4", "10", "9", tostring(interval), "vanilla_ores"})
        assert(w.home_unloads == 1 and w.output == 0 and w.cleaned)
        assert(total(w.slots[16].contents) == 4)
        assert(#w.placements == 4 / interval)
        assert(w.placements[1].x == interval)
        if interval == 1 then assert(w.placements[1].y == 9) end
    end
end)

test("periodic flush tries the next shulker even with free inventory slots", function()
    local w = world()
    w.slots[1] = item("minecraft:raw_iron", 10)
    w.slots[15] = item("minecraft:red_shulker_box", 1, 0)
    w.slots[16] = item("minecraft:blue_shulker_box", 1, 64)
    local ok, transferred = STORAGE.new(w.nav).unload(true)
    assert(ok and transferred == 10 and #w.placements == 2)
    assert(total(w.slots[16].contents) == 10 and not w.slots[1])
end)

test("periodic flush reports blocked storage despite free inventory slots", function()
    local w = world()
    w.slots[1] = item("minecraft:raw_iron", 10)
    w.slots[16] = item("dimstorage:dimensional_chest", 1, 0)
    local ok, transferred = STORAGE.new(w.nav).unload(true)
    assert(not ok and transferred == 0 and w.slots[1].count == 10)
end)

test("Pokey unloads a full inventory into linked storage in the field", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("enderstorage:ender_chest", 1, 10000)
    runPokey(w)
    assert(w.home_unloads == 1 and w.output == 0)
    assert(total(w.slots[16].contents) == 960)
end)

test("Pokey returns when storage rejects remaining items", function()
    local w = world()
    fill(w, 15)
    w.slots[16] = item("dimstorage:dimensional_chest", 1, 0)
    runPokey(w)
    assert(w.home_unloads == 2 and w.output == 960)
    assert(w.slots[16] and w.cleaned)
end)

test("Pokey refuels without trying to consume storage", function()
    local w = world()
    w.fuel = 0
    w.slots[1] = item("enderstorage:ender_chest", 1, 10000)
    w.slots[2] = item("minecraft:shulker_box", 1, 10000)
    w.slots[3] = item("minecraft:coal", 64)
    runPokey(w)
    assert(w.refueled["minecraft:coal"])
    assert(not w.refueled["enderstorage:ender_chest"] and not w.refueled["minecraft:shulker_box"])
    assert(w.slots[1] and w.slots[2] and w.cleaned)
end)

test("Pokey returns to refuel while using linked storage", function()
    local w = world()
    w.fuel = 5000
    w.slots[16] = item("enderstorage:ender_chest", 1, 10000)
    local low_fuel = false
    w.on_move = function()
        if not low_fuel and not w.home then
            w.fuel, low_fuel = 20, true
        elseif low_fuel and w.home and not w.refueled["minecraft:coal"] then
            w.slots[1] = item("minecraft:coal", 64)
        end
    end
    runPokey(w)
    assert(w.home_unloads == 2 and w.refueled["minecraft:coal"] and w.cleaned)
end)

test("Pokey empties full shulkers at home before resuming", function()
    local w = world()
    fill(w, 14)
    w.slots[15] = item("minecraft:red_shulker_box", 1, 64, {item("minecraft:diamond", 64)})
    w.slots[16] = item("minecraft:blue_shulker_box", 1, 64, {item("minecraft:diamond", 64)})
    runPokey(w)
    assert(w.home_unloads == 2 and w.output == 1024 and w.cleaned)
    assert(#w.slots[15].contents == 0 and #w.slots[16].contents == 0)
end)

test("Pokey rejects an inventory with no room to mine", function()
    local w = world()
    for slot = 1, 15 do w.slots[slot] = item("minecraft:shulker_box") end
    local ok, err = pcall(runPokey, w)
    assert(not ok and tostring(err):find("at least two inventory slots", 1, true))
end)

print(string.format("%d Pokey storage tests passed", passed))

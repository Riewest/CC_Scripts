-- Run from the repository root: lua tests/veinmine_test.lua
local function simulate(blocks, options, standalone)
    options = options or {}
    local world = { x = 0, y = 0, z = 0, heading = 0, fuel = options.fuel or "unlimited", digs = 0, moves = 0, output = {}, blocks = {} }
    local vectors = { {0, 0, 1}, {1, 0, 0}, {0, 0, -1}, {-1, 0, 0} }
    local function key(x, y, z) return x .. "," .. y .. "," .. z end
    for _, block in ipairs(blocks) do world.blocks[key(block[1], block[2], block[3])] = block[4] end
    local target = world.blocks[key(0, 0, 1)]
    local function falling(name)
        return name == "minecraft:sand" or name == "minecraft:gravel" or name == "test:tagged_falling"
    end
    local function coordinates(direction)
        local v = direction or vectors[world.heading + 1]
        return world.x + v[1], world.y + v[2], world.z + v[3]
    end
    local function inspect(direction)
        local x, y, z = coordinates(direction)
        local name = world.blocks[key(x, y, z)]
        if name then return true, { name = name, tags = { ["minecraft:falling_blocks"] = name == "test:tagged_falling" } } end
        return false, "No block to inspect"
    end
    local function dig(direction)
        local x, y, z = coordinates(direction)
        if options.failDig and world.digs == options.failDig then return false, "Protected" end
        local name = world.blocks[key(x, y, z)]
        assert(name == target or falling(name), "dug a different block")
        world.blocks[key(x, y, z)] = nil
        world.digs = world.digs + 1
        if options.settle then world.settling = {x, y, z} end
        return true
    end
    local function move(direction)
        local x, y, z = coordinates(direction)
        if options.failMove and world.moves == options.failMove
            and (not options.failAt or key(x, y, z) == options.failAt) then
            return false, "Blocked"
        end
        if options.transientMove and not world.failedMove then
            world.failedMove = true
            return false, "Falling entity"
        end
        if options.blockReturn and world.moves == 1 and x == 0 and y == 0 and z == 0 and not world.returnBlocked then
            world.returnBlocked = true
            world.blocks[key(x, y, z)] = options.blockReturn
        end
        if world.blocks[key(x, y, z)] then return false, "Blocked" end
        if world.fuel ~= "unlimited" then
            if world.fuel == 0 then return false, "Out of fuel" end
            world.fuel = world.fuel - 1
        end
        world.x, world.y, world.z = x, y, z
        world.moves = world.moves + 1
        return true
    end
    turtle = {
        turnRight = function() world.heading = (world.heading + 1) % 4; return true end,
        inspect = function() return inspect() end,
        inspectUp = function() return inspect({0, 1, 0}) end,
        inspectDown = function() return inspect({0, -1, 0}) end,
        dig = function() return dig() end,
        digUp = function() return dig({0, 1, 0}) end,
        digDown = function() return dig({0, -1, 0}) end,
        forward = function() return move() end,
        up = function() return move({0, 1, 0}) end,
        down = function() return move({0, -1, 0}) end,
        getFuelLevel = function() return world.fuel end,
        getItemCount = function() return (options.full or (options.fullAfter and world.digs >= options.fullAfter)) and 64 or 0 end,
    }
    sleep = function()
        if world.settling then
            local x, y, z = world.settling[1], world.settling[2], world.settling[3]
            while falling(world.blocks[key(x, y + 1, z)]) and not world.blocks[key(x, y, z)] do
                local above = world.blocks[key(x, y + 1, z)]
                world.blocks[key(x, y, z)] = above
                world.blocks[key(x, y + 1, z)] = nil
                y = y + 1
            end
            world.settling = nil
        end
    end
    if standalone then
        local oldPrint = print
        print = function(message) world.output[#world.output + 1] = tostring(message) end
        local ok, err = pcall(assert(loadfile("mining/veinmine.lua")))
        print = oldPrint
        assert(ok, err)
    else
        package.loaded["mining/veinmine"] = nil
        local miner = require("mining/veinmine")
        assert(world.digs == 0 and world.moves == 0, "require must not run the miner")
        world.success, world.reason, world.count, world.home = miner.mine()
    end
    world.block = function(x, y, z) return world.blocks[key(x, y, z)] end
    return world
end

local ore = "test:ore"
local blocks = {
    {0, 0, 1, ore}, {0, 0, 2, ore}, {1, 0, 1, ore}, {1, 0, 2, ore},
    {1, 1, 2, ore}, {1, -1, 2, ore}, {2, -1, 2, ore},
    {-1, 0, 0, ore}, -- Adjacent to the start, but disconnected from the vein.
    {0, 1, 1, "test:stone"},
}
local function atHome(world)
    return world.x == 0 and world.y == 0 and world.z == 0 and world.heading == 0
end

local complete = simulate(blocks)
assert(complete.success and complete.home and complete.count == 7 and atHome(complete))
assert(complete.block(-1, 0, 0) == ore and complete.block(0, 1, 1) == "test:stone")

local standalone = simulate({{0, 0, 1, ore}}, nil, true)
assert(standalone.digs == 1 and atHome(standalone) and standalone.output[1]:find("Mined 1 blocks", 1, true))

local empty = simulate({})
assert(not empty.success and empty.home and empty.count == 0 and atHome(empty))
assert(empty.reason:find("No block", 1, true))

local lowFuel = simulate(blocks, {fuel = 2})
assert(not lowFuel.success and lowFuel.home and lowFuel.count == 1 and atHome(lowFuel))
assert(lowFuel.reason:find("fuel", 1, true) and lowFuel.fuel == 0)

local full = simulate(blocks, {full = true})
assert(not full.success and full.home and full.count == 0 and atHome(full))
assert(full.reason:find("inventory", 1, true))

local protected = simulate(blocks, {failDig = 1})
assert(not protected.success and protected.home and protected.count == 1 and atHome(protected))
assert(protected.reason:find("Protected", 1, true))

local blockedEntry = simulate(blocks, {failMove = 1, failAt = "0,0,2"})
assert(not blockedEntry.success and blockedEntry.home and blockedEntry.count == 2 and atHome(blockedEntry))
assert(blockedEntry.reason:find("enter", 1, true))

local blockedReturn = simulate({{0, 0, 1, ore}}, {failMove = 1})
assert(not blockedReturn.success and not blockedReturn.home and blockedReturn.count == 1)
assert(blockedReturn.reason:find("return home", 1, true) and blockedReturn.heading == 0)

local fallingStack = simulate({
    {0, 0, 1, ore}, {0, 1, 1, "minecraft:sand"}, {0, 2, 1, "minecraft:gravel"},
    {0, 3, 1, "test:tagged_falling"}, {0, 4, 1, "test:stone"},
}, {settle = true})
assert(fallingStack.success and fallingStack.count == 1 and fallingStack.digs == 4 and atHome(fallingStack))
assert(fallingStack.block(0, 4, 1) == "test:stone")

local fallingTarget = simulate({
    {0, 0, 1, "minecraft:gravel"}, {0, 1, 1, "minecraft:gravel"}, {0, 2, 1, "minecraft:gravel"},
}, {settle = true})
assert(fallingTarget.success and fallingTarget.count == 3 and fallingTarget.digs == 3 and atHome(fallingTarget))

local returnFall = simulate({{0, 0, 1, ore}}, {blockReturn = "minecraft:sand"})
assert(returnFall.success and returnFall.count == 1 and returnFall.digs == 2 and atHome(returnFall))
local returnTarget = simulate({{0, 0, 1, ore}}, {blockReturn = ore})
assert(returnTarget.success and returnTarget.count == 2 and returnTarget.digs == 2 and atHome(returnTarget))
local returnSolid = simulate({{0, 0, 1, ore}}, {blockReturn = "test:stone"})
assert(not returnSolid.success and not returnSolid.home and returnSolid.digs == 1)
assert(returnSolid.reason:find("test:stone", 1, true))
local fullDuringFall = simulate({{0, 0, 1, ore}, {0, 1, 1, "minecraft:sand"}}, {settle = true, fullAfter = 1})
assert(not fullDuringFall.success and fullDuringFall.home and fullDuringFall.digs == 1 and atHome(fullDuringFall))
assert(fullDuringFall.reason:find("inventory", 1, true))
local protectedFall = simulate({{0, 0, 1, ore}, {0, 1, 1, "minecraft:sand"}}, {settle = true, failDig = 1})
assert(not protectedFall.success and protectedFall.home and protectedFall.count == 1 and atHome(protectedFall))
assert(protectedFall.reason:find("Protected", 1, true))
local fullOnReturn = simulate({{0, 0, 1, ore}}, {blockReturn = "minecraft:sand", fullAfter = 1})
assert(not fullOnReturn.success and not fullOnReturn.home and fullOnReturn.count == 1)
assert(fullOnReturn.reason:find("inventory", 1, true))
local temporaryEntity = simulate({{0, 0, 1, ore}}, {transientMove = true})
assert(temporaryEntity.success and temporaryEntity.count == 1 and atHome(temporaryEntity))
print("veinmine tests passed")
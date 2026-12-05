-- Run from the repository root: lua tests/staircase_test.lua
local function simulate(args, options)
    options = options or {}
    local world = { x = 0, y = 0, heading = 0, moves = 0, backwards = 0, forwardDigs = 0, blocks = {}, output = {}, digs = 0, fuel = options.fuel or "unlimited" }
    local function facing() return world.heading == 0 and 1 or -1 end
    local function key(x, y) return x .. "," .. y end
    local function block(x, y)
        local value = world.blocks[key(x, y)]
        if value ~= nil then return value or nil end
        if x == 0 and y == 0 then return nil end
        if y <= (options.bedrock or -20) then return "minecraft:bedrock" end
        if y > 10 then return nil end
        return "minecraft:stone"
    end
    local function set(x, y, value) world.blocks[key(x, y)] = value or false end
    for _, entry in ipairs(options.blocks or {}) do set(entry[1], entry[2], entry[3]) end
    local function inspect(dx, dy)
        local name = block(world.x + dx, world.y + dy)
        if name then return true, { name = name, tags = {} } end
        return false, "No block to inspect"
    end
    local function dig(dx, dy)
        local x, y = world.x + dx, world.y + dy
        local name = block(x, y)
        if not name then return false, "Nothing to dig here" end
        if name == "minecraft:bedrock" or name == "test:protected" then return false, "Unbreakable block" end
        set(x, y, nil)
        world.digs = world.digs + 1
        -- Simulate a falling stack settling into the newly cleared space.
        local above = block(x, y + 1)
        while above == "minecraft:gravel" or above == "minecraft:sand" do
            set(x, y, above)
            set(x, y + 1, nil)
            y = y + 1
            above = block(x, y + 1)
        end
        return true
    end
    local function move(dx, dy)
        if world.fuel ~= "unlimited" and world.fuel <= 0 then return false, "Out of fuel" end
        if block(world.x + dx, world.y + dy) then return false, "Movement obstructed" end
        world.x, world.y = world.x + dx, world.y + dy
        world.moves = world.moves + 1
        if world.fuel ~= "unlimited" then world.fuel = world.fuel - 1 end
        return true
    end
    turtle = {
        getFuelLevel = function() return world.fuel end,
        forward = function() return move(facing(), 0) end,
        back = function() world.backwards = world.backwards + 1; return move(-facing(), 0) end,
        turnLeft = function() world.heading = (world.heading + 1) % 4; return true end,
        up = function() return move(0, 1) end,
        down = function() return move(0, -1) end,
        inspect = function() return inspect(facing(), 0) end,
        inspectUp = function() return inspect(0, 1) end,
        inspectDown = function() return inspect(0, -1) end,
        dig = function() world.forwardDigs = world.forwardDigs + 1; return dig(facing(), 0) end,
        digUp = function() return dig(0, 1) end,
        digDown = function() return dig(0, -1) end,
        attack = function() return false end,
        attackUp = function() return false end,
        attackDown = function() return false end,
    }
    sleep = function() end
    local originalPrint = print
    print = function(message) world.output[#world.output + 1] = tostring(message) end
    local ok, err = pcall(assert(loadfile("helpers/staircase.lua")), table.unpack(args))
    print = originalPrint
    assert(ok, err)
    world.block = block
    world.messages = table.concat(world.output, "\n")
    return world
end

local finite = simulate({"3"})
assert(finite.x == 3 and finite.y == -3 and finite.messages:find("Completed 3 level", 1, true))
for x = 0, 3 do
    for y = -x, -x + 4 do assert(not finite.block(x, y), "staircase column not clear") end
    assert(finite.block(x, -x - 1), "staircase floor missing")
end

local long = simulate({"12"}, {bedrock = -30})
assert(long.x == 12 and long.y == -12 and long.heading == 0)
assert(long.messages:find("Completed 12 level", 1, true))
assert(long.moves == 8 + 8 * 12, "unexpected movement count")
assert(long.backwards == 0 and long.forwardDigs >= 4 * 12, "stairs were not cleared forwards")
for x = 0, 12 do
    for y = -x, -x + 4 do assert(not long.block(x, y), "staircase column not clear") end
    assert(long.block(x, -x - 1), "staircase floor missing")
end

local bedrock = simulate({}, {bedrock = -4})
assert(bedrock.x == 3 and bedrock.y == -3 and bedrock.messages:find("Bedrock", 1, true))
assert(bedrock.messages:find("Completed 3 level", 1, true))
local boundary = simulate({}, {bedrock = -6})
assert(boundary.x == 5 and boundary.y == -5 and boundary.heading == 0)
assert(boundary.messages:find("Completed 5 level", 1, true))
local immediate = simulate({}, {bedrock = -1})
assert(immediate.x == 0 and immediate.y == 0 and immediate.messages:find("Bedrock", 1, true))

local falling = simulate({"1"}, {blocks = {
    {0, 4, "minecraft:gravel"}, {0, 5, "minecraft:sand"}, {0, 6, "minecraft:gravel"},
    {1, 2, "minecraft:sand"}, {1, 3, "minecraft:gravel"}, {1, 4, "minecraft:sand"},
}})
assert(falling.x == 1 and falling.y == -1)
for x = 0, 1 do
    for y = -x, -x + 4 do assert(not falling.block(x, y), "falling block left in stair") end
end
assert(falling.block(0, 6) == nil and falling.block(1, 4) == nil)

local protected = simulate({"1"}, {blocks = {{1, -1, "test:protected"}}})
assert(protected.x == 0 and protected.y == 0 and protected.messages:find("Unbreakable", 1, true))
local partial = simulate({"5"}, {blocks = {{3, -3, "test:protected"}}})
assert(partial.x == 2 and partial.y == -2 and partial.heading == 0)
assert(partial.messages:find("Completed 2 level", 1, true))
for x = 0, 2 do
    for y = -x, -x + 4 do assert(not partial.block(x, y), "partial staircase column not clear") end
end
local insufficient = simulate({"1"}, {fuel = 8})
assert(insufficient.x == 0 and insufficient.y == 0 and insufficient.messages:find("not enough fuel", 1, true))
local invalid = simulate({"1.5"})
assert(invalid.digs == 0 and invalid.messages:find("Usage", 1, true))
print("staircase tests passed")
-- Dig a one-block-wide, five-block-high staircase in the direction faced.
-- Usage: staircase [levels]  (omit levels to continue until bedrock)
-- The turtle stays at the bottom of the staircase; supply fuel before starting.

local args = { ... }
local levels = args[1] and tonumber(args[1])
if #args > 1 or (args[1] and (not levels or levels < 1 or levels % 1 ~= 0)) then
    print("Usage: staircase [positive integer levels]")
    return
end

local HEIGHT = 5
local MAX_ATTEMPTS = 256
local completed = 0

local directions = {
    forward = { move = turtle.forward, dig = turtle.dig, inspect = turtle.inspect, attack = turtle.attack },
    up = { move = turtle.up, dig = turtle.digUp, inspect = turtle.inspectUp, attack = turtle.attackUp },
    down = { move = turtle.down, dig = turtle.digDown, inspect = turtle.inspectDown, attack = turtle.attackDown },
}

local function hasFuel(amount)
    local fuel = turtle.getFuelLevel()
    return fuel == "unlimited" or fuel >= amount
end

-- Retry falling blocks and temporary entities, but never loop forever on an
-- unbreakable block, a protected block, an entity, or the edge of the world.
local function move(direction)
    local action = directions[direction]
    for _ = 1, MAX_ATTEMPTS do
        if not hasFuel(1) then return false, "Out of fuel" end
        local moved, reason = action.move()
        if moved then return true end

        local present, block = action.inspect()
        if present then
            if block.name == "minecraft:bedrock" then return false, "Bedrock" end
            local dug, digReason = action.dig()
            if not dug then return false, digReason or "Cannot dig " .. direction end
        else
            action.attack()
        end
        sleep(0.2)
    end
    return false, "Cannot move " .. direction .. " after repeated attempts"
end

-- Sand and gravel immediately above the ceiling would fall into the cleared
-- staircase once the turtle descends. Remove the falling stack, not the roof.
local function isFallingBlock(block)
    local name = block.name
    local tags = block.tags or {}
    return tags["minecraft:falling_blocks"] or name == "minecraft:gravel"
        or name == "minecraft:sand" or name == "minecraft:red_sand"
        or name == "minecraft:suspicious_sand" or name == "minecraft:suspicious_gravel"
        or name:match("_concrete_powder$") ~= nil
        or name == "minecraft:anvil" or name == "minecraft:chipped_anvil"
        or name == "minecraft:damaged_anvil"
end

local function clearCeiling()
    for _ = 1, MAX_ATTEMPTS do
        local present, block = turtle.inspectUp()
        if not present or not isFallingBlock(block) then return true end
        local dug, reason = turtle.digUp()
        if not dug then return false, reason or "Cannot clear falling blocks above ceiling" end
        sleep(0.2)
    end
    return false, "Too many falling blocks above ceiling"
end

local function clearColumn()
    -- Reserve enough fuel to return to the stair after climbing.
    if not hasFuel(2 * (HEIGHT - 1)) then return false, "Not enough fuel to clear the next column" end
    local climbed = 0
    local ok, reason = true, nil
    for _ = 1, HEIGHT - 1 do
        ok, reason = move("up")
        if not ok then break end
        climbed = climbed + 1
    end
    if ok then ok, reason = clearCeiling() end

    for _ = 1, climbed do
        local descended, descentReason = move("down")
        if not descended then return false, "Could not return to stair: " .. descentReason end
    end
    return ok, reason
end

-- Clear the next column from the front. Recheck after each dig so falling
-- blocks have time to settle into the space before we continue.
local function clearForward()
    for _ = 1, MAX_ATTEMPTS do
        local present, block = turtle.inspect()
        if not present then return true end
        if block.name == "minecraft:bedrock" then return false, "Bedrock" end
        local dug, reason = turtle.dig()
        if not dug then return false, reason or "Cannot dig forward" end
        sleep(0.2)
    end
    return false, "Too many falling blocks in the next column"
end

local ok, reason = clearColumn()
if not ok then
    print("Stopped while clearing the starting column: " .. reason)
    return
end

while not levels or completed < levels do
    -- Climb within the already-cleared column, dig the next column from the
    -- top down, and step straight into it. No horizontal return trip is needed.
    if not hasFuel(2 * (HEIGHT - 2) + 2) then
        print("Stopped: not enough fuel for another stair.")
        break
    end

    local climbed = 0
    for _ = 1, HEIGHT - 2 do
        ok, reason = move("up")
        if not ok then break end
        climbed = climbed + 1
    end
    while ok do
        ok, reason = clearForward()
        if not ok or climbed == 0 then break end
        ok, reason = move("down")
        if ok then climbed = climbed - 1 end
    end

    -- On failure, return to the last completed stair before stopping.
    while climbed > 0 do
        local descended, descentReason = move("down")
        if not descended then print("Could not return to stair: " .. descentReason); return end
        climbed = climbed - 1
    end
    if not ok then print("Stopped: " .. reason); break end

    ok, reason = move("forward")
    if not ok then print("Stopped: " .. reason); break end
    ok, reason = move("down")
    if not ok then
        local returned, backReason = turtle.back()
        if not returned then print("Could not return to the previous stair: " .. (backReason or "blocked")) end
        print("Stopped: " .. reason)
        break
    end
    completed = completed + 1
end

print("Completed " .. completed .. " level(s) down.")
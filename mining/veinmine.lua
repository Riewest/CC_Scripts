-- Mine the connected blocks matching the block in front of the turtle.
-- require("mining/veinmine").mine() returns success, reason, blocksMined, returnedHome.
local veinmine = {}

local directions = {
    { x = 0, y = 0, z = 1, heading = 0 },
    { x = 1, y = 0, z = 0, heading = 1 },
    { x = 0, y = 0, z = -1, heading = 2 },
    { x = -1, y = 0, z = 0, heading = 3 },
    { x = 0, y = 1, z = 0 },
    { x = 0, y = -1, z = 0 },
}
local opposite = { 3, 4, 1, 2, 6, 5 }
local MAX_MOVE_ATTEMPTS = 256
local MAX_EMPTY_ATTEMPTS = 10
local SETTLE_TIME = 0.4

local function isFallingBlock(block)
    local name = block.name
    local tags = block.tags or {}
    return tags["minecraft:falling_blocks"] or name == "minecraft:sand"
        or name == "minecraft:red_sand" or name == "minecraft:gravel"
        or name == "minecraft:suspicious_sand" or name == "minecraft:suspicious_gravel"
        or name == "minecraft:anvil" or name == "minecraft:chipped_anvil"
        or name == "minecraft:damaged_anvil" or name:match("_concrete_powder$") ~= nil
end

local function key(x, y, z)
    return x .. "," .. y .. "," .. z
end

function veinmine.mine()
    if not turtle then return false, "Requires a turtle", 0, true end

    local found, target = turtle.inspect()
    if not found then return false, "No block in front of the turtle", 0, true end

    local heading = 0
    local mined = 0
    local active = { [key(0, 0, 0)] = true }
    -- The root is only allowed to explore forward: other blocks beside the
    -- starting position are not necessarily part of the target vein.
    local stack = { { x = 0, y = 0, z = 0, nextDirection = 1, root = true } }
    local reason

    local function face(direction)
        if direction.heading == nil then return end
        while heading ~= direction.heading do
            turtle.turnRight()
            heading = (heading + 1) % 4
        end
    end

    local function inspect(direction)
        face(direction)
        if direction.y == 1 then return turtle.inspectUp() end
        if direction.y == -1 then return turtle.inspectDown() end
        return turtle.inspect()
    end

    local function dig(direction)
        if direction.y == 1 then return turtle.digUp() end
        if direction.y == -1 then return turtle.digDown() end
        return turtle.dig()
    end

    local function move(direction)
        face(direction)
        if direction.y == 1 then return turtle.up() end
        if direction.y == -1 then return turtle.down() end
        return turtle.forward()
    end

    local function hasEmptySlot()
        for slot = 1, 16 do
            if turtle.getItemCount(slot) == 0 then return true end
        end
        return false
    end

    -- Falling blocks may refill an excavated position, including the path
    -- home. Only clear the target or known falling blocks, never other blocks.
    local function moveClearingFalls(direction)
        local lastError
        local emptyAttempts = 0
        for _ = 1, MAX_MOVE_ATTEMPTS do
            local ok, err = move(direction)
            if ok then return true end
            lastError = err
            local exists, block = inspect(direction)
            if exists then
                emptyAttempts = 0
                if block.name ~= target.name and not isFallingBlock(block) then
                    return false, "Blocked by " .. block.name
                end
                if not hasEmptySlot() then return false, "No empty inventory slots" end
                local dug, digError = dig(direction)
                if not dug then return false, "Could not clear " .. block.name .. ": " .. tostring(digError) end
                if block.name == target.name then mined = mined + 1 end
            else
                emptyAttempts = emptyAttempts + 1
                if emptyAttempts >= MAX_EMPTY_ATTEMPTS then
                    return false, "Movement blocked after repeated attempts: " .. tostring(lastError)
                end
            end
            -- A falling block can be an entity before it settles, so a failed
            -- move with no inspectable block also needs a bounded retry.
            sleep(SETTLE_TIME)
        end
        return false, "Movement blocked after repeated attempts: " .. tostring(lastError)
    end

    while #stack > 0 do
        local current = stack[#stack]
        local limit = current.root and 1 or #directions
        if reason or current.nextDirection > limit then
            if #stack == 1 then break end
            local back = directions[opposite[current.entered]]
            local ok, err = moveClearingFalls(back)
            if not ok then
                face(directions[1])
                local prior = reason and (reason .. "; ") or ""
                return false, prior .. "Could not return home: " .. tostring(err), mined, false
            end
            active[key(current.x, current.y, current.z)] = nil
            table.remove(stack)
        else
            local index = current.nextDirection
            current.nextDirection = index + 1
            local direction = directions[index]
            local x, y, z = current.x + direction.x, current.y + direction.y, current.z + direction.z
            local position = key(x, y, z)
            if not active[position] then
                local exists, data = inspect(direction)
                if exists and data.name == target.name then
                    local fuel = turtle.getFuelLevel()
                    -- One step into this block and one step back, plus the
                    -- entire existing path to the starting position.
                    if fuel ~= "unlimited" and fuel < #stack + 1 then
                        reason = "Not enough fuel to mine and return home"
                    elseif not hasEmptySlot() then
                        reason = "No empty inventory slots"
                    else
                        local ok, err = dig(direction)
                        if not ok then
                            reason = "Could not dig target block: " .. tostring(err)
                        else
                            mined = mined + 1
                            sleep(SETTLE_TIME)
                            ok, err = moveClearingFalls(direction)
                            if not ok then
                                reason = "Could not enter mined block: " .. tostring(err)
                            else
                                active[position] = true
                                stack[#stack + 1] = { x = x, y = y, z = z, nextDirection = 1, entered = index }
                            end
                        end
                    end
                end
            end
        end
    end

    face(directions[1])
    return reason == nil, reason, mined, true
end

-- require passes the module name as the first argument; an invocation with no
-- arguments runs immediately from the shell.
local moduleName = ...
if moduleName == "mining/veinmine" or moduleName == "mining.veinmine" or moduleName == "veinmine" then
    return veinmine
end

if moduleName ~= nil then
    print("Usage: veinmine (no arguments)")
else
    local ok, reason, count, home = veinmine.mine()
    if ok then
        print("Mined " .. count .. " blocks and returned home.")
    else
        print("Stopped after mining " .. count .. " blocks: " .. reason)
        if not home then print("Warning: turtle could not return to its starting position.") end
    end
end
return veinmine
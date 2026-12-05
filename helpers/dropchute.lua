-- Dig a shaft to bedrock, place water at the bottom, and return.
-- Usage: helpers/dropchute
-- Supply a water bucket and enough fuel for the round trip.
-- Exposed lava stops descent and prevents water placement.

if not turtle then error("Requires a Turtle") end

local depth = 0
local selected = turtle.getSelectedSlot()
local waterSlot

for slot = 1, 16 do
    local item = turtle.getItemDetail(slot)
    if item and item.name == "minecraft:water_bucket" then
        waterSlot = slot
        break
    end
end

if not waterSlot then
    error("Put a water bucket in the turtle first.")
end

local function isLava(inspect)
    local exists, block = inspect()
    return exists and (
        block.name == "minecraft:lava"
        or block.name == "minecraft:flowing_lava"
        or (block.tags and block.tags["minecraft:lava"])
    )
end

local function lavaNearby()
    local found = isLava(turtle.inspectDown)
        or isLava(turtle.inspectUp)

    for side = 1, 4 do
        if isLava(turtle.inspect) then found = true end
        turtle.turnRight()
    end

    return found
end

local ok, reason = pcall(function()
    local blocked = 0

    while true do
        if lavaNearby() then
            error("Lava detected. Returning without water.", 0)
        end

        local exists, block = turtle.inspectDown()
        if exists and block.name == "minecraft:bedrock" then
            break
        end

        local fuel = turtle.getFuelLevel()
        if fuel ~= "unlimited" and fuel < depth + 4 then
            error("Fuel reserve reached. Returning without water.", 0)
        end

        -- Try moving first; this also handles water and empty space.
        if turtle.down() then
            depth = depth + 1
            blocked = 0
        else
            local dug, message = turtle.digDown()
            blocked = blocked + 1
            if blocked >= 10 then
                error("Cannot descend: " .. tostring(message), 0)
            end
            sleep(0.2)
        end
    end

    if depth == 0 then
        error("Already above bedrock; no shaft to fill.", 0)
    end

    -- Move up so the block below is empty for the water source.
    if not turtle.up() then
        error("Cannot move up to place water.", 0)
    end
    depth = depth - 1

    turtle.select(waterSlot)
    local placed, message = turtle.placeDown()
    if not placed then
        error("Could not place water: " .. tostring(message), 0)
    end

    print("Water placed.")
end)

print("Returning up " .. depth .. " blocks...")

while depth > 0 do
    local moved = false
    for attempt = 1, 10 do
        if turtle.up() then
            moved = true
            break
        end
        turtle.digUp()
        sleep(0.2)
    end

    if not moved then
        error("Return blocked. Still " .. depth .. " blocks below start.")
    end
    depth = depth - 1
end

turtle.select(selected)
if not ok then print(reason) end
print("Back at starting height.")

-- Carried storage for mining turtles. No inventory changes occur on require.
local storage = {}

function storage.kind(item)
    local name = item and item.name
    if name == "enderstorage:ender_chest" or name == "dimstorage:dimensional_chest" then
        return "linked"
    end
    if name == "minecraft:shulker_box" or (name and name:match("^minecraft:[a-z_]+_shulker_box$")) then
        return "portable"
    end
end

function storage.isStorage(item)
    return storage.kind(item) ~= nil
end

function storage.hasStorage()
    for slot = 1, 16 do
        if storage.isStorage(turtle.getItemDetail(slot)) then return true end
    end
    return false
end

function storage.hasSpace()
    -- Keep one free slot as a buffer for the next dig's drops.
    local free = 0
    for slot = 1, 16 do
        if turtle.getItemCount(slot) == 0 then free = free + 1 end
    end
    return free > 1
end

function storage.new(nav)
    local self = {}
    local active = false

    local function verify(suffix, name)
        local exists, block = turtle["inspect" .. suffix]()
        if not exists or block.name ~= name then
            error("Placed storage changed or disappeared; stopped to protect items")
        end
    end

    -- The callback may turn, but must not move the turtle or invoke mining.
    local function withContainer(slot, callback, home_heading)
        if active then error("Recursive storage operation") end
        local item = turtle.getItemDetail(slot)
        local count = turtle.getItemCount(slot)
        local heading, selected = nav.direction, turtle.getSelectedSlot()
        local placed, suffix, placement_heading
        local candidates = {
            {suffix = "Up"},
            {suffix = "", heading = heading},
            {suffix = "", heading = (heading + 1) % 4},
            {suffix = "", heading = (heading + 2) % 4},
            {suffix = "", heading = (heading + 3) % 4},
            {suffix = "Down"}
        }
        active = true
        for _, candidate in ipairs(candidates) do
            nav:turnDir(candidate.heading or heading)
            if not (candidate.suffix == "" and candidate.heading == home_heading)
                and not turtle["detect" .. candidate.suffix]() then
                turtle.select(slot)
                if turtle["place" .. candidate.suffix]() then
                    placed, suffix, placement_heading = true, candidate.suffix, nav.direction
                    break
                end
            end
        end
        if not placed then
            nav:turnDir(heading)
            turtle.select(selected)
            active = false
            return false
        end

        local ok, failure = pcall(function()
            verify(suffix, item.name)
            callback(suffix, slot, placement_heading, item.name)
        end)
        -- Always attempt recovery, including after a transfer error.
        nav:turnDir(placement_heading)
        local recovered, recovery_error = pcall(function()
            verify(suffix, item.name)
            turtle.select(slot)
            if not turtle["dig" .. suffix]() then error("Could not break placed storage") end
            local recovered_item = turtle.getItemDetail(slot)
            if not recovered_item or recovered_item.name ~= item.name or turtle.getItemCount(slot) ~= count then
                error("Storage was not recovered into its reserved slot")
            end
        end)
        nav:turnDir(heading)
        turtle.select(selected)
        active = false
        if not recovered then error("Storage recovery failed; mining stopped: " .. tostring(recovery_error)) end
        if not ok then error(failure) end
        return true
    end

    -- Periodic unloads flush all loose items, even when inventory has room.
    function self.unload(flush)
        local transferred = 0
        local function finished()
            if not flush then return storage.hasSpace() end
            for slot = 1, 16 do
                local item = turtle.getItemDetail(slot)
                if item and not storage.isStorage(item) then return false end
            end
            return true
        end
        if flush and finished() then return true, 0 end
        -- Try every linked chest before using finite portable storage.
        for _, kind in ipairs({"linked", "portable"}) do
            for slot = 1, 16 do
                if storage.kind(turtle.getItemDetail(slot)) == kind then
                    withContainer(slot, function(suffix, reserved, heading, name)
                        for source = 1, 16 do
                            local item = turtle.getItemDetail(source)
                            if source ~= reserved and item and not storage.isStorage(item) then
                                verify(suffix, name)
                                turtle.select(source)
                                local before = turtle.getItemCount(source)
                                turtle["drop" .. suffix]()
                                transferred = transferred + before - turtle.getItemCount(source)
                            end
                        end
                    end)
                    if finished() then return true, transferred end
                end
            end
        end
        return finished(), transferred
    end

    function self.emptyHome(home_heading)
        local function emptyLoose(reserved)
            nav:turnDir(home_heading)
            for slot = 1, 16 do
                local item = turtle.getItemDetail(slot)
                if slot ~= reserved and item and not storage.isStorage(item) then
                    turtle.select(slot)
                    while turtle.getItemCount(slot) > 0 do
                        if not peripheral.hasType("front", "inventory") then
                            error("Home output inventory is missing or inaccessible")
                        end
                        local before = turtle.getItemCount(slot)
                        turtle.drop()
                        if turtle.getItemCount(slot) == before then
                            print("Home chest is full or blocked; waiting for space...")
                            sleep(2)
                        end
                    end
                end
            end
        end

        emptyLoose()
        for slot = 1, 16 do
            if storage.kind(turtle.getItemDetail(slot)) == "portable" then
                while not withContainer(slot, function(suffix, reserved, heading, name)
                    while true do
                        emptyLoose(reserved)
                        local target
                        for candidate = 1, 16 do
                            if candidate ~= reserved and turtle.getItemCount(candidate) == 0 then
                                target = candidate
                                break
                            end
                        end
                        if not target then error("No free slot to empty portable storage") end
                        nav:turnDir(heading)
                        verify(suffix, name)
                        turtle.select(target)
                        if not turtle["suck" .. suffix](turtle.getItemSpace(target)) then break end
                    end
                    emptyLoose(reserved)
                end, home_heading) do
                    print("Clear an adjacent space to empty portable storage...")
                    sleep(2)
                end
            end
        end
        nav:turnDir(home_heading)
        turtle.select(1)
    end

    return self
end

return storage

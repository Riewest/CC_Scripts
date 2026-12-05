local inv = peripheral.wrap("right")

while true do
    if inv.list()[1] then
        redstone.setOutput("right", true)
        sleep(0.1)
        redstone.setOutput("right", false)
    end
    sleep(0.1)
end

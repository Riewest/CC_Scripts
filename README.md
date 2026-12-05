# CC_Scripts

A common place for my computercraft scripts. Use the [sgit](sgit.lua) script to download all scripts to a computercraft computer

## [Old Scripts/Pastebin](https://pastebin.com/u/Riewest14)

<!-- TODO: Upload sgit to pastebin when stable and insert code here -->
## Setup Computer/Turtle
Run the following
```lua
pastebin run HuSsRvQw
```

## Info
- ### [./squid](squid/)
  This is a common library for alot of the scripts in here and where new common code should be added. One of the more useful things in this library is the `squid.turtle.gps.goTo()` function which will allow the turtle to move to the given destination.

  **Important: If you are loading this library from a separate sub directory you need to add the root dir to the package.path. See example below.**
  ```lua
  -- Adds the root dir "/" to the lua path and loads squid
  package.path = ";/?;/?.lua;/?/init.lua" .. package.path
  local squid = require("squid")
  ```

  Example Imports:
  ```lua
  -- Access to everything in the squid library
  local squid = require("squid") 
  squid.util.findModem() -- Example Usage


  -- Access to everything in the turtle sub 
  local sturtle = require("squid/turtle") directory
  sturtle.inv.findEmptySlot() -- Example Usage


  -- Access to only the turtle gps functions
  local mygps = require("squid/turtle/gps") 
  mygps.gpsInit() -- Should be called when a turtle is turned on
  local newLocation = vector.new(10,66,10)
  local travelHeight = newLocation.y + 5
  mygps.goTo(newLocation, travelHeight, "south") 
  -- Travel to the above coords and face south when it gets there
  ```

- ### [./helpers](helpers/) 
  Useful one off scripts (example: gps-deploy)

  [staircase.lua](helpers/staircase.lua) digs a one-block-wide, five-block-high staircase in the direction the turtle faces. Run `staircase [levels]` with an optional positive number of levels; without one, it stops at bedrock. Fuel the turtle before starting; it remains at the bottom.

- ### [./mining](mining/)
  [veinmine.lua](mining/veinmine.lua) mines the face-connected vein of the exact block type in front of a mining turtle, including blocks above and below. Run `mining/veinmine` with no arguments, or load it with `local veinmine = require("mining/veinmine")` and call `veinmine.mine()`. Add the repository root to `package.path` as shown above if needed.

  `mine()` returns `success, reason, blocksMined, returnedHome`; `reason` is nil on success and the count includes only blocks matching the target. It stops before mining if no inventory slot is empty or there is not enough fuel to retrace its path. It clears sand, gravel, concrete powder, anvils and blocks tagged `minecraft:falling_blocks` when they obstruct the route, including on the way home; these extra blocks are not included in the count. It retries temporarily falling entities but stops on other obstructions or after repeated failures. Other modded falling blocks need the tag to be recognized. It does not refuel, unload, or attack. It attempts to return to its starting position and facing even after a failure, but a blocked return path or full inventory can prevent this. Drops may still be lost if they do not fit; keep inventory space available. Pointing at a common block such as stone can mine a very large connected area.

- ### [./farming](farming/)
  [tree.lua](farming/tree.lua) farms Dynamic Trees without a seed database. Put the desired sapling or seed in slot 1, fuel the turtle, and place an output inventory directly below it. The turtle starts at planting-block height, facing the near-left corner of the planting square; the square extends forward and to the right.

  Run `tree [scan width] [base width] [check seconds] [fall seconds] [minimum radius]`. Defaults are `5 1 30 10 8` for an oak-sized base. For a 3×3 planting square, for example, use `tree 9 3`. The scan is a square centered on the planting square (when the difference is odd, the extra row and column are on the far/right side). Use a larger scan for trees that scatter drops farther away.

  The turtle cuts recognized Dynamic Trees branch blocks or blocks tagged as logs, waits ten seconds by default for the tree to fall, collects drops at ground level, and plants one seed per square using forward placement. Increase the fall delay for trees that take longer to drop their items. It keeps slot 1's seed type, including enough additional seeds for a large base when possible, and puts excess items in the inventory below. The ground-level scan area and a one-block margin on its left and right must be clear. For multi-block bases, keep the space above and one block around the planting area clear; each empty planting square needs an empty adjacent square for the turtle to stand in. If a route is blocked, fuel is insufficient, the output is full, a seed runs out, or a block is unrecognized, it stops rather than digging an obstruction. The tree mod and species must actually support the chosen planting layout; a wider base setting alone does not force a tree to grow large.

  After scanning, the turtle returns by a shortest route through already visited squares rather than repeating the sweep. If that route becomes blocked, it attempts to retrace its steps; leave extra fuel for an unexpected detour.

  In the normal mode, the turtle waits until the branch directly in front reaches the minimum `radius` block state before cutting. Radius is a trunk-thickness threshold, not a guarantee of full height or maturity; different species and mod versions may need different values. For example, `tree 9 3 30 10 12` waits for radius 12. Check the branch's reported radius on a suitably grown tree before choosing a larger value, as some trees may never reach it. If the branch does not expose a radius, the turtle stops instead of cutting blindly.

  **Dynamic Trees Greatwood:** Use wide mode, for example `tree 9 1 30 10 8 wide 600`. Put the turtle at planting-block height with the output inventory below it; the single seed goes **two blocks directly in front**, leaving one clear block between the turtle and the seed. Keep the 3×3 ground-level area around the seed clear, with ample overhead and lateral space for growth and the scan. Use a larger scan if drops land outside it. The turtle waits for a Dynamic Trees trunk shell in the intermediate block, then waits 600 seconds by default before digging that shell. The last argument changes that wait; it starts again on restart and does not guarantee maturity. The fifth argument is unused in wide mode and must be at most 8: the shell does not expose the center branch's radius. Shells do not identify their tree species, so keep other trees away from the intermediate block. Shell cutting is based on the mod's current behavior and must be tested with your installed versions; the turtle stops if the shell remains after the fall delay. Do not use a 3×3 seed layout for a single Dynamic Trees Greatwood.

- ### [./ae2](ae2/) 
  Programs for use with AppliedEnergistics2 mod

- ### [./pastebins](pastebins/) 
  Programs that also need to be kept up to date on pastebin

- ### [./tests](tests/) 
  Programs that are ran to test another's program functionality or show things are working as they should
